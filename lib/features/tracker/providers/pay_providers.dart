import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/providers/core_providers.dart';
import '../data/pay_repository.dart';
import '../domain/pay_models.dart';

final payRepositoryProvider = Provider<PayRepository>(
  (ref) => PayRepository(ref.watch(appDatabaseProvider)),
);

final payEntriesProvider = StreamProvider<List<PayEntry>>((ref) {
  final pid = ref.watch(activeProfileIdProvider);
  if (pid == null) return Stream.value(const <PayEntry>[]);
  return ref.watch(payRepositoryProvider).watchEntries(pid);
});

final paySheetsProvider = StreamProvider<List<PaySheet>>((ref) {
  final pid = ref.watch(activeProfileIdProvider);
  if (pid == null) return Stream.value(const <PaySheet>[]);
  return ref.watch(payRepositoryProvider).watchSheets(pid);
});

final payHeadsProvider = StreamProvider<List<PayHead>>((ref) {
  final pid = ref.watch(activeProfileIdProvider);
  if (pid == null) return Stream.value(const <PayHead>[]);
  return ref.watch(payRepositoryProvider).watchHeads(pid);
});
