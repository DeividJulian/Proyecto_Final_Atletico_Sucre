import 'package:atletico_sucre/core/links.dart';
import 'package:atletico_sucre/data/models/player.dart';
import 'package:atletico_sucre/data/models/session_user.dart';
import 'package:atletico_sucre/data/models/tracking.dart';
import 'package:atletico_sucre/features/hijos/child_tabs.dart';
import 'package:flutter_test/flutter_test.dart';

Player _player({String status = 'approved'}) => Player.fromJson({
      'id': 1, 'first_names': 'Mateo', 'last_names': 'Castro', 'full_name': 'Mateo Castro', 'document_type': 'TI',
      'document_number': '1000000001', 'birth_date': '2015-03-14', 'age': 11, 'sex': 'M', 'category': null,
      'has_photo': false, 'jersey_number': null, 'position': null, 'school_name': 'Colegio', 'school_shift': 'morning',
      'training_shift': 'afternoon', 'enrollment_status': status, 'rejection_reason': null, 'monthly_fee': 65000,
    });

Map<String, dynamic> _month(int month, String name, String status) =>
    {'year': 2026, 'month': month, 'month_name': name, 'status': status, 'payment_id': null};

AccountStatus _account({bool enrollmentPaid = true, List<Map<String, dynamic>>? months}) => AccountStatus.fromJson({
      'player_id': 1, 'is_up_to_date': false, 'enrollment_paid': enrollmentPaid, 'overdue_months': 1, 'amount_due': 65000,
      'months': months ?? [_month(10, 'Octubre', 'paid'), _month(11, 'Noviembre', 'overdue'), _month(12, 'Diciembre', 'due')],
      'payments': [
        {
          'id': 4, 'player_id': 1, 'concept': 'monthly', 'period_year': 2026, 'period_month': 10, 'amount': 65000,
          'method': 'nequi', 'paid_on': '2026-10-03', 'reference_number': null, 'has_receipt': true, 'status': 'verified',
          'rejection_reason': null, 'notes': null, 'created_at': '2026-10-03T15:00:00Z',
        },
      ],
    });

void main() {
  group('WhatsApp links', () {
    test('wa.me with the club number and the text encoded', () {
      final uri = Links.whatsapp('573218543957', 'Comprobante de Mateo – Noviembre 2026 – \$ 65.000');
      expect(uri.toString(), startsWith('https://wa.me/573218543957?text='));
      expect(uri.queryParameters['text'], 'Comprobante de Mateo – Noviembre 2026 – \$ 65.000');
      expect(Links.whatsapp('321 854 3957', 'Hola').path, '/573218543957');
    });

    test('receipt message: child, month and value', () {
      expect(Links.receiptText('Mateo Castro', 'Noviembre 2026', 65000), 'Comprobante de Mateo Castro – Noviembre 2026 – \$ 65.000');
    });
  });

  group('payments tab', () {
    test('offers the unpaid enrollment and the pending months', () {
      final options = proofOptions(_account(enrollmentPaid: false), _player(), 20000);
      expect(options.map((o) => o.label), ['Inscripción', 'Noviembre 2026', 'Diciembre 2026']);
      expect(options.first.amount, 20000);
      expect(options.last.amount, 65000);
    });

    test('when everything is paid, the current month is offered', () {
      final account = _account(months: [_month(12, 'Diciembre', 'paid')]);
      final options = proofOptions(account, _player(), 20000, today: DateTime(2026, 12, 3));
      expect(options.single.label, 'Diciembre 2026');
    });

    test('account, attendance, notes and announcements parse the API answer', () {
      final account = _account();
      expect(account.months[1].isPending, isTrue);
      expect(account.payments.single.paidOn, DateTime(2026, 10, 3));

      final attendance = AttendanceSummary.fromJson({
        'total': 2, 'present': 1, 'absent': 1, 'excused': 0, 'late': 0, 'rate': 50.0,
        'records': [
          {'id': 1, 'session_date': '2026-11-24', 'status': 'present', 'training_session_id': 3, 'weekday': 2,
           'start_time': '14:30:00', 'venue_name': 'Cancha Grupo Cabal'},
        ],
      });
      expect(attendance.rate, 50);
      expect(attendance.records.single.venueName, 'Cancha Grupo Cabal');

      final note = CoachNote.fromJson({'id': 1, 'player_id': 1, 'note_date': '2026-11-20', 'content': 'Buen partido',
          'visible_to_guardian': true, 'created_at': '2026-11-20T10:00:00Z'});
      expect(note.content, 'Buen partido');

      final notice = Announcement.fromJson({'id': 1, 'category_id': null, 'category_name': null, 'title': 'Partido',
          'body': 'Sábado', 'created_at': '2026-11-20T10:00:00Z', 'expires_at': null});
      expect(notice.categoryName, isNull);
    });
  });

  test('a temporary password forces the change; copyWith clears it', () {
    final user = SessionUser.fromJson({'id': 1, 'phone': '+573000000001', 'role': 'parent', 'is_admin': false,
        'must_change_password': true, 'display_name': 'Andrea'});
    expect(user.mustChangePassword, isTrue);
    expect(user.copyWith(mustChangePassword: false).mustChangePassword, isFalse);
  });
}
