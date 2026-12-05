# Transactional messaging onboarding

Leave `NOTIFICATION_SMS_PROVIDER=disabled` until the operator selects a provider, authorizes test traffic, and approves the templates. Tests use a deterministic sender. The local provider acknowledges a message without contacting an external service.

For MSG91, register the relevant principal entity and sender header in the operator's DLT process. Record the approved template identifiers and exact text for login OTP, delivery OTP, payment links, and each transactional event. Map the approved entity, header, and DLT template to the corresponding MSG91 Flow. Confirm that the configured template variable receives the value approved for that template. [Map DLT templates](https://msg91.com/help/dlt-registration-in-india/map-approved-dlt-template-id-with-respective-flow-id-on-msg91-panel) · [MSG91 SMS Flow API](https://docs.msg91.com/sms/send-sms)

Keep the API credentials, the independent OTP signing secrets, and the callback authentication token in secret storage. Connect SMS delivery reports through the approved ingress and forward only authenticated report traffic to the app callback. Configure the callback to send `requestId`, `CRQID`, `senderId`, and the report `status`. The application uses its callback token at that trust boundary. Reconcile unknown or ambiguous submissions against provider reports before replay. [MSG91 delivery report setup](https://msg91.com/help/webhook-new/how-to-receive-sms-delivery-reports-via-webhook-new)

Use operator-approved test recipients to verify the approved template rendering, report correlation, failed submissions, timeouts, resend limits, and both OTP flows. Keep customer phone numbers and OTP values out of ordinary logs and general outbox payloads.
