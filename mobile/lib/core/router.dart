import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/auth/account_screens.dart';
import '../features/auth/auth_controller.dart';
import '../features/auth/login_screen.dart';
import '../features/avisos/announcements_screen.dart';
import '../features/cuenta/account_screens.dart';
import '../features/hijos/child_detail_screen.dart';
import '../features/hijos/children_screen.dart';
import '../features/profesor/attendance_screen.dart';
import '../features/profesor/categories_screen.dart';
import '../features/profesor/coach_announcements_screen.dart';
import '../features/profesor/coach_player_screen.dart';
import '../features/registro/register_screen.dart';
import '../ui/app_shell.dart';
import '../ui/components.dart';
import '../ui/theme.dart';
import '../ui/tokens.dart';

const _publicPaths = {'/login', '/registro', '/recuperar-clave'};

/// Navigation with redirect by session: without a session only the public screens; with one, the parent's panel
/// (bottom bar on phones, navigation rail on tablets).
final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier<int>(0);
  ref.listen(authControllerProvider, (_, __) => refresh.value++);
  ref.onDispose(refresh.dispose);

  return GoRouter(
    initialLocation: '/hijos',
    refreshListenable: refresh,
    redirect: (context, state) {
      final auth = ref.read(authControllerProvider);
      final path = state.matchedLocation;
      if (auth.isLoading && !auth.hasValue) return path == '/inicio' ? null : '/inicio';
      final user = auth.valueOrNull;
      if (user == null) return _publicPaths.contains(path) ? null : '/login';
      // Logged in with a temporary password sent by WhatsApp: a new password comes first
      if (user.mustChangePassword) return path == '/cambiar-clave' ? null : '/cambiar-clave';
      if (_publicPaths.contains(path) || path == '/inicio' || path == '/cambiar-clave') return user.homePath;
      // Each role only opens its own panel (one login for everybody)
      if (!user.areas.any((area) => path == area || path.startsWith('$area/'))) return user.homePath;
      return null;
    },
    routes: [
      GoRoute(path: '/inicio', builder: (_, __) => const SplashScreen()),
      GoRoute(path: '/login', builder: (_, __) => const LoginScreen()),
      GoRoute(path: '/registro', builder: (_, __) => const RegisterScreen()),
      GoRoute(path: '/recuperar-clave', builder: (_, __) => const RecoverPasswordScreen()),
      GoRoute(path: '/cambiar-clave', builder: (_, __) => const ChangePasswordScreen()),
      _coachShell(),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => AppShell(
          shell: shell,
          destinations: const [
            ShellDestination(label: 'Mis hijos', icon: Icons.family_restroom_outlined, selectedIcon: Icons.family_restroom),
            ShellDestination(label: 'Avisos', icon: Icons.campaign_outlined, selectedIcon: Icons.campaign),
            ShellDestination(label: 'Mi cuenta', icon: Icons.person_outline, selectedIcon: Icons.person),
          ],
        ),
        branches: [
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/hijos',
              builder: (_, __) => const ChildrenScreen(),
              routes: [
                // Before ':id', so "nuevo" is not read as a child id
                GoRoute(path: 'nuevo', builder: (_, __) => const AddChildScreen()),
                GoRoute(
                  path: ':id',
                  builder: (_, state) => ChildDetailScreen(playerId: int.parse(state.pathParameters['id']!)),
                ),
              ],
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: '/avisos', builder: (_, __) => const AnnouncementsScreen()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/cuenta',
              builder: (_, __) => const AccountScreen(),
              routes: [GoRoute(path: 'datos', builder: (_, __) => const MyDataScreen())],
            ),
          ]),
        ],
      ),
    ],
  );
});

/// Coach panel: attendance, categories (players and their sheet), notices and account.
StatefulShellRoute _coachShell() => StatefulShellRoute.indexedStack(
      builder: (context, state, shell) => AppShell(
        shell: shell,
        destinations: const [
          ShellDestination(label: 'Asistencia', icon: Icons.fact_check_outlined, selectedIcon: Icons.fact_check),
          ShellDestination(label: 'Categorías', icon: Icons.groups_outlined, selectedIcon: Icons.groups),
          ShellDestination(label: 'Avisos', icon: Icons.campaign_outlined, selectedIcon: Icons.campaign),
          ShellDestination(label: 'Mi cuenta', icon: Icons.person_outline, selectedIcon: Icons.person),
        ],
      ),
      branches: [
        StatefulShellBranch(routes: [GoRoute(path: '/profesor', builder: (_, __) => const AttendanceScreen())]),
        StatefulShellBranch(routes: [
          GoRoute(
            path: '/profesor/categorias',
            builder: (_, __) => const CoachCategoriesScreen(),
            routes: [
              GoRoute(
                path: ':id',
                builder: (_, state) => CategoryPlayersScreen(
                  categoryId: int.parse(state.pathParameters['id']!),
                  title: state.uri.queryParameters['nombre'] ?? 'Deportistas',
                ),
              ),
            ],
          ),
          GoRoute(
            path: '/profesor/deportistas/:id',
            builder: (_, state) => CoachPlayerScreen(playerId: int.parse(state.pathParameters['id']!)),
          ),
        ]),
        StatefulShellBranch(routes: [GoRoute(path: '/profesor/avisos', builder: (_, __) => const CoachAnnouncementsScreen())]),
        StatefulShellBranch(routes: [GoRoute(path: '/profesor/cuenta', builder: (_, __) => const AccountScreen())]),
      ],
    );

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = ClubPalette.of(context);
    return Scaffold(
      backgroundColor: palette.dark,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ClubCrest(),
            const SizedBox(height: AppSpace.xl),
            CircularProgressIndicator(color: palette.gold),
          ],
        ),
      ),
    );
  }
}
