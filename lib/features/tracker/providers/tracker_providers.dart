import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/providers/core_providers.dart';
import '../data/tracker_repository.dart';
import '../domain/tracker_models.dart';

final trackerRepositoryProvider = Provider<TrackerRepository>(
  (ref) => TrackerRepository(ref.watch(appDatabaseProvider)),
);

final trackerListProvider = StreamProvider<List<TrackerSummary>>((ref) {
  final pid = ref.watch(activeProfileIdProvider);
  if (pid == null) return Stream.value(const <TrackerSummary>[]);
  return ref.watch(trackerRepositoryProvider).watchTrackers(pid);
});

final trackerProvider = StreamProvider.family<TrackerSummary?, int>((ref, id) {
  final pid = ref.watch(activeProfileIdProvider);
  if (pid == null) return Stream.value(null);
  return ref
      .watch(trackerRepositoryProvider)
      .watchTrackers(pid, id: id)
      .map((list) => list.firstOrNull);
});

final trackerEntriesProvider = StreamProvider.family<List<TrackerEntry>, int>((
  ref,
  id,
) {
  final pid = ref.watch(activeProfileIdProvider);
  if (pid == null) return Stream.value(const <TrackerEntry>[]);
  return ref.watch(trackerRepositoryProvider).watchEntries(pid, id);
});

final flowPurposesProvider = StreamProvider<List<FlowPurpose>>((ref) {
  final pid = ref.watch(activeProfileIdProvider);
  if (pid == null) return Stream.value(const <FlowPurpose>[]);
  return ref.watch(trackerRepositoryProvider).watchPurposes(pid);
});

final trackableIncomesProvider = StreamProvider<List<TrackableIncome>>((ref) {
  final pid = ref.watch(activeProfileIdProvider);
  if (pid == null) return Stream.value(const <TrackableIncome>[]);
  return ref.watch(trackerRepositoryProvider).watchTrackableIncomes(pid);
});
