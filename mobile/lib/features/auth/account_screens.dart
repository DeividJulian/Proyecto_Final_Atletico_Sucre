import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config.dart';
import '../../core/links.dart';
import '../../core/validators.dart';
import '../../data/repositories/auth_repository.dart';
import '../../ui/components.dart';
import '../../ui/responsive.dart';
import '../../ui/tokens.dart';
import '../hijos/children_providers.dart';
import 'auth_controller.dart';

/// Scrollable form page: readable width, keyboard-safe (scrolls instead of overflowing) and inside the safe area.
class FormPage extends StatelessWidget {
  const FormPage({super.key, required this.title, required this.children, this.actions, this.showBack = true});

  final String title;
  final List<Widget> children;
  final List<Widget>? actions;
  final bool showBack;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title), automaticallyImplyLeading: showBack, actions: actions),
      body: PageList(
        maxWidth: AppSizes.formWidth,
        children: [
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
        ],
      ),
    );
  }
}

const _gap = SizedBox(height: AppSpace.lg);
const _smallGap = SizedBox(height: AppSpace.sm);

/// "¿Olvidaste tu contraseña?" without email.
/// - With the club's WhatsApp bot: the parent sends "RECUPERAR <code>" from their own WhatsApp; the app checks every
///   3 s and, once WhatsApp confirms it, asks for the new password.
/// - Without the bot (or if the parent has no access to that WhatsApp): write to the club for a temporary password.
class RecoverPasswordScreen extends ConsumerStatefulWidget {
  const RecoverPasswordScreen({super.key, this.pollEvery = const Duration(seconds: 3)});

  final Duration pollEvery;

  @override
  ConsumerState<RecoverPasswordScreen> createState() => _RecoverPasswordScreenState();
}

enum _Step { loading, club, phone, waiting, password, expired }

class _RecoverPasswordScreenState extends ConsumerState<RecoverPasswordScreen> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _phoneForm = GlobalKey<FormState>();
  final _passwordForm = GlobalKey<FormState>();
  _Step _step = _Step.loading;
  RecoveryStart? _started;
  String? _resetToken;
  String? _error;
  bool _busy = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _loadMethods();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _name.dispose();
    _phone.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _loadMethods() async {
    var enabled = false;
    try {
      enabled = await ref.read(authRepositoryProvider).recoveryByWhatsAppEnabled();
    } catch (_) {
      enabled = false;
    }
    if (mounted) setState(() => _step = enabled ? _Step.phone : _Step.club);
  }

  Future<void> _start() async {
    if (!(_phoneForm.currentState?.validate() ?? false) || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final started = await ref.read(authRepositoryProvider).recoveryStart(_phone.text);
      if (!mounted) return;
      setState(() {
        _started = started;
        _step = _Step.waiting;
      });
      _timer?.cancel();
      _timer = Timer.periodic(widget.pollEvery, (_) => _poll());
      _poll();
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _poll() async {
    final started = _started;
    if (started == null || _step != _Step.waiting) return;
    try {
      final status = await ref.read(authRepositoryProvider).recoveryStatus(started.requestId);
      if (!mounted || _step != _Step.waiting) return;
      if (status.isVerified) {
        _timer?.cancel();
        setState(() {
          _resetToken = status.resetToken;
          _step = _Step.password;
        });
      } else if (status.isFinished) {
        _timer?.cancel();
        setState(() => _step = _Step.expired);
      }
    } catch (_) {
      // Keep waiting: a dropped connection while the parent is in WhatsApp is normal
    }
  }

  Future<void> _open(Uri uri) async {
    final opened = await Links.open(uri);
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No pudimos abrir WhatsApp.')));
    }
  }

  Future<void> _save() async {
    final token = _resetToken;
    if (token == null || !(_passwordForm.currentState?.validate() ?? false) || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authRepositoryProvider).recoveryReset(token, _password.text);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Contraseña actualizada. Ya puedes ingresar con tu celular.')),
      );
      Navigator.of(context).maybePop();
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _restart() {
    _timer?.cancel();
    setState(() {
      _started = null;
      _resetToken = null;
      _error = null;
      _step = _Step.phone;
    });
  }

  void _writeToClub() {
    final club = ref.read(clubProvider).valueOrNull;
    final who = _name.text.trim();
    final text = 'Hola, olvidé mi contraseña de la app del Club Atlético Sucre. '
        '${who.isEmpty ? '' : 'Mi nombre es $who. '}¿Me pueden enviar una clave temporal? Gracias.';
    _open(Links.whatsapp(club?.whatsapp ?? AppConfig.whatsapp, text));
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return FormPage(
      title: 'Recuperar contraseña',
      children: [
        Text('¿Olvidaste tu contraseña?', style: text.headlineSmall),
        _smallGap,
        if (_error != null) ...[NoticeBox(message: _error!), _gap],
        ..._stepWidgets(text),
        if (_step == _Step.club || _step == _Step.phone || _step == _Step.expired) ..._clubWidgets(text),
      ],
    );
  }

  List<Widget> _stepWidgets(TextTheme text) {
    switch (_step) {
      case _Step.loading:
        return const [SkeletonBox(height: AppSizes.buttonHeight), _gap, SkeletonBox(height: AppSizes.buttonHeight)];
      case _Step.phone:
        return [
          const Text('Escribe tu celular. Te daremos un código para enviarlo desde tu WhatsApp y confirmar que eres tú.'),
          _gap,
          Form(
            key: _phoneForm,
            child: TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _start(),
              decoration: const InputDecoration(labelText: 'Celular (WhatsApp)', hintText: '321 854 3957'),
              validator: Validators.phone,
            ),
          ),
          _gap,
          PrimaryButton(label: _busy ? 'Generando código…' : 'Continuar', busy: _busy, onPressed: _start),
        ];
      case _Step.waiting:
        final started = _started!;
        return [
          Text('1. Pulsa "Verificar por WhatsApp": se abre el chat del club con el mensaje RECUPERAR ${started.code}.'),
          _smallGap,
          const Text('2. Envíalo desde el celular con el que te registraste y vuelve a esta pantalla.'),
          _gap,
          WhatsAppButton(label: 'Verificar por WhatsApp', onPressed: () => _open(Uri.parse(started.whatsappUrl))),
          _gap,
          Row(
            children: [
              const SizedBox.square(dimension: AppSizes.spinner, child: CircularProgressIndicator(strokeWidth: 2.5)),
              const SizedBox(width: AppSpace.md),
              Expanded(child: Text('Esperando tu mensaje… El código vence en 10 minutos.', style: text.bodySmall)),
            ],
          ),
          _smallGap,
          TextButton(onPressed: _restart, child: const Text('Usar otro celular')),
        ];
      case _Step.password:
        return [
          const Text('¡Listo, confirmamos que eres tú! Crea tu nueva contraseña.'),
          _gap,
          Form(
            key: _passwordForm,
            child: Column(
              children: [
                TextFormField(
                  controller: _password,
                  obscureText: true,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'Nueva contraseña',
                    helperText: 'Mínimo 8 caracteres, con letras y números.',
                  ),
                  validator: Validators.password,
                ),
                const SizedBox(height: AppSpace.md),
                TextFormField(
                  controller: _confirm,
                  obscureText: true,
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: (_) => _save(),
                  decoration: const InputDecoration(labelText: 'Repite la contraseña'),
                  validator: (value) => value == _password.text ? null : 'Las contraseñas no coinciden.',
                ),
              ],
            ),
          ),
          _gap,
          PrimaryButton(label: _busy ? 'Guardando…' : 'Guardar contraseña', busy: _busy, onPressed: _save),
        ];
      case _Step.expired:
        return [
          const Text('El código venció o ya se usó. Pide uno nuevo.'),
          _gap,
          PrimaryButton(label: 'Pedir otro código', onPressed: _restart),
        ];
      case _Step.club:
        return const [
          Text(
            'Escríbenos por WhatsApp desde el celular con el que te registraste y te enviamos una clave temporal. '
            'Al entrar con ella, la app te pedirá crear una nueva.',
          ),
        ];
    }
  }

  List<Widget> _clubWidgets(TextTheme text) {
    final main = _step == _Step.club;
    return [
      if (!main) ...[
        const Divider(),
        Text('¿No tienes acceso a ese WhatsApp? Pide ayuda al club:', style: text.bodySmall),
      ],
      _gap,
      TextField(
        controller: _name,
        textCapitalization: TextCapitalization.words,
        decoration: const InputDecoration(labelText: 'Tu nombre (opcional)'),
      ),
      _gap,
      if (main)
        WhatsAppButton(label: 'Escríbenos por WhatsApp', onPressed: _writeToClub)
      else
        SecondaryButton(label: 'Escríbenos por WhatsApp', onPressed: _writeToClub),
    ];
  }
}

/// Sign-up of a new family (part 2 of the redesign moves the 4-step form into the app).
class RegisterScreen extends StatelessWidget {
  const RegisterScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return FormPage(
      title: 'Inscribe a tu hijo',
      children: [
        Text('Inscripción en la página del club', style: text.headlineSmall),
        _smallGap,
        const Text(
          'La inscripción se hace en la página web del club (4 pasos: tus datos, los de tus hijos y las '
          'autorizaciones). Cuando termines, vuelve aquí y entra con tu celular y la contraseña que creaste.',
        ),
        _gap,
        PrimaryButton(
          label: 'Abrir el formulario de inscripción',
          icon: Icons.open_in_browser,
          onPressed: () => Links.open(Links.web('/registro')),
        ),
        _gap,
        Text('Te avisaremos por WhatsApp cuando la inscripción sea aprobada.', style: text.bodySmall),
      ],
    );
  }
}

/// Shown after logging in with a temporary password (must_change_password): a new password is required.
class ChangePasswordScreen extends ConsumerStatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  ConsumerState<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends ConsumerState<ChangePasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _new = TextEditingController();
  final _confirm = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _new.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_form.currentState?.validate() ?? false) || _saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(authControllerProvider.notifier).changePassword(_current.text, _new.text);
      // The router continues to the panel
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final onBar = Theme.of(context).appBarTheme.foregroundColor;
    return FormPage(
      title: 'Crea tu contraseña',
      showBack: false,
      actions: [
        TextButton(
          onPressed: () => ref.read(authControllerProvider.notifier).logout(),
          child: Text('Salir', style: TextStyle(color: onBar)),
        ),
      ],
      children: [
        const Text('Entraste con una clave temporal. Escríbela y crea una contraseña nueva que solo tú conozcas.'),
        _gap,
        if (_error != null) ...[NoticeBox(message: _error!), _gap],
        Form(
          key: _form,
          child: Column(
            children: [
              TextFormField(
                controller: _current,
                obscureText: true,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(labelText: 'Clave temporal (o contraseña actual)'),
                validator: (value) => Validators.required(value),
              ),
              const SizedBox(height: AppSpace.md),
              TextFormField(
                controller: _new,
                obscureText: true,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Nueva contraseña',
                  helperText: 'Mínimo 8 caracteres, con letras y números.',
                ),
                validator: Validators.password,
              ),
              const SizedBox(height: AppSpace.md),
              TextFormField(
                controller: _confirm,
                obscureText: true,
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => _save(),
                decoration: const InputDecoration(labelText: 'Repite la nueva contraseña'),
                validator: (value) => value == _new.text ? null : 'Las contraseñas no coinciden.',
              ),
            ],
          ),
        ),
        _gap,
        PrimaryButton(label: _saving ? 'Guardando…' : 'Guardar contraseña', busy: _saving, onPressed: _save),
      ],
    );
  }
}
