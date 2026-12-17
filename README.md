# Al-Shamaim Gynaemed Centre: Billing

A calm, simple Android app for the clinic's accountants to make medicine bills in seconds.
Built with Flutter. No account, no sign-up: open the app and bill.

| New bill | Choose quantity | Bill saved | Overview |
|---|---|---|---|
| ![](test/screenshots/goldens/normal_412x915/07_bill_with_items.png) | ![](test/screenshots/goldens/normal_412x915/05_choose_quantity.png) | ![](test/screenshots/goldens/normal_412x915/09_bill_saved.png) | ![](test/screenshots/goldens/normal_412x915/17_overview.png) |

Every screen, at a normal phone (412×915), a small phone (360×640) and a small phone with
large system text, is in [`test/screenshots/goldens/`](test/screenshots/goldens/).

## What it does

- **New Bill** opens first: "Create a New Bill", one big search field, tap a medicine, pick how
  many with large − / + buttons or quick numbers, and the price is worked out instantly.
  "Add to bill" and then "Generate Bill" stay pinned at the bottom, one clear action at a time.
- **Prices without maths**: a medicine is entered once as a pack ("box of 100 tablets for Rs 250");
  every bill charges per tablet automatically.
- Items sit in one tidy list with a small − / + per line (− becomes a bin at 1).
- **Other item** adds one-off charges such as an Ultrasound or Lab test with their price. Regular
  services can also be saved in Medicines with the type **Service** (price only, no pack).
- **Patient & fees** (patient name, WhatsApp number, doctor's fee, discount) opens in a sheet so the
  screen stays calm.
- **Bill saved** screen with a receipt preview, **Send on WhatsApp** (the PDF opens straight in the
  patient's WhatsApp chat when a number is set, otherwise the normal share sheet), **Edit bill**
  (same bill number, marked as edited) and **payment screenshot** attachment.
- **Bills** history by Today / This week / All, search by bill number, patient or medicine, and a
  filter for bills with payment screenshots.
- **Stock (optional)**: a medicine can carry "stock left" (in pieces or boxes). It goes down with each bill
  (and back on edit or delete), and billing more than is left shows a warning. Medicines without stock never warn.
- **Payment photo** opens the camera first, with "choose a saved screenshot" as the second option.
- **New bill notifications** on the other clinic phones when a bill arrives through sync.
- **Medicines** catalogue with add, edit and delete. An empty catalogue shows one action,
  "Add your first medicine", plus a worked pricing example and sample medicines to try.
- **Overview**: today's sales, last 7 days, this month, a simple week chart and most sold.
- **Settings**: clinic name, phone and address printed on bills, money sign, update check.
- **Backup & Restore** to one file the clinic can keep in Google Drive, WhatsApp or email,
  including payment screenshots, with a weekly reminder.
- **Automatic updates** in the background, like Chrome (see below).
- Safety: the bill in progress is saved as you go, destructive actions ask first, and removing or
  clearing anything offers **Undo**.

## Design system

Defined in [`lib/theme/app_theme.dart`](lib/theme/app_theme.dart) and reused by every screen
through [`lib/widgets/common.dart`](lib/widgets/common.dart).

- Font: **Figtree** (bundled, OFL), chosen for clear, friendly shapes on Android screens.
- Colours: off-white page `#F5F6F4`, white cards, ink `#14211F`, secondary text `#596663`
  (passes 4.5:1), one teal accent `#0B7A6D` with soft teal fills.
- Shapes: 22 px cards, 18 px fields and buttons, 58–62 px tall main buttons, 44 px minimum tap size.
- Words: plain and friendly ("Medicine added", "Bill saved successfully", "No medicines added yet").
- System font size is respected up to 130% so text stays readable without breaking layouts.

## Run it

```bash
flutter pub get
flutter run                      # on a connected Android phone or emulator
flutter build apk --release      # APK in build/app/outputs/flutter-apk/
```

Requires Flutter 3.50+ (uses `package:material_ui`).

### Releases and automatic updates

Every push to `main` runs [`.github/workflows/release.yml`](.github/workflows/release.yml), which tests the app,
builds a signed APK and publishes it as a GitHub Release (`build-N`, version `1.0.N`) with the APK and a
`latest.json`. Download the APK for a first install from the
[latest release](https://github.com/dataanalyst9900-beep/Medical/releases/latest/download/Al-Shamaim.apk).

The app then keeps itself up to date ([`lib/services/update_service.dart`](lib/services/update_service.dart)):
every 3 hours it reads `latest.json`, downloads a newer APK quietly, checks its SHA-256, and installs it the
next time the app goes to the background. On Android 12+ this needs no tap after the first update; the very
first time Android asks once to allow installs from the app and to confirm. On Android 11 and older, Android
always shows a one-tap confirmation.

The workflow needs two repository secrets: `ANDROID_KEYSTORE_BASE64` and `ANDROID_KEYSTORE_PASSWORD`
(key alias `alshamaim`). Keep a safe copy of the key: updates signed with a different key are refused by phones.

### Shared bills and photos (Cloudflare)

Every phone with the app can share the same bills and payment screenshots. Bills live in a Cloudflare D1
database (`alshamaim-bills`) and screenshots in R2 (`medicalbilling`), behind one small Worker
([`cloudflare/clinic-cloud`](cloudflare/clinic-cloud)). Each phone is connected once under
automatically: the release build includes the `CLINIC_CODE` secret, so no one has to type it (it can still be entered by hand under **Settings > Clinic sync**). Note that anyone with the public APK could extract it.

- New, edited and deleted bills are sent within a few seconds; other phones fetch changes every 30 seconds
  while open, when the app comes back to the screen, and on pull-down in Bills.
- Without internet nothing is lost: changes wait on the phone and go later.
- If two phones make the same bill number while offline, the later one gets the next free number.

The Worker is deployed by [`.github/workflows/cloudflare.yml`](.github/workflows/cloudflare.yml), which needs the
secrets `CLOUDFLARE_API_TOKEN` (Workers Scripts, Workers R2 Storage and D1: Edit), `CLOUDFLARE_ACCOUNT_ID` and
`CLINIC_CODE`. The release build reads the Worker address from Cloudflare and builds it into the app.

To try it locally: put `CLINIC_CODE=test` in `cloudflare/clinic-cloud/.dev.vars`, run `npx wrangler dev` there, then
`flutter test test/cloud --dart-define=CLOUD_URL=http://127.0.0.1:8787 --dart-define=TEST_CLINIC_CODE=test`.

## Tests and design review

```bash
flutter test test/widget_test.dart                     # prices, bills, undo, backup, billing flow
flutter test test/screenshots --update-goldens         # re-render every screen at 3 phone setups
```

The screenshot run fails if any screen overflows or cuts off text at any of the three setups.

## Project layout

```
lib/
  main.dart                 app start, theme, first-launch switch
  theme/app_theme.dart      colours, type, shapes
  widgets/                  shared cards, buttons, toasts, dialogs
  models/                   Medicine, Bill, settings
  data/app_store.dart       all app data, saved on the phone
  screens/                  New Bill, Medicines, Bills, Overview, Settings, Backup, Welcome, Invoice
  services/                 PDF bills, payment screenshots, backup, update check
```
