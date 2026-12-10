from datetime import datetime, timezone
from uuid import uuid4

from sqlalchemy import text
from sqlalchemy.engine import Engine

from .team_domain import AuditEvent, TeamMember, TeamDenied, TeamConflict, TeamMissing, permits


MEMBERS = (
    "SELECT u.id,u.email,u.display_name,m.role,m.active AS active "
    "FROM organization_memberships m JOIN identity_users u ON u.id=m.user_id "
    "WHERE m.organization_id=:org"
)


class SqlTeamRepository:
    def __init__(self, engine: Engine):
        self.engine = engine

    def _authorize(self, c, actor, org, permission, *, write=False):
        # Serialize membership mutations within a company; authorization is rechecked in transaction.
        if write:
            c.execute(text("SELECT id FROM organizations WHERE id=:org FOR UPDATE"), {"org": org})
        role = c.execute(text(
            "SELECT m.role FROM organization_memberships m "
            "JOIN organizations o ON o.id=m.organization_id "
            "JOIN identity_users u ON u.id=m.user_id "
            "WHERE m.organization_id=:org AND m.user_id=:actor "
            "AND m.active=true AND o.active=true AND u.active=true"
        ), {"org": org, "actor": actor}).scalar_one_or_none()
        if not permits(role or "", permission):
            raise TeamDenied()

    def _member(self, c, org, target):
        row = c.execute(text(MEMBERS + " AND u.id=:target"),
                        {"org": org, "target": target}).mappings().one_or_none()
        if row is None:
            raise TeamMissing()
        return TeamMember(**row)

    def _event(self, c, actor, org, target, action):
        c.execute(text(
            "INSERT INTO organization_audit (id,organization_id,actor_id,target_id,action,created_at) "
            "VALUES (:id,:org,:actor,:target,:action,:now)"
        ), {"id": str(uuid4()), "org": org, "actor": actor, "target": target,
            "action": action, "now": datetime.now(timezone.utc)})

    def members(self, actor, org, offset, limit):
        with self.engine.connect() as c:
            self._authorize(c, actor, org, "team.read")
            rows = c.execute(text(MEMBERS + " ORDER BY u.display_name,u.id LIMIT :limit OFFSET :offset"),
                             {"org": org, "offset": offset, "limit": limit}).mappings()
            return [TeamMember(**row) for row in rows]

    def add(self, actor, org, email):
        with self.engine.begin() as c:
            self._authorize(c, actor, org, "team.manage", write=True)
            target = c.execute(text(
                "SELECT id FROM identity_users WHERE email=:email AND active=true"
            ), {"email": email}).scalar_one_or_none()
            if target is None:
                raise TeamMissing()
            existing = c.execute(text(
                "SELECT role FROM organization_memberships WHERE organization_id=:org AND user_id=:target"
            ), {"org": org, "target": target}).scalar_one_or_none()
            if existing is not None:
                raise TeamConflict()
            c.execute(text(
                "INSERT INTO organization_memberships (organization_id,user_id,role,active) "
                "VALUES (:org,:target,'member',true)"
            ), {"org": org, "target": target})
            self._event(c, actor, org, target, "member.added")
            return self._member(c, org, target)

    def set_active(self, actor, org, target, active):
        with self.engine.begin() as c:
            self._authorize(c, actor, org, "team.manage", write=True)
            row = c.execute(text(
                "SELECT role,active FROM organization_memberships "
                "WHERE organization_id=:org AND user_id=:target"
            ), {"org": org, "target": target}).mappings().one_or_none()
            if row is None:
                raise TeamMissing()
            # Owner transfer and self-removal are deliberately unsupported.
            if row["role"] != "member" or actor == target:
                raise TeamConflict()
            if row["active"] != active:
                c.execute(text(
                    "UPDATE organization_memberships SET active=:active "
                    "WHERE organization_id=:org AND user_id=:target"
                ), {"org": org, "target": target, "active": active})
                self._event(c, actor, org, target, "member.enabled" if active else "member.disabled")
            return self._member(c, org, target)

    def audit(self, actor, org, offset, limit):
        with self.engine.connect() as c:
            self._authorize(c, actor, org, "audit.read")
            rows = c.execute(text(
                "SELECT a.id,a.actor_id,a.target_id,a.action,a.created_at, "
                "actor.display_name AS actor_name,CASE WHEN a.action LIKE 'document.%' THEN d.filename WHEN a.action = 'folder.created' THEN f.name ELSE target.display_name END AS target_name "
                "FROM organization_audit a LEFT JOIN identity_users actor ON actor.id=a.actor_id "
                "LEFT JOIN identity_users target ON target.id=a.target_id "
                "LEFT JOIN documents d ON d.id=a.target_id AND d.organization_id=a.organization_id "
                "LEFT JOIN document_folders f ON f.id=a.target_id AND f.organization_id=a.organization_id "
                "WHERE a.organization_id=:org ORDER BY a.created_at DESC,a.id DESC LIMIT :limit OFFSET :offset"
            ), {"org": org, "offset": offset, "limit": limit}).mappings()
            return [AuditEvent(id=r["id"], actor_id=r["actor_id"], target_id=r["target_id"],
                               action=r["action"], created_at=r["created_at"].isoformat(),
                               actor_name=r["actor_name"], target_name=r["target_name"]) for r in rows]
