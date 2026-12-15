import 'package:material_ui/material_ui.dart';

import '../data/app_store.dart';
import '../brand.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/medicine_bits.dart';
import 'medicine_form_sheet.dart';

/// Two short steps on first launch: the clinic's name, then medicines.
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  final _name = TextEditingController(text: Brand.appName);
  int _step = 0;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _addFirst() async {
    final store = StoreScope.read(context);
    final m = await showMedicineForm(context);
    if (m == null || !mounted) return;
    store.finishOnboarding(clinicName: _name.text);
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    return Scaffold(
      body: SafeArea(
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 260),
          transitionBuilder: (c, a) => FadeTransition(
            opacity: a,
            child: SlideTransition(position: Tween(begin: const Offset(0.06, 0), end: Offset.zero).animate(a), child: c),
          ),
          child: _step == 0 ? _nameStep() : _medicineStep(store),
        ),
      ),
    );
  }

  Widget _dots() => Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        for (var i = 0; i < 2; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            margin: const EdgeInsets.symmetric(horizontal: 4),
            width: i == _step ? 22 : 8,
            height: 8,
            decoration: BoxDecoration(color: i == _step ? AppColors.teal : AppColors.lineStrong, borderRadius: BorderRadius.circular(8)),
          ),
      ]);

  Widget _nameStep() => LayoutBuilder(
        key: const ValueKey(0),
        builder: (context, box) => SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: box.maxHeight - 40),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const SizedBox(height: 24),
              Center(
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(32), boxShadow: softShadow),
                  child: Image.asset(Brand.logoFull, width: 150, height: 150, filterQuality: FilterQuality.medium),
                ),
              ),
              const SizedBox(height: 18),
              Text('Welcome', style: AppText.hero.copyWith(fontSize: 34), textAlign: TextAlign.center),
              const SizedBox(height: 8),
              Text('Make clinic bills in seconds.\nNo account needed.',
                  style: AppText.secondary.copyWith(fontSize: 17), textAlign: TextAlign.center),
              const SizedBox(height: 36),
              LabeledField(
                label: "What is your clinic's name?",
                controller: _name,
                hint: Brand.appName,
                helper: 'It is printed at the top of every bill. You can skip this.',
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => setState(() => _step = 1),
              ),
              const SizedBox(height: 28),
              PrimaryButton(label: 'Continue', icon: Icons.arrow_forward_rounded, onPressed: () => setState(() => _step = 1)),
              const SizedBox(height: 20),
              _dots(),
            ]),
          ),
        ),
      );

  Widget _medicineStep(AppStore store) => ListView(
        key: const ValueKey(1),
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: BackCircleButton(onPressed: () => setState(() => _step = 0)),
          ),
          const SizedBox(height: 14),
          Text('Add your medicines', style: AppText.hero),
          const SizedBox(height: 8),
          Text('Type the price of a full box once. The app works out the price of each tablet for every bill.',
              style: AppText.secondary.copyWith(fontSize: 16)),
          const SizedBox(height: 20),
          PricingExampleCard(currency: store.currency),
          const SizedBox(height: 24),
          PrimaryButton(label: 'Add your first medicine', icon: Icons.add_rounded, onPressed: _addFirst),
          const SizedBox(height: 10),
          SoftButton(
            label: 'Try with sample medicines',
            onPressed: () => store.finishOnboarding(clinicName: _name.text, withSamples: true),
          ),
          const SizedBox(height: 8),
          Center(
            child: TextButton(
              onPressed: () => store.finishOnboarding(clinicName: _name.text),
              child: Text('Skip for now', style: AppText.bodyStrong.copyWith(color: AppColors.muted)),
            ),
          ),
          const SizedBox(height: 12),
          _dots(),
        ],
      );
}
