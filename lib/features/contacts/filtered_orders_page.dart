import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/order_repository.dart';
import '../../models/order.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/order_list_tile.dart';
import 'contact_utils.dart';

/// Orders with one person: by contact, by receiver/sender phone, or by
/// recurring schedule. Admin mode opens admin order pages.
class FilteredOrdersPage extends ConsumerStatefulWidget {
  const FilteredOrdersPage({
    super.key,
    required this.title,
    this.role = OrderRoleFilter.all,
    this.contactId,
    this.receiverPhone,
    this.senderPhone,
    this.phone,
    this.recurringOrderId,
    this.admin = false,
  });

  final String title;
  final OrderRoleFilter role;
  final String? contactId;
  final String? receiverPhone;
  final String? senderPhone;
  final String? phone;
  final String? recurringOrderId;
  final bool admin;

  @override
  ConsumerState<FilteredOrdersPage> createState() => _FilteredOrdersPageState();
}

class _FilteredOrdersPageState extends ConsumerState<FilteredOrdersPage> {
  final _orders = <Order>[];
  int _page = 1;
  int _totalPages = 1;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool more = false}) async {
    setState(() => _loading = true);
    try {
      final result = await ref.read(orderRepositoryProvider).list(
        role: widget.role,
        page: more ? _page + 1 : 1,
        contactId: widget.contactId,
        receiverPhone: widget.receiverPhone,
        senderPhone: widget.senderPhone,
        phone: widget.phone,
        recurringOrderId: widget.recurringOrderId,
      );
      if (!mounted) return;
      setState(() {
        if (!more) _orders.clear();
        _orders.addAll(result.data);
        _page = result.meta.page;
        _totalPages = result.meta.totalPages;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(authControllerProvider).user?.id;
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _orders.isEmpty && _loading
            ? const Center(child: CircularProgressIndicator())
            : _orders.isEmpty
            ? ListView(children: [
                Padding(
                  padding: const EdgeInsets.all(32),
                  child: Center(child: Text(_error ?? 'No shipments yet.')),
                ),
              ])
            : ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: _orders.length + (_page < _totalPages ? 1 : 0),
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, i) {
                  if (i == _orders.length) {
                    return TextButton(
                      onPressed: _loading ? null : () => _load(more: true),
                      child: const Text('Load more'),
                    );
                  }
                  final o = _orders[i];
                  final sentByMe = widget.admin || o.senderId == me;
                  return OrderListTile(
                    order: o,
                    counterpartyLabel: sentByMe ? 'To' : 'From',
                    counterpartyName: sentByMe ? o.receiverName : (o.senderName ?? o.senderShopName ?? 'Sender'),
                    onTap: () => context.push(widget.admin ? '/admin/orders/${o.id}' : '/orders/${o.id}'),
                  );
                },
              ),
      ),
    );
  }
}
