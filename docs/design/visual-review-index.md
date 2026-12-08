# Visual review index

The latest reference-based captures are in `artifacts/uat/redesign/references`. That set contains the Customer and Staff login at 390 × 844 and Admin sign-in and dashboard at desktop and mobile widths.

Visual evidence is stored under the ignored local `artifacts/uat/redesign` directory. The [Figma draft](https://www.figma.com/design/bqvYMrL74QnIfZsErBwJZp) contains editable reference studies for grocery discovery, receiving and Admin overview.

| Capture | Local location | State |
| --- | --- | --- |
| Admin desktop sign-in | `artifacts/uat/redesign/before/admin-login.png` | Live production-runtime baseline at 1440 × 1000. |
| Android baseline | `artifacts/uat/redesign/before/` | Early captures showed the splash and emulator response dialog. A clean screen inventory remains open. |
| Redesigned Android native splash | `artifacts/uat/redesign/after/customer-entry.png` and `staff-entry.png` | Captured from both installed apps on the isolated API 36.1 emulator. |
| Redesigned Customer welcome | `artifacts/uat/redesign/after/customer-welcome-web.png` | Running Flutter web release build at 390 × 844. |
| Customer sign-in and browsing | `customer-sign-in-web.png`, `customer-home-web.png` and `customer-area-checked-web.png` in `artifacts/uat/redesign/after/` | Browser interaction confirmed the onboarding, guest browsing and postcode-selection transitions against the synthetic service. |
| Redesigned Staff sign-in | `artifacts/uat/redesign/after/staff-sign-in-web.png` | Running Flutter web release build at 390 × 844 in the browser's dark theme. |
| Staff native sign-in and receiving | `staff-android-sign-in.png`, `staff-android-receiving.png` and `staff-android-camera-permission.png` in `artifacts/uat/redesign/after/` | Android emulator signed into the synthetic Receiver workspace and opened the camera permission prompt. |
| Redesigned Admin sign-in | `artifacts/uat/redesign/after/admin-login-1440.png` and `admin-login-390.png` | Live captures at two browser widths. |
| Redesigned Admin overview | `artifacts/uat/redesign/after/admin-overview-1440.png` and `admin-overview-390.png` | Live authenticated Super Admin with synthetic data. Collapsible navigation was exercised in the browser. |
| Admin operational records and forms | `artifacts/uat/redesign/after/admin-{orders,catalogue,inventory,fulfilment,delivery,support,platform}-1440.png`, `admin-inventory-390.png`, `admin-store-detail-1440.png` and `admin-store-form-390.png` | Synthetic browser session opened seven workspaces and the store lifecycle review form. |
| Functional screen inventory | `artifacts/uat/redesign/after/` | Additional native, responsive and workflow coverage is pending before owner review. |
