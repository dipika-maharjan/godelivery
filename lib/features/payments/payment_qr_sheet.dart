import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/network/api_exception.dart';
import '../../data/payment_qrs_repository.dart';
import '../../models/order.dart';
import '../../models/payment_qr.dart';

final _orderPaymentQrProvider = FutureProvider.autoDispose
    .family<OrderPaymentQr, (String, OrderPaymentQrKind)>((ref, key) {
      return ref.watch(paymentQrsRepositoryProvider).forOrder(key.$1, key.$2);
    });

/// QR amounts a rider on [leg] can show: the delivery charge when its payer
/// is at this stop and it isn't paid; on the delivery leg also the COD
/// amount, and the total when the receiver owes both.
List<OrderPaymentQrKind> riderPaymentQrKinds(Order order, OrderLeg? leg) {
  if (leg == null) return const [];
  final chargeHere =
      order.paymentStatus != PaymentStatus.paid &&
      (leg == OrderLeg.pickup ? order.payer == OrderPayer.sender : order.payer == OrderPayer.receiver);
  final codHere =
      leg == OrderLeg.delivery && (double.tryParse(order.codAmount ?? '') ?? 0) > 0 && order.codCollectedAt == null;
  return [
    if (chargeHere && codHere) OrderPaymentQrKind.total,
    if (chargeHere) OrderPaymentQrKind.deliveryCharge,
    if (codHere) OrderPaymentQrKind.codAmount,
  ];
}

/// Opens the full-screen payment QR for [orderId]. With more than one of
/// [kinds] the user can switch which amount the QR collects.
Future<void> showPaymentQr(
  BuildContext context, {
  required String orderId,
  required List<OrderPaymentQrKind> kinds,
}) {
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => PaymentQrPage(orderId: orderId, kinds: kinds),
    ),
  );
}

class PaymentQrPage extends ConsumerStatefulWidget {
  const PaymentQrPage({super.key, required this.orderId, required this.kinds});

  final String orderId;
  final List<OrderPaymentQrKind> kinds;

  @override
  ConsumerState<PaymentQrPage> createState() => _PaymentQrPageState();
}

class _PaymentQrPageState extends ConsumerState<PaymentQrPage> {
  late OrderPaymentQrKind _kind = widget.kinds.first;

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(_orderPaymentQrProvider((widget.orderId, _kind)));
    // Always light: QR scanners need dark modules on a white background.
    return Theme(
      data: ThemeData.light(useMaterial3: true),
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          backgroundColor: Colors.white,
          foregroundColor: Colors.black,
          title: const Text('Scan to pay'),
          systemOverlayStyle: SystemUiOverlayStyle.dark,
        ),
        body: Column(
          children: [
            if (widget.kinds.length > 1)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<OrderPaymentQrKind>(
                    showSelectedIcon: false,
                    segments: [
                      for (final k in widget.kinds) ButtonSegment(value: k, label: Text(k.label)),
                    ],
                    selected: {_kind},
                    onSelectionChanged: (s) => setState(() => _kind = s.first),
                  ),
                ),
              ),
            Expanded(
              child: data.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => _Message(
                  icon: LucideIcons.circleAlert,
                  text: e is ApiException ? e.message : 'Could not load the payment QR.',
                  onRetry: () => ref.invalidate(_orderPaymentQrProvider((widget.orderId, _kind))),
                ),
                data: (qr) => qr.qrs.isEmpty
                    ? const _Message(
                        icon: LucideIcons.qrCode,
                        text: 'No payment QR is set up yet. Please pay by cash or ask support.',
                      )
                    : _QrPages(data: qr),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QrPages extends StatefulWidget {
  const _QrPages({required this.data});

  final OrderPaymentQr data;

  @override
  State<_QrPages> createState() => _QrPagesState();
}

class _QrPagesState extends State<_QrPages> {
  final _controller = PageController();
  int _index = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.data;
    final amount = NumberFormat('#,##0.##').format(d.amount);
    final payer = d.payer == 'RECEIVER' ? 'Receiver' : 'Sender';
    return Column(
      children: [
        Text(
          '${d.currency} $amount',
          style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: Colors.black),
        ),
        const SizedBox(height: 2),
        Text(
          [
            d.trackingNumber,
            '$payer pays${d.payerName != null ? ': ${d.payerName}' : ''}',
            ?d.payerPhone,
          ].join(' · '),
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 13, color: Colors.black54),
        ),
        if (d.qrs.length > 1) ...[
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                for (var i = 0; i < d.qrs.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(d.qrs[i].name),
                      selected: _index == i,
                      onSelected: (_) => _controller.animateToPage(
                        i,
                        duration: const Duration(milliseconds: 250),
                        curve: Curves.easeOut,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
        Expanded(
          child: PageView.builder(
            controller: _controller,
            itemCount: d.qrs.length,
            onPageChanged: (i) => setState(() => _index = i),
            itemBuilder: (_, i) => _QrView(item: d.qrs[i], amountText: '${d.currency} $amount'),
          ),
        ),
      ],
    );
  }
}

class _QrView extends StatelessWidget {
  const _QrView({required this.item, required this.amountText});

  final OrderPaymentQrItem item;
  final String amountText;

  @override
  Widget build(BuildContext context) {
    final payload = item.payload;
    final size = (MediaQuery.of(context).size.shortestSide - 48).clamp(180.0, 360.0);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
      child: Column(
        children: [
          if (payload != null && payload.isNotEmpty)
            QrImageView(
              data: payload,
              size: size,
              backgroundColor: Colors.white,
              errorCorrectionLevel: QrErrorCorrectLevel.M,
              padding: const EdgeInsets.all(12),
              eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: Colors.black),
              dataModuleStyle: const QrDataModuleStyle(
                dataModuleShape: QrDataModuleShape.square,
                color: Colors.black,
              ),
            )
          else if (item.imageUrl != null)
            Image.network(
              item.imageUrl!,
              width: size,
              height: size,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => const _Message(icon: LucideIcons.imageOff, text: 'Could not load the QR image.'),
            )
          else
            const _Message(icon: LucideIcons.qrCode, text: 'This QR has no image.'),
          const SizedBox(height: 14),
          Text(
            item.merchantName ?? item.name,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Colors.black),
          ),
          if (!item.amountLoaded) ...[
            const SizedBox(height: 6),
            Text(
              'Enter $amountText in your app when you pay.',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: Colors.black87),
            ),
          ],
          if (item.instructions?.isNotEmpty == true) ...[
            const SizedBox(height: 10),
            Text(
              item.instructions!,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: Colors.black54),
            ),
          ],
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.text, this.onRetry});

  final IconData icon;
  final String text;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 40, color: Colors.black45),
            const SizedBox(height: 12),
            Text(text, textAlign: TextAlign.center, style: const TextStyle(color: Colors.black87)),
            if (onRetry != null) ...[
              const SizedBox(height: 12),
              OutlinedButton(onPressed: onRetry, child: const Text('Try again')),
            ],
          ],
        ),
      ),
    );
  }
}
