from dataclasses import dataclass
from typing import Protocol


@dataclass(frozen=True)
class Workspace:
    id: str
    name: str
    role: str


class WorkspaceRepository(Protocol):
    def list_for_user(self, user_id: str) -> list[Workspace]: ...
    def get_for_user(self, user_id: str, organization_id: str) -> Workspace | None: ...
