from datetime import datetime

from sqlalchemy import text
from sqlalchemy.engine import Engine

from .domain import User


class SqlIdentityRepository:
    def __init__(self, engine: Engine):
        self.engine = engine

    def find_email(self, email: str) -> User | None:
        with self.engine.connect() as connection:
            row = connection.execute(text(
                "SELECT id,email,display_name,password_hash,active FROM identity_users WHERE email=:email"
            ), {"email": email}).mappings().one_or_none()
            return User(**row) if row else None

    def create_user(self, user: User, created_at: datetime) -> None:
        with self.engine.begin() as connection:
            connection.execute(text(
                "INSERT INTO identity_users (id,email,display_name,password_hash,active,created_at) "
                "VALUES (:id,:email,:display_name,:password_hash,:active,:created_at)"
            ), {**vars(user), "created_at": created_at})

    def create_session(self, token_hash: str, user_id: str, expires_at: datetime) -> None:
        with self.engine.begin() as connection:
            connection.execute(text(
                "DELETE FROM identity_sessions WHERE user_id=:user_id AND expires_at <= CURRENT_TIMESTAMP"
            ), {"user_id": user_id})
            connection.execute(text(
                "INSERT INTO identity_sessions (token_hash,user_id,expires_at) "
                "VALUES (:token_hash,:user_id,:expires_at)"
            ), {"token_hash": token_hash, "user_id": user_id, "expires_at": expires_at})

    def find_session_user(self, token_hash: str, now: datetime) -> User | None:
        with self.engine.connect() as connection:
            row = connection.execute(text(
                "SELECT u.id,u.email,u.display_name,u.password_hash,u.active "
                "FROM identity_sessions s JOIN identity_users u ON u.id=s.user_id "
                "WHERE s.token_hash=:token_hash AND s.expires_at>:now AND u.active=true"
            ), {"token_hash": token_hash, "now": now}).mappings().one_or_none()
            return User(**row) if row else None

    def revoke_session(self, token_hash: str) -> None:
        with self.engine.begin() as connection:
            connection.execute(text(
                "DELETE FROM identity_sessions WHERE token_hash=:token_hash"
            ), {"token_hash": token_hash})
