# notifications

Business operations write outbox events in the same PostgreSQL transaction as their order, payment, refund, invoice, or support record. The worker leases events with `SKIP LOCKED`, records attempts, and retries eligible failures with backoff. System administrators can replay a dead letter after verifying the message was never submitted. Ambiguous MSG91 submissions require reconciliation before replay.

The local SMS adapter and deterministic failure adapter support verification. SMS, push, and email have provider interfaces. Transactional SMS uses approved template records. Login and delivery OTPs use separate paths and secrets. Those paths pass the code directly to the sender and store only protected verifiers in the application database.

The MSG91 adapter uses the official SMS Flow endpoint and correlates submission and delivery using a stable request identifier. The callback accepts delivery observations through an authenticated ingress and never uses a callback to confirm a payment or a delivery. [Send SMS API](https://docs.msg91.com/sms/send-sms) · [SMS delivery reports](https://msg91.com/help/webhook-new/how-to-receive-sms-delivery-reports-via-webhook-new)
