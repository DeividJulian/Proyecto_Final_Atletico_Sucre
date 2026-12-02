import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/labels.dart';
import '../../data/models/tracking.dart';
import '../../ui/components.dart';
import '../../ui/responsive.dart';
import '../../ui/tokens.dart';
import '../hijos/children_providers.dart';

/// Notices of the club and of the categories of the parent's children.
class AnnouncementsScreen extends ConsumerWidget {
  const AnnouncementsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(announcementsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Avisos')),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(announcementsProvider.future),
        child: PageList(
          maxWidth: AppSizes.wideContentWidth,
          children: [
            items.when(
              loading: () => const SkeletonList(),
              error: (error, _) => ErrorState(message: error.toString(), onRetry: () => ref.invalidate(announcementsProvider)),
              data: (list) => list.isEmpty
                  ? const EmptyState(message: 'No hay avisos por ahora.', icon: Icons.campaign_outlined)
                  : ResponsiveGrid(children: [for (final item in list) AnnouncementCard(item: item)]),
            ),
          ],
        ),
      ),
    );
  }
}

class AnnouncementCard extends StatelessWidget {
  const AnnouncementCard({super.key, required this.item});

  final Announcement item;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          StatusBadge(
            label: item.categoryName ?? 'Todo el club',
            kind: item.categoryName == null ? BadgeKind.danger : BadgeKind.neutral,
          ),
          const SizedBox(height: AppSpace.sm),
          Text(item.title, style: text.titleMedium),
          Text(Formats.date(item.createdAt), style: text.bodySmall),
          const SizedBox(height: AppSpace.sm),
          Text(item.body),
        ],
      ),
    );
  }
}
