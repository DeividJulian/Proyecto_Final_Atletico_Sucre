import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config.dart';
import '../../core/labels.dart';
import '../../core/links.dart';
import '../../core/theme.dart';
import '../../data/models/player.dart';
import '../../data/models/tracking.dart';
import '../../shared/widgets.dart';
import 'children_providers.dart';

/// Shared shell of a tab: loading, error with retry, pull to refresh.
class _AsyncTab<T> extends StatelessWidget {
  const _AsyncTab({required this.value, required this.onRefresh, required this.builder});

  final AsyncValue<T> value;
  final Future<void> Function() onRefresh;
  final List<Widget> Function(T data) builder;

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      color: ClubColors.red,
      onRefresh: onRefresh,
      child: value.when(
        loading: () => const Center(child: CircularProgressIndicator(color: ClubColors.red)),
        error: (error, _) => ListView(children: [
          const SizedBox(height: 60),
          ErrorView(message: error.toString(), onRetry: onRefresh),
        ]),
        data: (data) => ListView(padding: const EdgeInsets.all(16), children: builder(data)),
      ),
    );
  }
}

// ---------------------------------------------------------------- attendance

class AttendanceTab extends ConsumerWidget {
  const AttendanceTab({super.key, required this.playerId});

  final int playerId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _AsyncTab<AttendanceSummary>(
      value: ref.watch(attendanceProvider(playerId)),
      onRefresh: () => ref.refresh(attendanceProvider(playerId).future),
      builder: (summary) => [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Text('${summary.rate.round()} %',
                    style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w900, color: ClubColors.red)),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    'Asistió a ${summary.present + summary.late} de ${summary.total} entrenamientos '
                    '(${summary.absent} faltas, ${summary.excused} con excusa).',
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (summary.records.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Text('Todavía no hay asistencia registrada.', textAlign: TextAlign.center),
            ),
          ),
        for (final record in summary.records)
          Card(
            child: ListTile(
              title: Text(Formats.date(record.date)),
              subtitle: Text('${Formats.time(record.startTime)} · ${record.venueName}'),
              trailing: StatusPill(text: Labels.attendance(record.status), tone: attendanceTone(record.status)),
            ),
          ),
      ],
    );
  }
}

String attendanceTone(String status) => switch (status) {
      'present' => 'ok',
      'late' || 'excused' => 'warn',
      'absent' => 'bad',
      _ => 'neutral',
    };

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
    return _AsyncTab<AccountStatus>(
      value: ref.watch(accountProvider(player.id)),
      onRefresh: () => ref.refresh(accountProvider(player.id).future),
      builder: (account) {
        final options = proofOptions(account, player, club?.enrollmentFee ?? 0);
        final selected = options.isEmpty ? null : options[_selected.clamp(0, options.length - 1)];
        return [
          Card(
            color: account.isUpToDate ? ClubColors.successSoft : null,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    account.isUpToDate ? 'Al día ✓' : (player.isApproved ? 'Pendiente de pago' : 'Inscripción en revisión'),
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
                  ),
                  if (account.amountDue > 0)
                    Text('Debe ${Formats.cop(account.amountDue)}'
                        '${account.overdueMonths > 0 ? ' (${account.overdueMonths} mes(es) vencido(s))' : ''}'),
                  const SizedBox(height: 8),
                  Text(_howToPay(club), style: const TextStyle(color: ClubColors.gray)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('¿Ya pagaste?', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                  const Text('Se abre el chat del club con el mensaje escrito. Adjunta la foto del comprobante y envía.',
                      style: TextStyle(color: ClubColors.gray)),
                  const SizedBox(height: 12),
                  if (options.length > 1)
                    InputDecorator(
                      decoration: const InputDecoration(labelText: '¿Qué pagaste?'),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<int>(
                          isExpanded: true,
                          isDense: true,
                          value: _selected.clamp(0, options.length - 1),
                          items: [
                            for (var i = 0; i < options.length; i++)
                              DropdownMenuItem(
                                value: i,
                                child: Text('${options[i].label} – ${Formats.cop(options[i].amount)}'),
                              ),
                          ],
                          onChanged: (value) => setState(() => _selected = value ?? 0),
                        ),
                      ),
                    )
                  else if (selected != null)
                    Text('${selected.label} – ${Formats.cop(selected.amount)}',
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 12),
                  WhatsAppButton(label: 'Enviar comprobante por WhatsApp', onPressed: () => _sendProof(selected, club)),
                  const SizedBox(height: 6),
                  TextButton(
                    onPressed: () => Links.open(Links.web('/padre/hijos/${player.id}')),
                    child: const Text('O súbelo en la página web'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          const Text('MESES', style: TextStyle(fontWeight: FontWeight.w900)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final m in account.months.where((m) => m.status != 'not_enrolled'))
                Chip(
                  label: Text('${m.monthName.substring(0, 3)} · ${Labels.month(m.status)}'),
                  backgroundColor: switch (m.status) {
                    'paid' => ClubColors.successSoft,
                    'overdue' => ClubColors.redSoft,
                    'in_review' || 'due' => ClubColors.goldSoft,
                    _ => null,
                  },
                ),
            ],
          ),
          const SizedBox(height: 16),
          const Text('PAGOS REGISTRADOS', style: TextStyle(fontWeight: FontWeight.w900)),
          if (account.payments.isEmpty)
            const Padding(padding: EdgeInsets.only(top: 8), child: Text('Todavía no hay pagos registrados.')),
          for (final payment in account.payments)
            Card(
              child: ListTile(
                title: Text('${Labels.concept(payment.concept)}'
                    '${payment.periodMonth != null ? ' ${payment.periodMonth}/${payment.periodYear}' : ''}'
                    ' · ${Formats.cop(payment.amount)}'),
                subtitle: Text('${Labels.method(payment.method)} · ${Formats.date(payment.paidOn)}'
                    '${payment.rejectionReason != null ? '\nMotivo: ${payment.rejectionReason}' : ''}'),
                trailing: StatusPill(
                  text: Labels.payment(payment.status),
                  tone: switch (payment.status) { 'verified' => 'ok', 'rejected' => 'bad', _ => 'warn' },
                ),
              ),
            ),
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
    return _AsyncTab<List<CoachNote>>(
      value: ref.watch(notesProvider(playerId)),
      onRefresh: () => ref.refresh(notesProvider(playerId).future),
      builder: (notes) => [
        if (notes.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Text('El profesor todavía no ha escrito observaciones.', textAlign: TextAlign.center),
            ),
          ),
        for (final note in notes)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(Formats.date(note.date), style: const TextStyle(color: ClubColors.gray, fontSize: 13)),
                  const SizedBox(height: 4),
                  Text(note.content),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
