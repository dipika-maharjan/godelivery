/// Admin rider profile (`GET /riders/:id/profile`) and per-rider records.
library;

String _s(Object? v) => v == null ? '0' : '$v';
int _i(Object? v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;
DateTime? _d(Object? v) => v is String ? DateTime.tryParse(v)?.toLocal() : null;
Map<String, dynamic> _m(Object? v) => v is Map ? v.cast<String, dynamic>() : const {};

class AdminRiderInfo {
  AdminRiderInfo(Map<String, dynamic> j)
    : id = j['id'] as String,
      name = j['name'] as String? ?? '',
      phoneNumber = j['phoneNumber'] as String? ?? '',
      email = j['email'] as String?,
      accountStatus = j['accountStatus'] as String?,
      joinedAt = _d(j['joinedAt']),
      vehicleType = j['vehicleType'] as String?,
      vehiclePlateNumber = j['vehiclePlateNumber'] as String?,
      isActive = j['isActive'] as bool? ?? false,
      isAvailable = j['isAvailable'] as bool? ?? false,
      liveLocationOn = j['liveLocationOn'] as bool? ?? false,
      canAddLandmarks = j['canAddLandmarks'] as bool? ?? false,
      canShowPaymentQr = j['canShowPaymentQr'] as bool? ?? true,
      adminNotes = j['adminNotes'] as String?,
      suspendedAt = _d(j['suspendedAt']),
      suspensionEndsAt = _d(j['suspensionEndsAt']),
      suspensionReason = j['suspensionReason'] as String?,
      latitude = (_m(j['currentLocation'])['latitude'] as num?)?.toDouble(),
      longitude = (_m(j['currentLocation'])['longitude'] as num?)?.toDouble(),
      locationUpdatedAt = _d(_m(j['currentLocation'])['updatedAt']);

  final String id;
  final String name;
  final String phoneNumber;
  final String? email;
  final String? accountStatus;
  final DateTime? joinedAt;
  final String? vehicleType;
  final String? vehiclePlateNumber;
  final bool isActive;
  final bool isAvailable;
  final bool liveLocationOn;
  final bool canAddLandmarks;
  final bool canShowPaymentQr;
  final String? adminNotes;
  final DateTime? suspendedAt;
  final DateTime? suspensionEndsAt;
  final String? suspensionReason;
  final double? latitude;
  final double? longitude;
  final DateTime? locationUpdatedAt;
}

class AdminRiderWork {
  AdminRiderWork(Map<String, dynamic> j)
    : pickupsCompleted = _i(j['pickupsCompleted']),
      deliveriesCompleted = _i(j['deliveriesCompleted']),
      todayPickups = _i(j['todayPickups']),
      todayDeliveries = _i(j['todayDeliveries']),
      active = _i(j['active']),
      pendingClaims = _i(j['pendingClaims']),
      failed = _i(j['failed']),
      cancelled = _i(j['cancelled']),
      returned = _i(j['returned']),
      byStatus = _m(j['byStatus']).map((k, v) => MapEntry(k, _i(v))),
      averageDeliveryMinutes = (j['averageDeliveryMinutes'] as num?)?.toDouble();

  final int pickupsCompleted;
  final int deliveriesCompleted;
  final int todayPickups;
  final int todayDeliveries;
  final int active;
  final int pendingClaims;
  final int failed;
  final int cancelled;
  final int returned;
  final Map<String, int> byStatus;
  final double? averageDeliveryMinutes;
}

class AdminRiderMoney {
  AdminRiderMoney(Map<String, dynamic> j)
    : currency = j['currency'] as String? ?? 'NPR',
      totalEarned = _s(j['totalEarned']),
      paidOut = _s(j['paidOut']),
      payoutsPending = _s(j['payoutsPending']),
      unpaidEarnings = _s(j['unpaidEarnings']),
      unpaidDeliveries = _i(j['unpaidDeliveries']),
      cashChargesCollected = _s(j['cashChargesCollected']),
      cashChargeOrders = _i(j['cashChargeOrders']),
      codCollected = _s(j['codCollected']),
      codOrders = _i(j['codOrders']),
      cashDeposited = _s(j['cashDeposited']),
      cashDeposits = _i(j['cashDeposits']),
      cashDue = _s(j['cashDue']),
      netBalance = _s(j['netBalance']);

  final String currency;
  final String totalEarned;
  final String paidOut;
  final String payoutsPending;
  final String unpaidEarnings;
  final int unpaidDeliveries;
  final String cashChargesCollected;
  final int cashChargeOrders;
  final String codCollected;
  final int codOrders;
  final String cashDeposited;
  final int cashDeposits;
  final String cashDue;

  /// > 0: company owes the rider; < 0: rider owes the company.
  final String netBalance;
}

class AdminRiderCurrentOrder {
  AdminRiderCurrentOrder(Map<String, dynamic> j)
    : id = j['id'] as String,
      trackingNumber = j['trackingNumber'] as String? ?? '',
      status = j['status'] as String? ?? '',
      leg = j['leg'] as String?,
      awaitingApproval = j['awaitingApproval'] as bool? ?? false,
      receiverName = j['receiverName'] as String?,
      addressLine = j['addressLine'] as String?,
      landmark = j['landmark'] as String?,
      amount = j['amount']?.toString(),
      codAmount = j['codAmount']?.toString(),
      payer = j['payer'] as String?,
      paymentMethod = j['paymentMethod'] as String?,
      paymentStatus = j['paymentStatus'] as String?,
      updatedAt = _d(j['updatedAt']);

  final String id;
  final String trackingNumber;
  final String status;
  final String? leg;
  final bool awaitingApproval;
  final String? receiverName;
  final String? addressLine;
  final String? landmark;
  final String? amount;
  final String? codAmount;
  final String? payer;
  final String? paymentMethod;
  final String? paymentStatus;
  final DateTime? updatedAt;
}

class AdminRiderProfile {
  AdminRiderProfile(Map<String, dynamic> j)
    : rider = AdminRiderInfo(_m(j['rider'])),
      bankAccount = j['bankAccount'] == null ? null : _m(j['bankAccount']),
      work = AdminRiderWork(_m(j['work'])),
      money = AdminRiderMoney(_m(j['money'])),
      ratingAverage = (_m(j['rating'])['average'] as num?)?.toDouble(),
      ratingCount = _i(_m(j['rating'])['count']),
      ratingDistribution = _m(_m(j['rating'])['distribution']).map((k, v) => MapEntry(k, _i(v))),
      reportsTotal = _i(_m(j['reports'])['total']),
      reportsOpen = _i(_m(j['reports'])['open']),
      landmarks = _m(j['landmarks']).map((k, v) => MapEntry(k, _i(v))),
      currentOrders = [for (final o in (j['currentOrders'] as List? ?? const [])) AdminRiderCurrentOrder(_m(o))];

  final AdminRiderInfo rider;
  final Map<String, dynamic>? bankAccount;
  final AdminRiderWork work;
  final AdminRiderMoney money;
  final double? ratingAverage;
  final int ratingCount;
  final Map<String, int> ratingDistribution;
  final int reportsTotal;
  final int reportsOpen;
  final Map<String, int> landmarks;
  final List<AdminRiderCurrentOrder> currentOrders;
}

class AdminRiderRating {
  AdminRiderRating(Map<String, dynamic> j)
    : id = j['id'] as String,
      orderId = j['orderId'] as String?,
      trackingNumber = j['trackingNumber'] as String?,
      raterName = j['raterName'] as String?,
      leg = j['leg'] as String? ?? '',
      stars = _i(j['stars']),
      comment = j['comment'] as String?,
      isHidden = j['isHidden'] as bool? ?? false,
      createdAt = _d(j['createdAt']);

  final String id;
  final String? orderId;
  final String? trackingNumber;
  final String? raterName;
  final String leg;
  final int stars;
  final String? comment;
  final bool isHidden;
  final DateTime? createdAt;
}

class AdminCashDeposit {
  AdminCashDeposit(Map<String, dynamic> j)
    : id = j['id'] as String,
      amount = _s(j['amount']),
      currency = j['currency'] as String? ?? 'NPR',
      note = j['note'] as String?,
      receivedBy = _m(j['receivedBy'])['name'] as String?,
      depositedAt = _d(j['depositedAt']);

  final String id;
  final String amount;
  final String currency;
  final String? note;
  final String? receivedBy;
  final DateTime? depositedAt;
}
