import '../../models/order.dart';

/// Statuses in which the pickup leg is still the one "in play" — once an
/// order reaches AT_WAREHOUSE the pickup rider's job is done and the
/// delivery leg takes over, even for the same rider.
const pickupActiveStatuses = {
  OrderStatus.pending,
  OrderStatus.confirmed,
  OrderStatus.pickedUp,
  OrderStatus.inTransit,
};

/// Which leg [riderId] is currently acting on for [order], or null when
/// they are on neither. Identity alone isn't enough: the same rider can hold
/// both legs, so progress (status) breaks the tie — same rule as the web's
/// `resolveRiderLeg` (lib/order-leg.ts).
OrderLeg? activeRiderLeg(Order order, String? riderId) {
  if (riderId == null) return null;
  final isPickup = order.pickupRider?.id == riderId;
  final isDelivery = order.deliveryRider?.id == riderId;
  if (isPickup && isDelivery) {
    return pickupActiveStatuses.contains(order.status)
        ? OrderLeg.pickup
        : OrderLeg.delivery;
  }
  if (isDelivery) return OrderLeg.delivery;
  if (isPickup) return OrderLeg.pickup;
  return null;
}

/// Where the rider should head next on [leg].
class NavTarget {
  const NavTarget(this.label, this.latitude, this.longitude);

  final String label;
  final double latitude;
  final double longitude;
}

/// Pickup leg: PENDING/CONFIRMED → pickup point; PICKED_UP/IN_TRANSIT →
/// warehouse. Delivery leg: AT_WAREHOUSE → warehouse; OUT_FOR_DELIVERY and
/// later → delivery point. Falls back to the leg's own stop when there's no
/// warehouse on the order.
NavTarget navTargetFor(Order order, OrderLeg leg) {
  final warehouse = order.warehouse;
  final pickup = NavTarget(
    'Pickup',
    order.pickupLocation.latitude,
    order.pickupLocation.longitude,
  );
  final delivery = NavTarget(
    'Delivery',
    order.deliveryLocation.latitude,
    order.deliveryLocation.longitude,
  );
  final toWarehouse = warehouse == null
      ? null
      : NavTarget(
          'Warehouse · ${warehouse.name}',
          warehouse.latitude,
          warehouse.longitude,
        );
  if (leg == OrderLeg.pickup) {
    return switch (order.status) {
      OrderStatus.pickedUp || OrderStatus.inTransit => toWarehouse ?? pickup,
      _ => pickup,
    };
  }
  return switch (order.status) {
    OrderStatus.atWarehouse => toWarehouse ?? delivery,
    _ => delivery,
  };
}

double _money(String? value) => double.tryParse(value ?? '') ?? 0;

String formatMoney(double value) =>
    value == value.roundToDouble() ? value.toStringAsFixed(0) : value.toStringAsFixed(2);

/// Cash the rider handles at the stop of [leg] — same rule as the server's
/// assignment slip: the delivery charge is collected in cash (COD method,
/// not yet paid) from the sender at pickup or from the receiver at delivery;
/// the COD goods amount always comes from the receiver at delivery.
class StopCash {
  const StopCash({
    required this.leg,
    required this.chargePayerIsHere,
    required this.chargeInCash,
    required this.chargePaid,
    required this.collectCharge,
    required this.codAmount,
    required this.codCollected,
    required this.collectCod,
    required this.currency,
  });

  factory StopCash.of(Order order, OrderLeg leg) {
    final payerHere = leg == OrderLeg.pickup
        ? order.payer == OrderPayer.sender
        : order.payer == OrderPayer.receiver;
    final inCash = order.paymentMethod == PaymentMethod.cod;
    final paid = order.paymentStatus == PaymentStatus.paid;
    final cod = leg == OrderLeg.delivery ? _money(order.codAmount) : 0.0;
    final codCollected = order.codCollectedAt != null;
    return StopCash(
      leg: leg,
      chargePayerIsHere: payerHere,
      chargeInCash: inCash,
      chargePaid: paid,
      collectCharge: payerHere && inCash && !paid ? _money(order.amount) : 0,
      codAmount: cod,
      codCollected: codCollected,
      collectCod: cod > 0 && !codCollected ? cod : 0,
      currency: order.currency,
    );
  }

  final OrderLeg leg;

  /// The delivery-charge payer is the person at this stop.
  final bool chargePayerIsHere;
  final bool chargeInCash;
  final bool chargePaid;
  final double collectCharge;

  /// COD goods amount owed at this stop (delivery leg only).
  final double codAmount;
  final bool codCollected;
  final double collectCod;
  final String currency;

  double get total => collectCharge + collectCod;
}
