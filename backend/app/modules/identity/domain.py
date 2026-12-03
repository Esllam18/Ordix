from dataclasses import dataclass
from datetime import datetime
from typing import Protocol


@dataclass(frozen=True)
class User:
    id: str
    email: str
    display_name: str
    password_hash: str
    active: bool


class IdentityRepository(Protocol):
    def find_email(self, email: str) -> User | None: ...
    def create_user(self, user: User, created_at: datetime) -> None: ...
    def create_session(self, token_hash: str, user_id: str, expires_at: datetime) -> None: ...
    def find_session_user(self, token_hash: str, now: datetime) -> User | None: ...
    def revoke_session(self, token_hash: str) -> None: ...
