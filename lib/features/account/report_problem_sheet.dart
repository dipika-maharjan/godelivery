import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/network/api_exception.dart';
import '../../core/theme/app_theme.dart';
import '../../data/account_repository.dart';

/// One choice in "What is this about?" — `type` is the API's ReportTargetType.
class ReportTarget {
  const ReportTarget(this.type, this.label);

  final String type;
  final String label;
}

/// App-bar flag button that opens [showReportProblemSheet].
class ReportProblemButton extends StatelessWidget {
  const ReportProblemButton({
    super.key,
    required this.orderId,
    required this.targets,
  });

  final String orderId;
  final List<ReportTarget> targets;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Report a problem',
      icon: const Icon(LucideIcons.flag),
      onPressed: () =>
          showReportProblemSheet(context, orderId: orderId, targets: targets),
    );
  }
}

/// "Report a problem" on an order (App Store guideline 1.2).
Future<void> showReportProblemSheet(
  BuildContext context, {
  required String orderId,
  required List<ReportTarget> targets,
}) async {
  final sent = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _ReportSheet(orderId: orderId, targets: targets),
  );
  if (sent == true && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Report sent. Our team reviews reports within 24 hours.'),
      ),
    );
  }
}

class _ReportSheet extends ConsumerStatefulWidget {
  const _ReportSheet({required this.orderId, required this.targets});

  final String orderId;
  final List<ReportTarget> targets;

  @override
  ConsumerState<_ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends ConsumerState<_ReportSheet> {
  late String _target = widget.targets.first.type;
  String? _reason;
  final _details = TextEditingController();
  bool _pending = false;

  @override
  void initState() {
    super.initState();
    _details.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _pending = true);
    try {
      await ref
          .read(accountRepositoryProvider)
          .report(
            orderId: widget.orderId,
            targetType: _target,
            reason: _reason!,
            details: _details.text.trim(),
          );
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() => _pending = false);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final canSubmit =
        !_pending && _reason != null && _details.text.trim().length >= 5;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Report a problem',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(
              'Reports are private: the person you report is not told who sent '
              'it. In an emergency, call 100 (Nepal Police) first.',
              style: TextStyle(color: context.colors.textMuted, fontSize: 13),
            ),
            const SizedBox(height: 16),
            if (widget.targets.length > 1) ...[
              DropdownButtonFormField<String>(
                initialValue: _target,
                decoration: const InputDecoration(
                  labelText: 'What is this about?',
                ),
                items: [
                  for (final t in widget.targets)
                    DropdownMenuItem(value: t.type, child: Text(t.label)),
                ],
                onChanged: _pending
                    ? null
                    : (v) => setState(() => _target = v ?? _target),
              ),
              const SizedBox(height: 12),
            ],
            DropdownButtonFormField<String>(
              initialValue: _reason,
              decoration: const InputDecoration(labelText: 'Reason'),
              items: [
                for (final e in reportReasons.entries)
                  DropdownMenuItem(value: e.key, child: Text(e.value)),
              ],
              onChanged: _pending ? null : (v) => setState(() => _reason = v),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _details,
              enabled: !_pending,
              maxLines: 4,
              maxLength: 2000,
              decoration: const InputDecoration(
                labelText: 'What happened?',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: canSubmit ? _submit : null,
              child: Text(_pending ? 'Sending…' : 'Send report'),
            ),
          ],
        ),
      ),
    );
  }
}
