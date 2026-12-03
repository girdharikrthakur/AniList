"""CLI Emergency Rescue Utility to inspect, reset, or generate recovery codes for 2FA.

Usage:
    cd backend
    .venv\\Scripts\\python.exe -m scripts.reset_2fa --email admin@anitrack.local --status
    .venv\\Scripts\\python.exe -m scripts.reset_2fa --email admin@anitrack.local --disable
    .venv\\Scripts\\python.exe -m scripts.reset_2fa --email admin@anitrack.local --generate-recovery-codes
"""
import argparse
import asyncio
import sys
from sqlalchemy import delete, func, select
from app.auth.crypto import generate_recovery_codes
from app.db.database import async_session_factory
from app.models.user import User, UserRecoveryCode, UserSMSOTP


async def run_reset(
    identifier: str,
    by: str,
    action: str,
) -> None:
    async with async_session_factory() as db:
        stmt = select(User)
        if by == "id":
            stmt = stmt.where(User.id == int(identifier))
        elif by == "email":
            stmt = stmt.where(User.email == identifier.strip().lower())
        else:
            stmt = stmt.where(User.username == identifier.strip())

        user = (await db.execute(stmt)).scalar_one_or_none()
        if not user:
            print(f"[ERROR] User with {by}='{identifier}' not found.")
            sys.exit(1)

        rec_count = (
            await db.execute(
                select(func.count(UserRecoveryCode.id)).where(
                    UserRecoveryCode.user_id == user.id,
                    UserRecoveryCode.consumed_at.is_(None),
                )
            )
        ).scalar() or 0

        print("=" * 60)
        print(f" AniTrack 2FA Emergency Management: {user.username} (#{user.id})")
        print("=" * 60)
        print(f" Email:                   {user.email}")
        print(f" Role:                    {user.role}")
        print(f" 2FA Active:              {user.is_two_factor_enabled}")
        print(f" 2FA Method:              {user.two_factor_method}")
        print(f" Active Recovery Codes:   {rec_count}")
        print("-" * 60)

        if action == "status":
            print("[INFO] Status lookup complete.")
            return

        if action == "disable":
            user.is_two_factor_enabled = False
            user.totp_secret_encrypted = None
            await db.execute(delete(UserRecoveryCode).where(UserRecoveryCode.user_id == user.id))
            await db.execute(delete(UserSMSOTP).where(UserSMSOTP.user_id == user.id))
            await db.commit()
            print(f"[SUCCESS] Two-factor authentication has been completely disabled for '{user.username}'.")
            print("The user can now log in using only their primary password.")
            return

        if action == "generate-recovery-codes":
            plain_codes, hashed_codes = generate_recovery_codes(10)
            await db.execute(delete(UserRecoveryCode).where(UserRecoveryCode.user_id == user.id))
            for h in hashed_codes:
                db.add(UserRecoveryCode(user_id=user.id, code_hash=h))
            await db.commit()

            print(f"[SUCCESS] 10 fresh Emergency Recovery Codes generated for '{user.username}':")
            print("=" * 60)
            for idx, code in enumerate(plain_codes, start=1):
                print(f"  [{idx:02d}] {code}")
            print("=" * 60)
            print("[IMPORTANT] Store these codes securely. Each code is single-use.")


def main() -> None:
    parser = argparse.ArgumentParser(description="AniTrack Emergency 2FA Rescue Utility")
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("--email", help="User email address")
    group.add_argument("--username", help="User username")
    group.add_argument("--user-id", type=int, help="User database ID")

    action_group = parser.add_mutually_exclusive_group(required=True)
    action_group.add_argument("--status", action="store_true", help="View current 2FA status and recovery code counts")
    action_group.add_argument("--disable", action="store_true", help="Disable 2FA and remove all configured factors")
    action_group.add_argument(
        "--generate-recovery-codes",
        action="store_true",
        help="Generate and print 10 new emergency recovery codes",
    )

    args = parser.parse_args()

    if args.email:
        ident, by = args.email, "email"
    elif args.username:
        ident, by = args.username, "username"
    else:
        ident, by = str(args.user_id), "id"

    if args.status:
        action = "status"
    elif args.disable:
        action = "disable"
    else:
        action = "generate-recovery-codes"

    asyncio.run(run_reset(ident, by, action))


if __name__ == "__main__":
    main()
