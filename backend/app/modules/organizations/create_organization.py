"""Local operator provisioning; no public self-service owner creation."""
from datetime import datetime, timezone
from uuid import uuid4

from sqlalchemy import text

from app.core.database import get_engine
from app.modules.identity.application import normalize_email, InvalidAccount


def main() -> None:
    name = input("Organization name: ").strip()
    try:
        email = normalize_email(input("Existing owner email: "))
    except InvalidAccount as error:
        raise SystemExit(str(error)) from None
    if not 1 <= len(name) <= 160:
        raise SystemExit("Organization name must contain 1–160 characters.")
    if input("Create this organization and grant owner membership? [y/N]: ").lower() != "y":
        raise SystemExit("Canceled.")
    organization_id = str(uuid4())
    with get_engine().begin() as connection:
        owner = connection.execute(
            text("SELECT id FROM identity_users WHERE email=:email AND active=true FOR UPDATE"),
            {"email": email},
        ).scalar_one_or_none()
        if owner is None:
            raise SystemExit("Owner account does not exist or is inactive. Sign in first.")
        connection.execute(text(
            "INSERT INTO organizations (id,name,active,created_at) VALUES (:id,:name,true,:created_at)"
        ), {"id": organization_id, "name": name, "created_at": datetime.now(timezone.utc)})
        connection.execute(text(
            "INSERT INTO organization_memberships (organization_id,user_id,role,active) "
            "VALUES (:organization_id,:user_id,'owner',true)"
        ), {"organization_id": organization_id, "user_id": owner})
    print(f"Organization created: {organization_id}")


if __name__ == "__main__":
    main()
