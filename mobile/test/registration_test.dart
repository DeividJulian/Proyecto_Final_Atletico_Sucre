import 'package:atletico_sucre/core/api_client.dart';
import 'package:atletico_sucre/data/models/registration.dart';
import 'package:atletico_sucre/data/repositories/public_repository.dart';
import 'package:atletico_sucre/features/registro/family_fields.dart';
import 'package:atletico_sucre/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden/fixtures.dart';

void main() {
  group('registration data', () {
    test('player and guardian payloads use the API names and normalized values', () {
      final player = PlayerData(
        firstNames: ' Juan ', lastNames: 'Gómez', documentNumber: '1.085.333.444', birthDate: DateTime(2015, 5, 10),
        sex: 'M', schoolName: 'Champagnat', schoolShift: 'morning', eps: 'Nueva EPS', emergencyName: 'Pedro Gómez',
        emergencyPhone: '+57 300 111 2233', jerseyNumber: 100,
      );
      final json = player.toJson();
      expect(json['first_names'], 'Juan');
      expect(json['document_number'], '1085333444');
      expect(json['birth_date'], '2015-05-10');
      expect(json['emergency_contact_phone'], '3001112233');
      expect(json['jersey_number'], 100);
      expect(json['allergies'], isNull);

      final update = guardian.toUpdateJson();
      expect(update.containsKey('document_number'), isFalse);
      expect(update['phone'], '3000000001');
    });

    test('siblings in the same category can not repeat a number', () {
      final a = PlayerData(jerseyNumber: 9)..jerseyCategoryId = 4;
      final b = PlayerData(jerseyNumber: 5)..jerseyCategoryId = 4;
      final c = PlayerData(jerseyNumber: 3)..jerseyCategoryId = 7;
      expect(reservedBySiblings([a, b, c], a), [5]);
      expect(reservedBySiblings([a, b, c], c), isEmpty);
    });

    test('a 409 about the number is recognized', () {
      expect(isJerseyConflict(ApiException('Ese número ya no está disponible, elige otro.', status: 409)), isTrue);
      expect(isJerseyConflict(ApiException('Ya existe una cuenta con ese celular.', status: 409)), isFalse);
      expect(siblingDraftKeepsFamilyData(), isTrue);
    });
  });

  group('jersey selector', () {
    Future<void> pump(WidgetTester tester, Widget child) => tester.pumpWidget(ProviderScope(
          overrides: [publicRepositoryProvider.overrideWithValue(FakePublicRepository())],
          child: MaterialApp(theme: buildTheme(), home: Scaffold(body: SingleChildScrollView(child: child))),
        ));

    testWidgets('asks for birth date and sex first', (tester) async {
      await pump(tester, JerseySelector(birthDate: null, sex: null, value: null, onChanged: (_) {}));
      expect(find.text('Primero la fecha de nacimiento y el sexo'), findsOneWidget);
    });

    testWidgets('lists the free numbers, hides siblings\' numbers and clears a reserved choice', (tester) async {
      int? chosen = 12;
      int? category;
      await pump(
        tester,
        StatefulBuilder(
          builder: (context, setState) => JerseySelector(
            birthDate: DateTime(2015, 5, 10),
            sex: 'M',
            value: chosen,
            reserved: const [12],
            onChanged: (n) => setState(() => chosen = n),
            onCategory: (id) => category = id,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(category, 4);
      expect(find.textContaining('números libres en Categoría 2014-2015'), findsOneWidget);
      expect(chosen, isNull); // 12 is taken by a sibling of the same form
      expect(find.text('96 números libres en Categoría 2014-2015.'), findsOneWidget); // 100 - 3 taken - 1 reserved
    });
  });
}

bool siblingDraftKeepsFamilyData() {
  final first = PlayerData(lastNames: 'Gómez', eps: 'Sanitas', emergencyName: 'Ana', emergencyPhone: '3001112233');
  final second = first.siblingDraft();
  return second.lastNames == 'Gómez' && second.eps == 'Sanitas' && second.firstNames.isEmpty;
}
