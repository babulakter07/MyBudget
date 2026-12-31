import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:my_budget/app/app_constants.dart';
import 'package:my_budget/app/shell/about_screen.dart';
import 'package:my_budget/app/shell/settings_screen.dart';

import 'app_shell_localized_app.dart';

void main() {
  void tall(WidgetTester tester) {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(800, 2400);
    addTearDown(tester.view.reset);
  }

  testWidgets('settings screen in Bangla', (tester) async {
    tall(tester);
    await tester.pumpWidget(localizedApp(home: const SettingsScreen()));
    for (final t in [
      'সেটিংস',
      'মূল কনফিগারেশন',
      'বিনিময় হার',
      'নিরাপত্তা',
      'ব্যাকআপ ও রিস্টোর',
      'ত্রুটির লগ শেয়ার করুন',
      'সম্পর্কে',
    ]) {
      expect(find.text(t), findsOneWidget, reason: t);
    }
    // Operations live in the Home More sheet, not in Settings.
    expect(find.text('পুনরাবৃত্ত লেনদেন'), findsNothing);
    expect(find.text('ঋণ ও ধার'), findsNothing);
    expect(find.text('Security'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('about screen in Bangla', (tester) async {
    tall(tester);
    await tester.pumpWidget(localizedApp(home: const AboutScreen()));
    expect(find.text('সম্পর্কে'), findsOneWidget);
    expect(find.text('মতামত ও সহায়তা'), findsOneWidget);
    expect(find.text('Md. Babul Akter'), findsOneWidget);
    expect(find.text('babul.pust@gmail.com'), findsOneWidget);
    expect(
      find.text(
        'সংস্করণ ${AppConstants.version} (বিল্ড ${AppConstants.buildNumber})',
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  test('the version shown matches pubspec.yaml', () {
    expect(
      File('pubspec.yaml').readAsLinesSync(),
      contains('version: ${AppConstants.version}+${AppConstants.buildNumber}'),
    );
  });

  testWidgets('English smoke', (tester) async {
    tall(tester);
    await tester.pumpWidget(const MaterialApp(home: SettingsScreen()));
    expect(find.text('Security'), findsOneWidget);
    expect(find.text('Share error log'), findsOneWidget);
  });
}
