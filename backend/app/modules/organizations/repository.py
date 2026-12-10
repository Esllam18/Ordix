from sqlalchemy import text
from sqlalchemy.engine import Engine

from .domain import Workspace

VISIBLE = (
    "SELECT o.id, o.name, m.role FROM organizations o "
    "JOIN organization_memberships m ON m.organization_id=o.id "
    "JOIN identity_users u ON u.id=m.user_id "
    "WHERE m.user_id=:user_id AND m.active=true AND o.active=true AND u.active=true"
)


class SqlWorkspaceRepository:
    def __init__(self, engine: Engine):
        self.engine = engine

    def list_for_user(self, user_id: str) -> list[Workspace]:
        with self.engine.connect() as connection:
            rows = connection.execute(
                text(VISIBLE + " ORDER BY o.name, o.id"), {"user_id": user_id}
            ).mappings()
            return [Workspace(**row) for row in rows]

    def get_for_user(self, user_id: str, organization_id: str) -> Workspace | None:
        with self.engine.connect() as connection:
            row = connection.execute(
                text(VISIBLE + " AND o.id=:organization_id"),
                {"user_id": user_id, "organization_id": organization_id},
            ).mappings().one_or_none()
            return Workspace(**row) if row else None
