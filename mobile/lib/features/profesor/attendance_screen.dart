import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/labels.dart';
import '../../core/options.dart';
import '../../data/models/player.dart';
import '../../data/models/staff.dart';
import '../../data/repositories/coach_repository.dart';
import '../../ui/components.dart';
import '../../ui/form_fields.dart';
import '../../ui/responsive.dart';
import '../../ui/tokens.dart';
import 'coach_providers.dart';

/// Attendance statuses in the order the coach uses them most.
const attendanceOptions = [
  Option('present', 'Asistió'),
  Option('late', 'Tarde'),
  Option('excused', 'Excusa'),
  Option('absent', 'Faltó'),
];

/// Attendance by date and training: mark everybody present, change the exceptions, save in one request.
class AttendanceScreen extends ConsumerStatefulWidget {
  const AttendanceScreen({super.key, this.today});

  final DateTime? today;

  @override
  ConsumerState<AttendanceScreen> createState() => AttendanceScreenState();
}

class AttendanceScreenState extends ConsumerState<AttendanceScreen> {
  late DateTime day;
  ScheduleItem? session;
  AttendanceSheet? sheet;
  bool loadingSheet = false;
  bool saving = false;
  String? error;

  @override
  void initState() {
    super.initState();
    final now = widget.today ?? DateTime.now();
    day = DateTime(now.year, now.month, now.day);
  }

  Future<void> openSession(ScheduleItem item) async {
    setState(() {
      session = item;
      sheet = null;
      loadingSheet = true;
      error = null;
    });
    try {
      final loaded = await ref.read(coachRepositoryProvider).sheet(item.sessionId, day);
      if (mounted) setState(() => sheet = loaded);
    } catch (failure) {
      if (mounted) setState(() => error = failure.toString());
    } finally {
      if (mounted) setState(() => loadingSheet = false);
    }
  }

  void markAll(String status) => setState(() {
        for (final row in sheet?.rows ?? const <AttendanceRow>[]) {
          row.status = status;
        }
      });

  Future<void> save() async {
    final current = sheet;
    if (current == null || saving) return;
    if (current.records().isEmpty) {
      setState(() => error = 'Marca al menos a un deportista.');
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    try {
      final saved = await ref.read(coachRepositoryProvider).saveSheet(current);
      if (!mounted) return;
      setState(() => sheet = saved);
      messenger.showSnackBar(SnackBar(content: Text('Asistencia guardada (${saved.rows.length} deportistas).')));
    } catch (failure) {
      if (mounted) setState(() => error = failure.toString());
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final sessions = ref.watch(coachSessionsProvider(day));
    final now = widget.today ?? DateTime.now();
    return Scaffold(
      appBar: AppBar(title: const Text('Asistencia')),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(coachSessionsProvider(day).future),
        child: PageList(
          children: [
            DateField(
              label: 'Fecha del entrenamiento',
              value: day,
              firstDate: DateTime(now.year - 1),
              lastDate: DateTime(now.year, now.month, now.day),
              onChanged: (value) => setState(() {
                day = value;
                session = null;
                sheet = null;
              }),
            ),
            const SizedBox(height: AppSpace.lg),
            sessions.when(
              loading: () => const SkeletonList(items: 2),
              error: (failure, _) => ErrorState(message: failure.toString(), onRetry: () => ref.invalidate(coachSessionsProvider(day))),
              data: (list) => list.isEmpty
                  ? EmptyState(message: 'No tienes entrenamientos el ${Formats.date(day)}.', icon: Icons.event_busy)
                  : Wrap(
                      spacing: AppSpace.sm,
                      runSpacing: AppSpace.sm,
                      children: [
                        for (final item in list)
                          ChoiceChip(
                            selected: session?.sessionId == item.sessionId,
                            onSelected: (_) => openSession(item),
                            label: Text(
                              '${item.categoryName} · ${Formats.time(item.startTime)} · ${item.venueName}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                    ),
            ),
            if (error != null) ...[const SizedBox(height: AppSpace.lg), NoticeBox(message: error!)],
            if (loadingSheet) ...[const SizedBox(height: AppSpace.lg), const SkeletonList(items: 3)],
            if (sheet != null) ...[
              const SizedBox(height: AppSpace.lg),
              Text(sheet!.categoryName, style: text.titleLarge),
              Text(
                sheet!.rows.isEmpty
                    ? 'No hay deportistas aprobados de esta jornada.'
                    : '${sheet!.rows.length} deportistas · ${sheet!.pending} sin marcar',
                style: text.bodySmall,
              ),
              const SizedBox(height: AppSpace.md),
              if (sheet!.rows.isNotEmpty)
                SecondaryButton(label: 'Marcar a todos presentes', icon: Icons.done_all, onPressed: () => markAll('present')),
              const SizedBox(height: AppSpace.md),
              for (final row in sheet!.rows) ...[
                AttendanceRowCard(row: row, onChanged: (status) => setState(() => row.status = status)),
                const SizedBox(height: AppSpace.sm),
              ],
              if (sheet!.rows.isNotEmpty) ...[
                const SizedBox(height: AppSpace.md),
                PrimaryButton(label: saving ? 'Guardando…' : 'Guardar asistencia', busy: saving, onPressed: save),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class AttendanceRowCard extends StatelessWidget {
  const AttendanceRowCard({super.key, required this.row, required this.onChanged});

  final AttendanceRow row;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return AppCard(
      padding: const EdgeInsets.all(AppSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (row.jerseyNumber != null) ...[
                StatusBadge(label: '#${row.jerseyNumber}', kind: BadgeKind.neutral),
                const SizedBox(width: AppSpace.sm),
              ],
              Expanded(child: Text(row.playerName, style: text.titleSmall)),
            ],
          ),
          const SizedBox(height: AppSpace.sm),
          Wrap(
            spacing: AppSpace.xs,
            runSpacing: AppSpace.xs,
            children: [
              for (final option in attendanceOptions)
                ChoiceChip(
                  label: Text(option.label),
                  selected: row.status == option.value,
                  onSelected: (_) => onChanged(option.value),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
