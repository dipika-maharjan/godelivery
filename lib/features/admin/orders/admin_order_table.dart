import 'package:flutter/material.dart';

import '../../../core/utils/payment_display.dart';
import '../../../core/utils/status_display.dart';
import '../../../models/order.dart';
import '../widgets/admin_data_table.dart';

/// Order columns/filters shared by the Orders tab and the rider profile.
Widget orderStatusPill(BuildContext context, Order o) {
  final d = statusDisplayFor(o.status);
  return StatusPill(d.label, color: d.color);
}

Widget orderPaymentPill(BuildContext context, Order o) {
  final d = paymentStatusDisplayFor(o.paymentStatus);
  return StatusPill(d.label, color: d.color);
}

List<AdminColumn<Order>> adminOrderColumns() => [
  AdminColumn('Tracking #', text: (o) => o.trackingNumber, sortKey: 'trackingNumber'),
  AdminColumn('Sender', text: (o) => o.senderShopName ?? o.senderName ?? o.senderPhoneNumber, sortKey: 'senderName'),
  AdminColumn('Receiver', text: (o) => o.receiverName, sortKey: 'receiverName'),
  AdminColumn('To', text: (o) => o.deliveryLocation.addressLine, maxWidth: 200),
  AdminColumn(
    'Riders',
    text: (o) => [
      if (o.pickupRider != null) 'P: ${o.pickupRider!.name}',
      if (o.deliveryRider != null) 'D: ${o.deliveryRider!.name}',
    ].join(' · ').ifEmpty('Unassigned'),
  ),
  AdminColumn('Type', text: (o) => deliveryTypeLabel(o.deliveryType), sortKey: 'deliveryType'),
  AdminColumn('Amount', text: (o) => '${o.currency} ${o.amount}', sortKey: 'amount', numeric: true),
  AdminColumn('COD', text: (o) => o.codAmount == null ? '—' : '${o.codAmount}', sortKey: 'codAmount', numeric: true),
  AdminColumn(
    'Payment',
    text: (o) => '${paymentMethodDisplayFor(o.paymentMethod).label} · ${paymentStatusDisplayFor(o.paymentStatus).label}',
    cell: orderPaymentPill,
    sortKey: 'paymentStatus',
  ),
  AdminColumn('Created', text: (o) => fmtDate(o.createdAt, time: true), sortKey: 'createdAt'),
  AdminColumn('Status', text: (o) => statusDisplayFor(o.status).label, cell: orderStatusPill, sortKey: 'status'),
];

extension on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}

const _statusOptions = [
  AdminFilterOption('PENDING', 'Pending'),
  AdminFilterOption('CONFIRMED', 'Confirmed'),
  AdminFilterOption('PICKED_UP', 'Picked up'),
  AdminFilterOption('IN_TRANSIT', 'In transit'),
  AdminFilterOption('AT_WAREHOUSE', 'At warehouse'),
  AdminFilterOption('OUT_FOR_DELIVERY', 'Out for delivery'),
  AdminFilterOption('DELIVERED_PENDING_VERIFICATION', 'Awaiting confirmation'),
  AdminFilterOption('DELIVERED', 'Delivered'),
  AdminFilterOption('FAILED_DELIVERY', 'Failed delivery'),
  AdminFilterOption('CANCELLED', 'Cancelled'),
  AdminFilterOption('RETURNED', 'Returned'),
];

const adminOrderFilterFields = [
  AdminFilterField.choice('statuses', 'Status', _statusOptions, multi: true),
  AdminFilterField.choice('paymentMethod', 'Payment method', [
    AdminFilterOption('COD', 'Cash'),
    AdminFilterOption('BANK_TRANSFER', 'Bank transfer'),
    AdminFilterOption('ESEWA', 'eSewa'),
    AdminFilterOption('KHALTI', 'Khalti'),
    AdminFilterOption('FONEPAY', 'Fonepay'),
    AdminFilterOption('CONNECTIPS', 'connectIPS'),
  ]),
  AdminFilterField.choice('paymentStatus', 'Payment status', [
    AdminFilterOption('PENDING', 'Pending'),
    AdminFilterOption('PROOF_SUBMITTED', 'Proof submitted'),
    AdminFilterOption('PAID', 'Paid'),
    AdminFilterOption('FAILED', 'Failed'),
  ]),
  AdminFilterField.choice('payer', 'Payer', [AdminFilterOption('SENDER', 'Sender'), AdminFilterOption('RECEIVER', 'Receiver')]),
  AdminFilterField.choice('deliveryType', 'Delivery type', [
    AdminFilterOption('EXPRESS', 'Express'),
    AdminFilterOption('NORMAL', 'Normal'),
    AdminFilterOption('SCHEDULED', 'Scheduled'),
  ]),
  AdminFilterField.choice('source', 'Source', [
    AdminFilterOption('WEB', 'Web'),
    AdminFilterOption('MOBILE', 'Mobile'),
    AdminFilterOption('API', 'API'),
    AdminFilterOption('ADMIN', 'Admin'),
  ]),
  AdminFilterField.boolean('hasCod', 'Has COD'),
  AdminFilterField.boolean('codCollected', 'COD collected'),
  AdminFilterField.boolean('unassigned', 'Riders', yes: 'Unassigned', no: 'Assigned'),
  AdminFilterField.rider('riderId', 'Rider (either leg)'),
  AdminFilterField.rider('pickupRiderId', 'Pickup rider'),
  AdminFilterField.rider('deliveryRiderId', 'Delivery rider'),
  AdminFilterField.text('senderPhone', 'Sender phone'),
  AdminFilterField.text('receiverPhone', 'Receiver phone'),
  AdminFilterField.numberRange('minAmount', 'maxAmount', 'Amount (Rs)'),
  AdminFilterField.dateRange('createdFrom', 'createdTo', 'Created'),
];
