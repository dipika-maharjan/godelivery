import 'location.dart';

DateTime? _date(Object? v) => v == null ? null : DateTime.parse(v as String).toLocal();

/// A saved person in the sender's address book, matching `ContactResponseDto`.
class Contact {
  const Contact({
    required this.id,
    required this.name,
    this.nickname,
    required this.phoneNumber,
    this.alternatePhone,
    this.email,
    this.tags = const [],
    this.notes,
    required this.isFavorite,
    required this.source,
    this.location,
    this.linkedUserName,
    this.isRegistered = false,
    required this.orderCount,
    this.lastOrderedAt,
    required this.createdAt,
    this.ownerId,
    this.ownerName,
    this.ownerPhone,
    this.ownerShopName,
  });

  factory Contact.fromJson(Map<String, dynamic> json) {
    final linked = json['linkedUser'] as Map<String, dynamic>?;
    final owner = json['owner'] as Map<String, dynamic>?;
    return Contact(
      id: json['id'] as String,
      name: json['name'] as String,
      nickname: json['nickname'] as String?,
      phoneNumber: json['phoneNumber'] as String,
      alternatePhone: json['alternatePhone'] as String?,
      email: json['email'] as String?,
      tags: (json['tags'] as List? ?? const []).cast<String>(),
      notes: json['notes'] as String?,
      isFavorite: json['isFavorite'] as bool? ?? false,
      source: json['source'] as String? ?? 'MANUAL',
      location: json['location'] == null
          ? null
          : LocationResponse.fromJson(json['location'] as Map<String, dynamic>),
      linkedUserName: linked?['name'] as String?,
      isRegistered: linked?['isRegistered'] as bool? ?? false,
      orderCount: (json['orderCount'] as num?)?.toInt() ?? 0,
      lastOrderedAt: _date(json['lastOrderedAt']),
      createdAt: _date(json['createdAt']) ?? DateTime.now(),
      ownerId: owner?['id'] as String?,
      ownerName: owner?['name'] as String?,
      ownerPhone: owner?['phoneNumber'] as String?,
      ownerShopName: owner?['shopName'] as String?,
    );
  }

  final String id;
  final String name;
  final String? nickname;
  final String phoneNumber;
  final String? alternatePhone;
  final String? email;
  final List<String> tags;
  final String? notes;
  final bool isFavorite;
  final String source;
  final LocationResponse? location;
  final String? linkedUserName;
  final bool isRegistered;
  final int orderCount;
  final DateTime? lastOrderedAt;
  final DateTime createdAt;
  // Admin views only.
  final String? ownerId;
  final String? ownerName;
  final String? ownerPhone;
  final String? ownerShopName;

  String get displayName => nickname == null || nickname!.isEmpty ? name : '$name ($nickname)';
}

class ContactTag {
  const ContactTag(this.tag, this.count);
  factory ContactTag.fromJson(Map<String, dynamic> j) =>
      ContactTag(j['tag'] as String, (j['count'] as num).toInt());
  final String tag;
  final int count;
}

/// Someone the user shipped to or received from, grouped by number.
class Person {
  const Person({
    required this.phoneNumber,
    required this.name,
    required this.orderCount,
    required this.lastOrderAt,
    this.contactId,
  });
  factory Person.fromJson(Map<String, dynamic> j) => Person(
    phoneNumber: j['phoneNumber'] as String,
    name: j['name'] as String,
    orderCount: (j['orderCount'] as num).toInt(),
    lastOrderAt: _date(j['lastOrderAt']) ?? DateTime.now(),
    contactId: j['contactId'] as String?,
  );
  final String phoneNumber;
  final String name;
  final int orderCount;
  final DateTime lastOrderAt;
  final String? contactId;
}

class ImportResult {
  const ImportResult(this.created, this.skipped, this.invalid);
  factory ImportResult.fromJson(Map<String, dynamic> j) => ImportResult(
    (j['created'] as num).toInt(),
    (j['skipped'] as num).toInt(),
    (j['invalid'] as num).toInt(),
  );
  final int created;
  final int skipped;
  final int invalid;
}

enum RecurringFrequency { daily, weekly, monthly }

RecurringFrequency recurringFrequencyFromJson(String v) => switch (v) {
  'DAILY' => RecurringFrequency.daily,
  'MONTHLY' => RecurringFrequency.monthly,
  _ => RecurringFrequency.weekly,
};

String recurringFrequencyToJson(RecurringFrequency f) => switch (f) {
  RecurringFrequency.daily => 'DAILY',
  RecurringFrequency.weekly => 'WEEKLY',
  RecurringFrequency.monthly => 'MONTHLY',
};

const weekdayShort = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];

/// A shipment created automatically on a schedule (`RecurringOrderResponseDto`).
class RecurringOrder {
  const RecurringOrder({
    required this.id,
    required this.name,
    this.contactId,
    this.contactName,
    required this.frequency,
    required this.interval,
    required this.weekdays,
    this.dayOfMonth,
    required this.timeOfDay,
    required this.startDate,
    this.endDate,
    this.maxRuns,
    required this.isActive,
    this.nextRunAt,
    this.lastRunAt,
    this.lastOrderId,
    this.lastError,
    required this.runCount,
    required this.receiverSummary,
    this.ownerId,
    this.ownerName,
    this.ownerPhone,
  });

  factory RecurringOrder.fromJson(Map<String, dynamic> j) {
    final contact = j['contact'] as Map<String, dynamic>?;
    final owner = j['owner'] as Map<String, dynamic>?;
    return RecurringOrder(
      id: j['id'] as String,
      name: j['name'] as String,
      contactId: contact?['id'] as String?,
      contactName: contact?['name'] as String?,
      frequency: recurringFrequencyFromJson(j['frequency'] as String),
      interval: (j['interval'] as num).toInt(),
      weekdays: (j['weekdays'] as List? ?? const []).map((e) => (e as num).toInt()).toList(),
      dayOfMonth: (j['dayOfMonth'] as num?)?.toInt(),
      timeOfDay: j['timeOfDay'] as String,
      startDate: j['startDate'] as String,
      endDate: j['endDate'] as String?,
      maxRuns: (j['maxRuns'] as num?)?.toInt(),
      isActive: j['isActive'] as bool,
      nextRunAt: _date(j['nextRunAt']),
      lastRunAt: _date(j['lastRunAt']),
      lastOrderId: j['lastOrderId'] as String?,
      lastError: j['lastError'] as String?,
      runCount: (j['runCount'] as num).toInt(),
      receiverSummary: j['receiverSummary'] as String? ?? '',
      ownerId: owner?['id'] as String?,
      ownerName: owner?['name'] as String?,
      ownerPhone: owner?['phoneNumber'] as String?,
    );
  }

  final String id;
  final String name;
  final String? contactId;
  final String? contactName;
  final RecurringFrequency frequency;
  final int interval;
  final List<int> weekdays;
  final int? dayOfMonth;
  final String timeOfDay;
  final String startDate;
  final String? endDate;
  final int? maxRuns;
  final bool isActive;
  final DateTime? nextRunAt;
  final DateTime? lastRunAt;
  final String? lastOrderId;
  final String? lastError;
  final int runCount;
  final String receiverSummary;
  final String? ownerId;
  final String? ownerName;
  final String? ownerPhone;

  String get scheduleText {
    final every = interval > 1 ? 'Every $interval ' : 'Every ';
    switch (frequency) {
      case RecurringFrequency.daily:
        return '$every${interval > 1 ? 'days' : 'day'} at $timeOfDay';
      case RecurringFrequency.weekly:
        final days = (weekdays.isEmpty ? [DateTime.parse(startDate).weekday % 7] : weekdays)
            .map((d) => weekdayShort[d])
            .join(', ');
        return '$every${interval > 1 ? 'weeks' : 'week'} on $days at $timeOfDay';
      case RecurringFrequency.monthly:
        return '$every${interval > 1 ? 'months' : 'month'} on day ${dayOfMonth ?? DateTime.parse(startDate).day} at $timeOfDay';
    }
  }
}

class DuplicateGroup {
  const DuplicateGroup({
    required this.phoneNumber,
    required this.ownerCount,
    required this.names,
    required this.orderCount,
    this.accountName,
    this.accountId,
  });
  factory DuplicateGroup.fromJson(Map<String, dynamic> j) => DuplicateGroup(
    phoneNumber: j['phoneNumber'] as String,
    ownerCount: (j['ownerCount'] as num).toInt(),
    names: (j['names'] as List).cast<String>(),
    orderCount: (j['orderCount'] as num).toInt(),
    accountName: j['accountName'] as String?,
    accountId: j['accountId'] as String?,
  );
  final String phoneNumber;
  final int ownerCount;
  final List<String> names;
  final int orderCount;
  final String? accountName;
  final String? accountId;
}

class ContactStats {
  const ContactStats({
    required this.totalContacts,
    required this.uniqueNumbers,
    required this.duplicateNumbers,
    required this.registeredContacts,
    required this.owners,
    required this.activeRecurring,
  });
  factory ContactStats.fromJson(Map<String, dynamic> j) => ContactStats(
    totalContacts: (j['totalContacts'] as num).toInt(),
    uniqueNumbers: (j['uniqueNumbers'] as num).toInt(),
    duplicateNumbers: (j['duplicateNumbers'] as num).toInt(),
    registeredContacts: (j['registeredContacts'] as num).toInt(),
    owners: (j['owners'] as num).toInt(),
    activeRecurring: (j['activeRecurring'] as num).toInt(),
  );
  final int totalContacts;
  final int uniqueNumbers;
  final int duplicateNumbers;
  final int registeredContacts;
  final int owners;
  final int activeRecurring;
}

class PhoneLookup {
  const PhoneLookup({
    required this.phoneNumber,
    this.accountId,
    this.accountName,
    this.accountRole,
    this.accountRegistered = false,
    required this.contacts,
    required this.asReceiver,
    required this.asSender,
  });
  factory PhoneLookup.fromJson(Map<String, dynamic> j) {
    final account = j['account'] as Map<String, dynamic>?;
    final orders = j['orders'] as Map<String, dynamic>;
    return PhoneLookup(
      phoneNumber: j['phoneNumber'] as String,
      accountId: account?['id'] as String?,
      accountName: account?['name'] as String?,
      accountRole: account?['role'] as String?,
      accountRegistered: account?['isRegistered'] as bool? ?? false,
      contacts: (j['contacts'] as List).map((e) => Contact.fromJson(e as Map<String, dynamic>)).toList(),
      asReceiver: (orders['asReceiver'] as num).toInt(),
      asSender: (orders['asSender'] as num).toInt(),
    );
  }
  final String phoneNumber;
  final String? accountId;
  final String? accountName;
  final String? accountRole;
  final bool accountRegistered;
  final List<Contact> contacts;
  final int asReceiver;
  final int asSender;
}
