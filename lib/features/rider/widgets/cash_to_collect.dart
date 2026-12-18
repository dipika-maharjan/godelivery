import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/payment_display.dart';
import '../../../models/order.dart';
import '../order_leg.dart';

String _payerName(OrderPayer payer) =>
    payer == OrderPayer.sender ? 'Sender' : 'Receiver';

String _stopName(OrderLeg leg) => leg == OrderLeg.pickup ? 'pickup' : 'delivery';

/// Prominent card at the top of a rider's order: who pays the delivery
/// charge and how, the COD goods amount, and the total cash to take at
/// this stop.
class CashToCollectCard extends StatelessWidget {
  const CashToCollectCard({super.key, required this.order, required this.leg});

  final Order order;
  final OrderLeg leg;

  @override
  Widget build(BuildContext context) {
    final cash = StopCash.of(order, leg);
    final method = paymentMethodDisplayFor(order.paymentMethod);
    final payer = _payerName(order.payer);
    final otherStop = leg == OrderLeg.pickup ? 'delivery' : 'pickup';

    final String chargeNote;
    final Color chargeColor;
    if (cash.chargePaid) {
      chargeNote = 'Already paid — nothing to collect';
      chargeColor = AppColors.success;
    } else if (!cash.chargeInCash) {
      chargeNote = order.paymentStatus == PaymentStatus.proofSubmitted
          ? 'Paid by ${method.label} · proof under review — no cash'
          : 'Paid by ${method.label} — no cash. Ask for a payment proof if needed.';
      chargeColor = context.colors.textMuted;
    } else if (cash.chargePayerIsHere) {
      chargeNote = 'Collect in cash from the ${payer.toLowerCase()} here';
      chargeColor = AppColors.danger;
    } else {
      chargeNote = 'Collected at $otherStop (${payer.toLowerCase()} pays) — not here';
      chargeColor = context.colors.textMuted;
    }

    final hasCod = leg == OrderLeg.delivery && cash.codAmount > 0;
    final highlight = cash.total > 0;
    final accent = highlight ? AppColors.danger : AppColors.success;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accent.withValues(alpha: 0.5), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(LucideIcons.banknote, size: 20, color: accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Total cash to collect at ${_stopName(leg)}',
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                ),
              ),
              Text(
                '${cash.currency} ${formatMoney(cash.total)}',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 20,
                  color: highlight ? AppColors.danger : context.colors.text,
                ),
              ),
            ],
          ),
          const Divider(height: 20),
          _CashRow(
            title: 'Delivery charge · ${order.currency} ${order.amount}',
            subtitle: '$payer pays · ${method.label}',
            note: chargeNote,
            noteColor: chargeColor,
            amount: cash.collectCharge,
            currency: cash.currency,
          ),
          if (hasCod) ...[
            const SizedBox(height: 10),
            _CashRow(
              title: 'COD goods amount · ${order.currency} ${formatMoney(cash.codAmount)}',
              subtitle: 'From the receiver on delivery',
              note: cash.codCollected
                  ? 'Collected'
                  : 'Collect in cash from the receiver here',
              noteColor: cash.codCollected ? AppColors.success : AppColors.danger,
              amount: cash.collectCod,
              currency: cash.currency,
            ),
          ] else if (leg == OrderLeg.pickup && (double.tryParse(order.codAmount ?? '') ?? 0) > 0) ...[
            const SizedBox(height: 10),
            Text(
              'COD ${order.currency} ${order.codAmount} is collected from the receiver at delivery — not at pickup.',
              style: TextStyle(fontSize: 12, color: context.colors.textMuted),
            ),
          ],
        ],
      ),
    );
  }
}

class _CashRow extends StatelessWidget {
  const _CashRow({
    required this.title,
    required this.subtitle,
    required this.note,
    required this.noteColor,
    required this.amount,
    required this.currency,
  });

  final String title;
  final String subtitle;
  final String note;
  final Color noteColor;
  final double amount;
  final String currency;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
              Text(subtitle, style: TextStyle(fontSize: 12, color: context.colors.textMuted)),
              const SizedBox(height: 2),
              Text(note, style: TextStyle(fontSize: 12, color: noteColor, fontWeight: FontWeight.w600)),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Text(
          amount > 0 ? '+ $currency ${formatMoney(amount)}' : '—',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: amount > 0 ? AppColors.danger : context.colors.textMuted,
          ),
        ),
      ],
    );
  }
}

/// One-line cash summary for list tiles: "Collect NPR 450 here (charge 150
/// + COD 300)" or who pays and how when there's nothing to collect.
class CashToCollectStrip extends StatelessWidget {
  const CashToCollectStrip({super.key, required this.order, required this.leg});

  final Order order;
  final OrderLeg leg;

  @override
  Widget build(BuildContext context) {
    final cash = StopCash.of(order, leg);
    final method = paymentMethodDisplayFor(order.paymentMethod).label;
    final payer = _payerName(order.payer);
    final collect = cash.total > 0;
    final parts = <String>[
      if (cash.collectCharge > 0) 'charge ${formatMoney(cash.collectCharge)}',
      if (cash.collectCod > 0) 'COD ${formatMoney(cash.collectCod)}',
    ];
    final text = collect
        ? 'Collect ${cash.currency} ${formatMoney(cash.total)} cash here (${parts.join(' + ')})'
        : cash.chargePaid
        ? 'No cash here · charge paid'
        : 'No cash here · $payer pays ${order.amount} by $method';
    final color = collect ? AppColors.danger : context.colors.textMuted;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: collect ? 0.1 : 0.06),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(LucideIcons.banknote, size: 14, color: color),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: collect ? FontWeight.w700 : FontWeight.w500,
                color: collect ? AppColors.danger : context.colors.text,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
