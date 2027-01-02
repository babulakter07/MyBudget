import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:my_budget/core/database/app_database.dart';
import 'package:my_budget/features/tracker/data/pay_repository.dart';
import 'package:my_budget/features/tracker/presentation/pay_sheet_screen.dart';
import 'package:my_budget/shared/providers/core_providers.dart';

import 'l10n_test_helpers.dart';
import 'ledger_test_helpers.dart';

class _Profile extends ActiveProfileIdNotifier {
  @override
  int? build() => 1;
}

void main() {
  for (final lang in ['en', 'bn']) {
    testWidgets('two salaries and a deduction; remove and undo ($lang)', (
      tester,
    ) async {
      final en = lang == 'en';
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final db = AppDatabase.memory();
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 5));
        await tester.runAsync(() => db.close());
      });
      await tester.runAsync(() async {
        await addProfile(db, 'Home');
        final repo = PayRepository(db);
        await repo.addSheet(1, 'Personal');
        await repo.addHead(1, 'Salary', isDeduction: false);
        await repo.addHead(1, 'Rent', isDeduction: true);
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
            home: const PaySheetScreen(sheetId: 1),
          ),
        ),
      );
      await settle();

      Future<void> addLine(
        String button,
        String type,
        String amount,
        String company,
      ) async {
        await tester.tap(find.widgetWithText(FilledButton, button));
        await settle();
        await tester.tap(find.byType(DropdownButtonFormField<int>));
        await settle();
        await tester.tap(find.text(type).last);
        await settle();
        await tester.enterText(find.byType(TextField).at(0), amount);
        await tester.enterText(find.byType(TextField).at(1), company);
        await tester.tap(find.text(en ? 'Save' : 'সংরক্ষণ করুন').last);
        await settle();
      }

      final add = en ? 'Add' : 'যোগ';
      await addLine(add, 'Salary', '50000', 'Acme');
      await addLine(add, 'Salary', '30000', 'Globex');
      await addLine(en ? 'Deduction' : 'কর্তন', 'Rent', '10000', '');
      expect(find.text('৳70,000.00'), findsOneWidget);
      // Totals tile (and the by-type line).
      expect(find.text('৳80,000.00'), findsWidgets);
      expect(find.text('Salary · Acme'), findsOneWidget);
      expect(find.text('Salary · Globex'), findsOneWidget);

      // Newest first, so the last row is the first salary.
      await tester.ensureVisible(find.byIcon(Icons.delete_outline).last);
      await tester.pump();
      await tester.tap(find.byIcon(Icons.delete_outline).last);
      await settle();
      expect(find.text('৳80,000.00'), findsNothing);
      await tester.tap(find.text(en ? 'Undo' : 'ফিরিয়ে আনুন'));
      await settle();
      expect(find.text('৳80,000.00'), findsWidgets);
    });
  }
}
