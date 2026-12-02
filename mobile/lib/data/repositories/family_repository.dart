import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../models/player.dart';
import '../models/registration.dart';
import '../models/tracking.dart';

/// Parent data (/me/*). The backend checks on every call that the child belongs to this parent.
class FamilyRepository {
  FamilyRepository(this._api);

  final ApiClient _api;

  Future<List<Player>> players() async {
    final list = await _api.get('/me/players') as List<dynamic>;
    return list.map((item) => Player.fromJson(item as Map<String, dynamic>)).toList();
  }

  Future<PlayerDetail> player(int id) async {
    final json = await _api.get('/me/players/$id') as Map<String, dynamic>;
    return PlayerDetail.fromJson(json);
  }

  Future<Uint8List?> photo(int id) => _api.getBytes('/me/players/$id/photo');

  Future<AttendanceSummary> attendance(int id) async {
    final json = await _api.get('/me/players/$id/attendance') as Map<String, dynamic>;
    return AttendanceSummary.fromJson(json);
  }

  Future<AccountStatus> account(int id) async {
    final json = await _api.get('/me/players/$id/payments') as Map<String, dynamic>;
    return AccountStatus.fromJson(json);
  }

  Future<List<CoachNote>> notes(int id) async {
    final list = await _api.get('/me/players/$id/notes') as List<dynamic>;
    return list.map((item) => CoachNote.fromJson(item as Map<String, dynamic>)).toList();
  }

  Future<List<Announcement>> announcements() async {
    final list = await _api.get('/me/announcements') as List<dynamic>;
    return list.map((item) => Announcement.fromJson(item as Map<String, dynamic>)).toList();
  }

  Future<GuardianData> guardian() async {
    final json = await _api.get('/me/guardian') as Map<String, dynamic>;
    return GuardianData.fromJson(json);
  }

  Future<void> updateGuardian(GuardianData data) => _api.put('/me/guardian', data.toUpdateJson());

  /// "Inscribir otro hijo" (pending until the club approves it).
  Future<Player> addPlayer(PlayerData data) async {
    final json = await _api.post('/me/players', data.toJson()) as Map<String, dynamic>;
    return Player.fromJson(json);
  }

  /// Photo of the child (JPG, PNG or WEBP up to 5 MB; the app sends a reduced copy).
  Future<void> uploadPhoto(int playerId, String filePath) =>
      _api.multipart('/me/players/$playerId/photo', const {}, fileField: 'photo', filePath: filePath);

  /// Payment reported with its receipt photo (the club verifies it).
  Future<void> reportPayment(int playerId, Map<String, String> fields, {String? receiptPath}) =>
      _api.multipart('/me/players/$playerId/payments', fields, fileField: 'receipt', filePath: receiptPath);

  /// Public data of the club (WhatsApp, fees, Nequi). No session needed.
  Future<ClubInfo> club() async {
    final json = await _api.get('/public/club', auth: false) as Map<String, dynamic>;
    return ClubInfo.fromJson(json);
  }
}

final familyRepositoryProvider = Provider<FamilyRepository>((ref) => FamilyRepository(ref.watch(apiClientProvider)));
