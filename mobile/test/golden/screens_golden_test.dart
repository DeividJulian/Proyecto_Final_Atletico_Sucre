// Screenshots of the main screens in 6 window sizes and 2 text scales (CI uploads them as an artifact).
// Each case also fails if anything overflows (Flutter reports RenderFlex overflows as test errors).
@Tags(['golden'])
library;

import 'dart:io';

import 'package:atletico_sucre/app.dart';
import 'package:atletico_sucre/core/router.dart';
import 'package:atletico_sucre/data/models/session_user.dart';
import 'package:atletico_sucre/features/registro/register_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'fixtures.dart';

/// Window sizes (dp) from Android Go phones to big tablets.
const sizes = [Size(320, 640), Size(360, 800), Size(393, 873), Size(412, 915), Size(600, 1024), Size(800, 1280)];
const scales = [1.0, 1.5];
const pixelRatio = 2.0;

Future<void> _loadFonts() async {
  final oswald = FontLoader('Oswald')..addFont(rootBundle.load('assets/fonts/Oswald-Variable.ttf'));
  await oswald.load();
  // Body text uses Roboto (Android's system font) and icons use Material Icons: both come with the Flutter SDK
  final root = Platform.environment['FLUTTER_ROOT'];
  final dir = root == null ? null : Directory('$root/bin/cache/artifacts/material_fonts');
  if (dir == null || !dir.existsSync()) return;
  final roboto = FontLoader('Roboto');
  final icons = FontLoader('MaterialIcons');
  for (final file in dir.listSync().whereType<File>()) {
    final name = file.uri.pathSegments.last;
    if (name.startsWith('Roboto-') && name.endsWith('.ttf') && !name.contains('Italic')) {
      roboto.addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())));
    } else if (name == 'MaterialIcons-Regular.otf') {
      icons.addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())));
    }
  }
  await roboto.load();
  await icons.load();
}

String _name(String screen, Size size, double scale) =>
    'goldens/${screen}_${size.width.toInt()}x${size.height.toInt()}_x${scale.toStringAsFixed(1)}.png';

/// Pumps the real app (router, theme, frame) with fake data, in the given window, at the given route.
Future<void> _pumpApp(
  WidgetTester tester, {
  required Size size,
  required double scale,
  required String location,
  bool signedIn = true,
  SessionUser user = parentUser,
  Future<void> Function(WidgetTester tester)? then,
}) async {
  tester.view.physicalSize = size * pixelRatio;
  tester.view.devicePixelRatio = pixelRatio;
  // Edge-to-edge phone: status bar with a camera cutout on top, gesture bar at the bottom
  tester.view.padding = const FakeViewPadding(top: 32 * pixelRatio, bottom: 24 * pixelRatio);
  tester.view.viewPadding = const FakeViewPadding(top: 32 * pixelRatio, bottom: 24 * pixelRatio);
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

  final container = ProviderContainer(overrides: overrides(user: signedIn ? user : null));
  addTearDown(container.dispose);
  await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const AtleticoSucreApp()));
  await tester.pumpAndSettle();
  container.read(routerProvider).go(location);
  await tester.pumpAndSettle();
  if (then != null) {
    await then(tester);
    await tester.pumpAndSettle();
  }
  // Decode the crest image for real before the screenshot
  await tester.runAsync(() async {
    for (final element in find.byType(Image).evaluate()) {
      final image = element.widget as Image;
      await precacheImage(image.image, element);
    }
  });
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('es');
    await _loadFonts();
  });

  final screens = <String, ({String location, bool signedIn, Future<void> Function(WidgetTester)? then})>{
    'login': (location: '/login', signedIn: false, then: null),
    'recuperar_clave': (location: '/recuperar-clave', signedIn: false, then: null),
    'mis_hijos': (location: '/hijos', signedIn: true, then: null),
    'ficha_hijo': (location: '/hijos/1', signedIn: true, then: null),
    'pagos_hijo': (
      location: '/hijos/1',
      signedIn: true,
      then: (tester) async => DefaultTabController.of(tester.element(find.byType(TabBarView))).animateTo(2),
    ),
    'avisos': (location: '/avisos', signedIn: true, then: null),
    'registro_acudiente': (location: '/registro', signedIn: false, then: null),
    'registro_hijos': (
      location: '/registro',
      signedIn: false,
      then: (tester) async {
        final state = tester.state<RegisterScreenState>(find.byType(RegisterScreen));
        state.children.first
          ..firstNames = 'Mateo Alejandro'
          ..birthDate = DateTime(2015, 5, 10)
          ..sex = 'M';
        state.showStep(1);
        await tester.pump(const Duration(milliseconds: 400)); // jersey list (debounced)
      },
    ),
    'registro_autorizaciones': (
      location: '/registro',
      signedIn: false,
      then: (tester) async => tester.state<RegisterScreenState>(find.byType(RegisterScreen)).showStep(2),
    ),
    'inscribir_hijo': (location: '/hijos/nuevo', signedIn: true, then: null),
    'mi_cuenta': (location: '/cuenta', signedIn: true, then: null),
    'mis_datos': (location: '/cuenta/datos', signedIn: true, then: null),
  };

  // Coach panel (signed in as a coach)
  final coachScreens = <String, ({String location, Future<void> Function(WidgetTester)? then})>{
    'profesor_asistencia': (
      location: '/profesor',
      then: (tester) async {
        await tester.tap(find.byType(ChoiceChip).first);
        await tester.pumpAndSettle();
      },
    ),
    'profesor_categorias': (location: '/profesor/categorias', then: null),
    'profesor_deportista': (location: '/profesor/deportistas/1', then: null),
    'profesor_avisos': (location: '/profesor/avisos', then: null),
  };

  // Admin panel (a coach with admin permissions)
  final adminScreens = <String, ({String location, Future<void> Function(WidgetTester)? then})>{
    'admin_resumen': (location: '/admin', then: null),
    'admin_inscripciones': (location: '/admin/inscripciones', then: null),
    'admin_pagos': (location: '/admin/pagos', then: null),
    'admin_recordatorios': (location: '/admin/recordatorios', then: null),
    'admin_mas': (location: '/admin/mas', then: null),
    'admin_deportistas': (location: '/admin/mas/deportistas', then: null),
    'admin_riesgo': (location: '/admin/mas/riesgo', then: null),
    'admin_profesores': (location: '/admin/mas/profesores', then: null),
    'admin_catalogo': (location: '/admin/mas/catalogo', then: null),
    'admin_ajustes': (location: '/admin/mas/ajustes', then: null),
    'admin_galeria': (location: '/admin/mas/galeria', then: null),
  };

  for (final entry in adminScreens.entries) {
    for (final size in sizes) {
      for (final scale in scales) {
        testWidgets('${entry.key} ${size.width.toInt()}x${size.height.toInt()} texto x$scale', (tester) async {
          await _pumpApp(tester, size: size, scale: scale, location: entry.value.location, user: adminUser, then: entry.value.then);
          await expectLater(find.byType(AtleticoSucreApp), matchesGoldenFile(_name(entry.key, size, scale)));
        });
      }
    }
  }

  for (final entry in coachScreens.entries) {
    for (final size in sizes) {
      for (final scale in scales) {
        testWidgets('${entry.key} ${size.width.toInt()}x${size.height.toInt()} texto x$scale', (tester) async {
          await _pumpApp(tester, size: size, scale: scale, location: entry.value.location, user: coachUser, then: entry.value.then);
          await expectLater(find.byType(AtleticoSucreApp), matchesGoldenFile(_name(entry.key, size, scale)));
        });
      }
    }
  }

  for (final entry in screens.entries) {
    for (final size in sizes) {
      for (final scale in scales) {
        testWidgets('${entry.key} ${size.width.toInt()}x${size.height.toInt()} texto x$scale', (tester) async {
          await _pumpApp(
            tester,
            size: size,
            scale: scale,
            location: entry.value.location,
            signedIn: entry.value.signedIn,
            then: entry.value.then,
          );
          await expectLater(find.byType(AtleticoSucreApp), matchesGoldenFile(_name(entry.key, size, scale)));
        });
      }
    }
  }
}
