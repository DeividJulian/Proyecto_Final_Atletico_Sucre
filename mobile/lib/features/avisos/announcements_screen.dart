import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/labels.dart';
import '../../core/theme.dart';
import '../../shared/widgets.dart';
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
        color: ClubColors.red,
        onRefresh: () => ref.refresh(announcementsProvider.future),
        child: items.when(
          loading: () => const Center(child: CircularProgressIndicator(color: ClubColors.red)),
          error: (error, _) => ListView(children: [
            const SizedBox(height: 80),
            ErrorView(message: error.toString(), onRetry: () => ref.invalidate(announcementsProvider)),
          ]),
          data: (list) => ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (list.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('No hay avisos por ahora.', textAlign: TextAlign.center),
                  ),
                ),
              for (final item in list)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        StatusPill(
                          text: item.categoryName ?? 'Todo el club',
                          tone: item.categoryName == null ? 'bad' : 'neutral',
                        ),
                        const SizedBox(height: 8),
                        Text(item.title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                        Text(Formats.date(item.createdAt), style: const TextStyle(color: ClubColors.gray, fontSize: 13)),
                        const SizedBox(height: 8),
                        Text(item.body),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
