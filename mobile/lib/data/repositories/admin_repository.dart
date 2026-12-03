import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../../core/config.dart';
import '../models/player.dart';
import '../models/staff.dart';

typedef Json = Map<String, dynamic>;

/// Admin panel (/admin/*): the same endpoints as the website, so the rules never split.
class AdminRepository {
  AdminRepository(this._api);

  final ApiClient _api;

  Future<Json> stats() async => await _api.get('/admin/stats') as Json;

  // ---------- enrollments and players

  Future<List<Player>> enrollments(String status) async {
    final list = await _api.get('/admin/enrollments', query: {'status': status}) as List<dynamic>;
    return list.map((p) => Player.fromJson(p as Json)).toList();
  }

  Future<void> approve(int playerId, {int? categoryId, int? monthlyFee}) =>
      _api.post('/admin/enrollments/$playerId/approve', {'category_id': categoryId, 'monthly_fee': monthlyFee});

  Future<void> reject(int playerId, String reason) => _api.post('/admin/enrollments/$playerId/reject', {'reason': reason});

  /// wa.me link with the message for the family (after approving or rejecting).
  Future<String> enrollmentWhatsApp(int playerId) async =>
      ((await _api.get('/admin/enrollments/$playerId/whatsapp')) as Json)['whatsapp_url'] as String;

  Future<List<Player>> players({String? text, int? categoryId, String? status}) async {
    final list = await _api.get('/admin/players', query: {
      if (text != null && text.trim().isNotEmpty) 'q': text.trim(),
      if (categoryId != null) 'category_id': '$categoryId',
      if (status != null) 'status': status,
    }) as List<dynamic>;
    return list.map((p) => Player.fromJson(p as Json)).toList();
  }

  Future<PlayerDetail> player(int id) async => PlayerDetail.fromJson(await _api.get('/admin/players/$id') as Json);

  Future<void> updatePlayer(int id, Json changes) => _api.put('/admin/players/$id', changes);

  // ---------- payments and reminders

  Future<List<Json>> payments({String? status}) async {
    final list = await _api.get('/admin/payments', query: {if (status != null) 'status': status}) as List<dynamic>;
    return list.cast<Json>();
  }

  Future<void> verifyPayment(int id) => _api.post('/admin/payments/$id/verify', const {});

  Future<void> rejectPayment(int id, String reason) => _api.post('/admin/payments/$id/reject', {'reason': reason});

  Future<Uint8List?> receipt(int id) => _api.getBytes('/admin/payments/$id/receipt');

  /// Payment received by WhatsApp (Nequi) or in cash: saved as verified.
  Future<void> registerPayment(Json data) => _api.post('/admin/payments', data);

  Future<List<Json>> reminders() async => (await _api.get('/admin/reminders') as List<dynamic>).cast<Json>();

  Future<void> markReminderSent(String key) => _api.post('/admin/reminders/sent', {'key': key});

  Future<Json> risk() async => await _api.get('/admin/risk') as Json;

  // ---------- coaches and accounts

  Future<List<Json>> coaches() async => (await _api.get('/admin/coaches') as List<dynamic>).cast<Json>();

  Future<void> saveCoach(int? id, Json data) => id == null ? _api.post('/admin/coaches', data) : _api.put('/admin/coaches/$id', data);

  Future<void> createCoachAccount(int id, String phone, String password) =>
      _api.post('/admin/coaches/$id/account', {'phone': phone.trim(), 'password': password});

  Future<void> setCoachPhone(int id, String phone) => _api.put('/admin/coaches/$id/account/phone', {'phone': phone.trim()});

  Future<void> setCoachActive(int id, bool active) =>
      _api.post('/admin/coaches/$id/account/active?active=$active', const {});

  /// New random password; returns the wa.me link with the message ready to send.
  Future<Json> temporaryPassword(int userId) async => await _api.post('/admin/users/$userId/temporary-password', const {}) as Json;

  // ---------- catalogs (generic CRUD: venues, categories, training sessions, news)

  Future<List<Json>> list(String endpoint) async => (await _api.get(endpoint) as List<dynamic>).cast<Json>();

  Future<void> save(String endpoint, int? id, Json data) => id == null ? _api.post(endpoint, data) : _api.put('$endpoint/$id', data);

  Future<void> remove(String endpoint, int id) => _api.delete('$endpoint/$id');

  Future<List<CategoryItem>> categories() async =>
      (await list('/admin/categories')).map(CategoryItem.fromJson).toList();

  // ---------- gallery photos (ordering and editing stay on the website)

  Future<List<Json>> recentGallery() async => (await _api.get('/admin/gallery/recent') as List<dynamic>).cast<Json>();

  /// The photo is already reduced by MediaPicker (max 1600 px, JPEG quality 82) before it is sent.
  Future<void> uploadGalleryPhoto(String filePath, {String? title, String? caption, String? tag}) => _api.multipart(
        '/admin/gallery/photo',
        {
          if (title != null && title.trim().isNotEmpty) 'title': title.trim(),
          if (caption != null && caption.trim().isNotEmpty) 'caption': caption.trim(),
          if (tag != null && tag.trim().isNotEmpty) 'tag': tag.trim(),
        },
        fileField: 'photo',
        filePath: filePath,
      );

  Future<void> removeGalleryItem(int id) => remove('/admin/gallery', id);

  /// Where a gallery image is: uploaded from the app → the API; /img/... → the website; or a full URL.
  String galleryImageUrl(String mediaUrl) {
    if (mediaUrl.startsWith('http')) return mediaUrl;
    if (mediaUrl.startsWith('/public/')) return '${_api.baseUrl}$mediaUrl';
    return '${AppConfig.webUrl}$mediaUrl';
  }

  // ---------- settings and app versions

  Future<Json> settings() async => await _api.get('/admin/settings') as Json;

  Future<void> saveSettings(Json data) => _api.put('/admin/settings', data);

  Future<List<Json>> releases() async => (await _api.get('/admin/app-releases') as List<dynamic>).cast<Json>();

  Future<void> publishRelease(Json data) => _api.post('/admin/app-releases', data);

  Future<void> makeCurrent(int id) => _api.post('/admin/app-releases/$id/current', const {});
}

final adminRepositoryProvider = Provider<AdminRepository>((ref) => AdminRepository(ref.watch(apiClientProvider)));
