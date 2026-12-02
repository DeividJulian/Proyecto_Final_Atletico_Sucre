import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/server_status.dart';
import '../../data/models/player.dart';
import '../../data/models/registration.dart';
import '../../data/models/tracking.dart';
import '../../data/repositories/family_repository.dart';

/// My children. Waits for the server first (Render may be asleep).
final childrenProvider = FutureProvider.autoDispose<List<Player>>((ref) async {
  await ref.read(serverStatusProvider.notifier).ensureAwake();
  return ref.read(familyRepositoryProvider).players();
});

/// One child with health data and the schedule of their shift.
final childDetailProvider = FutureProvider.autoDispose.family<PlayerDetail, int>((ref, id) async {
  await ref.read(serverStatusProvider.notifier).ensureAwake();
  return ref.read(familyRepositoryProvider).player(id);
});

/// Private photo (needs the session), null when the child has none.
final childPhotoProvider = FutureProvider.autoDispose.family<Uint8List?, int>((ref, id) {
  return ref.read(familyRepositoryProvider).photo(id);
});

final attendanceProvider = FutureProvider.autoDispose.family<AttendanceSummary, int>((ref, id) async {
  await ref.read(serverStatusProvider.notifier).ensureAwake();
  return ref.read(familyRepositoryProvider).attendance(id);
});

final accountProvider = FutureProvider.autoDispose.family<AccountStatus, int>((ref, id) async {
  await ref.read(serverStatusProvider.notifier).ensureAwake();
  return ref.read(familyRepositoryProvider).account(id);
});

final notesProvider = FutureProvider.autoDispose.family<List<CoachNote>, int>((ref, id) async {
  await ref.read(serverStatusProvider.notifier).ensureAwake();
  return ref.read(familyRepositoryProvider).notes(id);
});

final announcementsProvider = FutureProvider.autoDispose<List<Announcement>>((ref) async {
  await ref.read(serverStatusProvider.notifier).ensureAwake();
  return ref.read(familyRepositoryProvider).announcements();
});

/// Club data, kept while the app is open. Null if it could not be loaded (the default WhatsApp is used).
final clubProvider = FutureProvider<ClubInfo?>((ref) async {
  try {
    await ref.read(serverStatusProvider.notifier).ensureAwake();
    return await ref.read(familyRepositoryProvider).club();
  } catch (_) {
    return null;
  }
});

/// The guardian's own data ("Mis datos").
final guardianProvider = FutureProvider.autoDispose<GuardianData>((ref) async {
  await ref.read(serverStatusProvider.notifier).ensureAwake();
  return ref.read(familyRepositoryProvider).guardian();
});
