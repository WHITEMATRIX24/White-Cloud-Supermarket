import json
import sys
from difflib import unified_diff
from pathlib import Path

from fastapi.openapi.models import OpenAPI

from app.main import app


def main(snapshot: Path) -> None:
    recorded = json.loads(snapshot.read_text(encoding="utf-8"))
    generated = app.openapi()
    OpenAPI.model_validate(recorded)
    if recorded == generated:
        print(f"OpenAPI matches {snapshot}")
        return

    before = json.dumps(recorded, indent=2, sort_keys=True).splitlines(keepends=True)
    after = json.dumps(generated, indent=2, sort_keys=True).splitlines(keepends=True)
    sys.stderr.writelines(unified_diff(before, after, fromfile=str(snapshot), tofile="FastAPI"))
    raise SystemExit(1)


if __name__ == "__main__":
    main(Path(sys.argv[1]))
