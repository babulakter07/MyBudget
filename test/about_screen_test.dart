import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:my_budget/app/app_constants.dart';
import 'package:my_budget/app/shell/about_screen.dart';

import 'l10n_test_helpers.dart';

void main() {
  test('manual link follows the language', () {
    expect(AppConstants.manualUrl('bn'), endsWith('manual-bn.html'));
    expect(AppConstants.manualUrl('fr'), endsWith('manual-en.html'));
  });

  for (final (lang, manual) in [
    ('en', 'User manual'),
    ('bn', 'ব্যবহার নির্দেশিকা'),
  ]) {
    testWidgets('shows the manual and privacy links ($lang)', (tester) async {
      tester.view.physicalSize = const Size(800, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        localizedApp(locale: Locale(lang), home: const AboutScreen()),
      );
      await tester.pumpAndSettle();
      expect(find.text(manual), findsOneWidget);
      expect(find.byIcon(Icons.open_in_new), findsNWidgets(2));
    });
  }
}
