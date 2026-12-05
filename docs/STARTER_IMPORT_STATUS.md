# Starter import status

| Area | Selected source | Current state | Required adaptation |
|---|---|---|---|
| Backend foundation | [FastAPI Full Stack Template](https://github.com/fastapi/full-stack-fastapi-template) | Local White Cloud backend skeleton created; upstream repo is downloaded as reference by bootstrap script | Keep FastAPI + PostgreSQL patterns; use SQLAlchemy 2 + Alembic, not SQLModel; discard React frontend |
| Admin web | [Next Shadcn Dashboard Starter](https://github.com/Kiranism/next-shadcn-dashboard-starter) | Import script prepared; not fetched in this assembly environment | Remove Clerk SaaS auth/org/billing and wire White Cloud APIs; retain suitable dashboard components |
| Flutter base | [Flutter Structure](https://github.com/MiguelCovarrubiasdaiz/flutter-structure) | Import script prepared; same starter copied into two app targets | Rename packages; replace demo auth; split customer/staff features; validate package compatibility |
| Staff inventory reference | [Inventory Management App](https://github.com/dejanbasic/inventoryapp) | Optional reference only; not imported into runtime | Study barcode/offline interaction patterns; do not reuse its local inventory as server authority |

The assembly container could not resolve `github.com`. The scripts therefore perform the upstream imports on a developer machine with Git and internet access. This archive does not claim that the upstream source code has already been downloaded or built.
