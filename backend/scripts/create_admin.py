"""CLI utility to create or promote an AniTrack administrator account.

Usage:
    cd backend
    .venv\\Scripts\\python.exe -m scripts.create_admin --email admin@anitrack.local --username admin --password "ChangeMe123!"
"""
import argparse
import asyncio
import getpass
from sqlalchemy import select
from app.auth.password import hash_password
from app.db.database import async_session_factory
from app.models.user import User


async def upsert_admin(email: str, username: str | None, password: str | None, role: str) -> None:
    email_clean = email.strip().lower()
    async with async_session_factory() as db:
        res = await db.execute(select(User).where(User.email == email_clean))
        user = res.scalar_one_or_none()

        if user:
            old_role = user.role
            user.role = role
            user.is_active = True
            if password:
                if len(password) < 8:
                    raise ValueError("Password must be at least 8 characters.")
                user.hashed_password = hash_password(password)
            await db.commit()
            print(f"[OK] Promoted existing user '{user.username}' ({user.email}) from '{old_role}' -> '{role}'.")
            return

        if not username:
            username = email_clean.split("@")[0][:30]
        if not password:
            password = getpass.getpass("Enter password for new admin user: ")
        if len(password) < 8:
            raise ValueError("Password must be at least 8 characters.")

        new_user = User(
            email=email_clean,
            username=username.strip(),
            hashed_password=hash_password(password),
            role=role,
            is_verified=True,
            is_active=True,
        )
        db.add(new_user)
        await db.commit()
        print(f"[OK] Created new {role} account: username='{new_user.username}', email='{new_user.email}'.")


def main() -> None:
    parser = argparse.ArgumentParser(description="Create or promote an AniTrack admin account.")
    parser.add_argument("--email", required=True, help="Account email address")
    parser.add_argument("--username", help="Username (required if creating a new account)")
    parser.add_argument("--password", help="Password (prompted if omitted for new accounts)")
    parser.add_argument(
        "--role",
        default="super_admin",
        choices=["super_admin", "admin", "catalog_editor", "moderator", "analyst"],
        help="RBAC role to assign",
    )
    args = parser.parse_args()
    asyncio.run(upsert_admin(args.email, args.username, args.password, args.role))


if __name__ == "__main__":
    main()
