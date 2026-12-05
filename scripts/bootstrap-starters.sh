#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

command -v git >/dev/null 2>&1 || { echo "Git is required." >&2; exit 1; }

clone_repo() {
  local url="$1" target="$2"
  git clone --depth 1 "$url" "$target"
}

copy_repo_contents() {
  local source="$1" target="$2"
  mkdir -p "$target"
  find "$target" -mindepth 1 -maxdepth 1 -exec rm -rf {} +
  find "$source" -mindepth 1 -maxdepth 1 ! -name .git -exec cp -R {} "$target" \;
}

echo "Importing official FastAPI template as a reference..."
clone_repo https://github.com/fastapi/full-stack-fastapi-template.git "$TMP/fastapi-template"
mkdir -p "$ROOT/vendor/fastapi-full-stack-template"
copy_repo_contents "$TMP/fastapi-template" "$ROOT/vendor/fastapi-full-stack-template"

echo "Importing Next.js admin starter..."
clone_repo https://github.com/Kiranism/next-shadcn-dashboard-starter.git "$TMP/admin-template"
copy_repo_contents "$TMP/admin-template" "$ROOT/apps/admin-web"

 echo "Importing Flutter starter..."
clone_repo https://github.com/MiguelCovarrubiasdaiz/flutter-structure.git "$TMP/flutter-template"
copy_repo_contents "$TMP/flutter-template" "$ROOT/apps/customer-app"
copy_repo_contents "$TMP/flutter-template" "$ROOT/apps/staff-app"

for app in customer-app staff-app; do
  if [[ "$app" == "customer-app" ]]; then package="white_cloud_customer"; else package="white_cloud_staff"; fi
  APP_DIR="$ROOT/apps/$app" PACKAGE="$package" python3 - <<'PY'
import os
from pathlib import Path
root = Path(os.environ["APP_DIR"])
package = os.environ["PACKAGE"]
pubspec = root / "pubspec.yaml"
if pubspec.exists():
    text = pubspec.read_text(encoding="utf-8")
    import re
    text = re.sub(r"(?m)^name:\s*[^\s]+", f"name: {package}", text, count=1)
    pubspec.write_text(text, encoding="utf-8")
for path in root.rglob("*.dart"):
    value = path.read_text(encoding="utf-8")
    value = value.replace("package:flutter_template/", f"package:{package}/")
    path.write_text(value, encoding="utf-8")
PY
done

cat <<'MSG'
Starter import complete.
Review:
- vendor/fastapi-full-stack-template (reference only; do not overwrite the SQLAlchemy backend)
- apps/admin-web (remove Clerk/SaaS auth and integrate White Cloud APIs)
- apps/customer-app and apps/staff-app (replace demo auth and tailor feature navigation)
Retain upstream LICENSE and NOTICE files. Run each app's tests before integration.
MSG
