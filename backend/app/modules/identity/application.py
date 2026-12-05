import re
import secrets
import uuid
from datetime import datetime, timedelta, timezone

from .domain import IdentityRepository, User
from .security import hash_password, token_digest, verify_password

_DUMMY_HASH = hash_password("not-a-user-password", bytes(16))


class InvalidCredentials(Exception):
    pass


class InvalidAccount(Exception):
    pass


def normalize_email(email: str) -> str:
    email = email.strip().lower()
    if len(email) > 254 or not re.fullmatch(r"[^\s@]+@[^\s@]+\.[^\s@]+", email):
        raise InvalidAccount("Enter a valid email address.")
    return email


class IdentityService:
    def __init__(self, repository: IdentityRepository):
        self.repository = repository

    def register_local(self, email: str, name: str, password: str) -> User:
        email = normalize_email(email)
        name = name.strip()
        if not name or len(name) > 120 or not 12 <= len(password) <= 256:
            raise InvalidAccount("Name required; password must contain 12–256 characters.")
        if self.repository.find_email(email):
            raise InvalidAccount("Account already exists.")
        user = User(str(uuid.uuid4()), email, name, hash_password(password), True)
        self.repository.create_user(user, datetime.now(timezone.utc))
        return user

    def login(self, email: str, password: str) -> tuple[str, User]:
        try:
            normalized = normalize_email(email)
        except InvalidAccount:
            normalized = ""
        user = self.repository.find_email(normalized)
        has_password = user is not None and user.password_hash.startswith("scrypt-v1$")
        valid = verify_password(password, user.password_hash if has_password else _DUMMY_HASH)
        if user is None or not user.active or not has_password or not valid:
            raise InvalidCredentials()
        return self.issue_session(user)

    def issue_session(self, user: User) -> tuple[str, User]:
        if not user.active:
            raise InvalidCredentials()
        token = secrets.token_urlsafe(32)
        self.repository.create_session(
            token_digest(token), user.id, datetime.now(timezone.utc) + timedelta(hours=8)
        )
        return token, user

    def authenticate(self, token: str) -> User:
        user = self.repository.find_session_user(token_digest(token), datetime.now(timezone.utc))
        if user is None or not user.active:
            raise InvalidCredentials()
        return user

    def logout(self, token: str) -> None:
        self.repository.revoke_session(token_digest(token))
