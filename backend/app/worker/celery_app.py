from celery import Celery

from app.core.config import settings

celery_app = Celery(
    "white_cloud",
    broker=settings.celery_broker_url,
    backend=settings.celery_result_backend,
    include=[
        "app.worker.inventory_tasks",
        "app.worker.commerce_tasks",
        "app.worker.payment_tasks",
        "app.worker.notification_tasks",
        "app.worker.operational_tasks",
    ],
)
celery_app.conf.update(
    task_serializer="json",
    result_serializer="json",
    accept_content=["json"],
    timezone="UTC",
    enable_utc=True,
    task_acks_late=True,
    worker_prefetch_multiplier=1,
    beat_schedule={
        "operational-automation": {"task": "operations.automate", "schedule": 15},
        "mobile-push-notifications": {"task": "notifications.push", "schedule": 15},
        "transactional-notifications": {"task": "notifications.deliver", "schedule": 60},
        "assisted-payment-links": {"task": "payments.assisted_links", "schedule": 60},
        "payment-reconciliation-and-refunds": {
            "task": "payments.maintain",
            "schedule": settings.payment_reconciliation_seconds,
        },
        "commerce-expiry-and-safety": {
            "task": "commerce.sweep",
            "schedule": settings.commerce_sweep_seconds,
        },
        "inventory-expiry-and-policy-review": {
            "task": "inventory.expire",
            "schedule": settings.inventory_expiry_interval_seconds,
        },
        "inventory-ledger-reconciliation": {
            "task": "inventory.reconcile",
            "schedule": settings.inventory_reconciliation_interval_seconds,
        },
    },
)
