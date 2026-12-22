import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'brand.dart';
import 'data/app_store.dart';
import 'screens/home_shell.dart';
import 'screens/welcome_screen.dart';
import 'services/cloud_photos.dart';
import 'services/bill_alerts.dart';
import 'services/cloud_sync.dart';
import 'services/live_alerts.dart';
import 'services/update_service.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      systemNavigationBarColor: Colors.white,
      systemNavigationBarIconBrightness: Brightness.dark,
    ),
  );
  final prefs = await SharedPreferences.getInstance();
  final store = AppStore(prefs);
  LiveAlerts.init();
  final updater = Updater(store);
  store.installUpdate = updater.installNow;
  store.checkForUpdate = updater.check;
  runApp(ClinicBillingApp(store: store));
  updater.start();
  CloudPhotos(store).start();
  CloudSync(store).start();
  await BillAlerts.init();
  // The live service already alerted about these the moment they were made.
  store.onNewRemoteBills = (bills) => LiveAlerts.active ? null : BillAlerts.showNewBills(bills, store.currency);
  store.onLiveAlertsChanged = (_) => LiveAlerts.setUp(store);
}

class ClinicBillingApp extends StatelessWidget {
  const ClinicBillingApp({super.key, required this.store});
  final AppStore store;

  @override
  Widget build(BuildContext context) => StoreScope(
    store: store,
    child: MaterialApp(
      title: Brand.appName,
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      // Keep text readable but stop very large system font sizes breaking layouts.
      builder: (context, child) {
        final mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(textScaler: mq.textScaler.clamp(minScaleFactor: 1.0, maxScaleFactor: 1.3)),
          child: child!,
        );
      },
      home: const _Root(),
    ),
  );
}

class _Root extends StatelessWidget {
  const _Root();

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 300),
      child: store.settings.onboarded ? const HomeShell(key: ValueKey('home')) : const WelcomeScreen(key: ValueKey('welcome')),
    );
  }
}
