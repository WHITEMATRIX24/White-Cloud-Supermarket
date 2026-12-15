# White Cloud mobile push setup

1. In https://console.firebase.google.com/ create White Cloud Dev. Analytics is optional.
2. Register Android package com.whitecloudsupermarket.customer and save its own google-services.json in apps/customer-app/android/app/.
3. Register Android package com.whitecloudsupermarket.staff and save its own google-services.json in apps/staff-app/android/app/.
4. Both files must match the same development project and their respective app IDs.
5. Enable FCM HTTP v1 API. Create an authorized service account with Firebase Cloud Messaging API Admin permission. Save its key privately to secrets/firebase-service-account.json. Never upload or commit the private key or place it in an app. Worker mounts secrets read-only.
6. In root .env, set NOTIFICATION_PUSH_PROVIDER=fcm, FIREBASE_PROJECT_ID to actual project ID, FIREBASE_CREDENTIALS_FILE=/run/secrets/firebase-service-account.json.
7. Run docker compose build worker, then docker compose up -d --force-recreate api worker beat. Rebuild Android apps with flutter build apk --debug --dart-define-from-file=config/wifi.json in each app directory.
8. Install APKs and enable Phone alerts in Notifications. Test legitimate customer order updates and staff task assignments. Review Admin Notifications / Mobile push deliveries. Accepted is not confirmed device delivery.

Default push mode is disabled. Local mode is simulation only, restricted to local/test. Historical customer notices were migrated without sending old pushes. Session scope and device rebindings are checked. Generic lock-screen content contains no order details. Inbox remains available without Firebase. Staff links select relevant role/store workspace, not individual task. Only Android is configured; iOS/APNs, web push, additional staff event coverage, detailed category preferences and production retention/load/real-device tests remain separate work. Use separate development and production Firebase projects, credentials and signed release builds.
