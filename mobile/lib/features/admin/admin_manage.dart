import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/labels.dart';
import '../../core/options.dart';
import '../../data/models/player.dart';
import '../../data/models/registration.dart';
import '../../data/repositories/admin_repository.dart';
import '../../ui/components.dart';
import '../../ui/form_fields.dart';
import '../../ui/responsive.dart';
import '../../ui/tokens.dart';
import '../profesor/coach_player_screen.dart' show positions;
import 'admin_screens.dart';
import 'admin_widgets.dart';
import 'crud_screen.dart';

final adminPaymentsProvider = FutureProvider.autoDispose.family<List<Json>, String>((ref, status) {
  return ref.read(adminRepositoryProvider).payments(status: status == 'all' ? null : status);
});

final adminPlayersProvider = FutureProvider.autoDispose.family<List<Player>, String>((ref, query) {
  return ref.read(adminRepositoryProvider).players(text: query);
});

final adminCoachesProvider = FutureProvider.autoDispose<List<Json>>((ref) => ref.read(adminRepositoryProvider).coaches());
final adminSettingsProvider = FutureProvider.autoDispose<Json>((ref) => ref.read(adminRepositoryProvider).settings());
final adminReleasesProvider = FutureProvider.autoDispose<List<Json>>((ref) => ref.read(adminRepositoryProvider).releases());

// ---------------------------------------------------------------- payments

class AdminPaymentsScreen extends ConsumerStatefulWidget {
  const AdminPaymentsScreen({super.key});

  @override
  ConsumerState<AdminPaymentsScreen> createState() => _AdminPaymentsScreenState();
}

class _AdminPaymentsScreenState extends ConsumerState<AdminPaymentsScreen> {
  static const filters = {'pending_verification': 'Por verificar', 'all': 'Todos'};
  String _status = 'pending_verification';

  Future<void> _showReceipt(Json payment) async {
    final bytes = await ref.read(adminRepositoryProvider).receipt(payment['id'] as int);
    if (!mounted) return;
    if (bytes == null) {
      showMessage(context, 'Este pago no tiene comprobante.');
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        child: InteractiveViewer(child: Image.memory(bytes, fit: BoxFit.contain)),
      ),
    );
  }

  Future<void> _verify(Json payment) async {
    try {
      await ref.read(adminRepositoryProvider).verifyPayment(payment['id'] as int);
      ref.invalidate(adminPaymentsProvider(_status));
      if (mounted) showMessage(context, 'Pago verificado.');
    } catch (error) {
      if (mounted) showMessage(context, error.toString());
    }
  }

  Future<void> _reject(Json payment) async {
    final reason = await askReason(context, title: 'Rechazar el pago de ${payment['player_name']}');
    if (reason == null) return;
    try {
      await ref.read(adminRepositoryProvider).rejectPayment(payment['id'] as int, reason);
      ref.invalidate(adminPaymentsProvider(_status));
    } catch (error) {
      if (mounted) showMessage(context, error.toString());
    }
  }

  Future<void> _register() async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => const RegisterPaymentSheet(),
    );
    if (saved == true) ref.invalidate(adminPaymentsProvider(_status));
  }

  @override
  Widget build(BuildContext context) {
    final payments = ref.watch(adminPaymentsProvider(_status));
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Pagos')),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(adminPaymentsProvider(_status).future),
        child: PageList(
          maxWidth: AppSizes.wideContentWidth,
          children: [
            PrimaryButton(label: 'Registrar pago recibido', icon: Icons.add, onPressed: _register),
            const SizedBox(height: AppSpace.md),
            Wrap(
              spacing: AppSpace.sm,
              children: [
                for (final e in filters.entries)
                  ChoiceChip(label: Text(e.value), selected: _status == e.key, onSelected: (_) => setState(() => _status = e.key)),
              ],
            ),
            const SizedBox(height: AppSpace.lg),
            payments.when(
              loading: () => const SkeletonList(),
              error: (error, _) => ErrorState(message: error.toString(), onRetry: () => ref.invalidate(adminPaymentsProvider(_status))),
              data: (list) => list.isEmpty
                  ? const EmptyState(message: 'No hay pagos por verificar.', icon: Icons.receipt_long_outlined)
                  : ResponsiveGrid(
                      children: [
                        for (final p in list)
                          AppCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    Expanded(child: Text('${p['player_name']}', style: text.titleSmall)),
                                    StatusBadge(
                                      label: Labels.payment('${p['status']}'),
                                      kind: switch (p['status']) { 'verified' => BadgeKind.success, 'rejected' => BadgeKind.danger, _ => BadgeKind.warning },
                                    ),
                                  ],
                                ),
                                Text(
                                  '${Labels.concept('${p['concept']}')}${p['period_month'] != null ? ' ${p['period_month']}/${p['period_year']}' : ''}'
                                  ' · ${Formats.cop(p['amount'] as int)} · ${Labels.method('${p['method']}')}',
                                ),
                                Text('${p['guardian_name']} · ${Formats.phone('${p['guardian_phone']}')}', style: text.bodySmall),
                                if (p['rejection_reason'] != null) Text('Motivo: ${p['rejection_reason']}', style: text.bodySmall),
                                const SizedBox(height: AppSpace.md),
                                if (p['has_receipt'] == true)
                                  SecondaryButton(label: 'Ver comprobante', icon: Icons.image_outlined, onPressed: () => _showReceipt(p)),
                                if (p['status'] == 'pending_verification') ...[
                                  const SizedBox(height: AppSpace.sm),
                                  PrimaryButton(label: 'Verificar', icon: Icons.check, onPressed: () => _verify(p)),
                                  const SizedBox(height: AppSpace.sm),
                                  TextButton(onPressed: () => _reject(p), child: const Text('Rechazar')),
                                ],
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

/// Payment received by WhatsApp (Nequi receipt) or in cash: one step, saved as verified.
class RegisterPaymentSheet extends ConsumerStatefulWidget {
  const RegisterPaymentSheet({super.key});

  @override
  ConsumerState<RegisterPaymentSheet> createState() => _RegisterPaymentSheetState();
}

class _RegisterPaymentSheetState extends ConsumerState<RegisterPaymentSheet> {
  final _form = GlobalKey<FormState>();
  final _now = DateTime.now();
  int? _player;
  String _concept = 'monthly';
  late int _month = _now.month;
  late int _year = _now.year;
  String _amount = '';
  String _method = 'nequi';
  late DateTime _paidOn = DateTime(_now.year, _now.month, _now.day);
  String _reference = '';
  bool _saving = false;
  String? _error;

  Future<void> _save() async {
    if (!(_form.currentState?.validate() ?? false) || _saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(adminRepositoryProvider).registerPayment({
        'player_id': _player,
        'concept': _concept,
        'period_year': _concept == 'monthly' ? _year : null,
        'period_month': _concept == 'monthly' ? _month : null,
        'amount': int.parse(_amount.replaceAll(RegExp(r'\D'), '')),
        'method': _method,
        'paid_on': PlayerData.isoDate(_paidOn),
        'reference_number': _reference.trim().isEmpty ? null : _reference.trim(),
      });
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final players = ref.watch(adminPlayersProvider('')).valueOrNull ?? const <Player>[];
    final insets = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(AppSpace.lg, 0, AppSpace.lg, AppSpace.lg + insets),
      child: SingleChildScrollView(
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Registrar pago recibido', style: Theme.of(context).textTheme.titleLarge),
              Text('Comprobante recibido por WhatsApp o efectivo en la cancha. Queda verificado.', style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: AppSpace.md),
              if (_error != null) ...[NoticeBox(message: _error!), const SizedBox(height: AppSpace.md)],
              SelectField<int>(
                label: 'Deportista',
                items: [
                  for (final p in players)
                    DropdownMenuItem(value: p.id, child: Text('${p.fullName} · ${p.category?.name ?? ''}', overflow: TextOverflow.ellipsis)),
                ],
                value: _player,
                validator: (v) => v == null ? 'Elige el deportista.' : null,
                onChanged: (v) => setState(() {
                  _player = v;
                  final player = players.where((p) => p.id == v).firstOrNull;
                  if (player != null && _concept == 'monthly') _amount = '${player.monthlyFee}';
                }),
              ),
              const SizedBox(height: AppSpace.md),
              ChoiceField(
                label: 'Concepto',
                options: const [Option('monthly', 'Mensualidad'), Option('enrollment', 'Inscripción')],
                value: _concept,
                onChanged: (v) => setState(() => _concept = v),
              ),
              if (_concept == 'monthly') ...[
                const SizedBox(height: AppSpace.md),
                Row(
                  children: [
                    Expanded(
                      child: SelectField<int>(
                        label: 'Mes',
                        items: [for (var m = 1; m <= 12; m++) DropdownMenuItem(value: m, child: Text(Options.months[m - 1]))],
                        value: _month,
                        onChanged: (v) => _month = v ?? _month,
                      ),
                    ),
                    const SizedBox(width: AppSpace.md),
                    Expanded(
                      child: SelectField<int>(
                        label: 'Año',
                        items: [for (final y in [_now.year - 1, _now.year, _now.year + 1]) DropdownMenuItem(value: y, child: Text('$y'))],
                        value: _year,
                        onChanged: (v) => _year = v ?? _year,
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: AppSpace.md),
              TextFormField(
                key: ValueKey('amount-$_player-$_concept'),
                initialValue: _amount,
                keyboardType: TextInputType.number,
                onChanged: (v) => _amount = v,
                validator: (v) => (int.tryParse((v ?? '').replaceAll(RegExp(r'\D'), '')) ?? 0) > 0 ? null : 'Escribe el valor.',
                decoration: const InputDecoration(labelText: 'Valor (COP)', prefixText: r'$ '),
              ),
              const SizedBox(height: AppSpace.md),
              ChoiceField(label: 'Método', options: Options.paymentMethods, value: _method, onChanged: (v) => setState(() => _method = v)),
              const SizedBox(height: AppSpace.md),
              DateField(
                label: 'Fecha',
                value: _paidOn,
                firstDate: DateTime(_now.year - 1),
                lastDate: _now,
                onChanged: (v) => setState(() => _paidOn = v),
              ),
              const SizedBox(height: AppSpace.md),
              TextFormField(onChanged: (v) => _reference = v, decoration: const InputDecoration(labelText: 'Referencia de Nequi o recibo (opcional)')),
              const SizedBox(height: AppSpace.lg),
              PrimaryButton(label: _saving ? 'Guardando…' : 'Registrar pago', busy: _saving, onPressed: _save),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- players

class AdminPlayersScreen extends ConsumerStatefulWidget {
  const AdminPlayersScreen({super.key});

  @override
  ConsumerState<AdminPlayersScreen> createState() => _AdminPlayersScreenState();
}

class _AdminPlayersScreenState extends ConsumerState<AdminPlayersScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final players = ref.watch(adminPlayersProvider(_query));
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Deportistas')),
      body: PageList(
        maxWidth: AppSizes.wideContentWidth,
        children: [
          TextField(
            decoration: const InputDecoration(labelText: 'Buscar por nombre o documento', prefixIcon: Icon(Icons.search)),
            textInputAction: TextInputAction.search,
            onSubmitted: (v) => setState(() => _query = v.trim()),
          ),
          const SizedBox(height: AppSpace.lg),
          players.when(
            loading: () => const SkeletonList(),
            error: (error, _) => ErrorState(message: error.toString(), onRetry: () => ref.invalidate(adminPlayersProvider(_query))),
            data: (list) => list.isEmpty
                ? const EmptyState(message: 'No hay deportistas con esa búsqueda.')
                : ResponsiveGrid(
                    children: [
                      for (final p in list)
                        AppCard(
                          onTap: () async {
                            final saved = await showModalBottomSheet<bool>(
                              context: context,
                              isScrollControlled: true,
                              showDragHandle: true,
                              useSafeArea: true,
                              builder: (_) => AdminPlayerSheet(playerId: p.id),
                            );
                            if (saved == true) ref.invalidate(adminPlayersProvider(_query));
                          },
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(p.fullName, style: text.titleSmall),
                              Text('${p.category?.name ?? 'Sin categoría'} · ${p.age} años · ${Formats.cop(p.monthlyFee)}/mes'
                                  ' · #${p.jerseyNumber ?? '–'}', style: text.bodySmall),
                              const SizedBox(height: AppSpace.xs),
                              StatusBadge.enrollment(p.enrollmentStatus, Labels.enrollment(p.enrollmentStatus)),
                            ],
                          ),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

/// Edit category, status, fee, jersey and position; temporary password for the guardian.
class AdminPlayerSheet extends ConsumerStatefulWidget {
  const AdminPlayerSheet({super.key, required this.playerId});

  final int playerId;

  @override
  ConsumerState<AdminPlayerSheet> createState() => _AdminPlayerSheetState();
}

class _AdminPlayerSheetState extends ConsumerState<AdminPlayerSheet> {
  PlayerDetail? _detail;
  int? _category;
  String? _status;
  String _fee = '';
  String _jersey = '';
  String? _position;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    ref.read(adminRepositoryProvider).player(widget.playerId).then((d) {
      if (!mounted) return;
      setState(() {
        _detail = d;
        _category = d.player.category?.id;
        _status = d.player.enrollmentStatus;
        _fee = '${d.player.monthlyFee}';
        _jersey = d.player.jerseyNumber?.toString() ?? '';
        _position = d.player.position;
      });
    }, onError: (Object error) {
      if (mounted) setState(() => _error = error.toString());
    });
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(adminRepositoryProvider).updatePlayer(widget.playerId, {
        'category_id': _category,
        'enrollment_status': _status,
        'monthly_fee': int.tryParse(_fee),
        'jersey_number': _jersey.trim().isEmpty ? null : int.tryParse(_jersey.trim()),
        'position': _position,
      });
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      // e.g. "El número 10 ya no está disponible en Categoría 2016-2017, elige otro."
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _temporaryPassword(int userId, String name) async {
    if (!await confirmAction(context, title: 'Clave temporal', message: 'La contraseña actual de $name dejará de funcionar.', ok: 'Generar')) {
      return;
    }
    try {
      final result = await ref.read(adminRepositoryProvider).temporaryPassword(userId);
      if (mounted) await openWhatsApp(context, result['whatsapp_url'] as String);
    } catch (error) {
      if (mounted) showMessage(context, error.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final detail = _detail;
    final categories = ref.watch(adminCategoriesProvider).valueOrNull ?? const [];
    final insets = MediaQuery.viewInsetsOf(context).bottom;
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(AppSpace.lg, 0, AppSpace.lg, AppSpace.lg + insets),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_error != null) ...[NoticeBox(message: _error!), const SizedBox(height: AppSpace.md)],
            if (detail == null)
              const SkeletonList(items: 1)
            else ...[
              Text(detail.player.fullName, style: text.titleLarge),
              const SizedBox(height: AppSpace.md),
              SelectField<int>(
                label: 'Categoría',
                items: [for (final c in categories) DropdownMenuItem(value: c.id, child: Text(c.name))],
                value: _category,
                onChanged: (v) => _category = v,
              ),
              const SizedBox(height: AppSpace.md),
              SelectField<String>(
                label: 'Estado',
                items: [for (final s in ['approved', 'pending', 'rejected', 'inactive']) DropdownMenuItem(value: s, child: Text(Labels.enrollment(s)))],
                value: _status,
                onChanged: (v) => _status = v,
              ),
              const SizedBox(height: AppSpace.md),
              TextFormField(initialValue: _fee, keyboardType: TextInputType.number, onChanged: (v) => _fee = v,
                  decoration: const InputDecoration(labelText: 'Mensualidad (COP)')),
              const SizedBox(height: AppSpace.md),
              TextFormField(initialValue: _jersey, keyboardType: TextInputType.number, onChanged: (v) => _jersey = v,
                  decoration: const InputDecoration(labelText: 'Número de camiseta (1 a 100)')),
              const SizedBox(height: AppSpace.md),
              SelectField<String>(label: 'Posición', items: SelectField.fromOptions(positions), value: _position, onChanged: (v) => _position = v),
              const SizedBox(height: AppSpace.lg),
              PrimaryButton(label: _saving ? 'Guardando…' : 'Guardar', busy: _saving, onPressed: _save),
              if (detail.guardian != null) ...[
                const Divider(),
                InfoRow(label: 'Acudiente', value: '${detail.guardian!.fullName} · ${Formats.phone(detail.guardian!.phone)}'),
                if (detail.guardian!.userId != null)
                  SecondaryButton(
                    label: 'Generar clave temporal',
                    icon: Icons.key_outlined,
                    onPressed: () => _temporaryPassword(detail.guardian!.userId!, detail.guardian!.fullName),
                  ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- coaches

class AdminCoachesScreen extends ConsumerWidget {
  const AdminCoachesScreen({super.key});

  Future<void> _profile(BuildContext context, WidgetRef ref, [Json? coach]) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => CrudForm(config: coachProfileConfig, item: coach),
    );
    if (saved == true) ref.invalidate(adminCoachesProvider);
  }

  Future<void> _account(BuildContext context, WidgetRef ref, Json coach) async {
    final phone = TextEditingController(text: coach['phone'] == null ? '' : Formats.phone('${coach['phone']}'));
    final password = TextEditingController();
    final hasAccount = coach['has_account'] == true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(hasAccount ? 'Celular para ingresar' : 'Crear cuenta'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Celular (WhatsApp)')),
            if (!hasAccount) ...[
              const SizedBox(height: AppSpace.md),
              TextField(controller: password, decoration: const InputDecoration(labelText: 'Contraseña inicial', helperText: 'Deberá cambiarla al entrar.')),
            ],
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Guardar')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final repository = ref.read(adminRepositoryProvider);
      if (hasAccount) {
        await repository.setCoachPhone(coach['id'] as int, phone.text);
      } else {
        await repository.createCoachAccount(coach['id'] as int, phone.text, password.text);
      }
      ref.invalidate(adminCoachesProvider);
    } catch (error) {
      if (context.mounted) showMessage(context, error.toString());
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final coaches = ref.watch(adminCoachesProvider);
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Profesores')),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(adminCoachesProvider.future),
        child: PageList(
          maxWidth: AppSizes.wideContentWidth,
          children: [
            PrimaryButton(label: 'Nuevo profesor', icon: Icons.add, onPressed: () => _profile(context, ref)),
            const SizedBox(height: AppSpace.lg),
            coaches.when(
              loading: () => const SkeletonList(),
              error: (error, _) => ErrorState(message: error.toString(), onRetry: () => ref.invalidate(adminCoachesProvider)),
              data: (list) => ResponsiveGrid(
                children: [
                  for (final c in list)
                    AppCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text('${c['full_name']}', style: text.titleSmall),
                          Text('${c['role_title']} · ${c['is_public'] == true ? 'Visible en el sitio' : 'No visible en el sitio'}', style: text.bodySmall),
                          const SizedBox(height: AppSpace.xs),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: StatusBadge(
                              label: c['has_account'] == true
                                  ? '${c['account_active'] == true ? 'Cuenta' : 'Cuenta desactivada'}: ${c['phone'] == null ? 'sin celular' : Formats.phone('${c['phone']}')}'
                                  : 'Sin cuenta',
                              kind: c['has_account'] == true && c['account_active'] == true ? BadgeKind.success : BadgeKind.neutral,
                            ),
                          ),
                          const SizedBox(height: AppSpace.md),
                          Wrap(
                            spacing: AppSpace.sm,
                            runSpacing: AppSpace.xs,
                            children: [
                              TextButton(onPressed: () => _profile(context, ref, c), child: const Text('Editar perfil')),
                              if (c['role_title'] != 'Administrador')
                                TextButton(
                                  onPressed: () => _account(context, ref, c),
                                  child: Text(c['has_account'] == true ? 'Cambiar celular' : 'Crear cuenta'),
                                ),
                              if (c['has_account'] == true && c['role_title'] != 'Administrador')
                                TextButton(
                                  onPressed: () async {
                                    await ref.read(adminRepositoryProvider).setCoachActive(c['id'] as int, c['account_active'] != true);
                                    ref.invalidate(adminCoachesProvider);
                                  },
                                  child: Text(c['account_active'] == true ? 'Desactivar' : 'Reactivar'),
                                ),
                            ],
                          ),
                          if (c['has_account'] == true && c['account_active'] == true && c['user_id'] != null && c['phone'] != null)
                            WhatsAppButton(
                              label: 'Clave temporal por WhatsApp',
                              onPressed: () async {
                                if (!await confirmAction(context, title: 'Clave temporal',
                                    message: 'La contraseña actual de ${c['full_name']} dejará de funcionar.', ok: 'Generar')) {
                                  return;
                                }
                                try {
                                  final result = await ref.read(adminRepositoryProvider).temporaryPassword(c['user_id'] as int);
                                  if (context.mounted) await openWhatsApp(context, result['whatsapp_url'] as String);
                                } catch (error) {
                                  if (context.mounted) showMessage(context, error.toString());
                                }
                              },
                            ),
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

final coachProfileConfig = CrudConfig(
  title: 'Profesor',
  endpoint: '/admin/coaches',
  newLabel: 'Nuevo profesor',
  titleOf: (c) => '${c['full_name']}',
  fields: const [
    FieldSpec('full_name', 'Nombre completo', required: true),
    FieldSpec('role_title', 'Cargo', required: true, initial: 'Entrenador'),
    FieldSpec('photo_url', 'Foto (ruta o URL)'),
    FieldSpec('display_order', 'Orden en el sitio', kind: FieldKind.number, initial: 0),
    FieldSpec('is_public', 'Visible en el sitio', kind: FieldKind.toggle, initial: true),
  ],
);

// ---------------------------------------------------------------- catalogs and news

Future<List<Option>> _categoryOptions(AdminRepository r) async =>
    [for (final c in await r.categories()) Option('${c.id}', c.name)];

Future<List<Option>> _venueOptions(AdminRepository r) async =>
    [for (final v in await r.list('/admin/venues')) Option('${v['id']}', '${v['name']}')];

Future<List<Option>> _coachOptions(AdminRepository r) async =>
    [for (final c in await r.coaches()) Option('${c['id']}', '${c['full_name']}')];

const _weekdays = [
  Option('1', 'Lunes'), Option('2', 'Martes'), Option('3', 'Miércoles'), Option('4', 'Jueves'),
  Option('5', 'Viernes'), Option('6', 'Sábado'), Option('7', 'Domingo'),
];

final catalogConfigs = [
  CrudConfig(
    title: 'Categorías',
    endpoint: '/admin/categories',
    newLabel: 'Nueva categoría',
    titleOf: (c) => '${c['name']}',
    subtitleOf: (c) => 'Nacidos entre ${c['birth_year_from']} y ${c['birth_year_to']}${c['is_active'] == true ? '' : ' · inactiva'}',
    fields: const [
      FieldSpec('name', 'Nombre', required: true),
      FieldSpec('birth_year_from', 'Año de nacimiento desde', kind: FieldKind.number, required: true),
      FieldSpec('birth_year_to', 'Año de nacimiento hasta', kind: FieldKind.number, required: true),
      FieldSpec('gender', 'Género', kind: FieldKind.select, initial: 'mixed', options: [Option('mixed', 'Mixta'), Option('female', 'Femenina')]),
      FieldSpec('coach_id', 'Profesor a cargo', kind: FieldKind.select, optionsLoader: _coachOptions),
      FieldSpec('is_active', 'Activa', kind: FieldKind.toggle, initial: true),
    ],
  ),
  CrudConfig(
    title: 'Sedes',
    endpoint: '/admin/venues',
    newLabel: 'Nueva sede',
    titleOf: (v) => '${v['name']}',
    subtitleOf: (v) => '${v['address'] ?? ''}',
    fields: const [
      FieldSpec('name', 'Nombre', required: true),
      FieldSpec('description', 'Descripción', kind: FieldKind.multiline),
      FieldSpec('address', 'Dirección'),
      FieldSpec('maps_url', 'Enlace de Google Maps'),
      FieldSpec('is_main', 'Sede principal', kind: FieldKind.toggle, initial: false),
      FieldSpec('is_active', 'Activa', kind: FieldKind.toggle, initial: true),
    ],
  ),
  CrudConfig(
    title: 'Horarios',
    endpoint: '/admin/training-sessions',
    newLabel: 'Nuevo horario',
    titleOf: (s) => '${_weekdays.firstWhere((d) => d.value == '${s['weekday']}', orElse: () => const Option('', '')).label} '
        '${'${s['start_time']}'.substring(0, 5)}–${'${s['end_time']}'.substring(0, 5)}',
    subtitleOf: (s) => 'Categoría ${s['category_id']} · sede ${s['venue_id']} · ${s['shift']}',
    fields: const [
      FieldSpec('category_id', 'Categoría', kind: FieldKind.select, required: true, optionsLoader: _categoryOptions),
      FieldSpec('venue_id', 'Sede', kind: FieldKind.select, required: true, optionsLoader: _venueOptions),
      FieldSpec('weekday', 'Día', kind: FieldKind.select, required: true, options: _weekdays),
      FieldSpec('start_time', 'Hora de inicio', kind: FieldKind.time, required: true),
      FieldSpec('end_time', 'Hora de fin', kind: FieldKind.time, required: true),
      FieldSpec('shift', 'Jornada', kind: FieldKind.select, initial: 'all',
          options: [Option('morning', 'Mañana'), Option('afternoon', 'Tarde'), Option('all', 'Ambas')]),
    ],
  ),
];

final newsConfig = CrudConfig(
  title: 'Noticias',
  endpoint: '/admin/news',
  newLabel: 'Nueva noticia',
  titleOf: (n) => '${n['title']}',
  subtitleOf: (n) => n['is_published'] == true ? 'Publicada' : 'Borrador',
  fields: const [
    FieldSpec('title', 'Título', required: true),
    FieldSpec('summary', 'Resumen'),
    FieldSpec('body', 'Texto', kind: FieldKind.multiline, required: true),
    FieldSpec('cover_url', 'Imagen de portada (ruta o URL)'),
    FieldSpec('is_published', 'Publicada', kind: FieldKind.toggle, initial: false),
  ],
);

class CatalogScreen extends StatelessWidget {
  const CatalogScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: catalogConfigs.length,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Catálogo'),
          bottom: TabBar(isScrollable: true, tabs: [for (final c in catalogConfigs) Tab(text: c.title)]),
        ),
        body: TabBarView(children: [for (final c in catalogConfigs) CrudList(config: c)]),
      ),
    );
  }
}

class NewsScreen extends StatelessWidget {
  const NewsScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      Scaffold(appBar: AppBar(title: const Text('Noticias')), body: CrudList(config: newsConfig));
}

// ---------------------------------------------------------------- settings

const templateLabels = {
  'template_upcoming': 'Mensualidad por vencer',
  'template_overdue': 'Mensualidad vencida',
  'template_rejected_payment': 'Comprobante rechazado',
  'template_enrollment_approved': 'Inscripción aprobada',
  'template_enrollment_rejected': 'Inscripción rechazada',
};

class AdminSettingsScreen extends ConsumerStatefulWidget {
  const AdminSettingsScreen({super.key});

  @override
  ConsumerState<AdminSettingsScreen> createState() => _AdminSettingsScreenState();
}

class _AdminSettingsScreenState extends ConsumerState<AdminSettingsScreen> {
  final _form = GlobalKey<FormState>();
  Json? _values;
  bool _saving = false;

  Future<void> _save() async {
    final values = _values;
    if (values == null || !(_form.currentState?.validate() ?? false) || _saving) return;
    setState(() => _saving = true);
    final data = Map<String, dynamic>.of(values)..remove('template_defaults');
    for (final key in ['enrollment_fee', 'monthly_fee', 'due_day', 'sibling_discount_percent']) {
      data[key] = int.tryParse('${data[key]}') ?? data[key];
    }
    for (final key in ['nequi_number', 'nequi_holder', 'payment_instructions', 'uniform_store', ...templateLabels.keys]) {
      final text = '${data[key] ?? ''}'.trim();
      data[key] = text.isEmpty ? null : text;
    }
    try {
      await ref.read(adminRepositoryProvider).saveSettings(data);
      if (mounted) showMessage(context, 'Ajustes guardados.');
    } catch (error) {
      if (mounted) showMessage(context, error.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _text(String key, String label, {bool number = false, int lines = 1, String? hint}) => Padding(
        padding: const EdgeInsets.only(bottom: AppSpace.md),
        child: TextFormField(
          initialValue: _values![key] == null ? '' : '${_values![key]}',
          keyboardType: number ? TextInputType.number : (lines > 1 ? TextInputType.multiline : TextInputType.text),
          minLines: 1,
          maxLines: lines,
          onChanged: (v) => _values![key] = v,
          decoration: InputDecoration(labelText: label, hintText: hint),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(adminSettingsProvider);
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Ajustes y app')),
      body: settings.when(
        loading: () => const PageList(children: [SkeletonList()]),
        error: (error, _) => PageList(children: [ErrorState(message: error.toString(), onRetry: () => ref.invalidate(adminSettingsProvider))]),
        data: (data) {
          _values ??= Map<String, dynamic>.of(data);
          final defaults = (data['template_defaults'] as Map?)?.cast<String, dynamic>() ?? const {};
          return PageList(
            maxWidth: AppSizes.formWidth,
            children: [
              Form(
                key: _form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SectionTitle('Tarifas'),
                    _text('enrollment_fee', 'Inscripción (COP)', number: true),
                    _text('monthly_fee', 'Mensualidad (COP)', number: true),
                    _text('due_day', 'Día límite de pago (1 a 28)', number: true),
                    _text('sibling_discount_percent', 'Descuento por hermano (%)', number: true),
                    const SectionTitle('Pagos y contacto'),
                    _text('nequi_number', 'Número de Nequi', hint: '321 854 3957'),
                    _text('nequi_holder', 'Titular de Nequi'),
                    _text('whatsapp', 'WhatsApp del club (57 + 10 dígitos)', hint: '573218543957'),
                    _text('payment_instructions', 'Instrucciones de pago', lines: 4),
                    const SectionTitle('Mensajes de WhatsApp'),
                    Text('Datos: {acudiente} {nino} {mes} {valor} {fecha_limite} {meses} {motivo} {pago} {categoria}. '
                        'Vacío = texto por defecto.', style: text.bodySmall),
                    const SizedBox(height: AppSpace.md),
                    for (final entry in templateLabels.entries)
                      _text(entry.key, entry.value, lines: 5, hint: '${defaults[entry.key] ?? ''}'),
                    PrimaryButton(label: _saving ? 'Guardando…' : 'Guardar ajustes', busy: _saving, onPressed: _save),
                  ],
                ),
              ),
              const SizedBox(height: AppSpace.xl),
              const AppReleasesCard(),
            ],
          );
        },
      ),
    );
  }
}

/// Versions of the app shown on the website ("Descarga nuestra app").
class AppReleasesCard extends ConsumerWidget {
  const AppReleasesCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final releases = ref.watch(adminReleasesProvider);
    final text = Theme.of(context).textTheme;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionTitle('App móvil'),
          SecondaryButton(
            label: 'Publicar una versión',
            icon: Icons.add,
            onPressed: () async {
              final saved = await showModalBottomSheet<bool>(
                context: context,
                isScrollControlled: true,
                showDragHandle: true,
                useSafeArea: true,
                builder: (_) => CrudForm(config: releaseConfig),
              );
              if (saved == true) ref.invalidate(adminReleasesProvider);
            },
          ),
          const SizedBox(height: AppSpace.md),
          releases.when(
            loading: () => const SkeletonBox(height: AppSizes.touch),
            error: (error, _) => Text(error.toString()),
            data: (list) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final r in list)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('Versión ${r['version']} (compilación ${r['build_number']})'),
                    subtitle: Text('${r['apk_url']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: text.bodySmall),
                    trailing: r['is_current'] == true
                        ? const StatusBadge(label: 'Actual', kind: BadgeKind.success)
                        : TextButton(
                            onPressed: () async {
                              await ref.read(adminRepositoryProvider).makeCurrent(r['id'] as int);
                              ref.invalidate(adminReleasesProvider);
                            },
                            child: const Text('Marcar actual'),
                          ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

final releaseConfig = CrudConfig(
  title: 'Versión de la app',
  endpoint: '/admin/app-releases',
  newLabel: 'Publicar versión',
  titleOf: (r) => '${r['version']}',
  fields: const [
    FieldSpec('version', 'Versión (por ejemplo 1.1.0)', required: true),
    FieldSpec('build_number', 'Número de compilación', kind: FieldKind.number, required: true),
    FieldSpec('apk_url', 'URL del APK (https://…)', required: true),
    FieldSpec('min_android', 'Android mínimo', initial: '7.0'),
    FieldSpec('release_notes', 'Notas', kind: FieldKind.multiline),
    FieldSpec('is_current', 'Marcar como actual', kind: FieldKind.toggle, initial: true),
  ],
);
