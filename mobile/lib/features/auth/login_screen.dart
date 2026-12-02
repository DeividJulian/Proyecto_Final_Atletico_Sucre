import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/validators.dart';
import '../../ui/components.dart';
import '../../ui/responsive.dart';
import '../../ui/theme.dart';
import '../../ui/tokens.dart';
import 'auth_controller.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  bool _loading = false;
  bool _showPassword = false;
  String? _error;

  @override
  void dispose() {
    _phone.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_form.currentState?.validate() ?? false) || _loading) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await ref.read(authControllerProvider.notifier).login(_phone.text, _password.text);
      // The router opens the panel
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = ClubPalette.of(context);
    final text = Theme.of(context).textTheme;
    final onDark = Theme.of(context).colorScheme.onInverseSurface;
    final size = WindowSize.of(context);
    final crest = size == WindowSize.small ? AppSizes.crest * 0.7 : AppSizes.crest;

    return Scaffold(
      backgroundColor: palette.dark,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.all(size.gutter),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: AppSizes.formWidth),
              child: Column(
                children: [
                  ClubCrest(size: crest),
                  const SizedBox(height: AppSpace.md),
                  Text(
                    'ATLÉTICO SUCRE',
                    textAlign: TextAlign.center,
                    style: text.headlineMedium?.copyWith(color: onDark, letterSpacing: 1),
                  ),
                  Text(
                    'EMBAJADORES DEL SUR',
                    textAlign: TextAlign.center,
                    style: text.labelLarge?.copyWith(color: palette.goldLight, letterSpacing: 2),
                  ),
                  const SizedBox(height: AppSpace.xl),
                  AppCard(
                    padding: EdgeInsets.all(size == WindowSize.small ? AppSpace.lg : AppSpace.xl),
                    child: Form(
                      key: _form,
                      child: AutofillGroup(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text('Ingresar', style: text.headlineSmall),
                            const SizedBox(height: AppSpace.xs),
                            Text('Entra con tu número de WhatsApp', style: text.bodySmall),
                            const SizedBox(height: AppSpace.lg),
                            if (_error != null) ...[
                              NoticeBox(message: _error!),
                              const SizedBox(height: AppSpace.md),
                            ],
                            TextFormField(
                              controller: _phone,
                              keyboardType: TextInputType.phone,
                              autofillHints: const [AutofillHints.telephoneNumberNational],
                              textInputAction: TextInputAction.next,
                              decoration: const InputDecoration(labelText: 'Celular (WhatsApp)', hintText: '321 854 3957'),
                              validator: Validators.phone,
                            ),
                            const SizedBox(height: AppSpace.md),
                            TextFormField(
                              controller: _password,
                              obscureText: !_showPassword,
                              autofillHints: const [AutofillHints.password],
                              textInputAction: TextInputAction.done,
                              onFieldSubmitted: (_) => _submit(),
                              decoration: InputDecoration(
                                labelText: 'Contraseña',
                                suffixIcon: IconButton(
                                  tooltip: _showPassword ? 'Ocultar contraseña' : 'Ver contraseña',
                                  icon: Icon(_showPassword ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                                  onPressed: () => setState(() => _showPassword = !_showPassword),
                                ),
                              ),
                              validator: (value) => Validators.required(value),
                            ),
                            const SizedBox(height: AppSpace.xl),
                            PrimaryButton(label: _loading ? 'Ingresando…' : 'Ingresar', busy: _loading, onPressed: _submit),
                            const SizedBox(height: AppSpace.sm),
                            TextButton(
                              onPressed: () => context.push('/recuperar-clave'),
                              child: const Text('¿Olvidaste tu contraseña?', textAlign: TextAlign.center),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpace.lg),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: onDark,
                      side: BorderSide(color: onDark, width: 1.5),
                      minimumSize: const Size(double.infinity, AppSizes.buttonHeight),
                    ),
                    onPressed: () => context.push('/registro'),
                    child: const Text('Inscribe a tu hijo', textAlign: TextAlign.center),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
