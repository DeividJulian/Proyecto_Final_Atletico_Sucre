import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../../core/token_storage.dart';
import '../models/session_user.dart';

/// Repository pattern: the screens never build HTTP calls; they use these methods.
class AuthRepository {
  AuthRepository(this._api, this._tokens);

  final ApiClient _api;
  final TokenStorage _tokens;

  /// [phone] as the parent typed it ("321 854 3957", "+57…"); the API normalizes it.
  Future<SessionUser> login(String phone, String password) async {
    final answer = await _api.post(
      '/auth/login',
      {'phone': phone.trim(), 'password': password},
      auth: false,
    ) as Map<String, dynamic>;
    return _start(answer);
  }

  /// Sign-up of the parent with their children (same JSON as the website). Returns the session.
  Future<SessionUser> register(Map<String, dynamic> payload) async {
    final answer = await _api.post('/auth/register', payload, auth: false) as Map<String, dynamic>;
    return _start(answer);
  }

  /// The saved session, checked with the server. Null when there is none or it expired.
  Future<SessionUser?> restore() async {
    if (await _tokens.read() == null) return null;
    try {
      final me = await _api.get('/auth/me') as Map<String, dynamic>;
      return SessionUser.fromJson(me);
    } on ApiException catch (error) {
      if (error.isUnauthorized) {
        await _tokens.clear();
        return null;
      }
      rethrow;
    }
  }

  /// Also used after a temporary password sent by the club over WhatsApp.
  Future<void> changePassword(String currentPassword, String newPassword) => _api.post(
        '/auth/password/change',
        {'current_password': currentPassword, 'new_password': newPassword},
      );

  // ---------- password recovery verified by WhatsApp (the user writes "RECUPERAR <code>" to the club's bot)

  /// True when the server has the WhatsApp bot configured; otherwise the club sends a temporary password.
  Future<bool> recoveryByWhatsAppEnabled() async {
    final answer = await _api.get('/auth/password/methods', auth: false) as Map<String, dynamic>;
    return answer['whatsapp_bot'] == true;
  }

  Future<RecoveryStart> recoveryStart(String phone) async {
    final answer =
        await _api.post('/auth/password/whatsapp-start', {'phone': phone.trim()}, auth: false) as Map<String, dynamic>;
    return RecoveryStart.fromJson(answer);
  }

  /// 'pending' | 'verified' (with the one-time token) | 'used' | 'expired'
  Future<RecoveryStatus> recoveryStatus(String requestId) async {
    final answer = await _api.post('/auth/password/whatsapp-status', {'request_id': requestId}, auth: false)
        as Map<String, dynamic>;
    return RecoveryStatus(answer['status'] as String, answer['reset_token'] as String?);
  }

  Future<void> recoveryReset(String resetToken, String newPassword) => _api.post(
        '/auth/password/whatsapp-reset',
        {'reset_token': resetToken, 'new_password': newPassword},
        auth: false,
      );

  Future<void> logout() => _tokens.clear();

  Future<SessionUser> _start(Map<String, dynamic> answer) async {
    await _tokens.write(answer['access_token'] as String);
    return SessionUser.fromJson(answer['user'] as Map<String, dynamic>);
  }
}

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepository(ref.watch(apiClientProvider), ref.watch(tokenStorageProvider)),
);

class RecoveryStart {
  const RecoveryStart({required this.requestId, required this.code, required this.whatsappUrl});

  final String requestId;
  final String code;

  /// `wa.me/BOT?text=RECUPERAR CODE` (the club bot and the 6 digits)
  final String whatsappUrl;

  factory RecoveryStart.fromJson(Map<String, dynamic> json) => RecoveryStart(
        requestId: json['request_id'] as String,
        code: json['code'] as String,
        whatsappUrl: json['whatsapp_url'] as String,
      );
}

class RecoveryStatus {
  const RecoveryStatus(this.status, this.resetToken);

  final String status;
  final String? resetToken;

  bool get isVerified => status == 'verified' && resetToken != null;
  bool get isFinished => status == 'expired' || status == 'used';
}
