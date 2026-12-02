import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/labels.dart';
import '../../data/models/player.dart';
import '../../ui/components.dart';
import '../../ui/responsive.dart';
import '../../ui/tokens.dart';
import '../auth/auth_controller.dart';
import 'children_providers.dart';
import 'player_avatar.dart';

class ChildrenScreen extends ConsumerWidget {
  const ChildrenScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authControllerProvider).valueOrNull;
    final children = ref.watch(childrenProvider);
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Mis hijos'),
        actions: [
          IconButton(
            tooltip: 'Cerrar sesión',
            icon: const Icon(Icons.logout),
            onPressed: () => ref.read(authControllerProvider.notifier).logout(),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(childrenProvider.future),
        child: PageList(
          maxWidth: AppSizes.wideContentWidth,
          children: [
            Text('Hola, ${user?.firstName ?? ''}', style: text.headlineMedium, maxLines: 2, overflow: TextOverflow.ellipsis),
            const SizedBox(height: AppSpace.xs),
            Text('Toca a tu hijo para ver su horario, asistencia y pagos.', style: text.bodySmall),
            const SizedBox(height: AppSpace.lg),
            children.when(
              loading: () => const SkeletonList(),
              error: (error, _) => ErrorState(message: error.toString(), onRetry: () => ref.invalidate(childrenProvider)),
              data: (list) => list.isEmpty
                  ? const EmptyState(message: 'Todavía no tienes hijos inscritos.', icon: Icons.family_restroom_outlined)
                  : ResponsiveGrid(children: [for (final player in list) ChildCard(player: player)]),
            ),
            const SizedBox(height: AppSpace.lg),
            SecondaryButton(
              label: 'Inscribir otro hijo',
              icon: Icons.person_add_alt,
              onPressed: () => context.push('/hijos/nuevo'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Card of one child in "Mis hijos".
class ChildCard extends StatelessWidget {
  const ChildCard({super.key, required this.player});

  final Player player;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return AppCard(
      onTap: () => context.push('/hijos/${player.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              PlayerAvatar(player: player),
              const SizedBox(width: AppSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(player.fullName, style: text.titleMedium, maxLines: 2, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: AppSpace.xs),
                    StatusBadge.enrollment(player.enrollmentStatus, Labels.enrollment(player.enrollmentStatus)),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: scheme.onSurfaceVariant),
            ],
          ),
          const SizedBox(height: AppSpace.sm),
          Wrap(
            spacing: AppSpace.xl,
            runSpacing: 0,
            children: [
              InfoRow(label: 'Categoría', value: player.category?.name ?? 'Por asignar'),
              InfoRow(label: 'Edad', value: '${player.age} años'),
              InfoRow(label: 'Entrena en', value: Labels.trainingShift(player.trainingShift)),
              InfoRow(label: 'Mensualidad', value: Formats.cop(player.monthlyFee)),
            ],
          ),
          if (player.enrollmentStatus == 'pending') ...[
            const SizedBox(height: AppSpace.sm),
            const NoticeBox(
              kind: BadgeKind.warning,
              message: 'El club está revisando la inscripción. Te avisaremos por WhatsApp cuando sea aprobada.',
            ),
          ],
          if (player.enrollmentStatus == 'rejected' && player.rejectionReason != null) ...[
            const SizedBox(height: AppSpace.sm),
            NoticeBox(message: 'Motivo: ${player.rejectionReason}'),
          ],
        ],
      ),
    );
  }
}
