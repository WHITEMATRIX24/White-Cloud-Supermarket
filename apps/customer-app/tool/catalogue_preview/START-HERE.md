# White Cloud customer UI preview

Use this private bundle for local UI work with the White Cloud customer app. It runs independently of the shared store. Keep the bundle and images out of Git and use them only for authorized local testing.

## Start on Windows

1. Install Python 3.10 or newer, Flutter and Android Studio. See the tools section of the repository README. Run `flutter doctor -v` and start an Android emulator. Use a separate test emulator if you already have another build of White Cloud installed.
2. Clone the White Cloud repository if you have not done so. Use the full repository because the app depends on the shared brand package.
3. Extract this ZIP into the repository's ignored `build` folder. The launcher should be at `build/customer-ui-preview/preview.py`. Keep `catalogue.json` and `images` beside it.
4. In the repository root run

```powershell
python build/customer-ui-preview/preview.py
```

The launcher checks the images, serves the catalogue on your laptop, restores Flutter packages and starts the customer app. Internet is needed for the first dependency and Android build downloads. No Docker, database, cloud credentials, environment file or real SMS service is required. If the emulator is not `emulator-5554`, run `flutter devices` and append the correct ID, for example `--device emulator-5556`.

Choose a language. Enter **9000000000** in the +91 phone field and **123456** for the test code. The demo shopper has a sample address. Only use these fictional credentials. This server is a local UI fixture and has no production authentication.

## Work on the UI

Edit files in `apps/customer-app/lib`. Press `r` in the running terminal for hot reload, `R` for hot restart or `q` to quit. The app uses port 18765. The preview server listens only on your machine and stops when Flutter exits. On macOS or Linux use `python3` if needed.

The preview supports categories, search, product pages, front and back galleries where supplied, combo offers, a cart and a sample checkout summary. Prices are from the snapshot. Availability, manufacturer fields, delivery windows and totals for tax and delivery are illustrative. The preview uses combo images as sample banners when the store has no active banners. Stock and the catalogue never sync. Cart edits stay in memory and reset on server restart. Use hot reload to see UI changes. Restart the launcher after editing local catalogue data.

Order placement, real payments, account changes, messaging and staff functions are unavailable. No requests are forwarded to the original backend. To run against the normal development backend later, quit the preview and follow the main README.

## Troubleshooting

- For an occupied port, close any other copy of this launcher.
- If Flutter cannot find the app, run the command from the folder containing `apps` and `packages`.
- For a missing or corrupt image, extract a fresh copy of the ZIP.
- To run from an IDE, start `python build/customer-ui-preview/preview.py --serve-only`. In the customer app use the Flutter run argument `--dart-define=API_BASE_URL=http://10.0.2.2:18765`. Stop the server with Ctrl+C.
- To check that the data is loaded, open http://127.0.0.1:18765/v1/catalogue?limit=1 on your laptop while the server is running.
