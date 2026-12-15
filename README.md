# Clinic Billing

A calm, simple Android app for clinic accountants to make medicine bills in seconds.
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
- **Optional extras** (patient name, doctor's fee, other charges, discount) sit behind one
  "Optional" section so they never get in the way.
- **Bill saved** screen with a receipt preview, Print (80 mm receipt printers or any printer via
  Android), Share as PDF, and **payment screenshot** attachment.
- **Bills** history by Today / This week / All, search by bill number, patient or medicine, and a
  filter for bills with payment screenshots.
- **Medicines** catalogue with add, edit and delete. An empty catalogue shows one action,
  "Add your first medicine", plus a worked pricing example and sample medicines to try.
- **Overview**: today's sales, last 7 days, this month, a simple week chart and most sold.
- **Settings**: clinic name, phone and address printed on bills, money sign, update check.
- **Backup & Restore** to one file the clinic can keep in Google Drive, WhatsApp or email,
  including payment screenshots, with a weekly reminder.
- **Update notifications** from a small JSON feed (see below).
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

### Update notifications

Host a file like this and build with `--dart-define=UPDATE_FEED_URL=https://…/version.json`:

```json
{ "version": "1.1.0", "notes": "Faster medicine search.", "url": "https://…/clinic-billing.apk" }
```

When the version is newer than the installed app, a gentle "A new version is ready" card appears.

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
