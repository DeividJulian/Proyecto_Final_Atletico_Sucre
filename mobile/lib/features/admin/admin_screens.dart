import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/labels.dart';
import '../../core/server_status.dart';
import '../../data/models/player.dart';
import '../../data/models/staff.dart';
import '../../data/repositories/admin_repository.dart';
import '../../ui/components.dart';
import '../../ui/form_fields.dart';
import '../../ui/responsive.dart';
import '../../ui/tokens.dart';
import '../auth/auth_controller.dart';
import 'admin_widgets.dart';

final adminStatsProvider = FutureProvider.autoDispose<Json>((ref) async {
  await ref.read(serverStatusProvider.notifier).ensureAwake();
  return ref.read(adminRepositoryProvider).stats();
});

final adminEnrollmentsProvider = FutureProvider.autoDispose.family<List<Player>, String>((ref, status) async {
  await ref.read(serverStatusProvider.notifier).ensureAwake();
  return ref.read(adminRepositoryProvider).enrollments(status);
});

final adminCategoriesProvider = FutureProvider.autoDispose<List<CategoryItem>>((ref) {
  return ref.read(adminRepositoryProvider).categories();
});

final adminRemindersProvider = FutureProvider.autoDispose<List<Json>>((ref) async {
  await ref.read(serverStatusProvider.notifier).ensureAwake();
  return ref.read(adminRepositoryProvider).reminders();
});

final adminRiskProvider = FutureProvider.autoDispose<Json>((ref) async {
  await ref.read(serverStatusProvider.notifier).ensureAwake();
  return ref.read(adminRepositoryProvider).risk();
});

// ---------------------------------------------------------------- dashboard

class AdminDashboardScreen extends ConsumerWidget {
  const AdminDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(adminStatsProvider);
    final user = ref.watch(authControllerProvider).valueOrNull;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Resumen')),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(adminStatsProvider.future),
        child: PageList(
          maxWidth: AppSizes.wideContentWidth,
          children: [
            Text('Hola, ${user?.firstName ?? ''}', style: text.headlineMedium),
            const SizedBox(height: AppSpace.lg),
            stats.when(
              loading: () => const SkeletonList(),
              error: (error, _) => ErrorState(message: error.toString(), onRetry: () => ref.invalidate(adminStatsProvider)),
              data: (s) {
                final rate = (s['attendance_rate_30_days'] as num).toDouble();
                final tiles = [
                  StatTile(value: '${s['players_pending']}', label: 'Inscripciones pendientes', highlight: (s['players_pending'] as int) > 0),
                  StatTile(value: '${s['payments_to_verify']}', label: 'Pagos por verificar', highlight: (s['payments_to_verify'] as int) > 0),
                  StatTile(value: '${s['players_approved']}', label: 'Deportistas aprobados'),
                  StatTile(value: '${s['players_overdue']}', label: 'En mora'),
                  StatTile(value: Formats.cop(s['revenue_this_month'] as int), label: 'Recaudado este mes'),
                  StatTile(value: '${rate.round()} %', label: 'Asistencia (30 días)'),
                ];
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final columns = constraints.maxWidth >= Breakpoints.medium ? 3 : 2;
                        final width = (constraints.maxWidth - AppSpace.md * (columns - 1)) / columns;
                        return Wrap(
                          spacing: AppSpace.md,
                          runSpacing: AppSpace.md,
                          children: [for (final t in tiles) SizedBox(width: width, child: t)],
                        );
                      },
                    ),
                    const SizedBox(height: AppSpace.lg),
                    AppCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const SectionTitle('Deportistas por categoría'),
                          for (final c in (s['by_category'] as List<dynamic>).cast<Json>())
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: AppSpace.xs),
                              child: Row(
                                children: [
                                  Expanded(child: Text('${c['category_name']}')),
                                  Text('${c['players']}', style: text.titleSmall),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- enrollments

class EnrollmentsScreen extends ConsumerStatefulWidget {
  const EnrollmentsScreen({super.key});

  @override
  ConsumerState<EnrollmentsScreen> createState() => _EnrollmentsScreenState();
}

class _EnrollmentsScreenState extends ConsumerState<EnrollmentsScreen> {
  static const filters = {'pending': 'Pendientes', 'approved': 'Aprobadas', 'rejected': 'Rechazadas', 'inactive': 'Inactivas'};
  String _status = 'pending';

  /// Players decided in this visit whose WhatsApp notice is ready.
  final Map<int, String> _notices = {};

  Future<void> _prepareNotice(Player player) async {
    try {
      final url = await ref.read(adminRepositoryProvider).enrollmentWhatsApp(player.id);
      if (mounted) setState(() => _notices[player.id] = url);
    } catch (_) {}
  }

  Future<void> _approve(Player player) async {
    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => _ApproveSheet(player: player),
    );
    if (result == true) {
      ref.invalidate(adminEnrollmentsProvider(_status));
      ref.invalidate(adminStatsProvider);
      await _prepareNotice(player);
    }
  }

  Future<void> _reject(Player player) async {
    final reason = await askReason(context, title: 'Rechazar la inscripción de ${player.firstNames}');
    if (reason == null || !mounted) return;
    try {
      await ref.read(adminRepositoryProvider).reject(player.id, reason);
      ref.invalidate(adminEnrollmentsProvider(_status));
      await _prepareNotice(player);
    } catch (error) {
      if (mounted) showMessage(context, error.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = ref.watch(adminEnrollmentsProvider(_status));
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Inscripciones')),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(adminEnrollmentsProvider(_status).future),
        child: PageList(
          maxWidth: AppSizes.wideContentWidth,
          children: [
            Wrap(
              spacing: AppSpace.sm,
              runSpacing: AppSpace.sm,
              children: [
                for (final entry in filters.entries)
                  ChoiceChip(
                    label: Text(entry.value),
                    selected: _status == entry.key,
                    onSelected: (_) => setState(() => _status = entry.key),
                  ),
              ],
            ),
            if (_notices.isNotEmpty) ...[
              const SizedBox(height: AppSpace.lg),
              const NoticeBox(kind: BadgeKind.success, message: 'Avisos listos: se abre el chat del acudiente con el mensaje escrito.'),
            ],
            const SizedBox(height: AppSpace.lg),
            list.when(
              loading: () => const SkeletonList(),
              error: (error, _) => ErrorState(message: error.toString(), onRetry: () => ref.invalidate(adminEnrollmentsProvider(_status))),
              data: (players) {
                final decided = _notices.keys.toSet();
                if (players.isEmpty && decided.isEmpty) {
                  return EmptyState(message: _status == 'pending' ? 'No hay inscripciones pendientes. ¡Todo al día!' : 'No hay inscripciones en este estado.');
                }
                return ResponsiveGrid(
                  children: [
                    for (final p in players)
                      AppCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(p.fullName, style: text.titleMedium),
                            Text('${p.documentType} ${p.documentNumber} · ${p.age} años · ${p.category?.name ?? 'Sin categoría'}'
                                '${p.jerseyNumber != null ? ' · #${p.jerseyNumber}' : ''}', style: text.bodySmall),
                            const SizedBox(height: AppSpace.sm),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: StatusBadge.enrollment(p.enrollmentStatus, Labels.enrollment(p.enrollmentStatus)),
                            ),
                            if (p.rejectionReason != null) Text('Motivo: ${p.rejectionReason}', style: text.bodySmall),
                            const SizedBox(height: AppSpace.md),
                            if (p.enrollmentStatus == 'pending') ...[
                              PrimaryButton(label: 'Aprobar', icon: Icons.check, onPressed: () => _approve(p)),
                              const SizedBox(height: AppSpace.sm),
                              SecondaryButton(label: 'Rechazar', onPressed: () => _reject(p)),
                            ] else
                              WhatsAppButton(
                                label: 'Avisar por WhatsApp',
                                onPressed: () async {
                                  final url = _notices[p.id] ?? await ref.read(adminRepositoryProvider).enrollmentWhatsApp(p.id);
                                  if (context.mounted) await openWhatsApp(context, url);
                                },
                              ),
                          ],
                        ),
                      ),
                    for (final id in decided.where((id) => !players.any((p) => p.id == id)))
                      AppCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text('Decisión guardada', style: text.titleSmall),
                            const SizedBox(height: AppSpace.sm),
                            WhatsAppButton(label: 'Avisar por WhatsApp', onPressed: () => openWhatsApp(context, _notices[id]!)),
                          ],
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _ApproveSheet extends ConsumerStatefulWidget {
  const _ApproveSheet({required this.player});

  final Player player;

  @override
  ConsumerState<_ApproveSheet> createState() => _ApproveSheetState();
}

class _ApproveSheetState extends ConsumerState<_ApproveSheet> {
  late int? _category = widget.player.category?.id;
  late String _fee = '${widget.player.monthlyFee}';
  bool _saving = false;
  String? _error;

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(adminRepositoryProvider).approve(widget.player.id, categoryId: _category, monthlyFee: int.tryParse(_fee));
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final categories = ref.watch(adminCategoriesProvider).valueOrNull ?? const <CategoryItem>[];
    final insets = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(AppSpace.lg, 0, AppSpace.lg, AppSpace.lg + insets),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Aprobar a ${widget.player.fullName}', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: AppSpace.md),
            if (_error != null) ...[NoticeBox(message: _error!), const SizedBox(height: AppSpace.md)],
            SelectField<int>(
              label: 'Categoría',
              items: [for (final c in categories) DropdownMenuItem(value: c.id, child: Text(c.name))],
              value: _category,
              onChanged: (v) => _category = v,
            ),
            const SizedBox(height: AppSpace.md),
            TextFormField(
              initialValue: _fee,
              keyboardType: TextInputType.number,
              onChanged: (v) => _fee = v,
              decoration: const InputDecoration(labelText: 'Mensualidad (COP)'),
            ),
            const SizedBox(height: AppSpace.lg),
            PrimaryButton(label: _saving ? 'Aprobando…' : 'Aprobar inscripción', busy: _saving, onPressed: _save),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- reminders

class RemindersScreen extends ConsumerStatefulWidget {
  const RemindersScreen({super.key});

  @override
  ConsumerState<RemindersScreen> createState() => _RemindersScreenState();
}

class _RemindersScreenState extends ConsumerState<RemindersScreen> {
  static const kinds = {'overdue': 'Vencida', 'rejected': 'Comprobante rechazado', 'upcoming': 'Por vencer'};
  final Set<String> _sentNow = {};

  Future<void> _send(Json r) async {
    await openWhatsApp(context, r['whatsapp_url'] as String);
    final key = r['key'] as String;
    if (r['sent_today'] == true || _sentNow.contains(key)) return;
    setState(() => _sentNow.add(key));
    try {
      await ref.read(adminRepositoryProvider).markReminderSent(key);
    } catch (error) {
      if (mounted) {
        setState(() => _sentNow.remove(key));
        showMessage(context, error.toString());
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = ref.watch(adminRemindersProvider);
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Recordatorios')),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(adminRemindersProvider.future),
        child: PageList(
          maxWidth: AppSizes.wideContentWidth,
          children: [
            Text('Mensualidades por vencer (3 días antes), vencidas y comprobantes rechazados. El botón abre el chat del '
                'acudiente con el mensaje escrito y lo marca como enviado hoy.', style: text.bodySmall),
            const SizedBox(height: AppSpace.lg),
            items.when(
              loading: () => const SkeletonList(),
              error: (error, _) => ErrorState(message: error.toString(), onRetry: () => ref.invalidate(adminRemindersProvider)),
              data: (list) => list.isEmpty
                  ? const EmptyState(message: '¡Todo al día! No hay recordatorios para enviar hoy.', icon: Icons.task_alt)
                  : ResponsiveGrid(
                      children: [
                        for (final r in list)
                          Builder(builder: (context) {
                            final sent = r['sent_today'] == true || _sentNow.contains(r['key']);
                            final kind = r['kind'] as String;
                            return AppCard(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Align(
                                    alignment: Alignment.centerLeft,
                                    child: StatusBadge(
                                      label: kinds[kind] ?? kind,
                                      kind: kind == 'overdue' ? BadgeKind.danger : (kind == 'rejected' ? BadgeKind.warning : BadgeKind.neutral),
                                    ),
                                  ),
                                  const SizedBox(height: AppSpace.sm),
                                  Text('${r['guardian_name']}', style: text.titleSmall),
                                  Text('${Formats.phone('${r['guardian_phone']}')} · ${r['player_name']}', style: text.bodySmall),
                                  const SizedBox(height: AppSpace.xs),
                                  Text('${r['period_label']} · ${Formats.cop(r['amount'] as int)} · ${r['detail']}'),
                                  const SizedBox(height: AppSpace.md),
                                  if (sent) ...[
                                    const StatusBadge(label: '✓ Enviado hoy', kind: BadgeKind.success),
                                    const SizedBox(height: AppSpace.sm),
                                    SecondaryButton(label: 'Enviar otra vez', onPressed: () => _send(r)),
                                  ] else
                                    WhatsAppButton(label: 'Enviar por WhatsApp', onPressed: () => _send(r)),
                                ],
                              ),
                            );
                          }),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- risk

class RiskScreen extends ConsumerStatefulWidget {
  const RiskScreen({super.key});

  @override
  ConsumerState<RiskScreen> createState() => _RiskScreenState();
}

class _RiskScreenState extends ConsumerState<RiskScreen> {
  static const levels = {'high': 'Riesgo alto', 'medium': 'Riesgo medio', 'low': 'Riesgo bajo'};
  String? _level;

  @override
  Widget build(BuildContext context) {
    final report = ref.watch(adminRiskProvider);
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Riesgo de deserción')),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(adminRiskProvider.future),
        child: PageList(
          maxWidth: AppSizes.wideContentWidth,
          children: [
            report.when(
              loading: () => const SkeletonList(),
              error: (error, _) => ErrorState(message: error.toString(), onRetry: () => ref.invalidate(adminRiskProvider)),
              data: (r) {
                final counts = r['counts'] as Json;
                final players = (r['players'] as List<dynamic>).cast<Json>().where((p) => _level == null || p['level'] == _level).toList();
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    NoticeBox(kind: BadgeKind.warning, message: '${(r['model'] as Json)['note']}'),
                    const SizedBox(height: AppSpace.lg),
                    Wrap(
                      spacing: AppSpace.sm,
                      runSpacing: AppSpace.sm,
                      children: [
                        for (final entry in levels.entries)
                          ChoiceChip(
                            label: Text('${entry.value} (${counts[entry.key]})'),
                            selected: _level == entry.key,
                            onSelected: (_) => setState(() => _level = _level == entry.key ? null : entry.key),
                          ),
                      ],
                    ),
                    const SizedBox(height: AppSpace.lg),
                    if (players.isEmpty) const EmptyState(message: 'No hay deportistas con este filtro.'),
                    ResponsiveGrid(
                      children: [
                        for (final p in players)
                          AppCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    Expanded(child: Text('${p['player_name']}', style: text.titleSmall)),
                                    StatusBadge(
                                      label: '${((p['probability'] as num) * 100).round()} %',
                                      kind: switch (p['level']) { 'high' => BadgeKind.danger, 'medium' => BadgeKind.warning, _ => BadgeKind.success },
                                    ),
                                  ],
                                ),
                                Text('${p['category_name'] ?? 'Sin categoría'} · ${p['guardian_name']}', style: text.bodySmall),
                                const SizedBox(height: AppSpace.sm),
                                for (final f in (p['factors'] as List<dynamic>).cast<Json>()) Text('• ${f['detail']}'),
                                const SizedBox(height: AppSpace.md),
                                WhatsAppButton(label: 'Escribir al acudiente', onPressed: () => openWhatsApp(context, p['whatsapp_url'] as String)),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- "Más"

class AdminMoreScreen extends StatelessWidget {
  const AdminMoreScreen({super.key});

  static const entries = [
    (icon: Icons.person_search_outlined, label: 'Deportistas', path: '/admin/mas/deportistas'),
    (icon: Icons.trending_down, label: 'Riesgo de deserción', path: '/admin/mas/riesgo'),
    (icon: Icons.sports_outlined, label: 'Profesores', path: '/admin/mas/profesores'),
    (icon: Icons.category_outlined, label: 'Categorías, sedes y horarios', path: '/admin/mas/catalogo'),
    (icon: Icons.article_outlined, label: 'Noticias', path: '/admin/mas/noticias'),
    (icon: Icons.add_a_photo_outlined, label: 'Galería: subir fotos', path: '/admin/mas/galeria'),
    (icon: Icons.campaign_outlined, label: 'Avisos', path: '/admin/mas/avisos'),
    (icon: Icons.settings_outlined, label: 'Ajustes y app', path: '/admin/mas/ajustes'),
    (icon: Icons.fact_check_outlined, label: 'Tomar asistencia', path: '/admin/mas/asistencia'),
    (icon: Icons.person_outline, label: 'Mi cuenta', path: '/admin/mas/cuenta'),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Más')),
      body: PageList(
        maxWidth: AppSizes.formWidth,
        children: [
          for (final e in entries) ...[
            AppCard(
              padding: EdgeInsets.zero,
              child: ListTile(
                leading: Icon(e.icon),
                title: Text(e.label),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push(e.path),
              ),
            ),
            const SizedBox(height: AppSpace.sm),
          ],
        ],
      ),
    );
  }
}
