"""Admin user management from the command line.

Examples:
    python -m scripts.manage_user create admin@example.com --admin
    python -m scripts.manage_user list
    python -m scripts.manage_user promote user@example.com
    python -m scripts.manage_user set-password user@example.com
"""

from __future__ import annotations

import argparse
import getpass
import sys
from uuid import uuid4

from email_validator import EmailNotValidError, validate_email
from sqlmodel import Session, select

from app.config import PASSWORD_MAX_LENGTH, PASSWORD_MIN_LENGTH
from app.db import engine, init_db
from app.models import User, utcnow
from app.services.security import hash_password, normalize_email, revoke_all_user_tokens


def _email(value: str) -> str:
    try:
        validated = validate_email(value, check_deliverability=False)
    except EmailNotValidError as exc:
        raise SystemExit(f"Invalid email: {exc}") from exc
    return normalize_email(validated.normalized)


def _check_password(value: str) -> str:
    if len(value) < PASSWORD_MIN_LENGTH:
        raise SystemExit(f"Password must be at least {PASSWORD_MIN_LENGTH} characters")
    if len(value) > PASSWORD_MAX_LENGTH:
        raise SystemExit(f"Password must be at most {PASSWORD_MAX_LENGTH} characters")
    return value


def _prompt_password() -> str:
    password = getpass.getpass("Password: ")
    _check_password(password)
    confirmation = getpass.getpass("Confirm password: ")
    if password != confirmation:
        raise SystemExit("Passwords do not match")
    return password


def _get_user(session: Session, email: str) -> User:
    user = session.exec(select(User).where(User.email == email)).first()
    if user is None:
        raise SystemExit(f"No user with email {email}")
    return user


def _cmd_create(args: argparse.Namespace) -> None:
    email = _email(args.email)
    password = _check_password(args.password) if args.password else _prompt_password()
    with Session(engine) as session:
        if session.exec(select(User).where(User.email == email)).first():
            raise SystemExit(f"A user with email {email} already exists")
        user = User(
            id=uuid4().hex,
            email=email,
            password_hash=hash_password(password),
            role="admin" if args.admin else "user",
        )
        session.add(user)
        session.commit()
        session.refresh(user)
        print(f"Created {user.role} {user.email} ({user.id})")


def _cmd_list(_args: argparse.Namespace) -> None:
    with Session(engine) as session:
        users = session.exec(select(User).order_by(User.created_at)).all()
        if not users:
            print("No users yet.")
            return
        print(f"{'ID':32}  {'ROLE':5}  {'ACTIVE':6}  EMAIL")
        for user in users:
            print(f"{user.id:32}  {user.role:5}  {str(user.is_active):6}  {user.email}")


def _cmd_set_password(args: argparse.Namespace) -> None:
    email = _email(args.email)
    password = _check_password(args.password) if args.password else _prompt_password()
    with Session(engine) as session:
        user = _get_user(session, email)
        user.password_hash = hash_password(password)
        user.updated_at = utcnow()
        session.add(user)
        session.commit()
        revoke_all_user_tokens(session, user.id)
        print(f"Password updated for {user.email}; all sessions revoked.")


def _cmd_set_role(args: argparse.Namespace, role: str) -> None:
    email = _email(args.email)
    with Session(engine) as session:
        user = _get_user(session, email)
        user.role = role
        user.updated_at = utcnow()
        session.add(user)
        session.commit()
        if role != "admin":
            revoke_all_user_tokens(session, user.id)
        print(f"{user.email} is now role={user.role}")


def _cmd_set_active(args: argparse.Namespace, is_active: bool) -> None:
    email = _email(args.email)
    with Session(engine) as session:
        user = _get_user(session, email)
        user.is_active = is_active
        user.updated_at = utcnow()
        session.add(user)
        session.commit()
        if not is_active:
            revoke_all_user_tokens(session, user.id)
        print(f"{user.email} is now {'active' if is_active else 'disabled'}")


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description="Manage AI Home Decor users")
    subparsers = parser.add_subparsers(dest="command", required=True)

    create = subparsers.add_parser("create", help="create a user")
    create.add_argument("email")
    create.add_argument("--password", help="skip the interactive prompt")
    create.add_argument("--admin", action="store_true", help="grant the admin role")
    create.set_defaults(func=_cmd_create)

    listing = subparsers.add_parser("list", help="list users")
    listing.set_defaults(func=_cmd_list)

    password = subparsers.add_parser("set-password", help="reset a password")
    password.add_argument("email")
    password.add_argument("--password", help="skip the interactive prompt")
    password.set_defaults(func=_cmd_set_password)

    promote = subparsers.add_parser("promote", help="make a user an admin")
    promote.add_argument("email")
    promote.set_defaults(func=lambda args: _cmd_set_role(args, "admin"))

    demote = subparsers.add_parser("demote", help="make an admin a regular user")
    demote.add_argument("email")
    demote.set_defaults(func=lambda args: _cmd_set_role(args, "user"))

    activate = subparsers.add_parser("activate", help="enable a user")
    activate.add_argument("email")
    activate.set_defaults(func=lambda args: _cmd_set_active(args, True))

    deactivate = subparsers.add_parser("deactivate", help="disable a user")
    deactivate.add_argument("email")
    deactivate.set_defaults(func=lambda args: _cmd_set_active(args, False))

    return parser


def main() -> None:
    args = build_parser().parse_args()
    init_db()
    args.func(args)


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        sys.exit(130)
