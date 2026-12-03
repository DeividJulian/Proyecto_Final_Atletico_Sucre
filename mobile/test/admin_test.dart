import 'package:atletico_sucre/features/admin/admin_manage.dart';
import 'package:atletico_sucre/features/admin/crud_screen.dart';
import 'package:atletico_sucre/data/repositories/admin_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden/fixtures.dart';

void main() {
  test('one login: an admin opens the admin panel only', () {
    expect(adminUser.homePath, '/admin');
    expect(adminUser.areas, ['/admin']);
    expect(coachUser.areas, isNot(contains('/admin')));
    expect(parentUser.areas, isNot(contains('/admin')));
  });

  testWidgets('editing a coach keeps the fields the form does not show (credentials)', (tester) async {
    final repository = FakeAdminRepository();
    await tester.pumpWidget(ProviderScope(
      overrides: [adminRepositoryProvider.overrideWithValue(repository)],
      child: MaterialApp(home: Scaffold(body: CrudForm(config: coachProfileConfig, item: adminCoaches.first))),
    ));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'Cargo'), 'Director deportivo');
    await tester.ensureVisible(find.text('Guardar'));
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();

    final sent = repository.saved['/admin/coaches']!;
    expect(sent['role_title'], 'Director deportivo');
    expect(sent['credentials'], ['Licencia A FCF']);
    expect(sent.containsKey('id'), isFalse);
  });

  testWidgets('a training session form only accepts times like 14:30', (tester) async {
    final repository = FakeAdminRepository();
    final sessions = catalogConfigs.firstWhere((c) => c.endpoint == '/admin/training-sessions');
    await tester.pumpWidget(ProviderScope(
      overrides: [adminRepositoryProvider.overrideWithValue(repository)],
      child: MaterialApp(home: Scaffold(body: CrudForm(config: sessions))),
    ));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'Hora de inicio'), '3 pm');
    await tester.ensureVisible(find.text('Guardar'));
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(find.text('Escribe la hora así: 14:30'), findsOneWidget);
    expect(repository.saved, isEmpty);
  });
}
