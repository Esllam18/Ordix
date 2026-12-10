from app.modules.organizations.team_domain import permits
from app.modules.organizations.team_application import TeamService
from app.modules.organizations.team_domain import TeamInvalid
import pytest


def test_permissions_default_deny():
    for permission in ("team.read", "team.manage", "audit.read"):
        assert permits("owner", permission)
        assert not permits("member", permission)
        assert not permits("unknown", permission)
    assert not permits("owner", "unknown.permission")


def test_email_validation_before_repository():
    with pytest.raises(TeamInvalid):
        TeamService(object()).add("actor", "org", "not-an-email")
