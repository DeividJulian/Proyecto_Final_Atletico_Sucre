import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config.dart';
import '../../core/links.dart';
import '../../core/theme.dart';
import '../../core/validators.dart';
import '../../shared/widgets.dart';
import '../hijos/children_providers.dart';
import 'auth_controller.dart';

/// "¿Olvidaste tu contraseña?": there is no email. The parent writes to the club by WhatsApp and an admin sends
/// back a temporary password; on the next login the app asks for a new one.
class RecoverPasswordScreen extends ConsumerStatefulWidget {
  const RecoverPasswordScreen({super.key});

  @override
  ConsumerState<RecoverPasswordScreen> createState() => _RecoverPasswordScreenState();
}

class _RecoverPasswordScreenState extends ConsumerState<RecoverPasswordScreen> {
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _write() async {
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
          const Text(
            'Escríbenos por WhatsApp desde el celular con el que te registraste y te enviamos una clave temporal. '
            'Al entrar con ella, la app te pedirá crear una nueva.',
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Tu nombre (opcional)'),
          ),
          const SizedBox(height: 20),
          WhatsAppButton(label: 'Escríbenos por WhatsApp', onPressed: _write),
        ],
      ),
    );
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
