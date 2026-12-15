import 'package:material_ui/material_ui.dart';

import 'bills_screen.dart';
import 'medicines_screen.dart';
import 'new_bill_screen.dart';
import 'overview_screen.dart';

/// The four main sections, always one tap away at the bottom.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key, this.initialTab = 0});
  final int initialTab;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  late int _tab = widget.initialTab;

  void _go(int i) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _tab = i);
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      NewBillScreen(onOpenMedicines: () => _go(1)),
      const MedicinesScreen(),
      BillsScreen(onNewBill: () => _go(0)),
      OverviewScreen(onNewBill: () => _go(0)),
    ];
    return PopScope(
      canPop: _tab == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _go(0);
      },
      child: Scaffold(
        body: SafeArea(bottom: false, child: IndexedStack(index: _tab, children: pages)),
        bottomNavigationBar: DecoratedBox(
          decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0xFFE5E9E7)))),
          child: NavigationBar(
            selectedIndex: _tab,
            onDestinationSelected: _go,
            labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
            destinations: const [
              NavigationDestination(icon: Icon(Icons.add_card_outlined), selectedIcon: Icon(Icons.add_card_rounded), label: 'New Bill'),
              NavigationDestination(icon: Icon(Icons.medication_outlined), selectedIcon: Icon(Icons.medication_rounded), label: 'Medicines'),
              NavigationDestination(icon: Icon(Icons.receipt_long_outlined), selectedIcon: Icon(Icons.receipt_long_rounded), label: 'Bills'),
              NavigationDestination(icon: Icon(Icons.insights_outlined), selectedIcon: Icon(Icons.insights_rounded), label: 'Overview'),
            ],
          ),
        ),
      ),
    );
  }
}
