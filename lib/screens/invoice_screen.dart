import 'package:material_ui/material_ui.dart';

import '../data/app_store.dart';
import '../models/bill.dart';
import '../models/settings.dart';
import '../services/cloud_photos.dart';
import '../services/pdf_invoice.dart';
import '../services/screenshot_service.dart';
import '../theme/app_theme.dart';
import '../util/format.dart';
import '../widgets/common.dart';
import '../widgets/screenshot_image.dart';
import 'new_bill_flow.dart';

/// Shows a saved bill like a printed receipt, with print, share and payment proof.
class InvoiceScreen extends StatefulWidget {
  const InvoiceScreen({super.key, required this.billId, this.justCreated = false});
  final String billId;
  final bool justCreated;

  @override
  State<InvoiceScreen> createState() => _InvoiceScreenState();
}

class _InvoiceScreenState extends State<InvoiceScreen> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() job, String failMessage) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await job();
    } catch (_) {
      if (mounted) showToast(context, failMessage, icon: Icons.info_outline_rounded);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _attach(Bill bill, {bool camera = true}) => _run(() async {
    final store = StoreScope.read(context);
    final path = await ScreenshotService.pickAndKeep(bill.id, camera: camera);
    if (path == null || !mounted) return;
    final old = bill.paymentScreenshot;
    store.setScreenshot(bill.id, path);
    if (old != null) await ScreenshotService.forget(old);
    final updated = store.billById(bill.id);
    if (updated != null) store.uploadScreenshot?.call(updated);
    if (mounted) showToast(context, 'Payment screenshot attached');
  }, camera ? "Couldn't open the camera. Try choosing a photo instead." : "Couldn't open your photos. Please try again.");

  Future<void> _removeShot(Bill bill) async {
    final ok = await confirmAction(
      context,
      title: 'Remove screenshot?',
      message: 'The payment screenshot will be taken off this bill.',
      confirmLabel: 'Remove',
    );
    if (!ok || !mounted) return;
    final store = StoreScope.read(context);
    final path = bill.paymentScreenshot;
    final cloud = bill.cloudScreenshot;
    store.setScreenshot(bill.id, null);
    showToast(context, 'Screenshot removed', onUndo: () => store.setScreenshot(bill.id, path, cloud: cloud));
  }

  Future<void> _delete(Bill bill) async {
    final ok = await confirmAction(
      context,
      title: 'Delete Bill #${bill.number}?',
      message: 'It will be removed from your bills. You can undo this right after.',
      confirmLabel: 'Delete bill',
    );
    if (!ok || !mounted) return;
    final store = StoreScope.read(context);
    final messenger = ScaffoldMessenger.of(context);
    final undo = store.deleteBill(bill);
    Navigator.pop(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 5),
        persist: false,
        content: Row(
          children: const [
            Icon(Icons.check_circle_rounded, color: Color(0xFF7FE0CF), size: 22),
            SizedBox(width: 12),
            Expanded(child: Text('Bill deleted')),
          ],
        ),
        action: SnackBarAction(label: 'Undo', onPressed: undo),
      ),
    );
  }

  Future<void> _savePdf(Bill bill) =>
      _run(() => PdfInvoice.save(bill, StoreScope.read(context).settings), "Couldn't make the PDF. Please try again.");

  Future<void> _send(Bill bill) =>
      _run(() => PdfInvoice.share(bill, StoreScope.read(context).settings), "Couldn't share the bill. Please try again.");

  void _edit(Bill bill) {
    final store = StoreScope.read(context);
    store.startEditing(bill);
    Navigator.of(context).pushReplacement(billFlowRoute());
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final bill = store.billById(widget.billId);
    if (bill == null) {
      return const Scaffold(body: SizedBox.shrink());
    }
    final s = store.settings;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Row(
                children: [
                  BackCircleButton(
                    icon: widget.justCreated ? Icons.close_rounded : Icons.arrow_back_rounded,
                    label: widget.justCreated ? 'Close' : 'Back',
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: () => _edit(bill),
                    icon: const Icon(Icons.edit_rounded, size: 20),
                    label: const Text('Edit bill'),
                  ),
                  if (!widget.justCreated)
                    PopupMenuButton<String>(
                      tooltip: 'More options',
                      icon: const Icon(Icons.more_horiz_rounded, color: AppColors.ink),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      onSelected: (_) => _delete(bill),
                      itemBuilder: (_) => [
                        PopupMenuItem(
                          value: 'delete',
                          child: Row(
                            children: [
                              const Icon(Icons.delete_outline_rounded, color: AppColors.danger),
                              const SizedBox(width: 10),
                              Text('Delete bill', style: AppText.bodyStrong.copyWith(color: AppColors.danger)),
                            ],
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(AppSpace.page, 8, AppSpace.page, 20),
                children: [
                  if (widget.justCreated) _SuccessBanner(edited: bill.editedAt != null) else _HistoryTitle(bill: bill),
                  const SizedBox(height: 18),
                  if (widget.justCreated) ...[
                    _BillActions(bill: bill, onSave: () => _savePdf(bill), onSend: () => _send(bill)),
                    const SizedBox(height: 18),
                  ],
                  _Receipt(bill: bill, settings: s),
                  if (!widget.justCreated) ...[
                    const SizedBox(height: 14),
                    _BillActions(bill: bill, onSave: () => _savePdf(bill), onSend: () => _send(bill)),
                  ],
                  const SizedBox(height: 22),
                  SectionLabel('PAYMENT SCREENSHOT'),
                  _PaymentCard(
                    bill: bill,
                    onAttach: () => _attach(bill),
                    onPickFile: () => _attach(bill, camera: false),
                    onRemove: () => _removeShot(bill),
                    onOpen: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ScreenshotViewer(
                          path: bill.paymentScreenshot!,
                          cloudKey: bill.cloudScreenshot,
                          title: 'Bill #${bill.number} payment',
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (widget.justCreated)
              Padding(
                padding: const EdgeInsets.fromLTRB(AppSpace.page, 6, AppSpace.page, 14),
                child: Row(
                  children: [
                    Expanded(
                      child: SoftButton(label: 'Done', icon: Icons.home_rounded, onPressed: () => Navigator.pop(context)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: SoftButton(
                        label: 'Next bill',
                        icon: Icons.add_rounded,
                        onPressed: () => Navigator.of(context).pushReplacement(billFlowRoute()),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SuccessBanner extends StatelessWidget {
  const _SuccessBanner({this.edited = false});
  final bool edited;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: const Duration(milliseconds: 450),
    curve: Curves.easeOutBack,
    builder: (_, v, child) => Opacity(
      opacity: v.clamp(0, 1),
      child: Transform.scale(scale: 0.9 + 0.1 * v, child: child),
    ),
    child: Column(
      children: [
        Container(
          width: 72,
          height: 72,
          decoration: const BoxDecoration(color: AppColors.teal, shape: BoxShape.circle),
          child: const Icon(Icons.check_rounded, color: Colors.white, size: 44),
        ),
        const SizedBox(height: 12),
        Text(edited ? 'Changes saved' : 'Bill saved successfully', style: AppText.title),
        const SizedBox(height: 4),
        Text('Save the PDF, or send it to the patient.', style: AppText.secondary),
      ],
    ),
  );
}

class _HistoryTitle extends StatelessWidget {
  const _HistoryTitle({required this.bill});
  final Bill bill;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('Bill #${bill.number}', style: AppText.hero.copyWith(fontSize: 28)),
      Text(
        '${friendlyDate(bill.createdAt)}, ${timeOf(bill.createdAt)}${bill.editedAt != null ? ' · edited' : ''}',
        style: AppText.secondary,
      ),
    ],
  );
}

class _Receipt extends StatelessWidget {
  const _Receipt({required this.bill, required this.settings});
  final Bill bill;
  final ClinicSettings settings;

  @override
  Widget build(BuildContext context) {
    final c = settings.currency;
    Widget line(String a, String b, {TextStyle? style}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(a, style: style ?? AppText.secondary.copyWith(color: AppColors.ink)),
          ),
          Text(b, style: style ?? AppText.money.copyWith(fontWeight: FontWeight.w600)),
        ],
      ),
    );
    return AppCard(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const ClinicMark(size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(settings.displayName, style: AppText.section),
                    if (settings.address.trim().isNotEmpty || settings.phone.trim().isNotEmpty)
                      Text(
                        [settings.address, settings.phone].where((e) => e.trim().isNotEmpty).join(' · '),
                        style: AppText.secondary.copyWith(fontSize: 13.5),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(14)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text('Bill #${bill.number}', style: AppText.bodyStrong.copyWith(fontSize: 15)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        bill.displayPatient,
                        style: AppText.bodyStrong.copyWith(fontSize: 15),
                        textAlign: TextAlign.right,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(fullDate(bill.createdAt), style: AppText.secondary.copyWith(fontSize: 13.5)),
              ],
            ),
          ),
          const SizedBox(height: 12),
          for (final l in bill.lines)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(l.name, style: AppText.bodyStrong),
                        // A one-off charge (Ultrasound etc.) needs no "×1" under it.
                        if (!(l.medicineId.startsWith('custom-') && l.quantity == 1))
                          Text(
                            l.showsUnitPrice ? '${l.quantityLabel} × ${money(l.unitPrice, c)}' : l.quantityLabel,
                            style: AppText.secondary.copyWith(fontSize: 14),
                          ),
                      ],
                    ),
                  ),
                  Text(money(l.amount, c), style: AppText.money),
                ],
              ),
            ),
          const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: _DashedLine()),
          if (bill.hasExtras && bill.lines.isNotEmpty) line('Items', money(bill.medicinesTotal, c)),
          if (bill.doctorFee > 0) line("Doctor's fee", money(bill.doctorFee, c)),
          if (bill.otherCharges > 0) line('Other charges', money(bill.otherCharges, c)),
          if (bill.discount > 0) line('Discount', '− ${money(bill.discount, c)}'),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(child: Text('Grand total', style: AppText.section)),
              Text(money(bill.total, c), style: AppText.bigMoney.copyWith(fontSize: 28)),
            ],
          ),
        ],
      ),
    );
  }
}

class _DashedLine extends StatelessWidget {
  const _DashedLine();

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, box) {
      final n = (box.maxWidth / 9).floor();
      return Row(
        children: List.generate(
          n,
          (_) => Expanded(
            child: Container(height: 1.4, margin: const EdgeInsets.symmetric(horizontal: 2), color: AppColors.lineStrong),
          ),
        ),
      );
    },
  );
}

class _PaymentCard extends StatelessWidget {
  const _PaymentCard({required this.bill, required this.onAttach, required this.onPickFile, required this.onRemove, required this.onOpen});
  final Bill bill;

  /// Opens the camera.
  final VoidCallback onAttach;

  /// Picks a saved photo or file instead.
  final VoidCallback onPickFile;
  final VoidCallback onRemove;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final path = bill.paymentScreenshot;
    if (path == null) {
      return AppCard(
        padding: EdgeInsets.zero,
        child: Column(
          children: [
            InkWell(
              onTap: onAttach,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadius.card)),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 12, 14),
                child: Row(
                  children: [
                    const IconBubble(Icons.photo_camera_rounded, size: 48),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Take payment photo', style: AppText.bodyStrong),
                          Text('Optional · opens the camera', style: AppText.secondary.copyWith(fontSize: 14)),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
                  ],
                ),
              ),
            ),
            const Divider(height: 1, indent: 16, endIndent: 16, color: AppColors.line),
            SizedBox(
              width: double.infinity,
              child: TextButton.icon(
                onPressed: onPickFile,
                style: TextButton.styleFrom(minimumSize: const Size(44, 50)),
                icon: const Icon(Icons.photo_library_outlined, size: 20),
                label: const Text('Or choose a saved screenshot'),
              ),
            ),
          ],
        ),
      );
    }
    return AppCard(
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          InkWell(
            onTap: onOpen,
            borderRadius: BorderRadius.circular(14),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: SizedBox(width: 64, height: 84, child: ScreenshotImage(path, cloudKey: bill.cloudScreenshot)),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.check_circle_rounded, color: AppColors.teal, size: 20),
                    const SizedBox(width: 6),
                    Flexible(child: Text('Payment screenshot attached', style: AppText.bodyStrong.copyWith(fontSize: 15))),
                  ],
                ),
                if (CloudPhotos.enabled)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      bill.cloudScreenshot != null ? 'Saved to cloud' : 'Saving to cloud…',
                      style: AppText.secondary.copyWith(fontSize: 13),
                    ),
                  ),
                const SizedBox(height: 2),
                Wrap(
                  children: [
                    TextButton(onPressed: onOpen, child: const Text('View')),
                    TextButton(onPressed: onAttach, child: const Text('Retake')),
                    TextButton(onPressed: onPickFile, child: const Text('Choose')),
                    TextButton(
                      onPressed: onRemove,
                      style: TextButton.styleFrom(foregroundColor: AppColors.danger),
                      child: const Text('Remove'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The two things to do with a finished bill: keep a PDF, or send it.
class _BillActions extends StatelessWidget {
  const _BillActions({required this.bill, required this.onSave, required this.onSend});
  final Bill bill;
  final VoidCallback onSave;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final phone = bill.customerPhone.trim();
    final save = SizedBox(
      height: 52,
      width: double.infinity,
      child: OutlinedButton.icon(
        onPressed: onSave,
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.tealDark,
          backgroundColor: AppColors.surface,
          side: const BorderSide(color: AppColors.lineStrong),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.button)),
          textStyle: const TextStyle(fontFamily: 'Figtree', fontSize: 16, fontWeight: FontWeight.w700),
        ),
        icon: const Icon(Icons.picture_as_pdf_rounded),
        label: const Text('Save PDF'),
      ),
    );
    final send = PrimaryButton(
      label: phone.isEmpty ? 'Share bill' : 'Send to patient',
      icon: phone.isEmpty ? Icons.ios_share_rounded : Icons.chat_rounded,
      height: 58,
      onPressed: onSend,
    );
    return Column(
      children: [
        // Side by side on wide phones; stacked on small ones so neither label is cut.
        LayoutBuilder(
          builder: (context, c) => c.maxWidth >= 420 * MediaQuery.textScalerOf(context).scale(1)
              ? Row(
                  children: [
                    Expanded(flex: 2, child: save),
                    const SizedBox(width: 12),
                    Expanded(flex: 3, child: send),
                  ],
                )
              : Column(children: [send, const SizedBox(height: 10), save]),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            phone.isEmpty ? 'Add a WhatsApp number to send it straight to the patient.' : 'Opens WhatsApp with the PDF for $phone',
            style: AppText.secondary.copyWith(fontSize: 13.5),
            textAlign: TextAlign.center,
          ),
        ),
      ],
    );
  }
}
