"""One-command offline customer UI preview. Python 3.10+, no pip or Docker."""
import argparse
from datetime import datetime, timedelta, timezone
from hashlib import sha256
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
from pathlib import Path
import re
import shutil
import subprocess
import threading
from urllib.parse import parse_qsl, urlsplit
from uuid import UUID

ROOT = Path(__file__).resolve().parent
PORT = 18765
USER, ADDRESS, CART, CHALLENGE, QUOTE = [str(UUID(int=i)) for i in range(1, 6)]
HOME = dict(id=ADDRESS, revision=1, is_default=True, label="Home", recipient_name="Demo Shopper",
            contact_phone="+919000000000", building="Sample Building", street="Example Street",
            locality="Central", city="Bengaluru", state="Karnataka", postal_code="560001")
EMPTY = {"items": [], "next_after": None}


def instant(minutes=0):
    return (datetime.now(timezone.utc) + timedelta(minutes=minutes)).isoformat()


def image(root, digest):
    if not re.fullmatch("[0-9a-f]{64}", digest):
        raise ValueError("Invalid image identifier")
    return (root / "images" / (digest + ".webp")).read_bytes()


class Preview:
    def __init__(self, root):
        self.root = root
        data = json.loads((root / "catalogue.json").read_text(encoding="utf-8"))
        self.store = data["store"]
        self.products = {p["sku_id"]: p for p in data["products"]}
        self.categories = data["categories"]
        self.galleries = data["galleries"]
        self.assets = {"/catalogue/media/" + k: v for k, v in data["media"].items()}
        for c in self.categories:
            if c["image_checksum"]:
                self.assets[f"/catalogue/categories/{c['id']}/image/{c['image_checksum']}"] = c["image_checksum"]
        self.banners = []
        for i, b in enumerate(data["banners"], 10):
            key = str(UUID(int=i))
            self.assets["/catalogue/banners/" + key] = b["image"]
            self.banners.append(dict(id=key, product=self.products[b["sku"]], ends_at=instant(43200)))
        for digest in set(self.assets.values()):
            if sha256(image(root, digest)).hexdigest() != digest:
                raise ValueError("Corrupt image. Extract the full bundle again.")
        for product in self.products.values():
            for photo in self.galleries[product["product_version_id"]]:
                if "/catalogue/media/" + photo["id"] not in self.assets:
                    raise ValueError("Missing product photo")
        self.quantities = {}
        self.revision = 1
        self.lock = threading.Lock()

    def catalogue(self, args):
        rows = list(self.products.values())
        if category := args.get("category_id"):
            branch = {category}
            while True:
                more = {c["id"] for c in self.categories if c["parent_id"] in branch} - branch
                if not more:
                    break
                branch.update(more)
            rows = [p for p in rows if p["category_id"] in branch]
        if query := args.get("q", "").strip().casefold():
            rows = [p for p in rows if query in " ".join(
                p[k] or "" for k in ("name", "brand", "variant")).casefold()]
        sku, cat = args.get("sku_scores", {}), args.get("category_scores", {})
        rows.sort(key=lambda p: sku.get(p["sku_id"], 0) + cat.get(p["category_id"], 0), reverse=True)
        start = max(0, int(args.get("after") or 0))
        end = start + min(100, max(1, int(args.get("limit", 48))))
        return dict(items=rows[start:end], next_after=str(end) if end < len(rows) else None)

    def cart(self):
        lines = []
        for sku, qty in self.quantities.items():
            p = self.products[sku]
            lines.append(dict(sku_id=sku, quantity=qty, name=p["name"], category_id=p["category_id"],
                              advisory_price_paise=p["price_paise"], current_price_paise=p["price_paise"],
                              available=p["available"], status="AVAILABLE"))
        return dict(id=CART, address_id=ADDRESS, store_id=self.store, revision=self.revision, items=lines)

    def quote(self):
        lines = []
        for sku, qty in self.quantities.items():
            p = self.products[sku]
            tax = dict(cgst_paise=0, sgst_paise=0, igst_paise=0, cess_paise=0,
                       gross_paise=qty * p["price_paise"])
            lines.append(dict(sku_id=sku, name=p["name"], quantity=qty,
                              unit_price_paise=p["price_paise"], tax=tax))
        total = sum(line["tax"]["gross_paise"] for line in lines)
        return dict(id=QUOTE, store_id=self.store, address_id=ADDRESS, cart_revision=self.revision,
                    lines=lines, expires_at=instant(10), window_start=instant(30), window_end=instant(60),
                    merchandise_paise=total, delivery_fee_paise=0, tax_added_paise=0,
                    tax_paise=0, payable_paise=total, payment_modes=["PAY_AT_DOOR"])

    def dispatch(self, method, path, args):
        if method == "GET":
            if path in self.assets:
                return image(self.root, self.assets[path])
            if path == "/catalogue":
                return self.catalogue(args)
            if path == "/catalogue/categories":
                return self.categories
            if path == "/catalogue/banners":
                return self.banners
            if path.startswith("/catalogue/products/"):
                return self.products[path.split("/")[-1]]
            if path.startswith("/catalogue/product-media/") and path.endswith("/items"):
                return self.galleries[path.split("/")[-2]]
            if path == "/customer/auth/me":
                return {"user_id": USER}
            if path == "/customer/profile":
                return dict(display_name="Demo Shopper", revision=1, phone_verified_at=instant(-60))
            if path == "/customer/addresses":
                return dict(items=[HOME], next_after=None)
            if path == "/customer/addresses/" + ADDRESS:
                return HOME
            if path in ("/serviceability", f"/customer/addresses/{ADDRESS}/delivery-estimate"):
                return dict(store_id=self.store, serviceable=True, is_open=True, has_delivery_capacity=True,
                            status="SERVICEABLE", delivery_window=dict(starts_at=instant(30), ends_at=instant(60)),
                            fee={"fee_paise": 0})
            if path == "/cart":
                return self.cart()
            if path in ("/orders", "/customer/inbox", "/customer/notifications", "/customer/support-cases"):
                return EMPTY
            if path == "/customer/notification-preferences":
                return []
        if method == "POST":
            if path == "/catalogue/feed":
                return self.catalogue(args)
            if path == "/customer/auth/otp" and args.get("phone_e164") == HOME["contact_phone"]:
                return dict(challenge_id=CHALLENGE, expires_at=instant(5))
            if path == "/customer/auth/otp/confirm":
                if args.get("code") != "123456" or args.get("challenge_id") != CHALLENGE:
                    raise ValueError
                return dict(access_token="preview-only", refresh_token="preview-only")
            if path == "/customer/auth/logout":
                return {}
            if path == "/checkout/quote":
                return self.quote()
        if method in ("POST", "PUT") and path.startswith(f"/cart/{CART}/items"):
            with self.lock:
                if args["expected_revision"] != self.revision:
                    raise ValueError
                sku = args.get("sku_id") or path.split("/")[4]
                qty = 0 if path.endswith("/remove") else args["quantity"]
                if type(qty) is not int or not 0 <= qty <= self.products[sku]["available"]:
                    raise ValueError
                if qty:
                    self.quantities[sku] = qty
                else:
                    self.quantities.pop(sku, None)
                self.revision += 1
                return self.cart()
        raise KeyError


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass  # Never log customer input, headers or query strings.

    def handle_request(self):
        url = urlsplit(self.path)
        status = 200
        try:
            if not url.path.startswith("/v1/"):
                raise KeyError
            length = int(self.headers.get("Content-Length", 0))
            if not 0 <= length <= 65536:
                raise ValueError
            args = json.loads(self.rfile.read(length)) if length else {}
            args.update(parse_qsl(url.query))
            result = self.server.preview.dispatch(self.command, url.path[3:], args)
        except KeyError:
            status, result = 404, {"detail": {"code": "PREVIEW_ONLY"}}
        except (IndexError, ValueError, TypeError, AttributeError):
            status, result = 422, {"detail": {"code": "INVALID_PREVIEW_INPUT"}}
        binary = isinstance(result, bytes)
        body = result if binary else json.dumps(result).encode()
        self.send_response(status)
        self.send_header("Content-Type", "image/webp" if binary else "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        try:
            self.wfile.write(body)
        except (ConnectionError, BrokenPipeError):
            pass

    do_GET = do_POST = do_PUT = do_DELETE = handle_request


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--data", type=Path, default=ROOT)
    parser.add_argument("--serve-only", action="store_true")
    parser.add_argument("--device", default="emulator-5554")
    options = parser.parse_args()
    preview = Preview(options.data)
    with ThreadingHTTPServer(("127.0.0.1", PORT), Handler) as server:
        server.preview = preview
        print(f"Preview ready on 127.0.0.1:{PORT} with {len(preview.products)} products")
        print("Demo mobile 9000000000 | Demo code 123456 | No SMS or real orders", flush=True)
        if options.serve_only:
            server.serve_forever()
            return
        app = Path.cwd() / "apps/customer-app"
        flutter = shutil.which("flutter")
        if not flutter or not (app / "pubspec.yaml").exists():
            raise SystemExit("Install Flutter and run this command from the White Cloud repository root.")
        if not re.fullmatch(r"emulator-\d+", options.device):
            raise SystemExit("Use the emulator ID from flutter devices, e.g. emulator-5554")
        threading.Thread(target=server.serve_forever, daemon=True).start()
        try:
            subprocess.run([flutter, "pub", "get", "--enforce-lockfile"], cwd=app, check=True)
            subprocess.run([flutter, "run", "-d", options.device,
                            f"--dart-define=API_BASE_URL=http://10.0.2.2:{PORT}"], cwd=app, check=True)
        finally:
            server.shutdown()


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        pass
    except (OSError, subprocess.CalledProcessError) as error:
        raise SystemExit(str(error))
