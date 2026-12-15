from fastapi import APIRouter

from app.api.routes.admin_dashboard import router as admin_dashboard_router
from app.api.routes.admin_reports import router as admin_reports_router
from app.api.routes.delivery_operations import router as delivery_operations_router
from app.api.routes.health import router as health_router
from app.core.config import settings
from app.modules.assisted_orders.router import router as assisted_orders_router
from app.modules.audit.router import router as audit_router
from app.modules.catalogue.admin_history import router as admin_history_router
from app.modules.catalogue.category_router import router as category_router
from app.modules.catalogue.media_router import router as media_router
from app.modules.catalogue.router import router as catalogue_router
from app.modules.catalogue.supplier_router import router as supplier_router
from app.modules.customer_support.router import router as support_router
from app.modules.delivery.router import manager_router as cash_settlement_router
from app.modules.delivery.router import router as delivery_router
from app.modules.fulfilment.router import router as fulfilment_router
from app.modules.identity.address_router import router as address_router
from app.modules.identity.availability import router as staff_availability_router
from app.modules.identity.admin_router import router as staff_admin_router
from app.modules.identity.admin_router import workspace_router as staff_options_router
from app.modules.identity.customer_router import router as customer_auth_router
from app.modules.identity.profile_router import router as customer_profile_router
from app.modules.identity.router import router as staff_auth_router
from app.modules.ingestion.router import router as ingestion_router
from app.modules.inventory.integrity_router import router as inventory_integrity_router
from app.modules.inventory.router import router as inventory_router
from app.modules.invoicing.router import router as invoicing_router
from app.modules.notifications.push_router import router as push_router
from app.modules.notifications.router import router as notifications_router
from app.modules.orders.router import router as orders_router
from app.modules.payments.admin_router import router as payment_admin_router
from app.modules.payments.router import router as payments_router
from app.modules.platform.admin_router import router as platform_admin_router
from app.modules.platform.router import router as platform_router

api_router = APIRouter()
api_router.include_router(health_router)
api_router.include_router(admin_dashboard_router, prefix=settings.api_v1_prefix)
api_router.include_router(admin_reports_router, prefix=settings.api_v1_prefix)
api_router.include_router(platform_router, prefix=settings.api_v1_prefix)
api_router.include_router(platform_admin_router, prefix=settings.api_v1_prefix)
api_router.include_router(staff_auth_router, prefix=settings.api_v1_prefix)
api_router.include_router(staff_availability_router, prefix=settings.api_v1_prefix)
api_router.include_router(staff_admin_router, prefix=settings.api_v1_prefix)
api_router.include_router(staff_options_router, prefix=settings.api_v1_prefix)
api_router.include_router(audit_router, prefix=settings.api_v1_prefix)
api_router.include_router(customer_auth_router, prefix=settings.api_v1_prefix)
api_router.include_router(customer_profile_router, prefix=settings.api_v1_prefix)
api_router.include_router(address_router, prefix=settings.api_v1_prefix)
api_router.include_router(delivery_operations_router, prefix=settings.api_v1_prefix)
api_router.include_router(inventory_router, prefix=settings.api_v1_prefix)
api_router.include_router(inventory_integrity_router, prefix=settings.api_v1_prefix)
api_router.include_router(catalogue_router, prefix=settings.api_v1_prefix)
api_router.include_router(admin_history_router, prefix=settings.api_v1_prefix)
api_router.include_router(ingestion_router, prefix=settings.api_v1_prefix)
api_router.include_router(orders_router, prefix=settings.api_v1_prefix)
api_router.include_router(payments_router, prefix=settings.api_v1_prefix)
api_router.include_router(payment_admin_router, prefix=settings.api_v1_prefix)
api_router.include_router(assisted_orders_router, prefix=settings.api_v1_prefix)
api_router.include_router(fulfilment_router, prefix=settings.api_v1_prefix)
api_router.include_router(delivery_router, prefix=settings.api_v1_prefix)
api_router.include_router(cash_settlement_router, prefix=settings.api_v1_prefix)
api_router.include_router(notifications_router, prefix=settings.api_v1_prefix)
api_router.include_router(push_router, prefix=settings.api_v1_prefix)
api_router.include_router(invoicing_router, prefix=settings.api_v1_prefix)
api_router.include_router(support_router, prefix=settings.api_v1_prefix)
api_router.include_router(media_router, prefix=settings.api_v1_prefix)
api_router.include_router(supplier_router, prefix=settings.api_v1_prefix)

api_router.include_router(category_router, prefix=settings.api_v1_prefix)
