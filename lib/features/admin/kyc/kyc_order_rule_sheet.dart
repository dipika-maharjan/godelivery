import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../models/kyc.dart';

/// Per-user order rule picked in [showKycOrderRuleSheet]. [mode] null means
/// "follow the global rule".
class KycRuleChoice {
  const KycRuleChoice({this.mode, this.limit, this.period});

  final String? mode;
  final int? limit;
  final String? period;
}

/// Mode (incl. follow global), limit and period. Null when cancelled.
Future<KycRuleChoice?> showKycOrderRuleSheet(
  BuildContext context, {
  required String title,
  OrderRule? current,
}) {
  return showModalBottomSheet<KycRuleChoice>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _RuleSheet(title: title, current: current),
  );
}

class _RuleSheet extends StatefulWidget {
  const _RuleSheet({required this.title, this.current});

  final String title;
  final OrderRule? current;

  @override
  State<_RuleSheet> createState() => _RuleSheetState();
}

class _RuleSheetState extends State<_RuleSheet> {
  late String? _mode = widget.current?.isOverride == true ? widget.current!.mode : null;
  late final _limit = TextEditingController(text: '${widget.current?.limit ?? 3}');
  late String _period = widget.current?.period ?? 'TOTAL';

  @override
  void dispose() {
    _limit.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 16, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 12),
          RadioGroup<String?>(
            groupValue: _mode,
            onChanged: (v) => setState(() => _mode = v),
            child: Column(
              children: [
                for (final m in [null, ...kycOrderModes])
                  RadioListTile<String?>(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    value: m,
                    title: Text(kycOrderModeLabel(m)),
                  ),
              ],
            ),
          ),
          if (_mode == 'LIMIT_UNVERIFIED') ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _limit,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(labelText: 'Max orders while unverified', isDense: true),
                  ),
                ),
                const SizedBox(width: 12),
                DropdownButton<String>(
                  value: _period,
                  items: [for (final p in kycLimitPeriods) DropdownMenuItem(value: p, child: Text(kycPeriodLabel(p)))],
                  onChanged: (v) => setState(() => _period = v ?? _period),
                ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(
              KycRuleChoice(
                mode: _mode,
                limit: _mode == 'LIMIT_UNVERIFIED' ? int.tryParse(_limit.text) ?? 0 : null,
                period: _mode == 'LIMIT_UNVERIFIED' ? _period : null,
              ),
            ),
            child: const Text('Apply'),
          ),
        ],
      ),
    );
  }
}
