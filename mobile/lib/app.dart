import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/router.dart';
import 'core/server_status.dart';
import 'ui/components.dart';
import 'ui/theme.dart';

/// Text scale range supported without overflow (system setting 85 % to 200 %).
const minTextScale = 0.85;
const maxTextScale = 2.0;

class AtleticoSucreApp extends ConsumerWidget {
  const AtleticoSucreApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: 'Atlético Sucre',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      routerConfig: ref.watch(routerProvider),
      locale: const Locale('es', 'CO'),
      supportedLocales: const [Locale('es', 'CO'), Locale('es')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) => AppFrame(child: child ?? const SizedBox.shrink()),
    );
  }
}

/// Wraps every screen: clamps the system text scale and shows "Conectando con el servidor…" on top.
/// While the banner is visible it already covers the status bar, so the screen below does not add that space again.
class AppFrame extends ConsumerWidget {
  const AppFrame({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(serverStatusProvider);
    final bannerVisible = status == ServerStatus.waking || status == ServerStatus.offline;
    return MediaQuery.withClampedTextScaling(
      minScaleFactor: minTextScale,
      maxScaleFactor: maxTextScale,
      child: Column(
        children: [
          const ServerBanner(),
          Expanded(
            child: bannerVisible ? MediaQuery.removePadding(context: context, removeTop: true, child: child) : child,
          ),
        ],
      ),
    );
  }
}
