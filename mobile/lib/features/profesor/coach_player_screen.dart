import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/labels.dart';
import '../../core/links.dart';
import '../../core/options.dart';
import '../../data/models/player.dart';
import '../../data/repositories/coach_repository.dart';
import '../../ui/components.dart';
import '../../ui/form_fields.dart';
import '../../ui/responsive.dart';
import '../../ui/tokens.dart';
import 'coach_providers.dart';

const positions = [
  Option('goalkeeper', 'Portero'),
  Option('defender', 'Defensa'),
  Option('midfielder', 'Mediocampista'),
  Option('forward', 'Delantero'),
];

/// Player sheet for the coach: health and emergency contact (with a call button), jersey and position,
/// whether the family is up to date, and performance notes.
class CoachPlayerScreen extends ConsumerWidget {
  const CoachPlayerScreen({super.key, required this.playerId});

  final int playerId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(coachPlayerProvider(playerId));
    return Scaffold(
      appBar: AppBar(title: Text(detail.valueOrNull?.player.firstNames ?? 'Deportista', maxLines: 1, overflow: TextOverflow.ellipsis)),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(coachPlayerProvider(playerId).future),
        child: detail.when(
          loading: () => const PageList(children: [SkeletonList(items: 2)]),
          error: (error, _) =>
              PageList(children: [ErrorState(message: error.toString(), onRetry: () => ref.invalidate(coachPlayerProvider(playerId)))]),
          data: (data) {
            final cards = [
              _HealthCard(detail: data),
              _SportsCard(player: data.player),
              _AccountCard(playerId: playerId),
              _NotesCard(playerId: playerId),
            ];
            return PageList(
              maxWidth: AppSizes.wideContentWidth,
              children: [
                Text(data.player.fullName, style: Theme.of(context).textTheme.headlineSmall),
                Text(data.player.category?.name ?? 'Sin categoría', style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(height: AppSpace.lg),
                ResponsiveGrid(children: cards),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _HealthCard extends StatelessWidget {
  const _HealthCard({required this.detail});

  final PlayerDetail detail;

  @override
  Widget build(BuildContext context) {
    final health = detail.health;
    final guardian = detail.guardian;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionTitle('Salud y emergencia'),
          InfoRow(label: 'EPS / RH', value: '${health.eps} · ${health.bloodType ?? '—'}'),
          InfoRow(label: 'Alergias', value: health.allergies ?? 'Ninguna registrada'),
          if (health.medicalNotes != null) InfoRow(label: 'Observaciones médicas', value: health.medicalNotes!),
          InfoRow(label: 'Contacto de emergencia', value: '${health.emergencyName} · ${Formats.phone(health.emergencyPhone)}'),
          const SizedBox(height: AppSpace.sm),
          PrimaryButton(
            label: 'Llamar al contacto de emergencia',
            icon: Icons.call_outlined,
            onPressed: () => Links.open(Links.call(health.emergencyPhone)),
          ),
          if (guardian != null) ...[
            const SizedBox(height: AppSpace.sm),
            InfoRow(label: 'Acudiente', value: '${guardian.fullName} · ${Formats.phone(guardian.phone)}'),
            SecondaryButton(
              label: 'Llamar al acudiente',
              icon: Icons.call_outlined,
              onPressed: () => Links.open(Links.call(guardian.phone)),
            ),
          ],
        ],
      ),
    );
  }
}

class _SportsCard extends ConsumerStatefulWidget {
  const _SportsCard({required this.player});

  final Player player;

  @override
  ConsumerState<_SportsCard> createState() => _SportsCardState();
}

class _SportsCardState extends ConsumerState<_SportsCard> {
  final _form = GlobalKey<FormState>();
  late String _jersey = widget.player.jerseyNumber?.toString() ?? '';
  late String? _position = widget.player.position;
  bool _saving = false;
  String? _error;

  Future<void> _save() async {
    if (!(_form.currentState?.validate() ?? false) || _saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(coachRepositoryProvider).updateSports(
            widget.player.id,
            jersey: _jersey.trim().isEmpty ? null : int.parse(_jersey.trim()),
            position: _position,
          );
      ref.invalidate(coachPlayerProvider(widget.player.id));
      messenger.showSnackBar(const SnackBar(content: Text('Dorsal y posición guardados.')));
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SectionTitle('Dorsal y posición'),
            if (_error != null) ...[NoticeBox(message: _error!), const SizedBox(height: AppSpace.md)],
            TextFormField(
              initialValue: _jersey,
              keyboardType: TextInputType.number,
              onChanged: (v) => _jersey = v,
              validator: (v) {
                if (v == null || v.trim().isEmpty) return null;
                final n = int.tryParse(v.trim());
                return n == null || n < 1 || n > 100 ? 'Del 1 al 100.' : null;
              },
              decoration: const InputDecoration(labelText: 'Número de camiseta', helperText: 'Del 1 al 100, libre en la categoría.'),
            ),
            const SizedBox(height: AppSpace.md),
            SelectField<String>(
              label: 'Posición',
              items: SelectField.fromOptions(positions),
              value: _position,
              onChanged: (v) => _position = v,
            ),
            const SizedBox(height: AppSpace.md),
            PrimaryButton(label: _saving ? 'Guardando…' : 'Guardar', busy: _saving, onPressed: _save),
          ],
        ),
      ),
    );
  }
}

class _AccountCard extends ConsumerWidget {
  const _AccountCard({required this.playerId});

  final int playerId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final account = ref.watch(coachAccountProvider(playerId));
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionTitle('Pagos'),
          account.when(
            loading: () => const SkeletonBox(height: AppSizes.touch),
            error: (error, _) => Text(error.toString()),
            data: (a) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                StatusBadge.account(upToDate: a.isUpToDate),
                const SizedBox(height: AppSpace.sm),
                Text(a.isUpToDate
                    ? 'Puede entrenar: está al día.'
                    : 'Debe ${Formats.cop(a.amountDue)}${a.overdueMonths > 0 ? ' (${a.overdueMonths} mes(es) vencido(s))' : ''}.'),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _NotesCard extends ConsumerStatefulWidget {
  const _NotesCard({required this.playerId});

  final int playerId;

  @override
  ConsumerState<_NotesCard> createState() => _NotesCardState();
}

class _NotesCardState extends ConsumerState<_NotesCard> {
  final _controller = TextEditingController();
  bool _visible = true;
  bool _saving = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    if (_controller.text.trim().length < 3 || _saving) return;
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(coachRepositoryProvider).addNote(widget.playerId, _controller.text, visibleToGuardian: _visible);
      _controller.clear();
      ref.invalidate(coachNotesProvider(widget.playerId));
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(error.toString())));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final notes = ref.watch(coachNotesProvider(widget.playerId));
    final text = Theme.of(context).textTheme;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionTitle('Observaciones'),
          TextField(
            controller: _controller,
            minLines: 2,
            maxLines: 5,
            decoration: const InputDecoration(labelText: 'Nueva observación', hintText: 'Rendimiento, actitud, progreso…'),
          ),
          CheckboxListTile(
            value: _visible,
            onChanged: (v) => setState(() => _visible = v ?? true),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: const Text('La familia puede verla'),
          ),
          SecondaryButton(label: 'Guardar observación', onPressed: _saving ? null : _add),
          const SizedBox(height: AppSpace.md),
          notes.when(
            loading: () => const SkeletonBox(height: AppSizes.touch),
            error: (error, _) => Text(error.toString()),
            data: (list) => list.isEmpty
                ? Text('Todavía no hay observaciones.', style: text.bodySmall)
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final note in list) ...[
                        Text(Formats.date(note.date), style: text.bodySmall),
                        Text(note.content),
                        const SizedBox(height: AppSpace.sm),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
