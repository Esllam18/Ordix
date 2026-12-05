"""Google account provisioning. Never silently link by email."""
import uuid
from datetime import datetime, timezone

from sqlalchemy import text
from sqlalchemy.engine import Engine
from sqlalchemy.exc import IntegrityError

from .domain import User
from .google_oidc import GoogleIdentity

GOOGLE_ONLY = "google-only"


class AccountConflict(Exception):
    pass


class GoogleAccountRepository:
    def __init__(self, engine: Engine):
        self.engine = engine

    def resolve(self, identity: GoogleIdentity) -> User:
        try:
            with self.engine.begin() as connection:
                row = connection.execute(text(
                    "SELECT id,email,display_name,password_hash,active "
                    "FROM identity_users WHERE google_subject=:subject"
                ), {"subject": identity.subject}).mappings().one_or_none()
                if row:
                    return User(**row)
                # An existing email belongs to a different local identity until
                # explicit, authenticated linking is implemented.
                if connection.execute(text(
                    "SELECT id FROM identity_users WHERE email=:email"
                ), {"email": identity.email}).scalar_one_or_none():
                    raise AccountConflict()
                user = User(str(uuid.uuid4()), identity.email, identity.name, GOOGLE_ONLY, True)
                connection.execute(text(
                    "INSERT INTO identity_users "
                    "(id,email,display_name,password_hash,active,created_at,google_subject) "
                    "VALUES (:id,:email,:display_name,:password_hash,:active,:created_at,:subject)"
                ), {**vars(user), "created_at": datetime.now(timezone.utc), "subject": identity.subject})
                return user
        except IntegrityError:
            # Concurrent creation or a unique constraint: never guess which identity owns the account.
            raise AccountConflict() from None
