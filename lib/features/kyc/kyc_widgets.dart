import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/network/api_exception.dart';
import '../../core/theme/app_theme.dart';
import '../../data/media_repository.dart';
import '../../models/kyc.dart';
import '../../models/rider.dart';
import '../../widgets/app_text_field.dart';

/// Status pill for a KYC record.
class KycStatusChip extends StatelessWidget {
  const KycStatusChip({super.key, required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final color = switch (status) {
      'VERIFIED' => AppColors.success,
      'REJECTED' => AppColors.danger,
      'PENDING' => const Color(0xFFE08A00),
      _ => context.colors.textMuted,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        kycStatusLabel(status),
        style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 12),
      ),
    );
  }
}

/// Order-rule message ("You can create 2 more orders before verifying…").
/// Hidden when there's no message. Red when orders are blocked.
class OrderRuleBanner extends StatelessWidget {
  const OrderRuleBanner({super.key, required this.rule, this.onOpenKyc});

  final OrderRule? rule;
  final VoidCallback? onOpenKyc;

  @override
  Widget build(BuildContext context) {
    final r = rule;
    final message = r?.message;
    if (r == null || message == null || message.isEmpty) {
      return const SizedBox.shrink();
    }
    final color = r.canCreateOrder ? const Color(0xFFE08A00) : AppColors.danger;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(LucideIcons.shieldAlert, size: 18, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(message, style: const TextStyle(fontSize: 13)),
                if (onOpenKyc != null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      style: TextButton.styleFrom(padding: EdgeInsets.zero),
                      onPressed: onOpenKyc,
                      child: const Text('Verify your business'),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Opens [image] (bytes or network URL) full screen with pinch zoom.
void showFullScreenImage(BuildContext context, {Uint8List? bytes, String? url, String? title}) {
  Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          title: title == null ? null : Text(title),
        ),
        body: Center(
          child: InteractiveViewer(
            maxScale: 6,
            child: bytes != null ? Image.memory(bytes) : Image.network(url!),
          ),
        ),
      ),
    ),
  );
}

/// Picks an image from camera or gallery; null when cancelled or too big.
Future<({Uint8List bytes, String name})?> pickKycImage(BuildContext context) async {
  final source = await showModalBottomSheet<ImageSource>(
    context: context,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(LucideIcons.camera),
            title: const Text('Take a photo'),
            onTap: () => Navigator.of(context).pop(ImageSource.camera),
          ),
          ListTile(
            leading: const Icon(LucideIcons.image),
            title: const Text('Choose from gallery'),
            onTap: () => Navigator.of(context).pop(ImageSource.gallery),
          ),
        ],
      ),
    ),
  );
  if (source == null) return null;
  final picked = await ImagePicker().pickImage(source: source, maxWidth: 2000, imageQuality: 85);
  if (picked == null) return null;
  final bytes = await picked.readAsBytes();
  if (bytes.length > 10 * 1024 * 1024) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('That image is over 10 MB.')));
    }
    return null;
  }
  return (bytes: bytes, name: picked.name);
}

/// Image slot: new [bytes] first, else [url], else a presigned URL for
/// [assetId]. Tap to view full screen; "Change" picks a new one.
class KycImageBox extends ConsumerWidget {
  const KycImageBox({
    super.key,
    required this.label,
    this.bytes,
    this.url,
    this.assetId,
    this.onPick,
    this.circle = false,
  });

  final String label;
  final Uint8List? bytes;
  final String? url;
  final String? assetId;
  final VoidCallback? onPick;
  final bool circle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    String? resolved = url;
    if (bytes == null && resolved == null && assetId != null) {
      resolved = ref.watch(mediaDownloadUrlProvider(assetId!)).valueOrNull;
    }
    final size = circle ? 96.0 : 140.0;
    Widget content;
    if (bytes != null) {
      content = Image.memory(bytes!, fit: BoxFit.cover);
    } else if (resolved != null) {
      content = Image.network(
        resolved,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => Icon(LucideIcons.imageOff, color: context.colors.textMuted),
      );
    } else {
      content = Icon(circle ? LucideIcons.user : LucideIcons.fileImage, size: 32, color: context.colors.textMuted);
    }
    final hasImage = bytes != null || resolved != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
        const SizedBox(height: 8),
        Row(
          children: [
            GestureDetector(
              onTap: hasImage ? () => showFullScreenImage(context, bytes: bytes, url: resolved, title: label) : onPick,
              child: Container(
                width: circle ? size : size * 1.4,
                height: size,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: context.colors.cardAlt,
                  shape: circle ? BoxShape.circle : BoxShape.rectangle,
                  borderRadius: circle ? null : BorderRadius.circular(12),
                  border: Border.all(color: context.colors.border),
                ),
                alignment: Alignment.center,
                child: hasImage ? SizedBox.expand(child: content) : content,
              ),
            ),
            const SizedBox(width: 12),
            if (onPick != null)
              OutlinedButton.icon(
                onPressed: onPick,
                icon: const Icon(LucideIcons.upload, size: 16),
                label: Text(hasImage ? 'Change' : 'Add photo'),
              ),
          ],
        ),
      ],
    );
  }
}

/// One rider document slot in [KycEditForm]: an existing upload
/// ([assetId]/[url]) or a newly [picked] image waiting to upload.
class _DocSlot {
  _DocSlot({required this.kind, this.assetId, this.url, String? note}) : note = TextEditingController(text: note ?? '');

  final String kind;
  String? assetId;
  String? url;
  ({Uint8List bytes, String name})? picked;
  final TextEditingController note;

  bool get hasImage => picked != null || assetId != null;
}

/// Small document thumbnail: new bytes, else [url], else a presigned URL for
/// [assetId]. Tap opens it full screen.
class KycDocThumb extends ConsumerWidget {
  const KycDocThumb({super.key, required this.title, this.bytes, this.url, this.assetId, this.onEmptyTap, this.size = 72});

  final String title;
  final Uint8List? bytes;
  final String? url;
  final String? assetId;
  final VoidCallback? onEmptyTap;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    String? resolved = url;
    if (bytes == null && resolved == null && assetId != null) {
      resolved = ref.watch(mediaDownloadUrlProvider(assetId!)).valueOrNull;
    }
    final hasImage = bytes != null || resolved != null;
    Widget content;
    if (bytes != null) {
      content = Image.memory(bytes!, fit: BoxFit.cover);
    } else if (resolved != null) {
      content = Image.network(
        resolved,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => Icon(LucideIcons.imageOff, color: context.colors.textMuted),
      );
    } else {
      content = Icon(assetId != null ? LucideIcons.loader : LucideIcons.fileImage, size: 24, color: context.colors.textMuted);
    }
    return GestureDetector(
      onTap: hasImage ? () => showFullScreenImage(context, bytes: bytes, url: resolved, title: title) : onEmptyTap,
      child: Container(
        width: size * 1.3,
        height: size,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: context.colors.cardAlt,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: context.colors.border),
        ),
        alignment: Alignment.center,
        child: hasImage ? SizedBox.expand(child: content) : content,
      ),
    );
  }
}

/// Editable KYC fields shared by the user's own page and the admin detail.
/// Riders get a "Rider & vehicle" section and document slots; customers get
/// PAN/VAT. Uploads newly picked images (KYC_PROFILE / KYC_DOCUMENT) before
/// handing the update body to [onSave].
class KycEditForm extends ConsumerStatefulWidget {
  const KycEditForm({
    super.key,
    required this.kyc,
    required this.onSave,
    this.allowSubmit = true,
    this.readOnly = false,
  });

  final Kyc kyc;

  /// Body follows UpdateMyKycDto / AdminUpdateKycDto (without status).
  final Future<void> Function(Map<String, dynamic> body, bool submit) onSave;
  final bool allowSubmit;
  final bool readOnly;

  @override
  ConsumerState<KycEditForm> createState() => _KycEditFormState();
}

class _KycEditFormState extends ConsumerState<KycEditForm> {
  late final _legalName = TextEditingController(text: widget.kyc.legalName ?? '');
  late final _businessName = TextEditingController(text: widget.kyc.businessName ?? '');
  late final _taxNumber = TextEditingController(text: widget.kyc.taxIdNumber ?? '');
  late String _taxType = widget.kyc.taxIdType ?? 'PAN';
  ({Uint8List bytes, String name})? _profile;
  ({Uint8List bytes, String name})? _doc;
  bool _saving = false;

  // Rider fields.
  late final _citizenship = TextEditingController(text: widget.kyc.citizenshipNumber ?? '');
  late final _licenseNumber = TextEditingController(text: widget.kyc.licenseNumber ?? '');
  late final _licenseCategory = TextEditingController(text: widget.kyc.licenseCategory ?? '');
  late final _blueBook = TextEditingController(text: widget.kyc.blueBookNumber ?? '');
  late final _vehicleModel = TextEditingController(text: widget.kyc.vehicleModel ?? '');
  late final _plate = TextEditingController(text: widget.kyc.vehicle?.plateNumber ?? '');
  late String? _licenseExpiry = widget.kyc.licenseExpiry;
  late String _vehicleType = widget.kyc.vehicle?.type ?? 'MOTORBIKE';
  late final List<_DocSlot> _docs = [
    for (final d in widget.kyc.documents) _DocSlot(kind: d.kind, assetId: d.assetId, url: d.url, note: d.note),
  ];

  bool get _isRider => widget.kyc.isRider;

  @override
  void dispose() {
    for (final c in [
      _legalName,
      _businessName,
      _taxNumber,
      _citizenship,
      _licenseNumber,
      _licenseCategory,
      _blueBook,
      _vehicleModel,
      _plate,
    ]) {
      c.dispose();
    }
    for (final d in _docs) {
      d.note.dispose();
    }
    super.dispose();
  }

  String? _text(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();

  bool _hasDoc(String kind) => _docs.any((d) => d.kind == kind && d.hasImage);

  /// What's still missing before a rider can submit (labels).
  List<String> get _riderMissing {
    final motor = kycIsMotorVehicle(_vehicleType);
    return [
      if (_legalName.text.trim().isEmpty) 'legal name',
      if (_citizenship.text.trim().isEmpty) 'citizenship no.',
      if (motor && _plate.text.trim().isEmpty) 'plate number',
      if (motor && _licenseNumber.text.trim().isEmpty) 'licence number',
      if (motor && _blueBook.text.trim().isEmpty) 'blue book number',
      for (final k in kycRequiredDocumentKinds(_vehicleType))
        if (!_hasDoc(k)) kycDocumentKindLabel(k).toLowerCase(),
    ];
  }

  bool get _canSubmit => _isRider
      ? _riderMissing.isEmpty
      : _legalName.text.trim().isNotEmpty &&
            _taxNumber.text.trim().isNotEmpty &&
            (_doc != null || widget.kyc.taxDocImageAssetId != null);

  Future<void> _save(bool submit) async {
    if (_saving) return;
    if (widget.kyc.status == 'VERIFIED' && widget.allowSubmit) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Change verified details?'),
          content: Text(
            _isRider
                ? 'Your account is verified. Saving changes sends it back for review (Pending) until we check it again.'
                : 'Your business is verified. Saving changes sends it back for review (Pending) until we check it again.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
            TextButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Save anyway')),
          ],
        ),
      );
      if (ok != true) return;
    }
    setState(() => _saving = true);
    try {
      final media = ref.read(mediaRepositoryProvider);
      String? profileId;
      String? docId;
      if (_profile != null) {
        profileId = await media.uploadImage(purpose: 'KYC_PROFILE', filename: _profile!.name, bytes: _profile!.bytes);
      }
      if (_doc != null) {
        docId = await media.uploadImage(purpose: 'KYC_DOCUMENT', filename: _doc!.name, bytes: _doc!.bytes);
      }
      if (_isRider) {
        for (final d in _docs) {
          final p = d.picked;
          if (p == null) continue;
          d.assetId = await media.uploadImage(purpose: 'KYC_DOCUMENT', filename: p.name, bytes: p.bytes);
          d.url = null;
          d.picked = null;
        }
      }
      final hasTaxNumber = _taxNumber.text.trim().isNotEmpty;
      await widget.onSave({
        'legalName': _text(_legalName),
        'businessName': _text(_businessName),
        'taxIdType': hasTaxNumber ? _taxType : null,
        'taxIdNumber': _text(_taxNumber),
        'profileImageAssetId': ?profileId,
        'taxDocImageAssetId': ?docId,
        if (_isRider) ...{
          'citizenshipNumber': _text(_citizenship),
          'licenseNumber': _text(_licenseNumber),
          'licenseCategory': _text(_licenseCategory),
          'licenseExpiry': _licenseExpiry,
          'blueBookNumber': _text(_blueBook),
          'vehicleModel': _text(_vehicleModel),
          'vehicleType': _vehicleType,
          'vehiclePlateNumber': _text(_plate),
          'documents': [
            for (final d in _docs)
              if (d.assetId != null)
                {'kind': d.kind, 'assetId': d.assetId, if (d.kind == 'OTHER') 'note': _text(d.note)},
          ],
        },
        if (submit) 'submit': true,
      }, submit);
      if (mounted) {
        setState(() {
          _profile = null;
          _doc = null;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e is ApiException ? e.message : 'Could not save. Please try again.')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _pick(bool profile) async {
    final picked = await pickKycImage(context);
    if (picked == null || !mounted) return;
    setState(() => profile ? _profile = picked : _doc = picked);
  }

  /// Picks an image for [kind]; replaces that kind's slot, or [slot] for OTHER.
  Future<void> _pickDoc(String kind, {_DocSlot? slot}) async {
    final picked = await pickKycImage(context);
    if (picked == null || !mounted) return;
    setState(() {
      var target = slot ?? (kind == 'OTHER' ? null : _docs.where((d) => d.kind == kind).firstOrNull);
      if (target == null) {
        target = _DocSlot(kind: kind);
        _docs.add(target);
      }
      target.picked = picked;
    });
  }

  void _removeDoc(_DocSlot slot) {
    setState(() => _docs.remove(slot));
    // Dispose after the frame so the field isn't disposed while mounted.
    WidgetsBinding.instance.addPostFrameCallback((_) => slot.note.dispose());
  }

  Future<void> _pickExpiry() async {
    final now = DateTime.now();
    final current = _licenseExpiry == null ? null : DateTime.tryParse(_licenseExpiry!);
    final picked = await showDatePicker(
      context: context,
      initialDate: current ?? now,
      firstDate: DateTime(now.year - 10),
      lastDate: DateTime(now.year + 20),
      helpText: 'Licence expiry',
    );
    if (picked == null || !mounted) return;
    setState(() {
      _licenseExpiry =
          '${picked.year.toString().padLeft(4, '0')}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
    });
  }

  String _req(String label, bool required) => required ? '$label *' : label;

  Widget _sectionTitle(String title) => Padding(
    padding: const EdgeInsets.only(top: 8, bottom: 10),
    child: Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
  );

  Widget _docRow(String kind, {_DocSlot? slot, required bool required}) {
    final ro = widget.readOnly;
    final s = slot ?? _docs.where((d) => d.kind == kind).firstOrNull;
    final label = kycDocumentKindLabel(kind);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          KycDocThumb(
            key: ValueKey(s?.picked?.bytes.hashCode ?? s?.assetId ?? kind),
            title: label,
            bytes: s?.picked?.bytes,
            url: s?.picked == null ? s?.url : null,
            assetId: s?.picked == null ? s?.assetId : null,
            onEmptyTap: ro ? null : () => _pickDoc(kind, slot: slot),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_req(label, required), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                if (kind == 'OTHER' && s != null) ...[
                  const SizedBox(height: 6),
                  TextField(
                    controller: s.note,
                    readOnly: ro,
                    decoration: const InputDecoration(hintText: 'What is this document?', isDense: true),
                  ),
                ],
                if (!ro)
                  Wrap(
                    spacing: 4,
                    children: [
                      TextButton.icon(
                        style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 6)),
                        onPressed: () => _pickDoc(kind, slot: slot ?? s),
                        icon: const Icon(LucideIcons.camera, size: 16),
                        label: Text(s?.hasImage == true ? 'Replace' : 'Add photo'),
                      ),
                      if (s != null)
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            foregroundColor: AppColors.danger,
                          ),
                          onPressed: () => _removeDoc(s),
                          icon: const Icon(LucideIcons.trash2, size: 16),
                          label: const Text('Remove'),
                        ),
                    ],
                  )
                else if (s == null)
                  Text('Not uploaded', style: TextStyle(fontSize: 12, color: context.colors.textMuted)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _riderSection() {
    final ro = widget.readOnly;
    final motor = kycIsMotorVehicle(_vehicleType);
    final required = kycRequiredDocumentKinds(_vehicleType);
    final types = [
      for (final t in VehicleType.values) vehicleTypeToJson(t),
      if (!VehicleType.values.map(vehicleTypeToJson).contains(_vehicleType)) _vehicleType,
    ];
    return [
      _sectionTitle('Rider & vehicle'),
      AppTextField(
        controller: _citizenship,
        label: _req('Citizenship no.', true),
        readOnly: ro,
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: 12),
      DropdownButtonFormField<String>(
        initialValue: _vehicleType,
        decoration: const InputDecoration(labelText: 'Vehicle type'),
        items: [
          for (final t in types)
            DropdownMenuItem(
              value: t,
              child: Text(VehicleType.values.map(vehicleTypeToJson).contains(t) ? vehicleTypeLabel(vehicleTypeFromJson(t)) : t),
            ),
        ],
        onChanged: ro ? null : (v) => setState(() => _vehicleType = v ?? _vehicleType),
      ),
      const SizedBox(height: 12),
      AppTextField(
        controller: _plate,
        label: _req('Plate number', motor),
        readOnly: ro,
        textCapitalization: TextCapitalization.characters,
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: 12),
      AppTextField(
        controller: _vehicleModel,
        label: 'Vehicle model',
        hint: 'e.g. Honda Shine 125',
        readOnly: ro,
        textCapitalization: TextCapitalization.words,
      ),
      const SizedBox(height: 12),
      AppTextField(
        controller: _licenseNumber,
        label: _req('Driving licence number', motor),
        readOnly: ro,
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: 12),
      Row(
        children: [
          Expanded(
            child: AppTextField(
              controller: _licenseCategory,
              label: 'Licence category',
              hint: 'e.g. A, K',
              readOnly: ro,
              textCapitalization: TextCapitalization.characters,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: InkWell(
              onTap: ro ? null : _pickExpiry,
              borderRadius: BorderRadius.circular(12),
              child: InputDecorator(
                decoration: InputDecoration(
                  labelText: 'Licence expiry',
                  suffixIcon: _licenseExpiry != null && !ro
                      ? IconButton(
                          icon: const Icon(LucideIcons.x, size: 16),
                          onPressed: () => setState(() => _licenseExpiry = null),
                        )
                      : const Icon(LucideIcons.calendar, size: 16),
                ),
                child: Text(_licenseExpiry ?? 'Select date'),
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      AppTextField(
        controller: _blueBook,
        label: _req('Blue book number', motor),
        readOnly: ro,
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: 16),
      _sectionTitle('Documents'),
      if (!ro)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(
            motor
                ? '* Required: citizenship (front), licence (front), blue book owner page and a vehicle photo with the plate visible.'
                : '* Required: citizenship (front).',
            style: TextStyle(fontSize: 12, color: context.colors.textMuted),
          ),
        ),
      for (final kind in kycDocumentKinds)
        if (kind != 'OTHER') _docRow(kind, required: required.contains(kind)),
      for (final d in _docs.where((d) => d.kind == 'OTHER').toList()) _docRow('OTHER', slot: d, required: false),
      if (!ro)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => _pickDoc('OTHER'),
            icon: const Icon(LucideIcons.plus, size: 16),
            label: const Text('Add other document'),
          ),
        ),
    ];
  }

  List<Widget> _businessFields(Kyc kyc) {
    final ro = widget.readOnly;
    return [
      AppTextField(
        controller: _businessName,
        label: 'Business name (optional)',
        readOnly: ro,
        textCapitalization: TextCapitalization.words,
      ),
      const SizedBox(height: 16),
      SegmentedButton<String>(
        showSelectedIcon: false,
        segments: const [
          ButtonSegment(value: 'PAN', label: Text('PAN')),
          ButtonSegment(value: 'VAT', label: Text('VAT')),
        ],
        selected: {_taxType},
        onSelectionChanged: ro ? null : (s) => setState(() => _taxType = s.first),
      ),
      const SizedBox(height: 12),
      AppTextField(
        controller: _taxNumber,
        label: _isRider ? '$_taxType number (optional)' : '$_taxType number',
        keyboardType: TextInputType.number,
        readOnly: ro,
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: 16),
      KycImageBox(
        label: '$_taxType certificate photo',
        bytes: _doc?.bytes,
        url: kyc.taxDocImageUrl,
        assetId: kyc.taxDocImageAssetId,
        onPick: ro ? null : () => _pick(false),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final kyc = widget.kyc;
    final ro = widget.readOnly;
    final hasBusiness = (kyc.businessName?.isNotEmpty ?? false) || (kyc.taxIdNumber?.isNotEmpty ?? false);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KycImageBox(
          label: 'Profile photo',
          circle: true,
          bytes: _profile?.bytes,
          url: kyc.profileImageUrl,
          assetId: kyc.profileImageAssetId,
          onPick: ro ? null : () => _pick(true),
        ),
        const SizedBox(height: 16),
        AppTextField(
          controller: _legalName,
          label: _isRider ? _req('Legal name', true) : 'Legal name',
          hint: _isRider ? 'Name as on your citizenship' : 'Name as on your PAN/VAT certificate',
          readOnly: ro,
          textCapitalization: TextCapitalization.words,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),
        if (_isRider) ...[
          ..._riderSection(),
          const SizedBox(height: 8),
          Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              initiallyExpanded: hasBusiness,
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(bottom: 8),
              title: const Text('Business / PAN (optional)', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
              children: _businessFields(kyc),
            ),
          ),
        ] else
          ..._businessFields(kyc),
        if (!ro) ...[
          const SizedBox(height: 24),
          if (widget.allowSubmit && kyc.status != 'PENDING') ...[
            FilledButton(
              onPressed: _saving || !_canSubmit ? null : () => _save(true),
              child: Text(_saving ? 'Saving…' : 'Submit for verification'),
            ),
            if (!_canSubmit)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  _isRider
                      ? 'To submit, add: ${_riderMissing.join(', ')}.'
                      : 'To submit, add your legal name, $_taxType number and certificate photo.',
                  style: TextStyle(fontSize: 12, color: context.colors.textMuted),
                ),
              ),
            const SizedBox(height: 8),
          ],
          OutlinedButton(
            onPressed: _saving ? null : () => _save(false),
            child: Text(_saving ? 'Saving…' : 'Save'),
          ),
        ],
      ],
    );
  }
}
