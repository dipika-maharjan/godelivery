import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/date_format.dart';
import '../../../data/admin_access_repository.dart';
import '../../../data/media_repository.dart';
import '../../../data/payment_qrs_repository.dart';
import '../../../models/payment_qr.dart';
import '../../../widgets/app_text_field.dart';

void _snack(BuildContext context, String message) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

/// Admin: payment QR codes shown to customers ("Pay now") and riders.
class AdminPaymentQrsPage extends ConsumerWidget {
  const AdminPaymentQrsPage({super.key});

  Future<void> _open(BuildContext context, WidgetRef ref, [PaymentQr? qr]) async {
    final saved = await Navigator.of(
      context,
    ).push<bool>(MaterialPageRoute(builder: (_) => PaymentQrFormPage(existing: qr)));
    if (saved == true) ref.invalidate(adminPaymentQrsProvider);
  }

  Future<void> _delete(BuildContext context, WidgetRef ref, PaymentQr qr) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this QR?'),
        content: Text('"${qr.name}" will no longer be shown to anyone.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete', style: TextStyle(color: AppColors.danger)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref.read(paymentQrsRepositoryProvider).delete(qr.id);
      ref.invalidate(adminPaymentQrsProvider);
    } catch (e) {
      if (context.mounted) _snack(context, e is ApiException ? e.message : 'Could not delete the QR.');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final access = ref.watch(adminAccessProvider).value;
    bool can(String p) => access == null || access.can(p);
    final qrs = ref.watch(adminPaymentQrsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Payment QR codes')),
      floatingActionButton: can('payment_qrs:create')
          ? FloatingActionButton.extended(
              onPressed: () => _open(context, ref),
              icon: const Icon(LucideIcons.plus),
              label: const Text('Add QR'),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(adminPaymentQrsProvider.future),
        child: qrs.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ListView(
            children: [
              Padding(
                padding: const EdgeInsets.all(32),
                child: Center(child: Text(e is ApiException ? e.message : 'Could not load payment QR codes.')),
              ),
            ],
          ),
          data: (list) => list.isEmpty
              ? ListView(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(32),
                      child: Text(
                        'No payment QR codes yet. Add your Fonepay merchant QR so customers and riders can collect payments.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: context.colors.textMuted),
                      ),
                    ),
                  ],
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                  children: [
                    for (final qr in list)
                      _QrCard(
                        qr: qr,
                        onTap: can('payment_qrs:update') ? () => _open(context, ref, qr) : null,
                        onDelete: can('payment_qrs:delete') ? () => _delete(context, ref, qr) : null,
                      ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _QrCard extends StatelessWidget {
  const _QrCard({required this.qr, this.onTap, this.onDelete});

  final PaymentQr qr;
  final VoidCallback? onTap;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final muted = TextStyle(fontSize: 12, color: context.colors.textMuted);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: context.colors.card,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: context.colors.border),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(qr.kind == PaymentQrKind.fonepay ? LucideIcons.qrCode : LucideIcons.image, size: 22),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(qr.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                        ),
                        if (qr.isDefault) ...[
                          const SizedBox(width: 6),
                          const Icon(LucideIcons.star, size: 14, color: AppColors.primary),
                        ],
                      ],
                    ),
                    Text(
                      [
                        qr.kind == PaymentQrKind.fonepay ? 'Fonepay' : 'Image',
                        ?qr.merchantName,
                        'Order ${qr.sortOrder}',
                      ].join(' · '),
                      style: muted,
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        _Flag(label: qr.isActive ? 'Active' : 'Inactive', on: qr.isActive),
                        _Flag(label: 'Customers', on: qr.showToCustomers),
                        _Flag(label: 'Riders', on: qr.showToRiders),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text('Updated ${formatDateTime(qr.updatedAt)}', style: muted),
                  ],
                ),
              ),
              if (onDelete != null)
                IconButton(
                  tooltip: 'Delete',
                  icon: const Icon(LucideIcons.trash2, size: 18, color: AppColors.danger),
                  onPressed: onDelete,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Flag extends StatelessWidget {
  const _Flag({required this.label, required this.on});

  final String label;
  final bool on;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: on ? AppColors.primary.withValues(alpha: 0.15) : context.colors.cardAlt,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: on ? null : context.colors.textMuted,
          decoration: on ? null : TextDecoration.lineThrough,
        ),
      ),
    );
  }
}

/// Create or edit a payment QR.
class PaymentQrFormPage extends ConsumerStatefulWidget {
  const PaymentQrFormPage({super.key, this.existing});

  final PaymentQr? existing;

  @override
  ConsumerState<PaymentQrFormPage> createState() => _PaymentQrFormPageState();
}

class _PaymentQrFormPageState extends ConsumerState<PaymentQrFormPage> {
  late final _name = TextEditingController(text: widget.existing?.name ?? '');
  late final _payload = TextEditingController(text: widget.existing?.merchantPayload ?? '');
  late final _instructions = TextEditingController(text: widget.existing?.instructions ?? '');
  late final _sortOrder = TextEditingController(text: '${widget.existing?.sortOrder ?? 0}');
  late PaymentQrKind _kind = widget.existing?.kind ?? PaymentQrKind.fonepay;
  late bool _isActive = widget.existing?.isActive ?? true;
  late bool _isDefault = widget.existing?.isDefault ?? false;
  late bool _showToCustomers = widget.existing?.showToCustomers ?? true;
  late bool _showToRiders = widget.existing?.showToRiders ?? true;

  ParsedPaymentQr? _parsed;
  late String? _imageAssetId = widget.existing?.imageAssetId;
  Uint8List? _imageBytes;
  String? _imageName;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _payload.dispose();
    _instructions.dispose();
    _sortOrder.dispose();
    super.dispose();
  }

  bool get _payloadChanged => _payload.text.trim() != (widget.existing?.merchantPayload ?? '');

  bool get _valid {
    if (_name.text.trim().isEmpty) return false;
    if (_kind == PaymentQrKind.fonepay) return _payload.text.trim().isNotEmpty;
    return _imageAssetId != null || _imageBytes != null;
  }

  Future<void> _parse(String raw) async {
    final text = raw.trim();
    if (text.isEmpty) return;
    setState(() => _busy = true);
    try {
      final parsed = await ref.read(paymentQrsRepositoryProvider).parse(text);
      if (!mounted) return;
      setState(() {
        _parsed = parsed;
        _payload.text = parsed.payload;
        if (_name.text.trim().isEmpty && parsed.merchantName != null) _name.text = parsed.merchantName!;
      });
      if (!parsed.fonepay) _snack(context, 'This QR does not look like a Fonepay QR. Check it before saving.');
    } catch (e) {
      if (mounted) _snack(context, e is ApiException ? e.message : 'Could not read this QR.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<XFile?> _pickImage() => ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 2000, imageQuality: 92);

  /// Picks a QR picture, decodes it on the device and parses the text.
  /// The picture is also kept to upload as the QR's image.
  Future<void> _decodeFromImage() async {
    final file = await _pickImage();
    if (file == null) return;
    setState(() => _busy = true);
    final controller = MobileScannerController(autoStart: false, formats: const [BarcodeFormat.qrCode]);
    try {
      final capture = await controller.analyzeImage(file.path, formats: const [BarcodeFormat.qrCode]);
      final raw = capture?.barcodes.map((b) => b.rawValue).whereType<String>().firstOrNull;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      if (raw == null) {
        setState(() => _busy = false);
        _snack(context, 'No QR code found in that picture. Try a clearer crop.');
        return;
      }
      setState(() {
        _imageBytes = bytes;
        _imageName = file.name;
      });
      await _parse(raw);
    } catch (e) {
      if (mounted) _snack(context, 'Could not read the picture.');
    } finally {
      await controller.dispose();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _scan() async {
    final raw = await Navigator.of(context).push<String>(MaterialPageRoute(builder: (_) => const _QrScanPage()));
    if (raw != null) await _parse(raw);
  }

  Future<void> _pasteText() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim();
    if (text == null || text.isEmpty) {
      if (mounted) _snack(context, 'Clipboard is empty.');
      return;
    }
    await _parse(text);
  }

  Future<void> _pickPicture() async {
    final file = await _pickImage();
    if (file == null) return;
    final bytes = await file.readAsBytes();
    setState(() {
      _imageBytes = bytes;
      _imageName = file.name;
    });
  }

  Future<void> _save() async {
    if (!_valid || _busy) return;
    setState(() => _busy = true);
    final repo = ref.read(paymentQrsRepositoryProvider);
    try {
      var assetId = _imageAssetId;
      if (_imageBytes != null) {
        assetId = await ref
            .read(mediaRepositoryProvider)
            .uploadImage(purpose: 'PAYMENT_QR', filename: _imageName ?? 'payment-qr.jpg', bytes: _imageBytes!);
      }
      final instructions = _instructions.text.trim();
      final data = <String, dynamic>{
        'name': _name.text.trim(),
        'kind': paymentQrKindToJson(_kind),
        if (_kind == PaymentQrKind.fonepay && (widget.existing == null || _payloadChanged))
          'merchantPayload': _payload.text.trim(),
        'imageAssetId': assetId,
        'instructions': instructions.isEmpty ? null : instructions,
        'isActive': _isActive,
        'isDefault': _isDefault,
        'showToCustomers': _showToCustomers,
        'showToRiders': _showToRiders,
        'sortOrder': int.tryParse(_sortOrder.text.trim()) ?? 0,
      };
      if (widget.existing == null) {
        await repo.create(data);
      } else {
        await repo.update(widget.existing!.id, data);
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) _snack(context, e is ApiException ? e.message : 'Could not save the QR.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final payload = _payload.text.trim();
    final parsed = _parsed;
    return Scaffold(
      appBar: AppBar(title: Text(widget.existing == null ? 'Add payment QR' : 'Edit payment QR')),
      body: AbsorbPointer(
        absorbing: _busy,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            if (_busy) const LinearProgressIndicator(),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<PaymentQrKind>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: PaymentQrKind.fonepay, label: Text('Fonepay'), icon: Icon(LucideIcons.qrCode)),
                  ButtonSegment(value: PaymentQrKind.image, label: Text('Other (image)'), icon: Icon(LucideIcons.image)),
                ],
                selected: {_kind},
                onSelectionChanged: (s) => setState(() => _kind = s.first),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _kind == PaymentQrKind.fonepay
                  ? 'Fonepay QRs get the order amount loaded automatically.'
                  : 'Any other bank or wallet QR picture. The payer types the amount.',
              style: TextStyle(fontSize: 12.5, color: context.colors.textMuted),
            ),
            const SizedBox(height: 16),
            AppTextField(controller: _name, label: 'Name', hint: 'e.g. GoDelivery Fonepay', onChanged: (_) => setState(() {})),
            const SizedBox(height: 16),
            if (_kind == PaymentQrKind.fonepay) ...[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: _scan,
                    icon: const Icon(LucideIcons.scanLine, size: 16),
                    label: const Text('Scan with camera'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _decodeFromImage,
                    icon: const Icon(LucideIcons.imageUp, size: 16),
                    label: const Text('Pick QR picture'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _pasteText,
                    icon: const Icon(LucideIcons.clipboardPaste, size: 16),
                    label: const Text('Paste text'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _payload,
                minLines: 2,
                maxLines: 4,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                decoration: InputDecoration(
                  labelText: 'QR text (EMV payload)',
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    tooltip: 'Check',
                    icon: const Icon(LucideIcons.check, size: 18),
                    onPressed: () => _parse(_payload.text),
                  ),
                ),
                onChanged: (_) => setState(() => _parsed = null),
              ),
              if (parsed != null) ...[
                const SizedBox(height: 8),
                Text(
                  [
                    parsed.fonepay ? 'Fonepay QR' : 'Not a Fonepay QR',
                    ?parsed.merchantName,
                    ?parsed.merchantCity,
                    if (parsed.wasDynamic) 'amount removed (stored as static)',
                  ].join(' · '),
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: parsed.fonepay ? AppColors.primary : AppColors.danger,
                  ),
                ),
              ],
              if (payload.isNotEmpty) ...[
                const SizedBox(height: 12),
                Center(
                  child: Container(
                    color: Colors.white,
                    child: QrImageView(data: payload, size: 180, backgroundColor: Colors.white),
                  ),
                ),
              ],
              const SizedBox(height: 16),
            ],
            _ImageRow(
              bytes: _imageBytes,
              existingUrl: _imageBytes == null && _imageAssetId != null ? widget.existing?.imageUrl : null,
              required: _kind == PaymentQrKind.image,
              onPick: _pickPicture,
              onClear: () => setState(() {
                _imageBytes = null;
                _imageName = null;
                _imageAssetId = null;
              }),
            ),
            const SizedBox(height: 16),
            AppTextField(
              controller: _instructions,
              label: 'Instructions (optional)',
              hint: 'e.g. Write the tracking number in remarks',
            ),
            const SizedBox(height: 12),
            AppTextField(controller: _sortOrder, label: 'Sort order', keyboardType: TextInputType.number),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Active'),
              value: _isActive,
              onChanged: (v) => setState(() => _isActive = v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Default'),
              subtitle: const Text('Shown first; only one QR is default'),
              value: _isDefault,
              onChanged: (v) => setState(() => _isDefault = v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Show to customers'),
              value: _showToCustomers,
              onChanged: (v) => setState(() => _showToCustomers = v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Show to riders'),
              value: _showToRiders,
              onChanged: (v) => setState(() => _showToRiders = v),
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: _valid && !_busy ? _save : null, child: const Text('Save')),
          ],
        ),
      ),
    );
  }
}

class _ImageRow extends StatelessWidget {
  const _ImageRow({this.bytes, this.existingUrl, required this.required, required this.onPick, required this.onClear});

  final Uint8List? bytes;
  final String? existingUrl;
  final bool required;
  final VoidCallback onPick;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final hasImage = bytes != null || existingUrl != null;
    return Row(
      children: [
        Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(
            color: context.colors.cardAlt,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: context.colors.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: bytes != null
              ? Image.memory(bytes!, fit: BoxFit.cover)
              : existingUrl != null
              ? Image.network(existingUrl!, fit: BoxFit.cover, errorBuilder: (_, _, _) => const Icon(LucideIcons.imageOff))
              : const Icon(LucideIcons.image),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            required ? 'QR picture (required)' : 'QR picture (optional, shown if the QR cannot be drawn)',
            style: TextStyle(fontSize: 12.5, color: context.colors.textMuted),
          ),
        ),
        TextButton(onPressed: onPick, child: Text(hasImage ? 'Change' : 'Pick')),
        if (hasImage) IconButton(onPressed: onClear, icon: const Icon(LucideIcons.x, size: 16)),
      ],
    );
  }
}

/// Live camera scan; pops the first QR text found.
class _QrScanPage extends StatefulWidget {
  const _QrScanPage();

  @override
  State<_QrScanPage> createState() => _QrScanPageState();
}

class _QrScanPageState extends State<_QrScanPage> {
  final _controller = MobileScannerController(formats: const [BarcodeFormat.qrCode]);
  bool _done = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Scan merchant QR')),
      body: MobileScanner(
        controller: _controller,
        onDetect: (capture) {
          if (_done) return;
          final raw = capture.barcodes.map((b) => b.rawValue).whereType<String>().firstOrNull;
          if (raw == null) return;
          _done = true;
          Navigator.of(context).pop(raw);
        },
      ),
    );
  }
}
