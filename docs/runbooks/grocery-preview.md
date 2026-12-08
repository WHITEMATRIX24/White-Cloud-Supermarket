# White Cloud grocery demo

| App | Local URL | Test identity |
| --- | --- | --- |
| Customer | http://127.0.0.1:3011 | `9810000001` opens the three-item cart. `9810000002` has the confirmed sample order. |
| Staff | http://127.0.0.1:3012 | `receiver.workflow` for barcode lookup or `picker_packer.workflow` for the picking queue |
| Admin | http://127.0.0.1:3117/login | `super.system-web` |
| Demo inbox | http://127.0.0.1:18052/__uat__/inbox | Customer OTPs and Admin authenticator codes |

The Staff and Admin demo password is `fixture-password-for-white-cloud`. For guest browsing use PIN code `560001`. Choose **Internal** barcode type in Staff Receiving and enter `DEMO-BANANA`. In Admin, open **Catalogue → Published products** for the shared product and **Orders** for the confirmed sample order.

The opt-in test fixture seeds a temporary PostgreSQL schema. It receives physical stock, approves and releases the lots, sets prices, publishes product images, adds three products to the first customer's cart and confirms the second customer's order through the local payment adapter. The first four grocery pictures are synthetic packshots and the packaged-food declarations are demonstration records. These values belong to the demo environment.

To recreate the demo, follow the [isolated system services setup](system-integration.md) in a dedicated test project. Run its service check first to prepare the private bucket. Run `tests/manual_uat_fixture.py` in its Compose test service with `WHITE_CLOUD_MANUAL_UAT=true`, `WHITE_CLOUD_MANUAL_UAT_PORT=18052`, CORS origins `http://127.0.0.1:3011,http://127.0.0.1:3012`, and the fixture port mapped as `127.0.0.1:18052:8000`.

Build both Flutter clients with `--dart-define=API_BASE_URL=http://127.0.0.1:18052` and serve their web bundles on ports 3011 and 3012. Start Admin on port 3117 with the same API origin, `ADMIN_APP_ORIGIN=http://127.0.0.1:3117`, and a dedicated Redis database and session key.
