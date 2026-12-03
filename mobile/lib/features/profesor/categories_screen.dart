import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/labels.dart';
import '../../ui/components.dart';
import '../../ui/responsive.dart';
import '../../ui/tokens.dart';
import 'coach_providers.dart';

/// "Mis categorías": each category with its approved players.
class CoachCategoriesScreen extends ConsumerWidget {
  const CoachCategoriesScreen({super.key, this.basePath = '/profesor'});

  /// Route prefix (the admin uses the same screens under /admin).
  final String basePath;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categories = ref.watch(coachCategoriesProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Mis categorías')),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(coachCategoriesProvider.future),
        child: PageList(
          maxWidth: AppSizes.wideContentWidth,
          children: [
            categories.when(
              loading: () => const SkeletonList(),
              error: (error, _) => ErrorState(message: error.toString(), onRetry: () => ref.invalidate(coachCategoriesProvider)),
              data: (list) => list.isEmpty
                  ? const EmptyState(message: 'Todavía no tienes categorías a cargo.', icon: Icons.groups_outlined)
                  : ResponsiveGrid(
                      children: [
                        for (final c in list)
                          AppCard(
                            onTap: () => context.push('$basePath/categorias/${c.id}?nombre=${Uri.encodeComponent(c.name)}'),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(c.name, style: Theme.of(context).textTheme.titleMedium),
                                      Text('Nacidos entre ${c.yearFrom} y ${c.yearTo}', style: Theme.of(context).textTheme.bodySmall),
                                    ],
                                  ),
                                ),
                                Icon(Icons.chevron_right, color: Theme.of(context).colorScheme.onSurfaceVariant),
                              ],
                            ),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Approved players of one category.
class CategoryPlayersScreen extends ConsumerWidget {
  const CategoryPlayersScreen({super.key, required this.categoryId, this.title = 'Deportistas', this.basePath = '/profesor'});

  final int categoryId;
  final String title;
  final String basePath;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final players = ref.watch(categoryPlayersProvider(categoryId));
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis)),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(categoryPlayersProvider(categoryId).future),
        child: PageList(
          children: [
            players.when(
              loading: () => const SkeletonList(),
              error: (error, _) =>
                  ErrorState(message: error.toString(), onRetry: () => ref.invalidate(categoryPlayersProvider(categoryId))),
              data: (list) => list.isEmpty
                  ? const EmptyState(message: 'No hay deportistas aprobados en esta categoría.', icon: Icons.person_off_outlined)
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text('${list.length} deportistas', style: text.bodySmall),
                        const SizedBox(height: AppSpace.sm),
                        for (final p in list) ...[
                          AppCard(
                            padding: const EdgeInsets.symmetric(horizontal: AppSpace.lg, vertical: AppSpace.md),
                            onTap: () => context.push('$basePath/deportistas/${p.id}'),
                            child: Row(
                              children: [
                                SizedBox(
                                  width: AppSizes.touch,
                                  child: Text(p.jerseyNumber == null ? '–' : '#${p.jerseyNumber}', style: text.titleMedium),
                                ),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(p.fullName, style: text.titleSmall),
                                      Text('${p.age} años · ${Labels.position(p.position)}', style: text.bodySmall),
                                    ],
                                  ),
                                ),
                                Icon(Icons.chevron_right, color: Theme.of(context).colorScheme.onSurfaceVariant),
                              ],
                            ),
                          ),
                          const SizedBox(height: AppSpace.sm),
                        ],
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
