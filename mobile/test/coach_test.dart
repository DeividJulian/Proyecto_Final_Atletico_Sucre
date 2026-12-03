import 'package:atletico_sucre/core/links.dart';
import 'package:atletico_sucre/data/models/session_user.dart';
import 'package:atletico_sucre/data/repositories/coach_repository.dart';
import 'package:atletico_sucre/features/profesor/attendance_screen.dart';
import 'package:atletico_sucre/features/profesor/coach_providers.dart';
import 'package:atletico_sucre/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'golden/fixtures.dart';

void main() {
  setUpAll(() => initializeDateFormatting('es'));

  test('one login: each role opens its own panel', () {
    expect(parentUser.homePath, '/hijos');
    expect(coachUser.homePath, '/profesor');
    expect(parentUser.areas, contains('/cuenta'));
    expect(coachUser.areas, isNot(contains('/hijos')));
    const admin = SessionUser(id: 1, phone: null, role: 'coach', isAdmin: true, mustChangePassword: false, displayName: 'Admin');
    expect(admin.isParent, isFalse);
  });

  test('attendance sends only the marked rows', () {
    final sheet = attendanceSheet();
    expect(sheet.pending, 1);
    expect(sheet.records(), [
      {'player_id': 1, 'status': 'present'},
      {'player_id': 3, 'status': 'late'},
    ]);
  });

  test('call and share links', () {
    expect(Links.call('300 111 2233').toString(), 'tel:+573001112233');
    expect(Links.share(coachAnnouncements.first.shareText()).toString(), startsWith('https://wa.me/?text='));
    expect(coachAnnouncements.first.shareText(), contains('Categoría 2014-2015'));
  });

  testWidgets('mark everybody present and save the sheet in one request', (tester) async {
    final repository = FakeCoachRepository();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        coachRepositoryProvider.overrideWithValue(repository),
        coachSessionsProvider.overrideWith((ref, day) async => coachSessions),
      ],
      child: MaterialApp(theme: buildTheme(), home: AttendanceScreen(today: DateTime(2026, 12, 1))),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(ChoiceChip).first);
    await tester.pumpAndSettle();
    expect(find.text('3 deportistas · 1 sin marcar'), findsOneWidget);

    await tester.ensureVisible(find.text('Marcar a todos presentes'));
    await tester.tap(find.text('Marcar a todos presentes'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Guardar asistencia'));
    await tester.tap(find.text('Guardar asistencia'));
    await tester.pumpAndSettle();
    expect(repository.saved!.records().map((r) => r['status']).toSet(), {'present'});
    expect(repository.saved!.records().length, 3);
  });
}
