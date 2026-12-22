import 'package:material_ui/material_ui.dart';

import '../data/app_store.dart';
import '../services/live_alerts.dart';
import 'bills_screen.dart';
import 'medicines_screen.dart';
import 'home_screen.dart';
import 'new_bill_flow.dart';
import 'overview_screen.dart';

/// The four main sections, always one tap away at the bottom: Home, Bills,
/// Medicines and Reports. New bills open as their own screen from Home.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key, this.initialTab = 0});
  final int initialTab;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  late int _tab = widget.initialTab;
  ValueNotifier<int>? _requests;

  @override
  void initState() {
    super.initState();
    // First thing on the home screen: ask for notifications and start the
    // new-bill alerts (both only do something on Android).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) LiveAlerts.setUp(StoreScope.read(context));
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final n = StoreScope.read(context).tab;
    if (n != _requests) {
      _requests?.removeListener(_onRequest);
      _requests = n..addListener(_onRequest);
    }
  }

  @override
  void dispose() {
    _requests?.removeListener(_onRequest);
    super.dispose();
  }

  void _onRequest() {
    if (_requests!.value != _tab) _go(_requests!.value);
  }

  void _go(int i) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _tab = i);
    _requests?.value = i; // keep the shared value in step
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomeScreen(onSeeAllBills: () => _go(1)),
      BillsScreen(onNewBill: () => openBillFlow(context)),
      const MedicinesScreen(),
      OverviewScreen(onNewBill: () => openBillFlow(context)),
    ];
    return PopScope(
      canPop: _tab == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _go(0);
      },
      child: Scaffold(
        body: SafeArea(
          bottom: false,
          child: IndexedStack(index: _tab, children: pages),
        ),
        bottomNavigationBar: DecoratedBox(
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: Color(0xFFE5E9E7))),
          ),
          child: NavigationBar(
            selectedIndex: _tab,
            onDestinationSelected: _go,
            labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
            destinations: const [
              NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home_rounded), label: 'Home'),
              NavigationDestination(
                icon: Icon(Icons.receipt_long_outlined),
                selectedIcon: Icon(Icons.receipt_long_rounded),
                label: 'Bills',
              ),
              NavigationDestination(
                icon: Icon(Icons.medication_outlined),
                selectedIcon: Icon(Icons.medication_rounded),
                label: 'Medicines',
              ),
              NavigationDestination(icon: Icon(Icons.insights_outlined), selectedIcon: Icon(Icons.insights_rounded), label: 'Reports'),
            ],
          ),
        ),
      ),
    );
  }
}
