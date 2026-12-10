from .domain import Workspace, WorkspaceRepository


class WorkspaceNotFound(Exception):
    pass


class WorkspaceService:
    def __init__(self, repository: WorkspaceRepository):
        self.repository = repository

    def list_workspaces(self, user_id: str) -> list[Workspace]:
        return self.repository.list_for_user(user_id)

    def select_workspace(self, user_id: str, organization_id: str) -> Workspace:
        result = self.repository.get_for_user(user_id, organization_id)
        if result is None:
            raise WorkspaceNotFound()
        return result
