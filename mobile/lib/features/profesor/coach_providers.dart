import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/server_status.dart';
import '../../data/models/player.dart';
import '../../data/models/staff.dart';
import '../../data/models/tracking.dart';
import '../../data/repositories/coach_repository.dart';

final coachCategoriesProvider = FutureProvider.autoDispose<List<CategoryItem>>((ref) async {
  await ref.read(serverStatusProvider.notifier).ensureAwake();
  return ref.read(coachRepositoryProvider).categories();
});

final categoryPlayersProvider = FutureProvider.autoDispose.family<List<Player>, int>((ref, categoryId) async {
  await ref.read(serverStatusProvider.notifier).ensureAwake();
  return ref.read(coachRepositoryProvider).players(categoryId);
});

final coachPlayerProvider = FutureProvider.autoDispose.family<PlayerDetail, int>((ref, id) async {
  await ref.read(serverStatusProvider.notifier).ensureAwake();
  return ref.read(coachRepositoryProvider).player(id);
});

final coachAccountProvider = FutureProvider.autoDispose.family<AccountStatus, int>((ref, id) {
  return ref.read(coachRepositoryProvider).account(id);
});

final coachNotesProvider = FutureProvider.autoDispose.family<List<CoachNote>, int>((ref, id) {
  return ref.read(coachRepositoryProvider).notes(id);
});

/// Trainings of a day (yyyy-mm-dd → sessions).
final coachSessionsProvider = FutureProvider.autoDispose.family<List<ScheduleItem>, DateTime>((ref, day) async {
  await ref.read(serverStatusProvider.notifier).ensureAwake();
  return ref.read(coachRepositoryProvider).sessions(day);
});

final coachAnnouncementsProvider = FutureProvider.autoDispose<List<AnnouncementItem>>((ref) async {
  await ref.read(serverStatusProvider.notifier).ensureAwake();
  return ref.read(coachRepositoryProvider).announcements();
});
