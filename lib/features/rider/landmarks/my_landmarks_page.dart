import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/date_format.dart';
import '../../../data/places_repository.dart';
import '../../../data/rider_self_repository.dart';
import '../../../models/landmark.dart';
import 'add_landmark_page.dart';

/// The rider's landmark suggestions and their review status.
class MyLandmarksPage extends ConsumerWidget {
  const MyLandmarksPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(myLandmarkSuggestionsProvider);
    final types = {
      for (final t in ref.watch(landmarkTypesProvider).valueOrNull ?? const <LandmarkType>[])
        t.type: t,
    };
    return Scaffold(
      appBar: AppBar(title: const Text('My landmark suggestions')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const AddLandmarkPage()),
        ),
        icon: const Icon(LucideIcons.mapPinPlus),
        label: const Text('Add landmark'),
      ),
      body: RefreshIndicator(
        onRefresh: () async => ref.invalidate(myLandmarkSuggestionsProvider),
        child: list.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ListView(
            children: [
              const SizedBox(height: 120),
              Center(child: Text(e is ApiException ? e.message : 'Something went wrong.')),
            ],
          ),
          data: (items) {
            if (items.isEmpty) {
              return ListView(
                children: [
                  const SizedBox(height: 120),
                  Center(
                    child: Text(
                      'No suggestions yet.',
                      style: TextStyle(color: context.colors.textMuted),
                    ),
                  ),
                ],
              );
            }
            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, i) {
                final s = items[i];
                final l = s.landmark;
                final (label, color) = switch (s.status) {
                  LandmarkStatus.approved => ('Approved', AppColors.success),
                  LandmarkStatus.rejected => ('Rejected', AppColors.danger),
                  LandmarkStatus.pending => ('Pending', Colors.orange),
                };
                return Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: context.colors.card,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l.icon, style: const TextStyle(fontSize: 24)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(l.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                            Text(
                              [
                                l.displayType ?? types[l.type]?.label ?? l.type,
                                if (l.placePath != null && l.placePath!.isNotEmpty) l.placePath!,
                                if (s.createdAt != null) formatDateTime(s.createdAt),
                              ].join(' · '),
                              style: TextStyle(fontSize: 12, color: context.colors.textMuted),
                            ),
                            if (s.status == LandmarkStatus.rejected && s.rejectionReason != null)
                              Text(
                                'Reason: ${s.rejectionReason}',
                                style: const TextStyle(fontSize: 12, color: AppColors.danger),
                              ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          label,
                          style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
