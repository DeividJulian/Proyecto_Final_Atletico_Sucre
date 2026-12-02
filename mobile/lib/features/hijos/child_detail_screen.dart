import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/labels.dart';
import '../../core/media.dart';
import '../../data/models/player.dart';
import '../../data/repositories/family_repository.dart';
import '../../ui/components.dart';
import '../../ui/responsive.dart';
import '../../ui/tokens.dart';
import 'child_tabs.dart';
import 'children_providers.dart';
import 'player_avatar.dart';

/// Sheet of one child in four tabs: schedule and data, attendance, payments (receipt by WhatsApp) and coach notes.
class ChildDetailScreen extends ConsumerWidget {
  const ChildDetailScreen({super.key, required this.playerId});

  final int playerId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(childDetailProvider(playerId));
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: Text(detail.valueOrNull?.player.firstNames ?? 'Deportista', maxLines: 1, overflow: TextOverflow.ellipsis),
          bottom: const TabBar(
            isScrollable: true,
            tabs: [
              Tab(text: 'Ficha y horario'),
              Tab(text: 'Asistencia'),
              Tab(text: 'Pagos'),
              Tab(text: 'Observaciones'),
            ],
          ),
        ),
        body: detail.when(
          loading: () => const PageList(children: [SkeletonList(items: 2)]),
          error: (error, _) => PageList(
            children: [ErrorState(message: error.toString(), onRetry: () => ref.invalidate(childDetailProvider(playerId)))],
          ),
          data: (data) => TabBarView(
            children: [
              RefreshIndicator(
                onRefresh: () => ref.refresh(childDetailProvider(playerId).future),
                child: PageList(maxWidth: AppSizes.wideContentWidth, children: [ProfileTab(detail: data)]),
              ),
              AttendanceTab(playerId: playerId),
              PaymentsTab(player: data.player),
              NotesTab(playerId: playerId),
            ],
          ),
        ),
      ),
    );
  }
}

/// First tab: header, schedule of the child's shift and data. Side by side on big tablets.
class ProfileTab extends StatelessWidget {
  const ProfileTab({super.key, required this.detail});

  final PlayerDetail detail;

  @override
  Widget build(BuildContext context) {
    final header = _Header(player: detail.player);
    final schedule = _ScheduleCard(detail: detail);
    final data = _DataCard(detail: detail);
    if (WindowSize.of(context).isExpanded) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
          const SizedBox(height: AppSpace.lg),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: schedule),
              const SizedBox(width: AppSpace.lg),
              Expanded(child: data),
            ],
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [header, const SizedBox(height: AppSpace.lg), schedule, const SizedBox(height: AppSpace.lg), data],
    );
  }
}

class _Header extends ConsumerStatefulWidget {
  const _Header({required this.player});

  final Player player;

  @override
  ConsumerState<_Header> createState() => _HeaderState();
}

class _HeaderState extends ConsumerState<_Header> {
  bool _uploading = false;

  /// Photo from the camera or the gallery (reduced in the phone), then refresh the child everywhere.
  Future<void> _changePhoto() async {
    final path = await ref.read(mediaPickerProvider).pick(context);
    if (path == null || !mounted) return;
    setState(() => _uploading = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(familyRepositoryProvider).uploadPhoto(widget.player.id, path);
      ref.invalidate(childPhotoProvider(widget.player.id));
      ref.invalidate(childDetailProvider(widget.player.id));
      ref.invalidate(childrenProvider);
      messenger.showSnackBar(const SnackBar(content: Text('Foto actualizada.')));
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(error.toString())));
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final player = widget.player;
    final text = Theme.of(context).textTheme;
    final small = WindowSize.of(context) == WindowSize.small;
    final avatar = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        PlayerAvatar(player: player, size: small ? AppSizes.avatar : AppSizes.avatarLarge),
        TextButton.icon(
          onPressed: _uploading ? null : _changePhoto,
          icon: _uploading
              ? const SizedBox.square(dimension: AppSizes.spinner, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.photo_camera_outlined, size: AppSizes.spinner),
          label: Text(player.hasPhoto ? 'Cambiar foto' : 'Subir foto'),
        ),
      ],
    );
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(player.fullName, style: text.headlineSmall, maxLines: 4, overflow: TextOverflow.ellipsis),
        const SizedBox(height: AppSpace.xs),
        StatusBadge.enrollment(player.enrollmentStatus, Labels.enrollment(player.enrollmentStatus)),
        const SizedBox(height: AppSpace.sm),
        Text(player.category?.name ?? 'Categoría por asignar', style: text.titleSmall),
        Text('Dorsal ${player.jerseyNumber ?? '–'} · ${Labels.position(player.position)}', style: text.bodySmall),
      ],
    );
    return AppCard(
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Narrow card or big text: the photo goes above, so the name keeps the whole width
          final stacked = constraints.maxWidth < 360 || MediaQuery.textScalerOf(context).scale(16) > 20;
          if (stacked) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [avatar, const SizedBox(height: AppSpace.md), info],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [avatar, const SizedBox(width: AppSpace.lg), Expanded(child: info)],
          );
        },
      ),
    );
  }
}

class _ScheduleCard extends StatelessWidget {
  const _ScheduleCard({required this.detail});

  final PlayerDetail detail;

  @override
  Widget build(BuildContext context) {
    final player = detail.player;
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionTitle('Horario y sede'),
          if (detail.schedule.isEmpty)
            Text('El horario aparecerá cuando se asigne la categoría.', style: text.bodySmall),
          for (final slot in detail.schedule)
            Container(
              margin: const EdgeInsets.only(bottom: AppSpace.sm),
              padding: const EdgeInsets.all(AppSpace.md),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Day and hours wrap to two lines on narrow screens or big text instead of overflowing
                  Wrap(
                    spacing: AppSpace.md,
                    runSpacing: AppSpace.xxs,
                    alignment: WrapAlignment.spaceBetween,
                    children: [
                      Text(slot.weekdayName, style: text.titleSmall),
                      Text(
                        '${Formats.time(slot.startTime)} – ${Formats.time(slot.endTime)}',
                        style: text.titleSmall?.copyWith(color: scheme.primary),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpace.xxs),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.place_outlined, size: AppSpace.lg, color: scheme.onSurfaceVariant),
                      const SizedBox(width: AppSpace.xs),
                      Expanded(child: Text(slot.venueName, style: text.bodySmall)),
                    ],
                  ),
                ],
              ),
            ),
          if (detail.schedule.isNotEmpty)
            Text(
              'Entrena en ${Labels.trainingShift(player.trainingShift).toLowerCase()} '
              '(colegio en la ${Labels.schoolShift(player.schoolShift).toLowerCase()}).',
              style: text.bodySmall,
            ),
        ],
      ),
    );
  }
}

class _DataCard extends StatelessWidget {
  const _DataCard({required this.detail});

  final PlayerDetail detail;

  @override
  Widget build(BuildContext context) {
    final player = detail.player;
    final health = detail.health;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionTitle('Datos del deportista'),
          InfoRow(label: 'Documento', value: '${player.documentType} ${player.documentNumber}'),
          InfoRow(label: 'Nacimiento', value: '${Formats.date(player.birthDate)} (${player.age} años)'),
          InfoRow(label: 'Colegio', value: player.schoolName),
          InfoRow(label: 'EPS / RH', value: '${health.eps} · ${health.bloodType ?? '—'}'),
          InfoRow(label: 'Alergias', value: health.allergies ?? 'Ninguna registrada'),
          InfoRow(
            label: 'Contacto de emergencia',
            value: '${health.emergencyName} · ${Formats.phone(health.emergencyPhone)}',
          ),
        ],
      ),
    );
  }
}
