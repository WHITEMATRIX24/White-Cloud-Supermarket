"""Opt-in live check of Compose worker processes and private local storage."""

import os
from contextlib import closing
from uuid import uuid4

import boto3
from botocore import UNSIGNED
from botocore.config import Config
from botocore.exceptions import ClientError

from app.core.config import settings
from app.modules.ingestion.evidence import _storage_client
from app.worker.celery_app import celery_app


def test_disposable_worker_and_storage() -> None:
    assert os.environ.get("WHITE_CLOUD_SYSTEM_E2E") == "true" and settings.app_env == "test"
    bucket = settings.s3_bucket
    assert bucket == "white-cloud-system-test"
    key = f"checks/{uuid4()}"
    with closing(_storage_client()) as storage:
        try:
            storage.head_bucket(Bucket=bucket)
        except ClientError as error:
            if error.response["ResponseMetadata"]["HTTPStatusCode"] != 404:
                raise
            storage.create_bucket(Bucket=bucket)
        storage.put_object(Bucket=bucket, Key=key, Body=b"local verification", ACL="private")
        try:
            with closing(storage.get_object(Bucket=bucket, Key=key)["Body"]) as content:
                assert content.read() == b"local verification"
            with closing(
                boto3.client(
                    "s3",
                    endpoint_url=settings.s3_endpoint_url,
                    region_name=settings.s3_region,
                    config=Config(signature_version=UNSIGNED, s3={"addressing_style": "path"}),
                )
            ) as public:
                try:
                    public.get_object(Bucket=bucket, Key=key)
                except ClientError as error:
                    assert error.response["ResponseMetadata"]["HTTPStatusCode"] in {401, 403}
                else:
                    raise AssertionError("The integration storage object was publicly readable")
        finally:
            storage.delete_object(Bucket=bucket, Key=key)

    for _ in range(6):
        if celery_app.control.ping(timeout=5):
            break
    else:
        raise AssertionError("No isolated Celery worker replied within the readiness window")
    names = {entry["task"] for entry in celery_app.conf.beat_schedule.values()}
    assert names == {
        "notifications.deliver",
        "payments.assisted_links",
        "payments.maintain",
        "commerce.sweep",
        "inventory.expire",
        "inventory.reconcile",
    }
    for _ in range(2):
        results = {name: celery_app.send_task(name) for name in names}
        for name, result in results.items():
            result.get(timeout=30)
            assert result.successful(), name
