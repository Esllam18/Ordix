"""Opt-in integration using an isolated temporary schema, never existing records."""
import os
from uuid import uuid4

import pytest
from sqlalchemy import create_engine, text
from sqlalchemy.engine import make_url

from app.core.database import database_url
from app.modules.organizations.team_domain import TeamDenied, TeamConflict
from app.modules.organizations.team_repository import SqlTeamRepository

pytestmark = pytest.mark.skipif(os.environ.get("ORDIX_TEST_POSTGRES") != "1",
                                reason="Enable local PostgreSQL integration explicitly")


def test_membership_and_audit_transaction():
    url = make_url(database_url())
    assert url.host in ("127.0.0.1", "localhost") and url.database == "ordix" and url.port == 5434
    schema = "ordix_test_" + uuid4().hex
    root = create_engine(url)
    engine = None
    try:
        with root.begin() as c:
            c.execute(text(f"CREATE SCHEMA {schema}"))
        engine = create_engine(url, connect_args={"options": f"-csearch_path={schema}"})
        with engine.begin() as c:
            c.execute(text("CREATE TABLE identity_users (id TEXT PRIMARY KEY, email TEXT UNIQUE, display_name TEXT, active BOOLEAN)"))
            c.execute(text("CREATE TABLE organizations (id TEXT PRIMARY KEY, active BOOLEAN)"))
            c.execute(text("CREATE TABLE organization_memberships (organization_id TEXT, user_id TEXT, role TEXT, active BOOLEAN, PRIMARY KEY(organization_id,user_id))"))
            c.execute(text("CREATE TABLE document_folders (id TEXT PRIMARY KEY, organization_id TEXT, name TEXT)"))
            c.execute(text("CREATE TABLE documents (id TEXT PRIMARY KEY, organization_id TEXT, filename TEXT)"))
            c.execute(text("CREATE TABLE organization_audit (id TEXT PRIMARY KEY, organization_id TEXT, actor_id TEXT, target_id TEXT, action TEXT, created_at TIMESTAMPTZ)"))
            c.execute(text("INSERT INTO identity_users VALUES ('a','a@example.test','A',true),('b','b@example.test','B',true),('c','c@example.test','C',true)"))
            c.execute(text("INSERT INTO organizations VALUES ('x',true),('y',true)"))
            c.execute(text("INSERT INTO organization_memberships VALUES ('x','a','owner',true),('y','b','owner',true)"))
        repo = SqlTeamRepository(engine)
        with pytest.raises(TeamDenied):
            repo.members("a", "y", 0, 50)
        with pytest.raises(TeamDenied):
            repo.add("b", "x", "c@example.test")
        assert repo.add("a", "x", "b@example.test").role == "member"
        with pytest.raises(TeamDenied):
            repo.members("b", "x", 0, 50)
        with pytest.raises(TeamConflict):
            repo.set_active("a", "x", "a", False)
        with pytest.raises(TeamConflict):
            repo.add("a", "x", "b@example.test")
        assert not repo.set_active("a", "x", "b", False).active
        assert not repo.set_active("a", "x", "b", False).active
        assert repo.members("b", "y", 0, 50)[0].active
        assert repo.set_active("a", "x", "b", True).active
        assert {event.action for event in repo.audit("a", "x", 0, 50)} == {
            "member.added", "member.disabled", "member.enabled"}
        assert len(repo.audit("a", "x", 0, 50)) == 3
        with engine.begin() as c:
            c.execute(text("ALTER TABLE organization_audit ADD CHECK (action <> 'member.disabled') NOT VALID"))
        from sqlalchemy.exc import IntegrityError
        with pytest.raises(IntegrityError):
            repo.set_active("a", "x", "b", False)
        assert next(m for m in repo.members("a", "x", 0, 50) if m.id == "b").active
    finally:
        if engine is not None:
            engine.dispose()
        with root.begin() as c:
            c.execute(text(f"DROP SCHEMA IF EXISTS {schema} CASCADE"))
        root.dispose()
