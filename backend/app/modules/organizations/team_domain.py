from dataclasses import dataclass
from typing import Protocol


class TeamDenied(Exception):
    pass


class TeamConflict(Exception):
    pass


class TeamMissing(Exception):
    pass


class TeamInvalid(Exception):
    pass


PERMISSIONS = {
    "owner": frozenset({"team.read", "team.manage", "audit.read", "documents.read", "documents.upload", "documents.archive", "documents.organize", "contracts.read", "contracts.manage"}),
    "member": frozenset(),
}


def permits(role: str, permission: str) -> bool:
    return permission in PERMISSIONS.get(role, frozenset())


@dataclass(frozen=True)
class TeamMember:
    id: str
    email: str
    display_name: str
    role: str
    active: bool


@dataclass(frozen=True)
class AuditEvent:
    id: str
    actor_id: str
    target_id: str
    action: str
    created_at: str
    actor_name: str | None = None
    target_name: str | None = None


class TeamRepository(Protocol):
    def members(self, actor: str, org: str, offset: int, limit: int) -> list[TeamMember]: ...
    def add(self, actor: str, org: str, email: str) -> TeamMember: ...
    def set_active(self, actor: str, org: str, target: str, active: bool) -> TeamMember: ...
    def audit(self, actor: str, org: str, offset: int, limit: int) -> list[AuditEvent]: ...
