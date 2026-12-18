import 'location.dart';

enum OrderStatus {
  pending,
  confirmed,
  pickedUp,
  inTransit,
  atWarehouse,
  outForDelivery,
  deliveredPendingVerification,
  delivered,
  failedDelivery,
  cancelled,
  returned,
}

OrderStatus orderStatusFromJson(String value) {
  switch (value) {
    case 'CONFIRMED':
      return OrderStatus.confirmed;
    case 'PICKED_UP':
      return OrderStatus.pickedUp;
    case 'IN_TRANSIT':
      return OrderStatus.inTransit;
    case 'AT_WAREHOUSE':
      return OrderStatus.atWarehouse;
    case 'OUT_FOR_DELIVERY':
      return OrderStatus.outForDelivery;
    case 'DELIVERED_PENDING_VERIFICATION':
      return OrderStatus.deliveredPendingVerification;
    case 'DELIVERED':
      return OrderStatus.delivered;
    case 'FAILED_DELIVERY':
      return OrderStatus.failedDelivery;
    case 'CANCELLED':
      return OrderStatus.cancelled;
    case 'RETURNED':
      return OrderStatus.returned;
    case 'PENDING':
    default:
      return OrderStatus.pending;
  }
}

String orderStatusToJson(OrderStatus status) => switch (status) {
  OrderStatus.pending => 'PENDING',
  OrderStatus.confirmed => 'CONFIRMED',
  OrderStatus.pickedUp => 'PICKED_UP',
  OrderStatus.inTransit => 'IN_TRANSIT',
  OrderStatus.atWarehouse => 'AT_WAREHOUSE',
  OrderStatus.outForDelivery => 'OUT_FOR_DELIVERY',
  OrderStatus.deliveredPendingVerification => 'DELIVERED_PENDING_VERIFICATION',
  OrderStatus.delivered => 'DELIVERED',
  OrderStatus.failedDelivery => 'FAILED_DELIVERY',
  OrderStatus.cancelled => 'CANCELLED',
  OrderStatus.returned => 'RETURNED',
};

enum OrderPayer { sender, receiver }

enum DeliveryType { express, normal, scheduled }

DeliveryType deliveryTypeFromJson(String? value) => switch (value) {
  'EXPRESS' => DeliveryType.express,
  'SCHEDULED' => DeliveryType.scheduled,
  _ => DeliveryType.normal,
};

String deliveryTypeToJson(DeliveryType type) => switch (type) {
  DeliveryType.express => 'EXPRESS',
  DeliveryType.normal => 'NORMAL',
  DeliveryType.scheduled => 'SCHEDULED',
};

String deliveryTypeLabel(DeliveryType type) => switch (type) {
  DeliveryType.express => 'Express',
  DeliveryType.normal => 'Normal',
  DeliveryType.scheduled => 'Scheduled',
};

OrderPayer orderPayerFromJson(String value) =>
    value == 'RECEIVER' ? OrderPayer.receiver : OrderPayer.sender;

String orderPayerToJson(OrderPayer payer) => switch (payer) {
  OrderPayer.sender => 'SENDER',
  OrderPayer.receiver => 'RECEIVER',
};

enum PaymentMethod { cod, bankTransfer, esewa, khalti, fonepay, connectIps }

PaymentMethod paymentMethodFromJson(String value) => switch (value) {
  'BANK_TRANSFER' => PaymentMethod.bankTransfer,
  'ESEWA' => PaymentMethod.esewa,
  'KHALTI' => PaymentMethod.khalti,
  'FONEPAY' => PaymentMethod.fonepay,
  'CONNECTIPS' => PaymentMethod.connectIps,
  _ => PaymentMethod.cod,
};

String paymentMethodToJson(PaymentMethod method) => switch (method) {
  PaymentMethod.cod => 'COD',
  PaymentMethod.bankTransfer => 'BANK_TRANSFER',
  PaymentMethod.esewa => 'ESEWA',
  PaymentMethod.khalti => 'KHALTI',
  PaymentMethod.fonepay => 'FONEPAY',
  PaymentMethod.connectIps => 'CONNECTIPS',
};

enum PaymentStatus { pending, proofSubmitted, paid, failed }

PaymentStatus paymentStatusFromJson(String value) => switch (value) {
  'PAID' => PaymentStatus.paid,
  'PROOF_SUBMITTED' => PaymentStatus.proofSubmitted,
  'FAILED' => PaymentStatus.failed,
  _ => PaymentStatus.pending,
};

/// `PICKUP` / `DELIVERY` — which half of the trip a rider, proof or rating
/// belongs to.
enum OrderLeg { pickup, delivery }

OrderLeg orderLegFromJson(String? value) =>
    value == 'DELIVERY' ? OrderLeg.delivery : OrderLeg.pickup;

String orderLegToJson(OrderLeg leg) =>
    leg == OrderLeg.delivery ? 'DELIVERY' : 'PICKUP';

/// What a payment proof is evidence for.
enum PaymentProofKind { deliveryCharge, codAmount }

PaymentProofKind paymentProofKindFromJson(String? value) =>
    value == 'COD_AMOUNT' ? PaymentProofKind.codAmount : PaymentProofKind.deliveryCharge;

String paymentProofKindToJson(PaymentProofKind kind) =>
    kind == PaymentProofKind.codAmount ? 'COD_AMOUNT' : 'DELIVERY_CHARGE';

String paymentProofKindLabel(PaymentProofKind kind) => switch (kind) {
  PaymentProofKind.deliveryCharge => 'Delivery charge',
  PaymentProofKind.codAmount => 'COD amount',
};

enum PaymentProofStatus { pending, approved, rejected }

PaymentProofStatus paymentProofStatusFromJson(String? value) => switch (value) {
  'APPROVED' => PaymentProofStatus.approved,
  'REJECTED' => PaymentProofStatus.rejected,
  _ => PaymentProofStatus.pending,
};

DateTime? _date(Object? value) =>
    value == null ? null : DateTime.tryParse(value as String);

/// `OrderPaymentProofResponseDto` — a photo and/or a signature submitted as
/// evidence of a payment, reviewed by an admin.
class OrderPaymentProof {
  const OrderPaymentProof({
    required this.id,
    this.mediaAssetId,
    this.signatureDataUrl,
    required this.kind,
    required this.submitterRole,
    this.note,
    required this.leg,
    required this.payer,
    required this.paymentMethod,
    required this.amount,
    required this.currency,
    required this.status,
    this.submittedById,
    this.submittedByName,
    required this.createdAt,
    this.reviewedByName,
    this.reviewedAt,
    this.rejectionReason,
  });

  factory OrderPaymentProof.fromJson(Map<String, dynamic> json) {
    final submittedBy = json['submittedBy'] as Map<String, dynamic>?;
    final reviewedBy = json['reviewedBy'] as Map<String, dynamic>?;
    return OrderPaymentProof(
      id: json['id'] as String,
      mediaAssetId: json['mediaAssetId'] as String?,
      signatureDataUrl: json['signatureDataUrl'] as String?,
      kind: paymentProofKindFromJson(json['kind'] as String?),
      submitterRole: json['submitterRole'] as String? ?? 'CUSTOMER',
      note: json['note'] as String?,
      leg: orderLegFromJson(json['leg'] as String?),
      payer: orderPayerFromJson(json['payer'] as String? ?? 'SENDER'),
      paymentMethod: paymentMethodFromJson(
        json['paymentMethod'] as String? ?? 'COD',
      ),
      amount: '${json['amount'] ?? '0'}',
      currency: json['currency'] as String? ?? 'NPR',
      status: paymentProofStatusFromJson(json['status'] as String?),
      submittedById: submittedBy?['id'] as String?,
      submittedByName: submittedBy?['name'] as String?,
      createdAt: _date(json['createdAt']) ?? DateTime.now(),
      reviewedByName: reviewedBy?['name'] as String?,
      reviewedAt: _date(json['reviewedAt']),
      rejectionReason: json['rejectionReason'] as String?,
    );
  }

  final String id;
  final String? mediaAssetId;
  final String? signatureDataUrl;
  final PaymentProofKind kind;

  /// `CUSTOMER` or `RIDER`.
  final String submitterRole;
  final String? note;
  final OrderLeg leg;
  final OrderPayer payer;
  final PaymentMethod paymentMethod;
  final String amount;
  final String currency;
  final PaymentProofStatus status;
  final String? submittedById;
  final String? submittedByName;
  final DateTime createdAt;
  final String? reviewedByName;
  final DateTime? reviewedAt;
  final String? rejectionReason;
}

/// `OrderRiderRatingDto` — a customer's stars for one leg's rider.
class OrderRiderRating {
  const OrderRiderRating({
    required this.id,
    required this.riderId,
    required this.raterId,
    required this.leg,
    required this.stars,
    this.comment,
    required this.createdAt,
  });

  factory OrderRiderRating.fromJson(Map<String, dynamic> json) {
    return OrderRiderRating(
      id: json['id'] as String,
      riderId: json['riderId'] as String,
      raterId: json['raterId'] as String,
      leg: orderLegFromJson(json['leg'] as String?),
      stars: (json['stars'] as num).toInt(),
      comment: json['comment'] as String?,
      createdAt: _date(json['createdAt']) ?? DateTime.now(),
    );
  }

  final String id;
  final String riderId;
  final String raterId;
  final OrderLeg leg;
  final int stars;
  final String? comment;
  final DateTime createdAt;
}

class MediaAsset {
  const MediaAsset({
    required this.id,
    required this.mimeType,
    required this.sizeBytes,
    this.width,
    this.height,
  });

  factory MediaAsset.fromJson(Map<String, dynamic> json) {
    return MediaAsset(
      id: json['id'] as String,
      mimeType: json['mimeType'] as String,
      sizeBytes: (json['sizeBytes'] as num).toInt(),
      width: (json['width'] as num?)?.toInt(),
      height: (json['height'] as num?)?.toInt(),
    );
  }

  final String id;
  final String mimeType;
  final int sizeBytes;
  final int? width;
  final int? height;
}

class OrderPackage {
  const OrderPackage({
    required this.id,
    required this.name,
    required this.weightKg,
    required this.isDangerous,
    required this.isFragile,
    required this.isFlammable,
    required this.needsToBeDry,
    required this.images,
  });

  factory OrderPackage.fromJson(Map<String, dynamic> json) {
    return OrderPackage(
      id: json['id'] as String,
      name: json['name'] as String,
      weightKg: (json['weightKg'] as num).toDouble(),
      isDangerous: json['isDangerous'] as bool,
      isFragile: json['isFragile'] as bool? ?? false,
      isFlammable: json['isFlammable'] as bool? ?? false,
      needsToBeDry: json['needsToBeDry'] as bool? ?? false,
      images: (json['images'] as List)
          .map((e) => MediaAsset.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  final String id;
  final String name;
  final double weightKg;
  final bool isDangerous;
  final bool isFragile;
  final bool isFlammable;
  final bool needsToBeDry;
  final List<MediaAsset> images;
}

class OrderTrackingEvent {
  const OrderTrackingEvent({
    required this.id,
    required this.status,
    required this.title,
    this.description,
    this.location,
    required this.createdAt,
  });

  factory OrderTrackingEvent.fromJson(Map<String, dynamic> json) {
    return OrderTrackingEvent(
      id: json['id'] as String,
      status: orderStatusFromJson(json['status'] as String),
      title: json['title'] as String,
      description: json['description'] as String?,
      location: json['location'] as String?,
      createdAt: DateTime.parse(json['createdAt'] as String),
    );
  }

  final String id;
  final OrderStatus status;
  final String title;
  final String? description;
  final String? location;
  final DateTime createdAt;
}

class OrderRider {
  const OrderRider({
    required this.id,
    required this.name,
    required this.phoneNumber,
  });

  factory OrderRider.fromJson(Map<String, dynamic> json) {
    return OrderRider(
      id: json['id'] as String,
      name: json['name'] as String,
      phoneNumber: json['phoneNumber'] as String,
    );
  }

  final String id;
  final String name;
  final String phoneNumber;
}

class OrderWarehouse {
  const OrderWarehouse({
    required this.id,
    required this.name,
    required this.addressLine,
    required this.latitude,
    required this.longitude,
  });

  factory OrderWarehouse.fromJson(Map<String, dynamic> json) {
    return OrderWarehouse(
      id: json['id'] as String,
      name: json['name'] as String,
      addressLine: json['addressLine'] as String,
      latitude: (json['latitude'] as num).toDouble(),
      longitude: (json['longitude'] as num).toDouble(),
    );
  }

  final String id;
  final String name;
  final String addressLine;
  final double latitude;
  final double longitude;
}

class Order {
  const Order({
    required this.id,
    required this.trackingNumber,
    required this.senderId,
    this.senderName,
    required this.senderPhoneNumber,
    this.senderEmail,
    this.senderShopName,
    required this.receiverId,
    required this.receiverName,
    required this.receiverPhoneNumber,
    this.receiverEmail,
    this.pickupRider,
    this.pickupRiderAssignedAt,
    this.pickupRiderClaimRequestedAt,
    this.warehouse,
    this.warehouseArrivedAt,
    this.deliveryRider,
    this.deliveryRiderAssignedAt,
    this.deliveryRiderClaimRequestedAt,
    required this.pickupLocation,
    required this.deliveryLocation,
    this.pickupContactName,
    this.pickupContactPhone,
    required this.deliveryType,
    this.scheduledPickupDate,
    this.pickupStartTime,
    this.pickupEndTime,
    required this.distanceKm,
    required this.totalWeightKg,
    required this.hasDangerousGoods,
    required this.amount,
    required this.currency,
    required this.payer,
    required this.paymentMethod,
    required this.paymentStatus,
    this.paidAt,
    this.codAmount,
    this.codCollectedAt,
    this.receiverVerifiedAt,
    this.adminVerifiedAt,
    required this.status,
    required this.packages,
    required this.trackingEvents,
    required this.createdAt,
    required this.updatedAt,
    this.remarks,
    this.paymentProofs = const [],
    this.riderRatings = const [],
  });

  factory Order.fromJson(Map<String, dynamic> json) {
    return Order(
      id: json['id'] as String,
      trackingNumber: json['trackingNumber'] as String,
      senderId: json['senderId'] as String,
      senderName: json['senderName'] as String?,
      senderPhoneNumber: json['senderPhoneNumber'] as String,
      senderEmail: json['senderEmail'] as String?,
      senderShopName: json['senderShopName'] as String?,
      receiverId: json['receiverId'] as String,
      receiverName: json['receiverName'] as String,
      receiverPhoneNumber: json['receiverPhoneNumber'] as String,
      receiverEmail: json['receiverEmail'] as String?,
      pickupRider: json['pickupRider'] == null
          ? null
          : OrderRider.fromJson(json['pickupRider'] as Map<String, dynamic>),
      pickupRiderAssignedAt: json['pickupRiderAssignedAt'] == null
          ? null
          : DateTime.parse(json['pickupRiderAssignedAt'] as String),
      pickupRiderClaimRequestedAt: json['pickupRiderClaimRequestedAt'] == null
          ? null
          : DateTime.parse(json['pickupRiderClaimRequestedAt'] as String),
      warehouse: json['warehouse'] == null
          ? null
          : OrderWarehouse.fromJson(json['warehouse'] as Map<String, dynamic>),
      warehouseArrivedAt: json['warehouseArrivedAt'] == null
          ? null
          : DateTime.parse(json['warehouseArrivedAt'] as String),
      deliveryRider: json['deliveryRider'] == null
          ? null
          : OrderRider.fromJson(json['deliveryRider'] as Map<String, dynamic>),
      deliveryRiderAssignedAt: json['deliveryRiderAssignedAt'] == null
          ? null
          : DateTime.parse(json['deliveryRiderAssignedAt'] as String),
      deliveryRiderClaimRequestedAt:
          json['deliveryRiderClaimRequestedAt'] == null
          ? null
          : DateTime.parse(json['deliveryRiderClaimRequestedAt'] as String),
      pickupLocation: LocationResponse.fromJson(
        json['pickupLocation'] as Map<String, dynamic>,
      ),
      deliveryLocation: LocationResponse.fromJson(
        json['deliveryLocation'] as Map<String, dynamic>,
      ),
      pickupContactName: json['pickupContactName'] as String?,
      pickupContactPhone: json['pickupContactPhone'] as String?,
      deliveryType: deliveryTypeFromJson(json['deliveryType'] as String?),
      scheduledPickupDate: json['scheduledPickupDate'] == null
          ? null
          : DateTime.parse(json['scheduledPickupDate'] as String),
      pickupStartTime: json['pickupStartTime'] as String?,
      pickupEndTime: json['pickupEndTime'] as String?,
      distanceKm: (json['distanceKm'] as num).toDouble(),
      totalWeightKg: (json['totalWeightKg'] as num).toDouble(),
      hasDangerousGoods: json['hasDangerousGoods'] as bool,
      amount: json['amount'] as String,
      currency: json['currency'] as String,
      payer: orderPayerFromJson(json['payer'] as String),
      paymentMethod: paymentMethodFromJson(json['paymentMethod'] as String),
      paymentStatus: paymentStatusFromJson(json['paymentStatus'] as String),
      paidAt: json['paidAt'] == null
          ? null
          : DateTime.parse(json['paidAt'] as String),
      codAmount: json['codAmount'] as String?,
      codCollectedAt: json['codCollectedAt'] == null
          ? null
          : DateTime.parse(json['codCollectedAt'] as String),
        receiverVerifiedAt: json['receiverVerifiedAt'] == null
          ? null
          : DateTime.parse(json['receiverVerifiedAt'] as String),
        adminVerifiedAt: json['adminVerifiedAt'] == null
          ? null
          : DateTime.parse(json['adminVerifiedAt'] as String),
      status: orderStatusFromJson(json['status'] as String),
      packages: (json['packages'] as List)
          .map((e) => OrderPackage.fromJson(e as Map<String, dynamic>))
          .toList(),
      trackingEvents: (json['trackingEvents'] as List)
          .map((e) => OrderTrackingEvent.fromJson(e as Map<String, dynamic>))
          .toList(),
      createdAt: DateTime.parse(json['createdAt'] as String),
      updatedAt: DateTime.parse(json['updatedAt'] as String),
      remarks: json['remarks'] as String?,
      paymentProofs: ((json['paymentProofs'] as List?) ?? const [])
          .map((e) => OrderPaymentProof.fromJson(e as Map<String, dynamic>))
          .toList(),
      riderRatings: ((json['riderRatings'] as List?) ?? const [])
          .map((e) => OrderRiderRating.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  final String id;
  final String trackingNumber;
  final String senderId;
  final String? senderName;
  final String senderPhoneNumber;
  final String? senderEmail;
  final String? senderShopName;
  final String receiverId;
  final String receiverName;
  final String receiverPhoneNumber;
  final String? receiverEmail;
  final OrderRider? pickupRider;
  final DateTime? pickupRiderAssignedAt;
  final DateTime? pickupRiderClaimRequestedAt;
  final OrderWarehouse? warehouse;
  final DateTime? warehouseArrivedAt;
  final OrderRider? deliveryRider;
  final DateTime? deliveryRiderAssignedAt;
  final DateTime? deliveryRiderClaimRequestedAt;
  final LocationResponse pickupLocation;
  final LocationResponse deliveryLocation;
  final String? pickupContactName;
  final String? pickupContactPhone;
  final DeliveryType deliveryType;
  final DateTime? scheduledPickupDate;
  final String? pickupStartTime;
  final String? pickupEndTime;
  final double distanceKm;
  final double totalWeightKg;
  final bool hasDangerousGoods;
  final String amount;
  final String currency;
  final OrderPayer payer;
  final PaymentMethod paymentMethod;
  final PaymentStatus paymentStatus;
  final DateTime? paidAt;
  final String? codAmount;
  final DateTime? codCollectedAt;
  final DateTime? receiverVerifiedAt;
  final DateTime? adminVerifiedAt;
  final OrderStatus status;
  final List<OrderPackage> packages;
  final List<OrderTrackingEvent> trackingEvents;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? remarks;
  final List<OrderPaymentProof> paymentProofs;
  final List<OrderRiderRating> riderRatings;
}
