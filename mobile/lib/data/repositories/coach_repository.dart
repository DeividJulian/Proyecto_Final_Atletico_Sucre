import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../models/player.dart';
import '../models/registration.dart';
import '../models/staff.dart';
import '../models/tracking.dart';

/// Coach panel (/coach/*). The API only gives the coach's own categories (an admin sees all).
class CoachRepository {
  CoachRepository(this._api);

  final ApiClient _api;

  Future<List<CategoryItem>> categories() async {
    final list = await _api.get('/coach/categories') as List<dynamic>;
    return list.map((c) => CategoryItem.fromJson(c as Map<String, dynamic>)).toList();
  }

  Future<List<Player>> players(int categoryId) async {
    final list = await _api.get('/coach/categories/$categoryId/players') as List<dynamic>;
    return list.map((p) => Player.fromJson(p as Map<String, dynamic>)).toList();
  }

  Future<PlayerDetail> player(int id) async =>
      PlayerDetail.fromJson(await _api.get('/coach/players/$id') as Map<String, dynamic>);

  /// Jersey (1-100, free in the category) and position.
  Future<Player> updateSports(int id, {int? jersey, String? position}) async => Player.fromJson(
        await _api.put('/coach/players/$id/sports', {'jersey_number': jersey, 'position': position}) as Map<String, dynamic>,
      );

  Future<AccountStatus> account(int id) async =>
      AccountStatus.fromJson(await _api.get('/coach/players/$id/payments') as Map<String, dynamic>);

  Future<List<ScheduleItem>> sessions(DateTime day) async {
    final list = await _api.get('/coach/sessions', query: {'day': PlayerData.isoDate(day)}) as List<dynamic>;
    return list.map((s) => ScheduleItem.fromJson(s as Map<String, dynamic>)).toList();
  }

  Future<AttendanceSheet> sheet(int sessionId, DateTime day) async => AttendanceSheet.fromJson(
        await _api.get('/coach/sessions/$sessionId/attendance', query: {'day': PlayerData.isoDate(day)})
            as Map<String, dynamic>,
      );

  /// The whole sheet in one request.
  Future<AttendanceSheet> saveSheet(AttendanceSheet sheet) async => AttendanceSheet.fromJson(
        await _api.put('/coach/sessions/${sheet.sessionId}/attendance', {
          'session_date': PlayerData.isoDate(sheet.date),
          'records': sheet.records(),
        }) as Map<String, dynamic>,
      );

  Future<List<CoachNote>> notes(int playerId) async {
    final list = await _api.get('/coach/players/$playerId/notes') as List<dynamic>;
    return list.map((n) => CoachNote.fromJson(n as Map<String, dynamic>)).toList();
  }

  Future<void> addNote(int playerId, String content, {bool visibleToGuardian = true}) =>
      _api.post('/coach/players/$playerId/notes', {'content': content.trim(), 'visible_to_guardian': visibleToGuardian});

  Future<List<AnnouncementItem>> announcements() async {
    final list = await _api.get('/coach/announcements') as List<dynamic>;
    return list.map((a) => AnnouncementItem.fromJson(a as Map<String, dynamic>)).toList();
  }

  Future<void> saveAnnouncement({int? id, int? categoryId, required String title, required String body}) {
    final data = {'category_id': categoryId, 'title': title.trim(), 'body': body.trim()};
    return id == null ? _api.post('/coach/announcements', data) : _api.put('/coach/announcements/$id', data);
  }

  Future<void> deleteAnnouncement(int id) => _api.delete('/coach/announcements/$id');
}

final coachRepositoryProvider = Provider<CoachRepository>((ref) => CoachRepository(ref.watch(apiClientProvider)));
