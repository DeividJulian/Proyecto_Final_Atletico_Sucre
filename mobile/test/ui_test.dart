import 'package:atletico_sucre/app.dart';
import 'package:atletico_sucre/ui/components.dart';
import 'package:atletico_sucre/ui/responsive.dart';
import 'package:atletico_sucre/ui/theme.dart';
import 'package:atletico_sucre/ui/tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Pumps [child] in a phone of [size] dp with a 24 dp gesture bar and the given text scale.
Future<void> _pump(WidgetTester tester, Widget child, {Size size = const Size(360, 800), double scale = 1}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.view.padding = const FakeViewPadding(bottom: 24);
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(MaterialApp(theme: buildTheme(), home: Scaffold(body: child)));
}

void main() {
  group('window sizes', () {
    test('breakpoints of the request', () {
      expect(WindowSize.fromWidth(320), WindowSize.small);
      expect(WindowSize.fromWidth(359), WindowSize.small);
      expect(WindowSize.fromWidth(360), WindowSize.normal);
      expect(WindowSize.fromWidth(411), WindowSize.normal);
      expect(WindowSize.fromWidth(412), WindowSize.large);
      expect(WindowSize.fromWidth(599), WindowSize.large);
      expect(WindowSize.fromWidth(600), WindowSize.medium);
      expect(WindowSize.fromWidth(840), WindowSize.expanded);
      expect(WindowSize.medium.usesRail, isTrue);
      expect(WindowSize.large.usesRail, isFalse);
      expect(WindowSize.expanded.columns, 2);
      expect(WindowSize.normal.columns, 1);
    });

    test('text scale range supported', () {
      expect(minTextScale, 0.85);
      expect(maxTextScale, 2.0);
    });
  });

  group('theme', () {
    test('club colours and bundled title font', () {
      final theme = buildTheme();
      expect(theme.useMaterial3, isTrue);
      expect(theme.colorScheme.primary, ClubColors.red);
      expect(theme.appBarTheme.backgroundColor, ClubColors.black);
      expect(theme.textTheme.headlineMedium?.fontFamily, displayFont);
      expect(theme.extension<ClubPalette>(), isNotNull);
    });
  });

  group('components', () {
    testWidgets('status badges map the statuses', (tester) async {
      await _pump(tester, Column(children: [
        StatusBadge.enrollment('approved', 'Aprobada'),
        StatusBadge.enrollment('pending', 'Pendiente'),
        StatusBadge.account(upToDate: false),
      ]));
      expect(find.text('Aprobada'), findsOneWidget);
      expect(find.text('En mora'), findsOneWidget);
    });

    testWidgets('buttons are at least 48 dp high and long labels wrap at 200 % text', (tester) async {
      await _pump(
        tester,
        const Padding(
          padding: EdgeInsets.all(16),
          child: PrimaryButton(label: 'Enviar comprobante de pago por WhatsApp al club'),
        ),
        size: const Size(320, 640),
        scale: 2,
      );
      expect(tester.takeException(), isNull); // no overflow
      expect(tester.getSize(find.byType(FilledButton)).height, greaterThanOrEqualTo(AppSizes.touch));
    });

    testWidgets('error state retries', (tester) async {
      var retried = false;
      await _pump(tester, ErrorState(message: 'Sin conexión', onRetry: () => retried = true));
      await tester.tap(find.text('Reintentar'));
      expect(retried, isTrue);
    });

    testWidgets('page list leaves room for the gesture bar (edge-to-edge)', (tester) async {
      await _pump(tester, const PageList(children: [Text('Hola')]));
      final list = tester.widget<ListView>(find.byType(ListView));
      final padding = list.padding! as EdgeInsets;
      expect(padding.bottom, greaterThanOrEqualTo(24));
    });

    testWidgets('grid uses two columns on tablets', (tester) async {
      await _pump(tester, const ResponsiveGrid(children: [Text('A'), Text('B')]), size: const Size(800, 1280));
      expect(find.byType(Wrap), findsOneWidget);
      await _pump(tester, const ResponsiveGrid(children: [Text('A'), Text('B')]));
      expect(find.byType(Wrap), findsNothing);
    });
  });
}
