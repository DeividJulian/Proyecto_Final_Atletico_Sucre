import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/labels.dart';
import '../../data/models/registration.dart';
import '../../data/repositories/family_repository.dart';
import '../../ui/components.dart';
import '../../ui/responsive.dart';
import '../../ui/tokens.dart';
import '../auth/auth_controller.dart';
import '../hijos/children_providers.dart';
import '../registro/family_fields.dart';

const _gap = SizedBox(height: AppSpace.lg);

/// "Mi cuenta": who is logged in and the account actions.
class AccountScreen extends ConsumerWidget {
  const AccountScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authControllerProvider).valueOrNull;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Mi cuenta')),
      body: PageList(
        maxWidth: AppSizes.formWidth,
        children: [
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(user?.displayName ?? '', style: text.titleLarge),
                const SizedBox(height: AppSpace.xs),
                Text('Entras con el celular ${Formats.phone(user?.phone ?? '')}', style: text.bodySmall),
              ],
            ),
          ),
          _gap,
          if (user?.isParent ?? false) ...[
            SecondaryButton(label: 'Mis datos', icon: Icons.badge_outlined, onPressed: () => context.push('/cuenta/datos')),
            const SizedBox(height: AppSpace.md),
            SecondaryButton(label: 'Inscribir otro hijo', icon: Icons.person_add_alt, onPressed: () => context.push('/hijos/nuevo')),
            const SizedBox(height: AppSpace.md),
          ] else ...[
            Text(user?.isAdmin ?? false ? 'Administrador del club' : 'Profesor del club', style: text.bodySmall),
            const SizedBox(height: AppSpace.md),
          ],
          SecondaryButton(
            label: 'Cerrar sesión',
            icon: Icons.logout,
            onPressed: () => ref.read(authControllerProvider.notifier).logout(),
          ),
        ],
      ),
    );
  }
}

/// "Mis datos": the guardian edits their profile. The phone is also the login.
class MyDataScreen extends ConsumerStatefulWidget {
  const MyDataScreen({super.key});

  @override
  ConsumerState<MyDataScreen> createState() => _MyDataScreenState();
}

class _MyDataScreenState extends ConsumerState<MyDataScreen> {
  final _form = GlobalKey<FormState>();
  GuardianData? _draft;
  String? _originalPhone;
  bool _saving = false;
  String? _error;

  Future<void> _save() async {
    final draft = _draft;
    if (draft == null || !(_form.currentState?.validate() ?? false) || _saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(familyRepositoryProvider).updateGuardian(draft);
      ref.invalidate(guardianProvider);
      if (!mounted) return;
      final phoneChanged = _originalPhone != draft.phone;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(phoneChanged
            ? 'Datos guardados. Desde ahora entras con el celular ${Formats.phone(draft.phone)}.'
            : 'Datos guardados.'),
      ));
      Navigator.of(context).maybePop();
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(guardianProvider);
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Mis datos')),
      body: data.when(
        loading: () => const PageList(maxWidth: AppSizes.formWidth, children: [SkeletonList(items: 2)]),
        error: (error, _) => PageList(
          maxWidth: AppSizes.formWidth,
          children: [ErrorState(message: error.toString(), onRetry: () => ref.invalidate(guardianProvider))],
        ),
        data: (guardian) {
          _draft ??= guardian;
          _originalPhone ??= guardian.phone;
          return PageList(
            maxWidth: AppSizes.formWidth,
            children: [
              Text('Tu celular es también tu usuario para ingresar: si lo cambias, entra con el número nuevo. '
                  'El documento no se puede cambiar desde aquí.', style: text.bodySmall),
              _gap,
              if (_error != null) ...[NoticeBox(message: _error!), _gap],
              Form(key: _form, child: GuardianFields(data: _draft!, withDocument: false)),
              _gap,
              PrimaryButton(label: _saving ? 'Guardando…' : 'Guardar', busy: _saving, onPressed: _save),
            ],
          );
        },
      ),
    );
  }
}

/// "Inscribir otro hijo": pending until the club approves it. The authorization given at sign-up covers it too.
class AddChildScreen extends ConsumerStatefulWidget {
  const AddChildScreen({super.key, this.today});

  final DateTime? today;

  @override
  ConsumerState<AddChildScreen> createState() => _AddChildScreenState();
}

class _AddChildScreenState extends ConsumerState<AddChildScreen> {
  final _form = GlobalKey<FormState>();
  final _child = PlayerData();
  int _refresh = 0;
  bool _sending = false;
  String? _error;

  Future<void> _send() async {
    if (!(_form.currentState?.validate() ?? false)) {
      setState(() => _error = 'Revisa los campos marcados en rojo.');
      return;
    }
    if (_sending) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final player = await ref.read(familyRepositoryProvider).addPlayer(_child);
      ref.invalidate(childrenProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Inscripción de ${player.firstNames} enviada. El club la revisará pronto.')),
      );
      Navigator.of(context).maybePop();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        if (isJerseyConflict(error)) _refresh++; // the list reloads by itself
      });
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Inscribir otro hijo')),
      body: PageList(
        maxWidth: AppSizes.formWidth,
        children: [
          Text('Quedará pendiente hasta que el club apruebe la inscripción.', style: text.bodySmall),
          _gap,
          if (_error != null) ...[NoticeBox(message: _error!), _gap],
          Form(key: _form, child: PlayerFields(data: _child, refresh: _refresh, today: widget.today, onChanged: () => setState(() {}))),
          _gap,
          Text(
            'Al enviar, la autorización de tratamiento de datos que aceptaste al registrarte (Ley 1581 de 2012) aplica '
            'también a este deportista.',
            style: text.bodySmall,
          ),
          _gap,
          PrimaryButton(label: _sending ? 'Enviando…' : 'Enviar inscripción', busy: _sending, onPressed: _send),
        ],
      ),
    );
  }
}
