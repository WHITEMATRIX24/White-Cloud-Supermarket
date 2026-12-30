from collections.abc import AsyncIterator
from uuid import uuid4

import pytest
from sqlalchemy import select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncConnection, AsyncSession

from app.modules.audit.models import AuditEvent
from app.modules.identity.assignments import grant_role, revoke_role
from app.modules.identity.authorization import (
    ActorContext,
    PermissionCode,
    RoleCode,
    has_permission,
    is_super_admin,
)
from app.modules.identity.models import Permission, Role, User, UserRole
from app.modules.platform.models import LegalEntity, Store


@pytest.fixture
async def session(database_connection: AsyncConnection) -> AsyncIterator[AsyncSession]:
    async with AsyncSession(bind=database_connection) as session:
        yield session


@pytest.fixture
async def stores(session: AsyncSession) -> tuple[Store, Store]:
    entity = LegalEntity(code="WHITE-CLOUD", legal_name="White Cloud")
    session.add(entity)
    await session.flush()
    first = Store(legal_entity_id=entity.id, code="FIRST", name="First store")
    second = Store(legal_entity_id=entity.id, code="SECOND", name="Second store")
    session.add_all([first, second])
    await session.flush()
    return first, second


async def test_migration_seeds_all_mvp_roles_and_permissions(session: AsyncSession) -> None:
    roles = (await session.scalars(select(Role))).all()
    assert {role.code for role in roles} == set(RoleCode)
    assert {role.code for role in roles if role.requires_mfa} == {
        RoleCode.MANAGER,
        RoleCode.SUPER_ADMIN,
    }
    assert set(await session.scalars(select(Permission.code))) == set(PermissionCode)


async def test_permissions_enforce_role_store_and_mfa(
    session: AsyncSession, stores: tuple[Store, Store]
) -> None:
    first_store, second_store = stores
    employee = User(account_type="STAFF")
    admin = User(account_type="STAFF")
    session.add_all([employee, admin])
    await session.flush()
    await grant_role(
        session,
        user_id=employee.id,
        role=RoleCode.RECEIVER,
        request_id=uuid4(),
        store_id=first_store.id,
    )
    await grant_role(
        session,
        user_id=employee.id,
        role=RoleCode.MANAGER,
        request_id=uuid4(),
        store_id=second_store.id,
    )
    await grant_role(session, user_id=admin.id, role=RoleCode.SUPER_ADMIN, request_id=uuid4())

    employee_without_mfa = ActorContext(employee.id)
    employee_with_mfa = ActorContext(employee.id, mfa_verified=True)
    assert await has_permission(
        session, employee_without_mfa, PermissionCode.RECEIPT_SUBMIT, store_id=first_store.id
    )
    assert not await has_permission(
        session, employee_with_mfa, PermissionCode.RECEIPT_SUBMIT, store_id=second_store.id
    )
    assert not await has_permission(session, employee_with_mfa, PermissionCode.RECEIPT_SUBMIT)
    assert not await has_permission(
        session, employee_without_mfa, PermissionCode.LOT_VERIFY, store_id=second_store.id
    )
    assert await has_permission(
        session, employee_with_mfa, PermissionCode.LOT_VERIFY, store_id=second_store.id
    )
    assert not await has_permission(
        session, employee_with_mfa, PermissionCode.LOT_VERIFY, store_id=first_store.id
    )
    assert not await has_permission(session, ActorContext(admin.id), PermissionCode.PLATFORM_STORES)

    admin_with_mfa = ActorContext(admin.id, mfa_verified=True)
    assert await is_super_admin(session, admin_with_mfa)
    assert not await is_super_admin(session, ActorContext(admin.id))
    assert not await is_super_admin(session, employee_with_mfa)
    assert await has_permission(session, admin_with_mfa, PermissionCode.PLATFORM_STORES)
    assert not await has_permission(session, admin_with_mfa, PermissionCode.LOT_VERIFY)
    assert await has_permission(
        session, admin_with_mfa, PermissionCode.LOT_VERIFY, store_id=first_store.id
    )
    assert not await has_permission(
        session, admin_with_mfa, PermissionCode.RECEIPT_SUBMIT, store_id=first_store.id
    )

    employee.status = "SUSPENDED"
    await session.flush()
    assert not await has_permission(
        session, employee_with_mfa, PermissionCode.LOT_VERIFY, store_id=second_store.id
    )


async def test_customer_and_rider_permissions_require_resource_scope(
    session: AsyncSession, stores: tuple[Store, Store]
) -> None:
    first_store, second_store = stores
    customer = User(account_type="CUSTOMER")
    rider = User(account_type="STAFF")
    session.add_all([customer, rider])
    await session.flush()
    await grant_role(session, user_id=customer.id, role=RoleCode.CUSTOMER, request_id=uuid4())
    await grant_role(
        session, user_id=rider.id, role=RoleCode.RIDER, request_id=uuid4(), store_id=first_store.id
    )

    assert await has_permission(
        session,
        ActorContext(customer.id),
        PermissionCode.CUSTOMER_ORDERS,
        resource_user_id=customer.id,
    )
    assert not await has_permission(
        session,
        ActorContext(customer.id),
        PermissionCode.CUSTOMER_ORDERS,
        resource_user_id=uuid4(),
    )
    assert not await has_permission(
        session, ActorContext(customer.id), PermissionCode.CUSTOMER_ORDERS
    )
    rider_context = ActorContext(rider.id)
    assert await has_permission(
        session,
        rider_context,
        PermissionCode.DELIVERY_COMPLETE,
        store_id=first_store.id,
        resource_user_id=rider.id,
    )
    assert not await has_permission(
        session,
        rider_context,
        PermissionCode.DELIVERY_COMPLETE,
        store_id=first_store.id,
        resource_user_id=uuid4(),
    )
    assert not await has_permission(
        session,
        rider_context,
        PermissionCode.DELIVERY_COMPLETE,
        store_id=second_store.id,
        resource_user_id=rider.id,
    )


async def test_grants_and_revocations_preserve_history_on_retry(
    session: AsyncSession, stores: tuple[Store, Store]
) -> None:
    first_store, second_store = stores
    employee = User(account_type="STAFF")
    customer = User(account_type="CUSTOMER")
    session.add_all([employee, customer])
    await session.flush()
    grant = {
        "user_id": employee.id,
        "role": RoleCode.RECEIVER,
        "request_id": uuid4(),
        "store_id": first_store.id,
    }
    original = await grant_role(session, **grant)
    assert (await grant_role(session, **grant)).id == original.id
    with pytest.raises(ValueError, match="request ID already used"):
        await grant_role(session, **(grant | {"store_id": second_store.id}))
    with pytest.raises(ValueError, match="active role conflicts"):
        await grant_role(session, **(grant | {"request_id": uuid4()}))
    manager = await grant_role(
        session, **(grant | {"role": RoleCode.MANAGER, "request_id": uuid4()})
    )
    assert manager.id != original.id
    await revoke_role(session, manager.id)
    with pytest.raises(ValueError, match="active role conflicts"):
        await grant_role(
            session, user_id=employee.id, role=RoleCode.SUPER_ADMIN, request_id=uuid4()
        )
    with pytest.raises(ValueError, match="account type or store scope"):
        await grant_role(session, **(grant | {"user_id": customer.id}))
    with pytest.raises(ValueError, match="account type or store scope"):
        await grant_role(session, **(grant | {"store_id": None}))

    await revoke_role(session, original.id)
    replay = await grant_role(session, **grant)
    assert replay.id == original.id and replay.revoked_at is not None
    assert not await has_permission(
        session, ActorContext(employee.id), PermissionCode.RECEIPT_SUBMIT, store_id=first_store.id
    )

    replacement = await grant_role(session, **(grant | {"request_id": uuid4()}))
    await revoke_role(session, original.id)
    assert replacement.id != original.id
    assert await has_permission(
        session, ActorContext(employee.id), PermissionCode.RECEIPT_SUBMIT, store_id=first_store.id
    )
    actions = await session.scalars(
        select(AuditEvent.action).where(AuditEvent.target_id == original.id)
    )
    assert sorted(actions) == ["identity.role.grant", "identity.role.revoke"]


async def test_database_rejects_scope_and_account_type_mismatches(
    session: AsyncSession, stores: tuple[Store, Store]
) -> None:
    first_store, _ = stores
    customer = User(account_type="CUSTOMER")
    staff = User(account_type="STAFF")
    session.add_all([customer, staff])
    await session.flush()

    with pytest.raises(IntegrityError, match="ck_user_roles_scope"):
        async with session.begin_nested():
            session.add(
                UserRole(
                    user_id=staff.id,
                    account_type="STAFF",
                    role_code=RoleCode.RECEIVER,
                    request_id=uuid4(),
                )
            )
            await session.flush()

    with pytest.raises(IntegrityError, match="ForeignKeyViolationError"):
        async with session.begin_nested():
            session.add(
                UserRole(
                    user_id=customer.id,
                    account_type="STAFF",
                    role_code=RoleCode.RECEIVER,
                    store_id=first_store.id,
                    request_id=uuid4(),
                )
            )
            await session.flush()
