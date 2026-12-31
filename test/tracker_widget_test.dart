import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:my_budget/core/database/app_database.dart';
import 'package:my_budget/features/tracker/data/tracker_repository.dart';
import 'package:my_budget/features/tracker/presentation/tracker_detail_screen.dart';
import 'package:my_budget/features/transactions/data/transaction_repository.dart';
import 'package:my_budget/shared/providers/core_providers.dart';

import 'l10n_test_helpers.dart';
import 'ledger_test_helpers.dart';

class _Profile extends ActiveProfileIdNotifier {
  @override
  int? build() => 1;
}

void main() {
  for (final lang in ['en', 'bn']) {
    testWidgets('set aside from the sheet updates remaining ($lang)', (
      tester,
    ) async {
      final en = lang == 'en';
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final db = AppDatabase.memory();
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
        await tester.runAsync(() => db.close());
      });
      late int tracker;
      await tester.runAsync(() async {
        await addProfile(db, 'Home');
        final bank = await addAccount(db, 1, 'Bank');
        final salary = await TransactionRepository(db).createIncome(
          profileId: 1,
          accountId: bank,
          incomeSource: 'Salary',
          amountMinor: 9000000,
          date: '2026-12-26',
        );
        final repo = TrackerRepository(db);
        tracker = await repo.track(1, salary.id);
        await repo.addPurpose(1, 'Budget', isSetAside: true);
      });

      Future<void> settle() async {
        for (var i = 0; i < 3; i++) {
          await tester.runAsync(
            () => Future.delayed(const Duration(milliseconds: 100)),
          );
          await tester.pump(const Duration(milliseconds: 400));
        }
      }

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            activeProfileIdProvider.overrideWith(_Profile.new),
          ],
          child: localizedApp(
            locale: Locale(lang),
            home: TrackerDetailScreen(trackerId: tracker),
          ),
        ),
      );
      await settle();
      expect(find.text('৳90,000.00'), findsWidgets);

      await tester.tap(find.text(en ? 'Add entry' : 'এন্ট্রি যোগ করুন'));
      await settle();
      await tester.tap(find.byType(DropdownButtonFormField<int>));
      await settle();
      await tester.tap(find.text('Budget').last);
      await settle();
      await tester.enterText(find.byType(TextField).first, '5000');
      await tester.tap(find.byType(FilledButton));
      await settle();

      expect(find.text('৳85,000.00'), findsOneWidget);
      expect(find.text('৳5,000.00'), findsWidgets);
    });
  }
}
