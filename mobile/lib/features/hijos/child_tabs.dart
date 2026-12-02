import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config.dart';
import '../../core/labels.dart';
import '../../core/links.dart';
import 'report_payment_sheet.dart';
import '../../data/models/player.dart';
import '../../data/models/tracking.dart';
import '../../ui/components.dart';
import '../../ui/responsive.dart';
import '../../ui/theme.dart';
import '../../ui/tokens.dart';
import 'children_providers.dart';

/// Shared shell of a tab: skeleton while loading, error with "Reintentar", pull to refresh, responsive page.
class _AsyncTab<T> extends StatelessWidget {
  const _AsyncTab({required this.value, required this.onRefresh, required this.builder});

  final AsyncValue<T> value;
  final Future<void> Function() onRefresh;
  final List<Widget> Function(T data) builder;

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: value.when(
        loading: () => const PageList(children: [SkeletonList(items: 2)]),
        error: (error, _) => PageList(children: [ErrorState(message: error.toString(), onRetry: onRefresh)]),
        data: (data) => PageList(children: builder(data)),
      ),
    );
  }
}

const _gap = SizedBox(height: AppSpace.md);

/// Tone of an attendance status for its badge.
BadgeKind attendanceKind(String status) => switch (status) {
      'present' => BadgeKind.success,
      'late' || 'excused' => BadgeKind.warning,
      'absent' => BadgeKind.danger,
      _ => BadgeKind.neutral,
    };

// ---------------------------------------------------------------- attendance

class AttendanceTab extends ConsumerWidget {
  const AttendanceTab({super.key, required this.playerId});

  final int playerId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return _AsyncTab<AttendanceSummary>(
      value: ref.watch(attendanceProvider(playerId)),
      onRefresh: () => ref.refresh(attendanceProvider(playerId).future),
      builder: (summary) => [
        AppCard(
          child: Wrap(
            spacing: AppSpace.lg,
            runSpacing: AppSpace.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('${summary.rate.round()} %', style: text.displaySmall?.copyWith(color: scheme.primary)),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: AppSizes.formWidth),
                child: Text(
                  'Asistió a ${summary.present + summary.late} de ${summary.total} entrenamientos '
                  '(${summary.absent} faltas, ${summary.excused} con excusa).',
                ),
              ),
            ],
          ),
        ),
        _gap,
        if (summary.records.isEmpty) const EmptyState(message: 'Todavía no hay asistencia registrada.', icon: Icons.event_available),
        for (final record in summary.records) ...[
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.lg, vertical: AppSpace.md),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(Formats.date(record.date), style: text.titleSmall),
                      Text('${Formats.time(record.startTime)} · ${record.venueName}', style: text.bodySmall),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpace.sm),
                StatusBadge(label: Labels.attendance(record.status), kind: attendanceKind(record.status)),
              ],
            ),
          ),
          const SizedBox(height: AppSpace.sm),
        ],
      ],
    );
  }
}

// ---------------------------------------------------------------- payments

/// Something the family can pay and send the receipt for.
class ProofOption {
  const ProofOption(this.label, this.amount);

  final String label;
  final int amount;
}

/// Pending items of the account: unpaid enrollment, then overdue or due months; the current month as fallback.
List<ProofOption> proofOptions(AccountStatus account, Player player, int enrollmentFee, {DateTime? today}) {
  final options = <ProofOption>[
    if (!account.enrollmentPaid) ProofOption('Inscripción', enrollmentFee),
    for (final m in account.months)
      if (m.isPending) ProofOption('${m.monthName} ${m.year}', player.monthlyFee),
  ];
  if (options.isEmpty && player.isApproved) {
    final now = today ?? DateTime.now();
    final current = account.months.where((m) => m.year == now.year && m.month == now.month);
    final label = current.isEmpty ? 'Mensualidad ${now.month}/${now.year}' : '${current.first.monthName} ${now.year}';
    options.add(ProofOption(label, player.monthlyFee));
  }
  return options;
}

/// Background of a month chip in the payments tab.
Color? monthColor(BuildContext context, String status) {
  final palette = ClubPalette.of(context);
  return switch (status) {
    'paid' => palette.successContainer,
    'overdue' => palette.dangerContainer,
    'in_review' || 'due' => palette.warningContainer,
    _ => null,
  };
}

class PaymentsTab extends ConsumerStatefulWidget {
  const PaymentsTab({super.key, required this.player});

  final Player player;

  @override
  ConsumerState<PaymentsTab> createState() => _PaymentsTabState();
}

class _PaymentsTabState extends ConsumerState<PaymentsTab> {
  int _selected = 0;

  Future<void> _sendProof(ProofOption? option, ClubInfo? club) async {
    final text = option == null
        ? 'Comprobante de ${widget.player.fullName}'
        : Links.receiptText(widget.player.fullName, option.label, option.amount);
    final opened = await Links.open(Links.whatsapp(club?.whatsapp ?? AppConfig.whatsapp, text));
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No pudimos abrir WhatsApp.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final player = widget.player;
    final club = ref.watch(clubProvider).valueOrNull;
    final text = Theme.of(context).textTheme;
    final palette = ClubPalette.of(context);
    return _AsyncTab<AccountStatus>(
      value: ref.watch(accountProvider(player.id)),
      onRefresh: () => ref.refresh(accountProvider(player.id).future),
      builder: (account) {
        final options = proofOptions(account, player, club?.enrollmentFee ?? 0);
        final index = options.isEmpty ? 0 : _selected.clamp(0, options.length - 1);
        final selected = options.isEmpty ? null : options[index];
        final summary = AppCard(
          color: account.isUpToDate ? palette.successContainer : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: AppSpace.sm,
                runSpacing: AppSpace.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    account.isUpToDate ? 'Al día' : (player.isApproved ? 'Pendiente de pago' : 'Inscripción en revisión'),
                    style: text.headlineSmall,
                  ),
                  if (player.isApproved) StatusBadge.account(upToDate: account.isUpToDate),
                ],
              ),
              if (account.amountDue > 0)
                Text('Debe ${Formats.cop(account.amountDue)}'
                    '${account.overdueMonths > 0 ? ' (${account.overdueMonths} mes(es) vencido(s))' : ''}'),
              const SizedBox(height: AppSpace.sm),
              Text(_howToPay(club), style: text.bodySmall),
            ],
          ),
        );
        final proof = AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('¿Ya pagaste?', style: text.titleLarge),
              const SizedBox(height: AppSpace.xs),
              Text('Se abre el chat del club con el mensaje escrito. Adjunta la foto del comprobante y envía.',
                  style: text.bodySmall),
              const SizedBox(height: AppSpace.md),
              if (options.length > 1)
                InputDecorator(
                  decoration: const InputDecoration(labelText: '¿Qué pagaste?'),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<int>(
                      isExpanded: true,
                      isDense: true,
                      value: index,
                      items: [
                        for (var i = 0; i < options.length; i++)
                          DropdownMenuItem(
                            value: i,
                            child: Text('${options[i].label} – ${Formats.cop(options[i].amount)}',
                                maxLines: 1, overflow: TextOverflow.ellipsis),
                          ),
                      ],
                      onChanged: (value) => setState(() => _selected = value ?? 0),
                    ),
                  ),
                )
              else if (selected != null)
                Text('${selected.label} – ${Formats.cop(selected.amount)}', style: text.titleSmall),
              const SizedBox(height: AppSpace.md),
              WhatsAppButton(label: 'Enviar comprobante por WhatsApp', onPressed: () => _sendProof(selected, club)),
              const SizedBox(height: AppSpace.sm),
              SecondaryButton(
                label: 'O súbelo aquí con una foto',
                icon: Icons.upload_file_outlined,
                onPressed: () => showReportPaymentSheet(context, player, account, club),
              ),
            ],
          ),
        );
        return [
          if (WindowSize.of(context).isExpanded)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [Expanded(child: summary), const SizedBox(width: AppSpace.lg), Expanded(child: proof)],
            )
          else ...[summary, _gap, proof],
          const SizedBox(height: AppSpace.lg),
          const SectionTitle('Meses'),
          Wrap(
            spacing: AppSpace.sm,
            runSpacing: AppSpace.sm,
            children: [
              for (final m in account.months.where((m) => m.status != 'not_enrolled'))
                Chip(
                  label: Text('${m.monthName.substring(0, 3)} · ${Labels.month(m.status)}'),
                  backgroundColor: monthColor(context, m.status),
                ),
            ],
          ),
          const SizedBox(height: AppSpace.lg),
          const SectionTitle('Pagos registrados'),
          if (account.payments.isEmpty)
            const EmptyState(message: 'Todavía no hay pagos registrados.', icon: Icons.receipt_long_outlined),
          for (final payment in account.payments) ...[
            AppCard(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.lg, vertical: AppSpace.md),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${Labels.concept(payment.concept)}'
                          '${payment.periodMonth != null ? ' ${payment.periodMonth}/${payment.periodYear}' : ''}'
                          ' · ${Formats.cop(payment.amount)}',
                          style: text.titleSmall,
                        ),
                        Text('${Labels.method(payment.method)} · ${Formats.date(payment.paidOn)}', style: text.bodySmall),
                        if (payment.rejectionReason != null)
                          Text('Motivo: ${payment.rejectionReason}', style: text.bodySmall?.copyWith(color: palette.danger)),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpace.sm),
                  StatusBadge(
                    label: Labels.payment(payment.status),
                    kind: switch (payment.status) {
                      'verified' => BadgeKind.success,
                      'rejected' => BadgeKind.danger,
                      _ => BadgeKind.warning,
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpace.sm),
          ],
        ];
      },
    );
  }

  String _howToPay(ClubInfo? club) {
    if (club == null) return 'Pregunta los datos de pago por WhatsApp.';
    final nequi = club.nequiNumber != null
        ? 'Nequi ${Formats.phone(club.nequiNumber!)}${club.nequiHolder != null ? ' a nombre de ${club.nequiHolder}' : ''}, o '
        : '${club.paymentContactMessage ?? 'Pregunta los datos de pago por WhatsApp'}. También ';
    return '${nequi}en efectivo en el entrenamiento. La mensualidad vence el día ${club.dueDay}.';
  }
}

// ---------------------------------------------------------------- coach notes

class NotesTab extends ConsumerWidget {
  const NotesTab({super.key, required this.playerId});

  final int playerId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    return _AsyncTab<List<CoachNote>>(
      value: ref.watch(notesProvider(playerId)),
      onRefresh: () => ref.refresh(notesProvider(playerId).future),
      builder: (notes) => [
        if (notes.isEmpty)
          const EmptyState(message: 'El profesor todavía no ha escrito observaciones.', icon: Icons.sports_soccer),
        for (final note in notes) ...[
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(Formats.date(note.date), style: text.bodySmall),
                const SizedBox(height: AppSpace.xs),
                Text(note.content),
              ],
            ),
          ),
          _gap,
        ],
      ],
    );
  }
}
