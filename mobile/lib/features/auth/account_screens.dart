import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config.dart';
import '../../core/links.dart';
import '../../core/theme.dart';
import '../../core/validators.dart';
import '../../data/repositories/auth_repository.dart';
import '../../shared/widgets.dart';
import '../hijos/children_providers.dart';
import 'auth_controller.dart';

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

  Future<void> _openBot() async {
    final started = _started;
    if (started == null) return;
    final opened = await Links.open(Uri.parse(started.whatsappUrl));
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

  Future<void> _writeToClub() async {
    final club = ref.read(clubProvider).valueOrNull;
    final who = _name.text.trim();
    final text = 'Hola, olvidé mi contraseña de la app del Club Atlético Sucre. '
        '${who.isEmpty ? '' : 'Mi nombre es $who. '}¿Me pueden enviar una clave temporal? Gracias.';
    final opened = await Links.open(Links.whatsapp(club?.whatsapp ?? AppConfig.whatsapp, text));
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No pudimos abrir WhatsApp.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Recuperar contraseña')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text('¿Olvidaste tu contraseña?', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
          const SizedBox(height: 8),
          if (_error != null) ...[
            Text(_error!, style: const TextStyle(color: ClubColors.redDark, fontWeight: FontWeight.w600)),
            const SizedBox(height: 12),
          ],
          ..._stepWidgets(),
          if (_step == _Step.club || _step == _Step.phone || _step == _Step.expired) ..._clubWidgets(),
        ],
      ),
    );
  }

  List<Widget> _stepWidgets() {
    switch (_step) {
      case _Step.loading:
        return const [Center(child: CircularProgressIndicator(color: ClubColors.red))];
      case _Step.phone:
        return [
          const Text('Escribe tu celular. Te daremos un código para enviarlo desde tu WhatsApp y confirmar que eres tú.'),
          const SizedBox(height: 16),
          Form(
            key: _phoneForm,
            child: TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Celular (WhatsApp)', hintText: '321 854 3957'),
              validator: Validators.phone,
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(onPressed: _busy ? null : _start, child: Text(_busy ? 'Generando código…' : 'Continuar')),
        ];
      case _Step.waiting:
        final started = _started!;
        return [
          Text('1. Pulsa "Verificar por WhatsApp": se abre el chat del club con el mensaje RECUPERAR ${started.code}.'),
          const SizedBox(height: 4),
          const Text('2. Envíalo desde el celular con el que te registraste y vuelve a esta pantalla.'),
          const SizedBox(height: 16),
          WhatsAppButton(label: 'Verificar por WhatsApp', onPressed: _openBot),
          const SizedBox(height: 16),
          const Row(
            children: [
              SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.5, color: ClubColors.whatsapp)),
              SizedBox(width: 12),
              Expanded(child: Text('Esperando tu mensaje… El código vence en 10 minutos.')),
            ],
          ),
          TextButton(onPressed: _restart, child: const Text('Usar otro celular')),
        ];
      case _Step.password:
        return [
          const Text('¡Listo, confirmamos que eres tú! Crea tu nueva contraseña.'),
          const SizedBox(height: 16),
          Form(
            key: _passwordForm,
            child: Column(
              children: [
                TextFormField(
                  controller: _password,
                  obscureText: true,
                  decoration: const InputDecoration(
                      labelText: 'Nueva contraseña', helperText: 'Mínimo 8 caracteres, con letras y números.'),
                  validator: Validators.password,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _confirm,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'Repite la contraseña'),
                  validator: (value) => value == _password.text ? null : 'Las contraseñas no coinciden.',
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(onPressed: _busy ? null : _save, child: Text(_busy ? 'Guardando…' : 'Guardar contraseña')),
        ];
      case _Step.expired:
        return [
          const Text('El código venció o ya se usó. Pide uno nuevo.'),
          const SizedBox(height: 12),
          FilledButton(onPressed: _restart, child: const Text('Pedir otro código')),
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

  List<Widget> _clubWidgets() {
    final main = _step == _Step.club;
    return [
      const SizedBox(height: 20),
      if (!main) ...[
        const Divider(),
        const Text('¿No tienes acceso a ese WhatsApp? Pide ayuda al club:', style: TextStyle(color: ClubColors.gray)),
        const SizedBox(height: 8),
      ],
      TextField(
        controller: _name,
        textCapitalization: TextCapitalization.words,
        decoration: const InputDecoration(labelText: 'Tu nombre (opcional)'),
      ),
      const SizedBox(height: 16),
      if (main)
        WhatsAppButton(label: 'Escríbenos por WhatsApp', onPressed: _writeToClub)
      else
        OutlinedButton(onPressed: _writeToClub, child: const Text('Escríbenos por WhatsApp')),
    ];
  }
}

/// Sign-up of a new family. Recommended flow: the website's 4-step form (one place with all the validations and
/// the Ley 1581 consent); afterwards the parent comes back and logs in with their phone.
class RegisterScreen extends StatelessWidget {
  const RegisterScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Inscribe a tu hijo')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text('Inscripción en la página del club', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
          const SizedBox(height: 8),
          const Text(
            'La inscripción se hace en la página web del club (4 pasos: tus datos, los de tus hijos y las '
            'autorizaciones). Cuando termines, vuelve aquí y entra con tu celular y la contraseña que creaste.',
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            icon: const Icon(Icons.open_in_browser),
            label: const Text('Abrir el formulario de inscripción'),
            onPressed: () => Links.open(Links.web('/registro')),
          ),
          const SizedBox(height: 12),
          const Text(
            'Te avisaremos por WhatsApp cuando la inscripción sea aprobada.',
            style: TextStyle(color: ClubColors.gray),
          ),
        ],
      ),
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
      // The router continues to "Mis hijos"
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Crea tu contraseña'),
        automaticallyImplyLeading: false,
        actions: [
          TextButton(
            onPressed: () => ref.read(authControllerProvider.notifier).logout(),
            child: const Text('Salir', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Text(
              'Entraste con una clave temporal. Escríbela y crea una contraseña nueva que solo tú conozcas.',
            ),
            const SizedBox(height: 16),
            if (_error != null) ...[
              Text(_error!, style: const TextStyle(color: ClubColors.redDark, fontWeight: FontWeight.w600)),
              const SizedBox(height: 12),
            ],
            TextFormField(
              controller: _current,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Clave temporal (o contraseña actual)'),
              validator: (value) => Validators.required(value),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _new,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Nueva contraseña', helperText: 'Mínimo 8 caracteres, con letras y números.'),
              validator: Validators.password,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _confirm,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Repite la nueva contraseña'),
              validator: (value) => value == _new.text ? null : 'Las contraseñas no coinciden.',
            ),
            const SizedBox(height: 20),
            FilledButton(onPressed: _saving ? null : _save, child: Text(_saving ? 'Guardando…' : 'Guardar contraseña')),
          ],
        ),
      ),
    );
  }
}
