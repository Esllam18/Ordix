"""Local operator command; no public registration endpoint."""
from getpass import getpass

from sqlalchemy.exc import IntegrityError

from app.core.database import get_engine
from .application import IdentityService, InvalidAccount
from .repository import SqlIdentityRepository


def main() -> None:
    email = input("Email: ")
    name = input("Display name: ")
    password = getpass("Password (12+ characters): ")
    if password != getpass("Confirm password: "):
        raise SystemExit("Passwords do not match.")
    try:
        user = IdentityService(SqlIdentityRepository(get_engine())).register_local(email, name, password)
    except InvalidAccount as error:
        raise SystemExit(str(error)) from None
    except IntegrityError:
        raise SystemExit("Account already exists or violates a database constraint.") from None
    print(f"Local account created: {user.email}")


if __name__ == "__main__":
    main()
