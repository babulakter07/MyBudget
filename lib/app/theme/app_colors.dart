import 'package:material_ui/material_ui.dart';

class AppColors {
  AppColors._();

  static const seed = Color(0xFF1B7F5C);
  static const income = Color(0xFF2E7D32);
  static const expense = Color(0xFFC62828);

  /// Lighter shades that stay readable on dark surfaces.
  static Color incomeOf(Brightness b) =>
      b == Brightness.dark ? const Color(0xFF81C784) : income;
  static Color expenseOf(Brightness b) =>
      b == Brightness.dark ? const Color(0xFFEF9A9A) : expense;
}
