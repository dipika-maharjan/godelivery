/// `FONEPAY` (EMV text, amount loaded per order) or `IMAGE` (any other
/// bank/wallet QR picture; the payer types the amount).
enum PaymentQrKind { fonepay, image }

PaymentQrKind paymentQrKindFromJson(String? value) =>
    value == 'IMAGE' ? PaymentQrKind.image : PaymentQrKind.fonepay;

String paymentQrKindToJson(PaymentQrKind kind) =>
    kind == PaymentQrKind.image ? 'IMAGE' : 'FONEPAY';

DateTime? _date(Object? v) => v is String ? DateTime.tryParse(v) : null;

/// Admin-managed payment QR (`PaymentQrDto`).
class PaymentQr {
  const PaymentQr({
    required this.id,
    required this.name,
    required this.kind,
    this.merchantPayload,
    this.merchantName,
    this.imageAssetId,
    this.imageUrl,
    this.instructions,
    required this.isActive,
    required this.isDefault,
    required this.showToCustomers,
    required this.showToRiders,
    required this.sortOrder,
    this.createdAt,
    this.updatedAt,
  });

  factory PaymentQr.fromJson(Map<String, dynamic> json) => PaymentQr(
    id: json['id'] as String,
    name: json['name'] as String? ?? '',
    kind: paymentQrKindFromJson(json['kind'] as String?),
    merchantPayload: json['merchantPayload'] as String?,
    merchantName: json['merchantName'] as String?,
    imageAssetId: json['imageAssetId'] as String?,
    imageUrl: json['imageUrl'] as String?,
    instructions: json['instructions'] as String?,
    isActive: json['isActive'] as bool? ?? false,
    isDefault: json['isDefault'] as bool? ?? false,
    showToCustomers: json['showToCustomers'] as bool? ?? false,
    showToRiders: json['showToRiders'] as bool? ?? false,
    sortOrder: (json['sortOrder'] as num?)?.toInt() ?? 0,
    createdAt: _date(json['createdAt']),
    updatedAt: _date(json['updatedAt']),
  );

  final String id;
  final String name;
  final PaymentQrKind kind;
  final String? merchantPayload;
  final String? merchantName;
  final String? imageAssetId;
  final String? imageUrl;
  final String? instructions;
  final bool isActive;
  final bool isDefault;
  final bool showToCustomers;
  final bool showToRiders;
  final int sortOrder;
  final DateTime? createdAt;
  final DateTime? updatedAt;
}

/// `POST /payment-qrs/parse` result.
class ParsedPaymentQr {
  const ParsedPaymentQr({
    required this.payload,
    this.merchantName,
    this.merchantCity,
    required this.fonepay,
    required this.wasDynamic,
  });

  factory ParsedPaymentQr.fromJson(Map<String, dynamic> json) => ParsedPaymentQr(
    payload: json['payload'] as String,
    merchantName: json['merchantName'] as String?,
    merchantCity: json['merchantCity'] as String?,
    fonepay: json['fonepay'] as bool? ?? false,
    wasDynamic: json['wasDynamic'] as bool? ?? false,
  );

  final String payload;
  final String? merchantName;
  final String? merchantCity;
  final bool fonepay;
  final bool wasDynamic;
}

/// Which amount of an order the QR collects.
enum OrderPaymentQrKind { deliveryCharge, codAmount, total }

extension OrderPaymentQrKindX on OrderPaymentQrKind {
  String get apiValue => switch (this) {
    OrderPaymentQrKind.deliveryCharge => 'DELIVERY_CHARGE',
    OrderPaymentQrKind.codAmount => 'COD_AMOUNT',
    OrderPaymentQrKind.total => 'TOTAL',
  };

  String get label => switch (this) {
    OrderPaymentQrKind.deliveryCharge => 'Delivery charge',
    OrderPaymentQrKind.codAmount => 'COD amount',
    OrderPaymentQrKind.total => 'Total',
  };
}

/// One QR in `OrderPaymentQrDto.qrs`.
class OrderPaymentQrItem {
  const OrderPaymentQrItem({
    required this.id,
    required this.name,
    required this.kind,
    this.payload,
    this.merchantName,
    this.imageUrl,
    this.instructions,
    required this.amountLoaded,
    required this.isDefault,
  });

  factory OrderPaymentQrItem.fromJson(Map<String, dynamic> json) => OrderPaymentQrItem(
    id: json['id'] as String,
    name: json['name'] as String? ?? '',
    kind: paymentQrKindFromJson(json['kind'] as String?),
    payload: json['payload'] as String?,
    merchantName: json['merchantName'] as String?,
    imageUrl: json['imageUrl'] as String?,
    instructions: json['instructions'] as String?,
    amountLoaded: json['amountLoaded'] as bool? ?? false,
    isDefault: json['isDefault'] as bool? ?? false,
  );

  final String id;
  final String name;
  final PaymentQrKind kind;

  /// EMV text with the amount loaded; render as a QR. Null for IMAGE.
  final String? payload;
  final String? merchantName;
  final String? imageUrl;
  final String? instructions;
  final bool amountLoaded;
  final bool isDefault;
}

/// `GET /orders/:id/payment-qr`.
class OrderPaymentQr {
  const OrderPaymentQr({
    required this.orderId,
    required this.trackingNumber,
    required this.kind,
    required this.amount,
    required this.currency,
    required this.payer,
    this.payerName,
    this.payerPhone,
    required this.qrs,
  });

  factory OrderPaymentQr.fromJson(Map<String, dynamic> json) => OrderPaymentQr(
    orderId: json['orderId'] as String,
    trackingNumber: json['trackingNumber'] as String? ?? '',
    kind: json['kind'] as String? ?? '',
    amount: (json['amount'] as num?)?.toDouble() ?? 0,
    currency: json['currency'] as String? ?? 'NPR',
    payer: json['payer'] as String? ?? '',
    payerName: json['payerName'] as String?,
    payerPhone: json['payerPhone'] as String?,
    qrs: ((json['qrs'] as List?) ?? const [])
        .map((e) => OrderPaymentQrItem.fromJson(e as Map<String, dynamic>))
        .toList(),
  );

  final String orderId;
  final String trackingNumber;
  final String kind;
  final double amount;
  final String currency;

  /// `SENDER` or `RECEIVER`.
  final String payer;
  final String? payerName;
  final String? payerPhone;
  final List<OrderPaymentQrItem> qrs;
}
