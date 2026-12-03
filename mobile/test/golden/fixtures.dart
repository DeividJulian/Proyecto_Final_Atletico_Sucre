// Example data and provider overrides for the screenshot tests (no network).
import 'dart:convert';

import 'package:atletico_sucre/core/api_client.dart';
import 'package:atletico_sucre/core/token_storage.dart';
import 'package:atletico_sucre/data/models/player.dart';
import 'package:atletico_sucre/data/models/session_user.dart';
import 'package:atletico_sucre/data/models/tracking.dart';
import 'package:atletico_sucre/data/models/registration.dart';
import 'package:atletico_sucre/data/repositories/auth_repository.dart';
import 'package:atletico_sucre/data/repositories/public_repository.dart';
import 'package:atletico_sucre/data/models/staff.dart';
import 'package:atletico_sucre/data/repositories/coach_repository.dart';
import 'package:atletico_sucre/data/repositories/admin_repository.dart';
import 'package:atletico_sucre/features/admin/admin_gallery.dart';
import 'package:atletico_sucre/features/admin/admin_screens.dart';
import 'package:flutter/widgets.dart' show AssetImage;
import 'package:atletico_sucre/features/profesor/coach_providers.dart';
import 'package:atletico_sucre/features/auth/auth_controller.dart';
import 'package:atletico_sucre/features/hijos/children_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const parentUser = SessionUser(
  id: 7, phone: '+573000000001', role: 'parent', isAdmin: false, mustChangePassword: false,
  displayName: 'María Fernanda Rosero',
);

Map<String, dynamic> _player(int id, String first, String last, String status, {String? reason}) => {
      'id': id, 'first_names': first, 'last_names': last, 'full_name': '$first $last', 'document_type': 'TI',
      'document_number': '10000000$id', 'birth_date': '2015-03-14', 'age': 11, 'sex': 'M',
      'category': {'id': 4, 'name': 'Categoría 2014-2015', 'birth_year_from': 2014, 'birth_year_to': 2015},
      'has_photo': false, 'jersey_number': status == 'approved' ? 10 : null, 'position': status == 'approved' ? 'forward' : null,
      'school_name': 'Institución Educativa Champagnat de Ipiales', 'school_shift': 'morning', 'training_shift': 'afternoon',
      'enrollment_status': status, 'rejection_reason': reason, 'monthly_fee': 65000,
    };

final players = [
  Player.fromJson(_player(1, 'Mateo Alejandro', 'Rosero Benavides', 'approved')),
  Player.fromJson(_player(2, 'Sofía Valentina', 'Rosero Benavides', 'pending')),
];

final detail = PlayerDetail.fromJson({
  ..._player(1, 'Mateo Alejandro', 'Rosero Benavides', 'approved'),
  'guardian': {'id': 1, 'full_name': 'María Fernanda Rosero', 'phone': '3000000001', 'relationship_to_player': 'mother'},
  'health': {
    'eps': 'Nueva EPS', 'blood_type': 'O+', 'allergies': 'Ninguna', 'medical_notes': null,
    'emergency_contact_name': 'Laura Benavides', 'emergency_contact_phone': '3001112233',
  },
  'schedule': [
    {'session_id': 1, 'weekday': 2, 'weekday_name': 'Martes', 'start_time': '14:30:00', 'end_time': '17:30:00',
     'venue_name': 'Cancha Grupo Cabal', 'shift': 'afternoon'},
    {'session_id': 2, 'weekday': 4, 'weekday_name': 'Jueves', 'start_time': '14:30:00', 'end_time': '17:30:00',
     'venue_name': 'Colegio Champagnat', 'shift': 'afternoon'},
    {'session_id': 3, 'weekday': 6, 'weekday_name': 'Sábado', 'start_time': '08:30:00', 'end_time': '12:30:00',
     'venue_name': 'Cancha Grupo Cabal', 'shift': 'all'},
  ],
});

final account = AccountStatus.fromJson({
  'player_id': 1, 'is_up_to_date': false, 'enrollment_paid': true, 'overdue_months': 1, 'amount_due': 65000,
  'months': [
    for (final (m, name, status) in [
      (9, 'Septiembre', 'grace'), (10, 'Octubre', 'paid'), (11, 'Noviembre', 'overdue'), (12, 'Diciembre', 'due'),
    ])
      {'year': 2026, 'month': m, 'month_name': name, 'status': status, 'payment_id': null},
  ],
  'payments': [
    {'id': 4, 'player_id': 1, 'concept': 'monthly', 'period_year': 2026, 'period_month': 10, 'amount': 65000,
     'method': 'nequi', 'paid_on': '2026-10-03', 'reference_number': null, 'has_receipt': true, 'status': 'verified',
     'rejection_reason': null, 'notes': null, 'created_at': '2026-10-03T15:00:00Z'},
    {'id': 5, 'player_id': 1, 'concept': 'monthly', 'period_year': 2026, 'period_month': 11, 'amount': 65000,
     'method': 'nequi', 'paid_on': '2026-11-04', 'reference_number': null, 'has_receipt': true, 'status': 'rejected',
     'rejection_reason': 'La foto del comprobante no se ve completa', 'notes': null, 'created_at': '2026-11-04T15:00:00Z'},
  ],
});

final attendance = AttendanceSummary.fromJson({
  'total': 3, 'present': 2, 'absent': 1, 'excused': 0, 'late': 0, 'rate': 66.7,
  'records': [
    {'id': 1, 'session_date': '2026-11-24', 'status': 'present', 'training_session_id': 1, 'weekday': 2,
     'start_time': '14:30:00', 'venue_name': 'Cancha Grupo Cabal'},
    {'id': 2, 'session_date': '2026-11-26', 'status': 'absent', 'training_session_id': 2, 'weekday': 4,
     'start_time': '14:30:00', 'venue_name': 'Colegio Champagnat'},
  ],
});

final announcements = [
  Announcement.fromJson({'id': 1, 'category_id': null, 'category_name': null, 'title': 'Partido amistoso este sábado',
      'body': 'Nos vemos a las 8:00 a. m. en la Cancha Grupo Cabal con el uniforme principal.',
      'created_at': '2026-11-28T10:00:00Z', 'expires_at': null}),
  Announcement.fromJson({'id': 2, 'category_id': 4, 'category_name': 'Categoría 2014-2015',
      'title': 'Cambio de horario', 'body': 'El jueves entrenamos de 3:00 a 6:00 p. m.',
      'created_at': '2026-11-27T10:00:00Z', 'expires_at': null}),
];

const club = ClubInfo(
  whatsapp: '573218543957', enrollmentFee: 20000, dueDay: 5, nequiNumber: '3218543957',
  nequiHolder: 'Club Atlético Sucre', paymentContactMessage: null,
);

/// Free jersey numbers without network (a few numbers taken in the category).
class FakePublicRepository extends PublicRepository {
  FakePublicRepository() : super(ApiClient(MemoryTokenStorage(), baseUrl: 'https://api.test'));

  @override
  Future<ClubInfo> club() async => club_;

  @override
  Future<JerseyNumbers> jerseyNumbers({required DateTime birthDate, required String sex}) async => JerseyNumbers(
        categoryId: 4,
        categoryName: 'Categoría 2014-2015',
        available: [for (var n = 1; n <= 100; n++) if (![7, 10, 11].contains(n)) n],
      );
}

const club_ = club;

final guardian = GuardianData(
  firstNames: 'María Fernanda', lastNames: 'Rosero Benavides', documentNumber: '1085111222', phone: '3000000001',
  address: 'Calle 15 # 7-30', neighborhood: 'Centro', relationship: 'mother',
);

const coachUser = SessionUser(
  id: 3, phone: '+573000000010', role: 'coach', isAdmin: false, mustChangePassword: false,
  displayName: 'Jerson Andrés Burbano',
);

final coachCategories = [
  const CategoryItem(id: 4, name: 'Categoría 2014-2015', yearFrom: 2014, yearTo: 2015),
  const CategoryItem(id: 5, name: 'Categoría 2016-2017', yearFrom: 2016, yearTo: 2017),
];

final coachSessions = [
  ScheduleItem.fromJson({'session_id': 1, 'category_name': 'Categoría 2014-2015', 'weekday': 2, 'weekday_name': 'Martes',
      'start_time': '14:30:00', 'end_time': '17:30:00', 'venue_name': 'Cancha Grupo Cabal', 'shift': 'afternoon'}),
  ScheduleItem.fromJson({'session_id': 2, 'category_name': 'Categoría 2016-2017', 'weekday': 2, 'weekday_name': 'Martes',
      'start_time': '14:30:00', 'end_time': '17:30:00', 'venue_name': 'Colegio Champagnat', 'shift': 'afternoon'}),
];

AttendanceSheet attendanceSheet() => AttendanceSheet.fromJson({
      'session_id': 1, 'session_date': '2026-12-01', 'category_name': 'Categoría 2014-2015',
      'rows': [
        {'player_id': 1, 'player_name': 'Mateo Alejandro Rosero Benavides', 'jersey_number': 10, 'status': 'present'},
        {'player_id': 2, 'player_name': 'Samuel David Ortiz', 'jersey_number': 7, 'status': null},
        {'player_id': 3, 'player_name': 'Juan Pablo Chamorro', 'jersey_number': null, 'status': 'late'},
      ],
    });

final coachAnnouncements = [
  AnnouncementItem.fromJson({'id': 1, 'category_id': 4, 'category_name': 'Categoría 2014-2015',
      'title': 'Cambio de horario', 'body': 'El jueves entrenamos de 3:00 a 6:00 p. m.',
      'created_at': '2026-11-27T10:00:00Z', 'expires_at': null}),
];

/// Coach API in memory; remembers the last attendance saved.
class FakeCoachRepository extends CoachRepository {
  FakeCoachRepository() : super(ApiClient(MemoryTokenStorage(), baseUrl: 'https://api.test'));

  AttendanceSheet? saved;

  @override
  Future<AttendanceSheet> sheet(int sessionId, DateTime day) async => attendanceSheet();

  @override
  Future<AttendanceSheet> saveSheet(AttendanceSheet sheet) async => saved = sheet;
}

class FakeAuthController extends AuthController {
  FakeAuthController(this.user);

  final SessionUser? user;

  @override
  Future<SessionUser?> build() async => user;
}

/// Auth repository whose API answers from memory (recovery screen: the WhatsApp bot is enabled).
AuthRepository fakeAuthRepository() {
  final client = MockClient((request) async {
    final body = request.url.path == '/auth/password/methods' ? {'whatsapp_bot': true} : <String, dynamic>{};
    return http.Response.bytes(utf8.encode(jsonEncode(body)), 200, headers: {'content-type': 'application/json'});
  });
  final tokens = MemoryTokenStorage();
  return AuthRepository(ApiClient(tokens, client: client, baseUrl: 'https://api.test'), tokens);
}

List<Override> overrides({SessionUser? user = parentUser}) => [
      authControllerProvider.overrideWith(() => FakeAuthController(user)),
      authRepositoryProvider.overrideWithValue(fakeAuthRepository()),
      childrenProvider.overrideWith((ref) async => players),
      childDetailProvider.overrideWith((ref, id) async => detail),
      childPhotoProvider.overrideWith((ref, id) async => null),
      attendanceProvider.overrideWith((ref, id) async => attendance),
      accountProvider.overrideWith((ref, id) async => account),
      notesProvider.overrideWith((ref, id) async => <CoachNote>[]),
      announcementsProvider.overrideWith((ref) async => announcements),
      clubProvider.overrideWith((ref) async => club),
      guardianProvider.overrideWith((ref) async => guardian),
      publicRepositoryProvider.overrideWithValue(FakePublicRepository()),
      coachRepositoryProvider.overrideWithValue(FakeCoachRepository()),
      coachCategoriesProvider.overrideWith((ref) async => coachCategories),
      categoryPlayersProvider.overrideWith((ref, id) async => players),
      coachPlayerProvider.overrideWith((ref, id) async => detail),
      coachAccountProvider.overrideWith((ref, id) async => account),
      coachNotesProvider.overrideWith((ref, id) async => <CoachNote>[]),
      coachSessionsProvider.overrideWith((ref, day) async => coachSessions),
      coachAnnouncementsProvider.overrideWith((ref) async => coachAnnouncements),
      adminRepositoryProvider.overrideWithValue(FakeAdminRepository()),
      adminStatsProvider.overrideWith((ref) async => adminStats),
      adminEnrollmentsProvider.overrideWith((ref, status) async => [players[1]]),
      adminRemindersProvider.overrideWith((ref) async => adminReminders),
      adminRiskProvider.overrideWith((ref) async => adminRisk),
      galleryImageProvider.overrideWithValue((url) => const AssetImage('assets/escudo_256.webp')),
    ];


// ---------------------------------------------------------------- admin panel

const adminUser = SessionUser(
  id: 1, phone: '+573000000020', role: 'coach', isAdmin: true, mustChangePassword: false,
  displayName: 'Carlos Andrés Alvarado',
);

final Map<String, dynamic> adminStats = {
  'players_pending': 3, 'payments_to_verify': 2, 'players_approved': 148, 'players_overdue': 12,
  'revenue_this_month': 4875000, 'attendance_rate_30_days': 86.4,
  'by_category': [
    {'category_id': 4, 'category_name': 'Categoría 2014-2015', 'players': 34},
    {'category_id': 5, 'category_name': 'Categoría 2016-2017', 'players': 41},
    {'category_id': 6, 'category_name': 'Femenina 2012-2015', 'players': 18},
  ],
};

final List<Map<String, dynamic>> adminReminders = [
  {'key': 'overdue-1-2026-11', 'kind': 'overdue', 'guardian_name': 'María Fernanda Rosero', 'guardian_phone': '+573000000001',
   'player_name': 'Mateo Alejandro Rosero', 'period_label': 'Noviembre 2026', 'amount': 65000, 'detail': '2 meses vencidos',
   'sent_today': false, 'whatsapp_url': 'https://wa.me/573000000001'},
  {'key': 'upcoming-2-2026-12', 'kind': 'upcoming', 'guardian_name': 'Jorge Iván Cabrera', 'guardian_phone': '+573000000002',
   'player_name': 'Samuel Cabrera', 'period_label': 'Diciembre 2026', 'amount': 65000, 'detail': 'vence el 5 de diciembre',
   'sent_today': true, 'whatsapp_url': 'https://wa.me/573000000002'},
];

final Map<String, dynamic> adminRisk = {
  'model': {'note': 'Modelo entrenado con datos sintéticos: úsalo como orientación, no como verdad.'},
  'counts': {'high': 1, 'medium': 1, 'low': 146},
  'players': [
    {'player_id': 1, 'player_name': 'Mateo Alejandro Rosero', 'category_name': 'Categoría 2014-2015',
     'guardian_name': 'María Fernanda Rosero', 'probability': 0.81, 'level': 'high',
     'factors': [{'detail': 'Asistió al 40 % de los entrenamientos del último mes'}, {'detail': '2 mensualidades vencidas'}],
     'whatsapp_url': 'https://wa.me/573000000001'},
    {'player_id': 3, 'player_name': 'Samuel Cabrera', 'category_name': 'Categoría 2016-2017',
     'guardian_name': 'Jorge Iván Cabrera', 'probability': 0.46, 'level': 'medium',
     'factors': [{'detail': 'Lleva menos de 3 meses en el club'}], 'whatsapp_url': 'https://wa.me/573000000002'},
  ],
};

final List<Map<String, dynamic>> adminPayments = [
  {'id': 9, 'player_id': 1, 'concept': 'monthly', 'period_year': 2026, 'period_month': 11, 'amount': 65000, 'method': 'nequi',
   'paid_on': '2026-11-03', 'reference_number': 'M123456', 'has_receipt': true, 'status': 'pending_verification',
   'rejection_reason': null, 'notes': null, 'created_at': '2026-11-03T10:00:00Z', 'verified_at': null,
   'player_name': 'Mateo Alejandro Rosero Benavides', 'guardian_name': 'María Fernanda Rosero', 'guardian_phone': '+573000000001'},
  {'id': 10, 'player_id': 2, 'concept': 'enrollment', 'period_year': null, 'period_month': null, 'amount': 80000, 'method': 'nequi',
   'paid_on': '2026-11-04', 'reference_number': null, 'has_receipt': true, 'status': 'pending_verification',
   'rejection_reason': null, 'notes': null, 'created_at': '2026-11-04T10:00:00Z', 'verified_at': null,
   'player_name': 'Sofía Valentina Rosero Benavides', 'guardian_name': 'María Fernanda Rosero', 'guardian_phone': '+573000000001'},
];

final List<Map<String, dynamic>> adminCoaches = [
  {'id': 1, 'full_name': 'Norvey Alvarado Morales', 'role_title': 'Presidente', 'credentials': ['Licencia A FCF'], 'photo_url': null,
   'photo_position': 'top', 'display_order': 0, 'is_public': true, 'has_account': true, 'user_id': 1, 'phone': '+573000000020',
   'account_active': true},
  {'id': 2, 'full_name': 'Andrés Felipe Narváez', 'role_title': 'Entrenador', 'credentials': [], 'photo_url': null,
   'photo_position': 'top', 'display_order': 1, 'is_public': true, 'has_account': false, 'user_id': null, 'phone': null,
   'account_active': null},
];

final Map<String, List<Map<String, dynamic>>> adminCatalogs = {
  '/admin/categories': [
    {'id': 4, 'name': 'Categoría 2014-2015', 'birth_year_from': 2014, 'birth_year_to': 2015, 'gender': 'mixed', 'coach_id': 2, 'is_active': true},
    {'id': 5, 'name': 'Categoría 2016-2017', 'birth_year_from': 2016, 'birth_year_to': 2017, 'gender': 'mixed', 'coach_id': 2, 'is_active': true},
  ],
  '/admin/venues': [
    {'id': 1, 'name': 'Cancha Grupo Cabal', 'description': 'Sede principal, gramado natural', 'address': 'Ipiales, Nariño',
     'maps_url': null, 'is_main': true, 'is_active': true},
  ],
  '/admin/training-sessions': [
    {'id': 1, 'category_id': 4, 'venue_id': 1, 'weekday': 2, 'start_time': '15:00:00', 'end_time': '17:00:00', 'shift': 'afternoon'},
  ],
  '/admin/news': [
    {'id': 1, 'title': 'Campeones del torneo departamental', 'summary': 'La categoría 2014-2015 ganó la final.', 'body': 'Texto',
     'cover_url': null, 'is_published': true},
  ],
};

final Map<String, dynamic> adminSettings = {
  'enrollment_fee': 80000, 'monthly_fee': 65000, 'due_day': 5, 'sibling_discount_percent': 10,
  'nequi_number': '+573000000020', 'nequi_holder': 'Club Atlético Sucre', 'whatsapp': '573000000020',
  'payment_instructions': 'Envía el comprobante por la app.', 'uniform_store': 'Liga Mundial, Calle 24 # 6-91',
  'data_policy_version': '1.0', 'data_policy_text': 'Autorizo el tratamiento de los datos personales de mi hijo.',
  'template_upcoming': null, 'template_overdue': null, 'template_rejected_payment': null,
  'template_enrollment_approved': null, 'template_enrollment_rejected': null,
  'template_defaults': {'template_upcoming': 'Hola {acudiente}, la mensualidad de {nino} vence el {fecha_limite}.'},
};

final List<Map<String, dynamic>> adminReleases = [
  {'id': 2, 'version': '1.0.1', 'build_number': 3, 'apk_url': 'https://github.com/club/app/releases/download/v1.0.1/app.apk',
   'release_notes': null, 'min_android': '7.0', 'is_current': true, 'released_at': '2026-11-28T10:00:00Z'},
  {'id': 1, 'version': '1.0.0', 'build_number': 1, 'apk_url': 'https://github.com/club/app/releases/download/v1.0.0/app.apk',
   'release_notes': null, 'min_android': '7.0', 'is_current': false, 'released_at': '2026-11-20T10:00:00Z'},
];

/// Admin API in memory.
class FakeAdminRepository extends AdminRepository {
  FakeAdminRepository() : super(ApiClient(MemoryTokenStorage(), baseUrl: 'https://api.test'));

  final saved = <String, Map<String, dynamic>>{};

  @override
  Future<List<Player>> players({String? text, int? categoryId, String? status}) async => samplePlayers;

  @override
  Future<PlayerDetail> player(int id) async => detail;

  @override
  Future<List<Map<String, dynamic>>> payments({String? status}) async => adminPayments;

  @override
  Future<List<Map<String, dynamic>>> coaches() async => adminCoaches;

  @override
  Future<List<Map<String, dynamic>>> list(String endpoint) async => adminCatalogs[endpoint] ?? const [];

  @override
  Future<void> save(String endpoint, int? id, Map<String, dynamic> data) async => saved[endpoint] = data;

  @override
  Future<List<CategoryItem>> categories() async => adminCatalogs['/admin/categories']!.map(CategoryItem.fromJson).toList();

  @override
  Future<Map<String, dynamic>> settings() async => Map.of(adminSettings);

  @override
  Future<List<Map<String, dynamic>>> releases() async => adminReleases;

  final uploads = <Map<String, String?>>[];

  @override
  Future<List<Map<String, dynamic>>> recentGallery() async => adminGallery;

  @override
  Future<void> uploadGalleryPhoto(String filePath, {String? title, String? caption, String? tag}) async =>
      uploads.add({'path': filePath, 'title': title, 'caption': caption, 'tag': tag});
}

final List<Map<String, dynamic>> adminGallery = [
  {'id': 12, 'title': 'Final del torneo', 'caption': 'La categoría 2014-2015 levantó la copa.', 'media_url': '/public/gallery/12/image',
   'media_type': 'image', 'tag': 'torneos', 'display_order': -1},
  {'id': 3, 'title': 'Equipo Femenino', 'caption': null, 'media_url': '/img/galeria/equipo-ninas.jpeg',
   'media_type': 'image', 'tag': 'femenino', 'display_order': 10},
];

List<Player> get samplePlayers => players;
