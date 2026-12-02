import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/labels.dart';
import '../../core/options.dart';
import '../../core/validators.dart';
import '../../data/models/registration.dart';
import '../../ui/components.dart';
import '../../ui/responsive.dart';
import '../../ui/tokens.dart';
import '../auth/auth_controller.dart';
import '../hijos/children_providers.dart';
import 'family_fields.dart';

const maxChildren = 6;
const _gap = SizedBox(height: AppSpace.lg);

/// Sign-up of the family in the app, in the same 4 steps as the website:
/// guardian and account → children (one or more, with jersey number) → authorizations (Ley 1581, image) → confirm.
/// Everything is sent in one request at the end (one transaction in the API).
class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key, this.today});

  /// Fixed date for tests.
  final DateTime? today;

  @override
  ConsumerState<RegisterScreen> createState() => RegisterScreenState();
}

class RegisterScreenState extends ConsumerState<RegisterScreen> {
  static const steps = ['Acudiente', 'Hijos', 'Autorizaciones', 'Confirmar'];

  final guardian = GuardianData();
  final children = <PlayerData>[PlayerData()];
  final _forms = List.generate(3, (_) => GlobalKey<FormState>());
  final _scroll = ScrollController();
  String password = '';
  String confirm = '';
  bool acceptData = false;
  bool acceptImage = false;
  int step = 0;
  int jerseyRefresh = 0;
  bool sending = false;
  String? error;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _goTo(int value) {
    setState(() => step = value.clamp(0, steps.length - 1));
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  /// Validates the current step before moving forward.
  void next() {
    final form = step < _forms.length ? _forms[step].currentState : null;
    if (form != null && !form.validate()) {
      setState(() => error = 'Revisa los campos marcados en rojo.');
      return;
    }
    if (step == 1) {
      final documents = children.map((c) => Validators.normalizeDocument(c.documentNumber)).toList();
      if (documents.toSet().length != documents.length) {
        setState(() => error = 'Hay dos deportistas con el mismo número de documento.');
        return;
      }
    }
    if (step == 2 && !acceptData) {
      setState(() => error = 'Debes aceptar la política de tratamiento de datos personales para registrarte.');
      return;
    }
    setState(() => error = null);
    _goTo(step + 1);
  }

  /// Jump to a step (screenshot tests).
  @visibleForTesting
  void showStep(int value) => _goTo(value);

  void back() {
    setState(() => error = null);
    _goTo(step - 1);
  }

  Map<String, dynamic> payload() => {
        'password': password,
        'guardian': guardian.toJson(),
        'players': [for (final child in children) child.toJson()],
        'accept_data_policy': acceptData,
        'accept_image_use': acceptImage,
      };

  Future<void> submit() async {
    if (sending) return;
    setState(() {
      sending = true;
      error = null;
    });
    try {
      await ref.read(authControllerProvider.notifier).register(payload());
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('¡Registro enviado! El club revisará la inscripción y te avisará por WhatsApp.')),
      );
      // The router opens "Mis hijos" with the new session
    } catch (failure) {
      if (!mounted) return;
      setState(() => error = failure.toString());
      if (isJerseyConflict(failure)) {
        // Another family took that number a moment ago: reload the lists and choose again
        setState(() => jerseyRefresh++);
        _goTo(1);
      }
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Inscribe a tu hijo')),
      body: PageList(
        controller: _scroll,
        maxWidth: AppSizes.formWidth,
        children: [
          _StepHeader(current: step),
          _gap,
          if (error != null) ...[NoticeBox(message: error!), _gap],
          ...switch (step) {
            0 => _guardianStep(text),
            1 => _childrenStep(text),
            2 => _consentStep(text),
            _ => _confirmStep(text),
          },
          _gap,
          Wrap(
            spacing: AppSpace.md,
            runSpacing: AppSpace.md,
            alignment: WrapAlignment.end,
            children: [
              if (step > 0) SecondaryButton(label: 'Atrás', onPressed: sending ? null : back, expand: false),
              if (step < steps.length - 1)
                PrimaryButton(label: 'Continuar', onPressed: next, expand: false)
              else
                PrimaryButton(label: sending ? 'Enviando…' : 'Enviar inscripción', busy: sending, onPressed: submit, expand: false),
            ],
          ),
        ],
      ),
    );
  }

  List<Widget> _guardianStep(TextTheme text) => [
        Form(
          key: _forms[0],
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Tus datos (acudiente)', style: text.titleLarge),
              const SizedBox(height: AppSpace.md),
              GuardianFields(data: guardian),
              _gap,
              Text('Tu cuenta', style: text.titleLarge),
              const SizedBox(height: AppSpace.xs),
              Text('Entrarás con tu celular de WhatsApp y esta contraseña. Por ese WhatsApp te avisaremos de la '
                  'inscripción y de los pagos.', style: text.bodySmall),
              const SizedBox(height: AppSpace.md),
              TextFormField(
                initialValue: password,
                obscureText: true,
                onChanged: (v) => password = v,
                validator: Validators.password,
                decoration: const InputDecoration(labelText: 'Contraseña *', helperText: 'Mínimo 8 caracteres, con letras y números.'),
              ),
              const SizedBox(height: AppSpace.md),
              TextFormField(
                initialValue: confirm,
                obscureText: true,
                onChanged: (v) => confirm = v,
                validator: (v) => v == password ? null : 'Las contraseñas no coinciden.',
                decoration: const InputDecoration(labelText: 'Repite la contraseña *'),
              ),
            ],
          ),
        ),
      ];

  List<Widget> _childrenStep(TextTheme text) => [
        Text('Datos de tus hijos', style: text.titleLarge),
        const SizedBox(height: AppSpace.md),
        Form(
          key: _forms[1],
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < children.length; i++) ...[
                AppCard(
                  key: ObjectKey(children[i]),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(child: Text('Deportista ${i + 1}', style: text.titleMedium)),
                          if (children.length > 1)
                            TextButton(
                              onPressed: () => setState(() => children.removeAt(i)),
                              child: const Text('Quitar'),
                            ),
                        ],
                      ),
                      const SizedBox(height: AppSpace.sm),
                      PlayerFields(
                        data: children[i],
                        today: widget.today,
                        refresh: jerseyRefresh,
                        reserved: reservedBySiblings(children, children[i]),
                        onChanged: () => setState(() {}),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpace.md),
              ],
            ],
          ),
        ),
        if (children.length < maxChildren)
          SecondaryButton(
            label: 'Agregar otro hijo',
            icon: Icons.add,
            onPressed: () => setState(() => children.add(children.last.siblingDraft())),
          ),
      ];

  List<Widget> _consentStep(TextTheme text) {
    final club = ref.watch(clubProvider).valueOrNull;
    final scheme = Theme.of(context).colorScheme;
    return [
      Text('Autorizaciones', style: text.titleLarge),
      const SizedBox(height: AppSpace.md),
      AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Política de tratamiento de datos personales (Ley 1581 de 2012)'
                '${club != null && club.dataPolicyVersion.isNotEmpty ? ' · versión ${club.dataPolicyVersion}' : ''}',
                style: text.titleSmall),
            const SizedBox(height: AppSpace.sm),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 240),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(AppSpace.md),
                  child: Text(
                    club?.dataPolicyText.isNotEmpty == true
                        ? club!.dataPolicyText
                        : 'El Club Atlético Sucre trata los datos del acudiente y de los deportistas solo para la '
                            'inscripción, la asistencia, los pagos y la comunicación con la familia.',
                    style: text.bodySmall,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: AppSpace.md),
      CheckboxListTile(
        value: acceptData,
        onChanged: (v) => setState(() => acceptData = v ?? false),
        controlAffinity: ListTileControlAffinity.leading,
        contentPadding: EdgeInsets.zero,
        title: const Text('Autorizo el tratamiento de los datos personales míos y de mis hijos (obligatorio).'),
      ),
      CheckboxListTile(
        value: acceptImage,
        onChanged: (v) => setState(() => acceptImage = v ?? false),
        controlAffinity: ListTileControlAffinity.leading,
        contentPadding: EdgeInsets.zero,
        title: const Text('Autorizo el uso de la imagen de mis hijos en fotos y videos del club (opcional).'),
      ),
    ];
  }

  List<Widget> _confirmStep(TextTheme text) {
    final club = ref.watch(clubProvider).valueOrNull;
    return [
      Text('Revisa y envía', style: text.titleLarge),
      const SizedBox(height: AppSpace.md),
      AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SectionTitle('Acudiente'),
            InfoRow(label: 'Nombre', value: '${guardian.firstNames} ${guardian.lastNames}'.trim()),
            InfoRow(label: 'Documento', value: '${guardian.documentType} ${guardian.documentNumber}'),
            InfoRow(label: 'Usuario para ingresar', value: 'Tu celular ${Formats.phone(guardian.phone)}'),
            InfoRow(label: 'Parentesco', value: Options.label(Options.relationships, guardian.relationship)),
          ],
        ),
      ),
      for (var i = 0; i < children.length; i++) ...[
        const SizedBox(height: AppSpace.md),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SectionTitle('Deportista ${i + 1}'),
              InfoRow(label: 'Nombre', value: '${children[i].firstNames} ${children[i].lastNames}'.trim()),
              InfoRow(
                label: 'Nacimiento',
                value: children[i].birthDate == null ? '—' : Formats.date(children[i].birthDate!),
              ),
              InfoRow(label: 'Número de camiseta', value: '${children[i].jerseyNumber ?? '—'}'),
              InfoRow(
                label: 'Colegio',
                value: '${children[i].schoolName} (${Options.label(Options.schoolShifts, children[i].schoolShift)})',
              ),
            ],
          ),
        ),
      ],
      const SizedBox(height: AppSpace.md),
      AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SectionTitle('Autorizaciones'),
            const Text('✓ Tratamiento de datos personales (Ley 1581)'),
            Text('${acceptImage ? '✓' : '✗'} Uso de imagen'),
            if (club != null) ...[
              const SizedBox(height: AppSpace.sm),
              Text(
                'Inscripción ${Formats.cop(club.enrollmentFee)} y mensualidad ${Formats.cop(club.monthlyFee)}. '
                'Se pagan cuando el club apruebe la inscripción.',
                style: text.bodySmall,
              ),
            ],
          ],
        ),
      ),
    ];
  }
}

class _StepHeader extends StatelessWidget {
  const _StepHeader({required this.current});

  final int current;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Paso ${current + 1} de ${RegisterScreenState.steps.length}', style: text.labelMedium),
        const SizedBox(height: AppSpace.xs),
        Wrap(
          spacing: AppSpace.sm,
          runSpacing: AppSpace.sm,
          children: [
            for (var i = 0; i < RegisterScreenState.steps.length; i++)
              StatusBadge(
                label: '${i + 1}. ${RegisterScreenState.steps[i]}',
                kind: i == current ? BadgeKind.warning : (i < current ? BadgeKind.success : BadgeKind.neutral),
              ),
          ],
        ),
      ],
    );
  }
}
