# Selected starter sources

| Destination | Source | Planned use | Integration caveat |
|---|---|---|---|
| `vendor/fastapi-full-stack-template` | https://github.com/fastapi/full-stack-fastapi-template | Backend infrastructure reference, Docker and CI patterns | Do not import its SQLModel or React app into the final architecture; White Cloud uses SQLAlchemy 2 + Alembic and separate clients. |
| `apps/admin-web` | https://github.com/Kiranism/next-shadcn-dashboard-starter | Admin dashboard layouts, tables, forms, UI primitives | Current starter uses Clerk and contains SaaS/organization/billing features; strip or replace those. |
| `apps/customer-app` | https://github.com/MiguelCovarrubiasdaiz/flutter-structure | Flutter clean architecture, Riverpod, go_router, Dio, tests and widget kit | Demo authentication is a stub; replace with customer OTP. |
| `apps/staff-app` | Same Flutter starter | Independent staff client using same base conventions | Replace demo authentication; add scanner and offline queue with White Cloud policies. |

The import script copies the upstream repositories and their license files. Check upstream changes and licence terms again when updating the imported code.
