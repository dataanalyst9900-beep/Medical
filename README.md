# Al-Shamaim Gynaemed Centre: Billing

A calm, simple Android app for the clinic's accountants to make medicine bills in seconds.
Built with Flutter. No account, no sign-up: open the app and bill.

| Home | 1 · Medicines | 2 · Fees | 3 · Patient | Bill saved |
|---|---|---|---|---|
| ![](test/screenshots/goldens/normal_412x915/03_home.png) | ![](test/screenshots/goldens/normal_412x915/05_step1_dropdown_keyboard.png) | ![](test/screenshots/goldens/normal_412x915/08b_step2_filled.png) | ![](test/screenshots/goldens/normal_412x915/08c_step3_patient.png) | ![](test/screenshots/goldens/normal_412x915/09_bill_saved.png) |

Every screen, at a normal phone (412×915), a small phone (360×640) and a small phone with
large system text, can be drawn again with `flutter test test/screenshots --update-goldens`.

## What it does

- **Home** is a small, clean dashboard: how many bills were handled today and their total, the last
  few bills, and one big **+ New bill** button.
- **A bill is made in three calm steps**, sliding from one to the next:
  1. **Medicines**: type a name and matching medicines drop down right under the search, each with
     an **Add** button. No match? "Add as a new medicine" right in the list (pack price and pieces).
     Lines get a small − / + (− becomes a bin at 1). No medicines is fine: just tap Next.
  2. **Fees**: doctor's fee with one-tap usual amounts or "No fee", other charges such as an
     Ultrasound or Lab test, and an optional discount.
  3. **Patient**: name and WhatsApp number (both optional), with a summary. Then **Create bill**.
- **Any mix is a bill**: only a doctor's fee, only an ultrasound, only medicines, or all of them.
- **Prices without maths**: a medicine is entered once as a pack ("box of 100 tablets for Rs 250");
  every bill charges per tablet automatically.
- **Bill saved** shows two clear choices: **Send to patient** (the PDF opens straight in the patient's
  WhatsApp chat when a number is set, otherwise the share sheet) and **Save PDF**. Also **Edit bill**
  (same bill number, opens the same three steps) and a **payment screenshot** attachment.
- **Bills** history by Today / This week / All, search by bill number, patient or medicine, and a
  filter for bills with payment screenshots.
- **Stock (optional)**: a medicine can carry "stock left" (in pieces or boxes). It goes down with each bill
  (and back on edit or delete), and billing more than is left shows a warning. Medicines without stock never warn.
- **Payment photo** opens the camera first, with "choose a saved screenshot" as the second option.
- **New bill alerts**: while the app is open or in the recent apps, it keeps one live connection
  (WebSocket) to the clinic storage, so a new bill from another phone shows as a notification at once.
  No permanent notification. Can be turned off per phone in Settings.
- **Shared medicine list**: medicines (and their prices and pack sizes) sync between all phones.
- **The clinic's own list** of 138 medicines is built in (from the pharmacy inventory, duplicates merged,
  box prices). For tablets, capsules and sachets the app asks "how many in one box?" the first time each is
  billed and remembers it. A medicine always goes on the bill as 1.
- **Export items sold** (Reports): today, last 7 days, this month, last month or all time, as a PDF to
  save or share.
- **Stock warnings** on every change: adding, +, or typing a quantity past the stock marks the line
  in amber, and Create bill asks before saving a bill that needs more than is left.
- **Medicine names are always in capitals.**
- **Medicines** catalogue with add, edit and delete. An empty catalogue shows one action,
  "Add your first medicine", plus a worked pricing example and sample medicines to try.
- **Reports**: today's sales, last 7 days, this month, a simple week chart and most sold.
- **Settings**: clinic name, phone and address printed on bills, money sign, update check.
- **Backup & Restore** to one file the clinic can keep in Google Drive, WhatsApp or email,
  including payment screenshots, with a weekly reminder.
- **Updates on your terms**: a small "New version available · Update" strip at the top of Home. Nothing
  downloads until it is tapped; then it shows the download, installs, and the app opens again.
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

The app looks for updates ([`lib/services/update_service.dart`](lib/services/update_service.dart)) when it
opens, when it comes back to the screen and every 3 hours, by reading `latest.json`. A newer version shows a
small strip at the top of Home. Nothing is downloaded until someone taps **Update**; then the APK downloads
with a progress bar, its SHA-256 is checked, and Android installs it. The app closes for a few seconds and
opens again on the new version (with a "tap to open" notification as a fallback). The very first time,
Android asks once to allow installs from the app.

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
  screens/                  Home, New bill steps, Medicines, Bills, Reports, Settings, Backup, Welcome, Invoice
  services/                 PDF bills, payment screenshots, backup, update check
```
