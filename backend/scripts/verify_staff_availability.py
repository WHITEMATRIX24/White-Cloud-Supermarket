import asyncio
from datetime import UTC, datetime, timedelta
from uuid import uuid4

from sqlalchemy import select, text

from app.db.session import SessionFactory
from app.modules.identity.authorization import ActorContext
from app.modules.identity.availability import available_staff, view
from app.modules.identity.models import User, UserRole
from app.modules.identity.staff_models import AuthSession, StaffAvailability


async def main():
    async with SessionFactory() as db:
        await db.execute(text("SELECT pg_advisory_xact_lock(573947201)"))
        now = datetime.now(UTC)
        for role in ("RIDER", "PICKER_PACKER"):
            row = (
                await db.execute(
                    select(UserRole.user_id, UserRole.store_id)
                    .join(User, User.id == UserRole.user_id)
                    .where(
                        UserRole.role_code == role,
                        UserRole.revoked_at.is_(None),
                        User.status == "ACTIVE",
                    )
                    .limit(1)
                )
            ).first()
            if not row:
                print(role, "SKIP: no staff fixture")
                continue
            user, store = row
            session = AuthSession(
                id=uuid4(),
                user_id=user,
                access_token_hash=uuid4().hex + uuid4().hex,
                expires_at=now + timedelta(hours=1),
                access_expires_at=now + timedelta(minutes=15),
            )
            db.add(session)
            await db.flush()
            old = await db.get(StaffAvailability, user)
            if old:
                await db.delete(old)
                await db.flush()
            availability = StaffAvailability(
                user_id=user,
                store_id=store,
                session_id=session.id,
                role_code=role,
                status="AVAILABLE",
                expires_at=now + timedelta(minutes=5),
            )
            db.add(availability)
            await db.flush()
            actor = ActorContext(user, session_id=session.id)
            state = await view(db, actor, store, role)
            users = await available_staff(db, store, role)
            assert (user in users) == (state.status == "AVAILABLE"), (role, state, users)
            print(
                role,
                "available without push registration:",
                user in users,
                "effective status:",
                state.status,
            )
            availability.status = "ON_BREAK"
            await db.flush()
            assert user not in await available_staff(db, store, role)
            availability.status = "OFFLINE"
            await db.flush()
            assert user not in await available_staff(db, store, role)
            availability.status = "AVAILABLE"
            availability.expires_at = now - timedelta(seconds=1)
            await db.flush()
            assert user not in await available_staff(db, store, role)
            availability.expires_at = now + timedelta(minutes=5)
            session.revoked_at = now
            await db.flush()
            assert user not in await available_staff(db, store, role)
            print(role, "break/offline/expired/revoked checks passed")
        await db.rollback()
        print("All test changes rolled back.")


asyncio.run(main())
