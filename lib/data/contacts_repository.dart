import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_exception.dart';
import '../core/network/dio_client.dart';
import '../models/contact.dart';
import '../models/location.dart';
import '../models/order.dart';
import '../models/pagination.dart';

final contactsRepositoryProvider = Provider<ContactsRepository>((ref) {
  return ContactsRepository(ref.watch(dioProvider));
});

/// Saved contacts, people lists, recurring shipments and the admin views of
/// them: `/contacts`, `/recurring-orders`, `/admin/contacts`,
/// `/admin/recurring-orders`.
class ContactsRepository {
  ContactsRepository(this._dio);

  final Dio _dio;

  Future<T> _run<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  Map<String, dynamic> _clean(Map<String, dynamic> m) =>
      m..removeWhere((_, v) => v == null || (v is String && v.isEmpty));

  // ------------------------------------------------------------ mine

  Future<Paginated<Contact>> list({
    String? search,
    String? tag,
    bool? favorite,
    String? sort,
    int page = 1,
    int pageSize = 50,
  }) => _run(() async {
    final r = await _dio.get('/contacts', queryParameters: _clean({
      'search': search,
      'tag': tag,
      'favorite': favorite,
      'sort': sort,
      'page': page,
      'pageSize': pageSize,
    }));
    return Paginated.fromJson(r.data as Map<String, dynamic>, Contact.fromJson);
  });

  Future<List<ContactTag>> tags() => _run(() async {
    final r = await _dio.get('/contacts/tags');
    return (r.data as List).map((e) => ContactTag.fromJson(e as Map<String, dynamic>)).toList();
  });

  Future<Paginated<Person>> people({required String direction, String? search, int page = 1}) => _run(() async {
    final r = await _dio.get('/contacts/people', queryParameters: _clean({
      'direction': direction,
      'search': search,
      'page': page,
      'pageSize': 50,
    }));
    return Paginated.fromJson(r.data as Map<String, dynamic>, Person.fromJson);
  });

  Future<Contact?> byPhone(String phone) => _run(() async {
    final r = await _dio.get('/contacts/by-phone/$phone');
    final data = (r.data as Map<String, dynamic>)['contact'];
    return data is Map<String, dynamic> ? Contact.fromJson(data) : null;
  });

  Future<Contact> get(String id) => _run(() async {
    final r = await _dio.get('/contacts/$id');
    return Contact.fromJson(r.data as Map<String, dynamic>);
  });

  Map<String, dynamic> _body({
    String? name,
    String? nickname,
    String? phoneNumber,
    String? alternatePhone,
    String? email,
    List<String>? tags,
    String? notes,
    bool? isFavorite,
    LocationInput? location,
    String? source,
  }) => {
    if (name != null) 'name': name,
    if (nickname != null) 'nickname': nickname,
    if (phoneNumber != null) 'phoneNumber': phoneNumber,
    if (alternatePhone != null) 'alternatePhone': alternatePhone,
    if (email != null) 'email': email,
    if (tags != null) 'tags': tags,
    if (notes != null) 'notes': notes,
    if (isFavorite != null) 'isFavorite': isFavorite,
    if (location != null) 'location': location.toJson(),
    if (source != null) 'source': source,
  };

  Future<Contact> create({
    required String name,
    required String phoneNumber,
    String? nickname,
    String? alternatePhone,
    String? email,
    List<String>? tags,
    String? notes,
    bool? isFavorite,
    LocationInput? location,
    String? source,
  }) => _run(() async {
    final body = _body(
      name: name,
      phoneNumber: phoneNumber,
      nickname: nickname?.isEmpty == true ? null : nickname,
      alternatePhone: alternatePhone?.isEmpty == true ? null : alternatePhone,
      email: email?.isEmpty == true ? null : email,
      tags: tags,
      notes: notes?.isEmpty == true ? null : notes,
      isFavorite: isFavorite,
      location: location,
      source: source,
    );
    final r = await _dio.post('/contacts', data: body);
    return Contact.fromJson(r.data as Map<String, dynamic>);
  });

  Future<Contact> update(
    String id, {
    String? name,
    String? nickname,
    String? phoneNumber,
    String? alternatePhone,
    String? email,
    List<String>? tags,
    String? notes,
    bool? isFavorite,
    LocationInput? location,
    bool clearLocation = false,
  }) => _run(() async {
    final r = await _dio.patch('/contacts/$id', data: {
      ..._body(
        name: name,
        nickname: nickname,
        phoneNumber: phoneNumber,
        alternatePhone: alternatePhone,
        email: email,
        tags: tags,
        notes: notes,
        isFavorite: isFavorite,
        location: location,
      ),
      if (clearLocation) 'clearLocation': true,
    });
    return Contact.fromJson(r.data as Map<String, dynamic>);
  });

  Future<void> delete(String id) => _run(() => _dio.delete('/contacts/$id'));

  Future<int> bulkDelete(List<String> ids) => _run(() async {
    final r = await _dio.post('/contacts/bulk-delete', data: {'ids': ids});
    return ((r.data as Map)['count'] as num).toInt();
  });

  Future<ImportResult> import(List<Map<String, String>> contacts, {List<String>? tags}) => _run(() async {
    final r = await _dio.post('/contacts/import', data: {
      'contacts': contacts,
      if (tags != null && tags.isNotEmpty) 'tags': tags,
    });
    return ImportResult.fromJson(r.data as Map<String, dynamic>);
  });

  // ------------------------------------------------------------ recurring

  Future<List<RecurringOrder>> recurring() => _run(() async {
    final r = await _dio.get('/recurring-orders');
    return (r.data as List).map((e) => RecurringOrder.fromJson(e as Map<String, dynamic>)).toList();
  });

  Map<String, dynamic> scheduleBody({
    String? name,
    RecurringFrequency? frequency,
    int? interval,
    List<int>? weekdays,
    int? dayOfMonth,
    String? timeOfDay,
    String? startDate,
    String? endDate,
    int? maxRuns,
  }) => {
    if (name != null) 'name': name,
    if (frequency != null) 'frequency': recurringFrequencyToJson(frequency),
    if (interval != null) 'interval': interval,
    if (weekdays != null) 'weekdays': weekdays,
    if (dayOfMonth != null) 'dayOfMonth': dayOfMonth,
    if (timeOfDay != null) 'timeOfDay': timeOfDay,
    if (startDate != null) 'startDate': startDate,
    if (endDate != null) 'endDate': endDate,
    if (maxRuns != null) 'maxRuns': maxRuns,
  };

  Future<RecurringOrder> createRecurring(Map<String, dynamic> body) => _run(() async {
    final r = await _dio.post('/recurring-orders', data: body);
    return RecurringOrder.fromJson(r.data as Map<String, dynamic>);
  });

  Future<RecurringOrder> updateRecurring(String id, Map<String, dynamic> body) => _run(() async {
    final r = await _dio.patch('/recurring-orders/$id', data: body);
    return RecurringOrder.fromJson(r.data as Map<String, dynamic>);
  });

  Future<void> deleteRecurring(String id) => _run(() => _dio.delete('/recurring-orders/$id'));

  Future<Order> runRecurring(String id) => _run(() async {
    final r = await _dio.post('/recurring-orders/$id/run');
    return Order.fromJson(r.data as Map<String, dynamic>);
  });

  // ------------------------------------------------------------ admin

  Future<Paginated<Contact>> adminList(Map<String, dynamic> filters, {int page = 1}) => _run(() async {
    final r = await _dio.get('/admin/contacts', queryParameters: _clean({...filters, 'page': page, 'pageSize': 50}));
    return Paginated.fromJson(r.data as Map<String, dynamic>, Contact.fromJson);
  });

  Future<ContactStats> adminStats() => _run(() async {
    final r = await _dio.get('/admin/contacts/stats');
    return ContactStats.fromJson(r.data as Map<String, dynamic>);
  });

  Future<Paginated<DuplicateGroup>> adminDuplicates({String? search, bool? nameMismatch, int page = 1}) => _run(() async {
    final r = await _dio.get('/admin/contacts/duplicates', queryParameters: _clean({
      'search': search,
      'nameMismatch': nameMismatch,
      'page': page,
      'pageSize': 50,
    }));
    return Paginated.fromJson(r.data as Map<String, dynamic>, DuplicateGroup.fromJson);
  });

  Future<PhoneLookup> adminPhone(String phone) => _run(() async {
    final r = await _dio.get('/admin/contacts/phone/$phone');
    return PhoneLookup.fromJson(r.data as Map<String, dynamic>);
  });

  Future<void> adminDelete(String id) => _run(() => _dio.delete('/admin/contacts/$id'));

  Future<Paginated<RecurringOrder>> adminRecurring({String? search, bool? active, bool? failing, int page = 1}) => _run(() async {
    final r = await _dio.get('/admin/recurring-orders', queryParameters: _clean({
      'search': search,
      'active': active,
      'failing': failing,
      'page': page,
      'pageSize': 50,
    }));
    return Paginated.fromJson(r.data as Map<String, dynamic>, RecurringOrder.fromJson);
  });

  Future<void> adminSetRecurringActive(String id, bool isActive) =>
      _run(() => _dio.patch('/admin/recurring-orders/$id', data: {'isActive': isActive}));
}
