import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/admin_lists_repository.dart';
import '../../../data/order_repository.dart';
import '../../../models/order.dart';
import '../../../models/pagination.dart';
import '../../../models/user.dart';
import '../../../providers/auth_provider.dart';
import '../widgets/admin_data_table.dart';
import 'admin_order_table.dart';

/// Pseudo filter: rider claims waiting for approval. The API has no param
/// for it, so it is applied to one large page client-side.
const _claimsKey = '_claims';

class AdminOrdersPage extends ConsumerStatefulWidget {
  const AdminOrdersPage({super.key});

  @override
  ConsumerState<AdminOrdersPage> createState() => _AdminOrdersPageState();
}

class _AdminOrdersPageState extends ConsumerState<AdminOrdersPage> {
  final _table = AdminTableController();
  final _selectedOrderIds = <String>{};
  bool _isDeleting = false;

  Future<Paginated<Order>> _fetch(Map<String, dynamic> q) async {
    final repo = ref.read(adminListsRepositoryProvider);
    final params = {...q, 'role': 'all'};
    if (params.remove(_claimsKey) == null) {
      return repo.list('/orders', params, Order.fromJson);
    }
    params
      ..['page'] = 1
      ..['pageSize'] = 100;
    params['statuses'] ??= 'PENDING,CONFIRMED,PICKED_UP,IN_TRANSIT,AT_WAREHOUSE,OUT_FOR_DELIVERY';
    final page = await repo.list('/orders', params, Order.fromJson);
    final rows = page.data.where((o) => o.pickupRiderClaimRequestedAt != null || o.deliveryRiderClaimRequestedAt != null).toList();
    return Paginated(
      data: rows,
      meta: PaginationMeta(page: 1, pageSize: 100, total: rows.length, totalPages: 1),
    );
  }

  void _toggleSelection(Order order) {
    setState(() {
      if (!_selectedOrderIds.add(order.id)) _selectedOrderIds.remove(order.id);
    });
  }

  Future<void> _deleteSelected() async {
    if (_selectedOrderIds.isEmpty || _isDeleting) return;
    final count = _selectedOrderIds.length;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete $count ${count == 1 ? 'order' : 'orders'}?'),
        content: const Text('This will cancel the selected orders. This action cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _isDeleting = true);
    var cancelled = 0;
    String? errorMessage;
    for (final orderId in _selectedOrderIds.toList()) {
      try {
        await ref.read(orderRepositoryProvider).adminCancel(orderId);
        cancelled++;
      } catch (error) {
        errorMessage = error is ApiException ? error.message : 'Could not delete all selected orders.';
      }
    }
    if (!mounted) return;
    setState(() {
      _isDeleting = false;
      _selectedOrderIds.clear();
    });
    await _table.refresh();
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(errorMessage ?? '$cancelled ${cancelled == 1 ? 'order' : 'orders'} deleted.')));
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = ref.watch(authControllerProvider).user?.role == UserRole.admin;
    final selecting = _selectedOrderIds.isNotEmpty;

    return SafeArea(
      child: Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 16, 72, 0),
                child: !selecting
                    ? const Padding(
                        padding: EdgeInsets.only(left: 8),
                        child: Text('Orders', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
                      )
                    : Row(
                        children: [
                          IconButton(
                            onPressed: () => setState(_selectedOrderIds.clear),
                            icon: const Icon(Icons.close),
                            tooltip: 'Clear selection',
                          ),
                          Text('${_selectedOrderIds.length} selected', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                        ],
                      ),
              ),
              Expanded(
                child: AdminDataTable<Order>(
                  controller: _table,
                  bottomPadding: 180,
                  fetch: _fetch,
                  searchHint: 'Tracking #, name or phone',
                  initialSortBy: 'createdAt',
                  quickFilters: const [
                    AdminQuickFilter('All', {'unassigned': null, 'statuses': null, _claimsKey: null, 'paymentStatus': null}),
                    AdminQuickFilter('Needs pickup', {
                      'unassigned': 'true',
                      'statuses': 'PENDING,CONFIRMED',
                      _claimsKey: null,
                      'paymentStatus': null,
                    }),
                    AdminQuickFilter('Needs delivery', {
                      'statuses': 'AT_WAREHOUSE',
                      'unassigned': null,
                      _claimsKey: null,
                      'paymentStatus': null,
                    }),
                    AdminQuickFilter('Pending approval', {_claimsKey: '1', 'unassigned': null, 'statuses': null, 'paymentStatus': null}),
                    AdminQuickFilter('Proof to verify', {
                      'paymentStatus': 'PROOF_SUBMITTED',
                      'unassigned': null,
                      'statuses': null,
                      _claimsKey: null,
                    }),
                  ],
                  filterFields: adminOrderFilterFields,
                  isSelected: (o) => _selectedOrderIds.contains(o.id),
                  onRowTap: (o) => selecting ? _toggleSelection(o) : context.push('/admin/orders/${o.id}'),
                  onRowLongPress: isAdmin ? _toggleSelection : null,
                  compactTitle: (o) => '${o.trackingNumber} · ${o.receiverName}',
                  compactSubtitle: (o) => [
                    'From ${o.senderShopName ?? o.senderName ?? o.senderPhoneNumber}',
                    '${o.currency} ${o.amount}',
                    fmtDate(o.createdAt),
                  ].join(' · '),
                  compactTrailing: orderStatusPill,
                  columns: adminOrderColumns(),
                ),
              ),
            ],
          ),
          if (isAdmin && !selecting)
            Positioned(
              right: 20,
              bottom: 88,
              child: FloatingActionButton.extended(
                onPressed: () async {
                  await context.push('/admin/orders/new');
                  _table.refresh();
                },
                backgroundColor: AppColors.primary,
                foregroundColor: AppColors.onPrimary,
                icon: const Icon(LucideIcons.plus, size: 19),
                label: const Text('New order'),
              ),
            ),
          if (isAdmin && selecting)
            Positioned(
              left: 20,
              right: 20,
              bottom: 88,
              child: SizedBox(
                height: 52,
                child: FilledButton.icon(
                  onPressed: _isDeleting ? null : _deleteSelected,
                  icon: _isDeleting
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.delete_outline),
                  label: Text(_isDeleting ? 'Deleting...' : 'Delete ${_selectedOrderIds.length} selected'),
                  style: FilledButton.styleFrom(backgroundColor: AppColors.danger, foregroundColor: Colors.white),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
