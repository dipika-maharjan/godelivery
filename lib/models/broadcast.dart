enum BroadcastAudience {
  riders('RIDERS', 'All riders', 'Every active (not suspended) rider'),
  onlineRiders('ONLINE_RIDERS', 'Online riders', 'Riders toggled available now'),
  customers('CUSTOMERS', 'Customers', 'Shop / sender accounts'),
  admins('ADMINS', 'Staff (admins)', 'Admin accounts'),
  allUsers('ALL_USERS', 'Everyone', 'Every account'),
  specificUsers('SPECIFIC_USERS', 'Specific people', 'Pick users or type numbers');

  const BroadcastAudience(this.json, this.label, this.hint);
  final String json;
  final String label;
  final String hint;

  static BroadcastAudience fromJson(String value) => BroadcastAudience.values
      .firstWhere((a) => a.json == value, orElse: () => BroadcastAudience.allUsers);
}

class Broadcast {
  const Broadcast({
    required this.id,
    required this.title,
    required this.body,
    required this.audience,
    required this.userCount,
    required this.extraPhoneCount,
    required this.sendPush,
    required this.sendSms,
    required this.status,
    required this.recipientCount,
    required this.pushDevices,
    required this.smsSent,
    required this.smsFailed,
    this.error,
    this.sentByName,
    required this.createdAt,
  });

  factory Broadcast.fromJson(Map<String, dynamic> json) {
    final sentBy = json['sentBy'] as Map<String, dynamic>?;
    return Broadcast(
      id: json['id'] as String,
      title: json['title'] as String,
      body: json['body'] as String,
      audience: BroadcastAudience.fromJson(json['audience'] as String),
      userCount: (json['userIds'] as List? ?? const []).length,
      extraPhoneCount: (json['extraPhones'] as List? ?? const []).length,
      sendPush: json['sendPush'] as bool,
      sendSms: json['sendSms'] as bool,
      status: json['status'] as String,
      recipientCount: (json['recipientCount'] as num).toInt(),
      pushDevices: (json['pushDevices'] as num).toInt(),
      smsSent: (json['smsSent'] as num).toInt(),
      smsFailed: (json['smsFailed'] as num).toInt(),
      error: json['error'] as String?,
      sentByName: sentBy?['name'] as String?,
      createdAt: DateTime.parse(json['createdAt'] as String),
    );
  }

  final String id;
  final String title;
  final String body;
  final BroadcastAudience audience;
  final int userCount;
  final int extraPhoneCount;
  final bool sendPush;
  final bool sendSms;
  /// SENDING | SENT | PARTIAL | FAILED
  final String status;
  final int recipientCount;
  final int pushDevices;
  final int smsSent;
  final int smsFailed;
  final String? error;
  final String? sentByName;
  final DateTime createdAt;
}

class BroadcastPreview {
  const BroadcastPreview({required this.recipients, required this.withPush});
  factory BroadcastPreview.fromJson(Map<String, dynamic> json) => BroadcastPreview(
        recipients: (json['recipients'] as num).toInt(),
        withPush: (json['withPush'] as num).toInt(),
      );
  final int recipients;
  final int withPush;
}
