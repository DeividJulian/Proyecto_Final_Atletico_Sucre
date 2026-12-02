import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../models/registration.dart';
import '../models/tracking.dart';

/// Public endpoints (no session): club data and free jersey numbers.
class PublicRepository {
  PublicRepository(this._api);

  final ApiClient _api;

  Future<ClubInfo> club() async {
    final json = await _api.get('/public/club', auth: false) as Map<String, dynamic>;
    return ClubInfo.fromJson(json);
  }

  /// Free numbers (1-100) in the category a child would get by birth date and sex.
  Future<JerseyNumbers> jerseyNumbers({required DateTime birthDate, required String sex}) async {
    final json = await _api.get(
      '/public/jersey-numbers',
      query: {'birth_date': PlayerData.isoDate(birthDate), 'sex': sex},
      auth: false,
    ) as Map<String, dynamic>;
    return JerseyNumbers.fromJson(json);
  }
}

final publicRepositoryProvider = Provider<PublicRepository>((ref) => PublicRepository(ref.watch(apiClientProvider)));
