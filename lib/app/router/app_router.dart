import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/categories/presentation/category_list_screen.dart';
import '../../features/cost_items/presentation/cost_item_list_screen.dart';
import '../../features/accounts/presentation/account_list_screen.dart';
import '../../features/backup/presentation/backup_screen.dart';
import '../../features/reports/presentation/custom_range_report_screen.dart';
import '../../features/reports/presentation/monthly_report_screen.dart';
import '../../features/reports/presentation/yearly_report_screen.dart';
import '../../features/transactions/presentation/edit_transaction_screen.dart';
import '../../features/transactions/presentation/transaction_detail_screen.dart';
import '../shell/about_screen.dart';
import '../shell/home_shell.dart';
import '../../features/profiles/data/profile_providers.dart';
import '../../features/profiles/presentation/profile_create_screen.dart';
import '../../features/profiles/presentation/profile_selection_screen.dart';
import '../shell/settings_screen.dart';
import '../../features/sub_categories/presentation/sub_category_list_screen.dart';
import '../../shared/providers/core_providers.dart';
import '../../features/currency/presentation/exchange_rates_screen.dart';
import '../../features/credit_cards/presentation/credit_card_bill_screen.dart';
import '../../features/credit_cards/presentation/credit_card_detail_screen.dart';
import '../../features/credit_cards/presentation/credit_card_list_screen.dart';
import '../../features/debts/presentation/debt_detail_screen.dart';
import '../../features/debts/presentation/debt_list_screen.dart';
import '../../features/goals/presentation/goal_list_screen.dart';
import '../../features/import/presentation/csv_import_screen.dart';
import '../../features/dps/presentation/dps_detail_screen.dart';
import '../../features/dps/presentation/dps_list_screen.dart';
import '../../features/tracker/presentation/head_list_screen.dart';
import '../../features/tracker/presentation/pay_screen.dart';
import '../../features/tracker/presentation/pay_sheet_screen.dart';
import '../../features/fixed_deposits/presentation/fd_detail_screen.dart';
import '../../features/fixed_deposits/presentation/fd_list_screen.dart';
import '../../features/loans/presentation/loan_detail_screen.dart';
import '../../features/loans/presentation/loan_list_screen.dart';
import '../../features/wallets/presentation/wallet_detail_screen.dart';
import '../../features/wallets/presentation/wallets_screen.dart';
import '../../features/help/presentation/user_manual_screen.dart';
import '../../features/onboarding/presentation/setup_guide_screen.dart';
import '../../features/transactions/presentation/split_expense_screen.dart';
import '../../features/insights/presentation/insights_screen.dart';
import '../../features/notifications/presentation/notification_schedule_screen.dart';
import '../../features/notifications/presentation/notification_settings_screen.dart';
import '../../features/preferences/preferences.dart';
import '../../features/recurring/presentation/recurring_list_screen.dart';
import '../../features/search/presentation/search_screen.dart';
import '../../features/security/security.dart';
import '../../features/tags/presentation/tag_list_screen.dart';
import '../../features/tags/presentation/tag_report_screen.dart';

/// Pure redirect decision, exposed for testing.
String? profileRedirect({
  required String location,
  required int? activeId,
  required bool profilesLoaded,
  required bool activeIsValid,
}) {
  final onProfileRoute = location == '/profiles' || location == '/profiles/new';
  if (onProfileRoute) return null;
  if (activeId == null) return '/profiles';
  // While profiles are loading we cannot judge validity yet.
  if (!profilesLoaded) return null;
  if (!activeIsValid) return '/profiles';
  return null;
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier<int>(0);
  ref.listen(activeProfileIdProvider, (_, _) => refresh.value++);
  ref.listen(profilesStreamProvider, (_, _) => refresh.value++);
  ref.onDispose(refresh.dispose);

  final router = GoRouter(
    initialLocation: '/home',
    refreshListenable: refresh,
    redirect: (context, state) {
      final activeId = ref.read(activeProfileIdProvider);
      final profiles = ref.read(profilesStreamProvider);
      final list = profiles.asData?.value;
      final valid =
          list != null &&
          activeId != null &&
          list.any((p) => p.id == activeId && p.isActive);
      return profileRedirect(
        location: state.matchedLocation,
        activeId: activeId,
        profilesLoaded: list != null,
        activeIsValid: valid,
      );
    },
    routes: [
      GoRoute(
        path: '/profiles',
        builder: (_, _) => const ProfileSelectionScreen(),
        routes: [
          GoRoute(path: 'new', builder: (_, _) => const ProfileCreateScreen()),
        ],
      ),
      GoRoute(path: '/home', builder: (_, _) => const HomeShell()),
      GoRoute(path: '/settings', builder: (_, _) => const SettingsScreen()),
      GoRoute(path: '/about', builder: (_, _) => const AboutScreen()),
      GoRoute(
        path: '/config/categories',
        builder: (_, _) => const CategoryListScreen(),
      ),
      GoRoute(
        path: '/config/sub-categories',
        builder: (_, _) => const SubCategoryListScreen(),
      ),
      GoRoute(
        path: '/config/cost-items',
        builder: (_, _) => const CostItemListScreen(),
      ),
      GoRoute(
        path: '/config/accounts',
        builder: (_, _) => const AccountListScreen(),
      ),
      GoRoute(
        path: '/transactions/split',
        builder: (_, _) => const SplitExpenseScreen(),
      ),
      GoRoute(
        path: '/transactions/:id',
        builder: (_, state) => TransactionDetailScreen(
          transactionId: int.tryParse(state.pathParameters['id'] ?? '') ?? -1,
        ),
        routes: [
          GoRoute(
            path: 'edit',
            builder: (_, state) => EditTransactionScreen(
              transactionId:
                  int.tryParse(state.pathParameters['id'] ?? '') ?? -1,
            ),
          ),
        ],
      ),
      GoRoute(
        path: '/reports/monthly',
        builder: (_, state) => MonthlyReportScreen(
          year: int.tryParse(state.uri.queryParameters['year'] ?? ''),
          month: int.tryParse(state.uri.queryParameters['month'] ?? ''),
        ),
      ),
      GoRoute(
        path: '/reports/yearly',
        builder: (_, state) => YearlyReportScreen(
          year: int.tryParse(state.uri.queryParameters['year'] ?? ''),
        ),
      ),
      GoRoute(
        path: '/reports/range',
        builder: (_, _) => const CustomRangeReportScreen(),
      ),
      GoRoute(path: '/search', builder: (_, _) => const SearchScreen()),
      GoRoute(path: '/insights', builder: (_, _) => const InsightsScreen()),
      GoRoute(path: '/goals', builder: (_, _) => const GoalListScreen()),
      GoRoute(
        path: '/debts',
        builder: (_, _) => const DebtListScreen(),
        routes: [
          GoRoute(
            path: ':id',
            builder: (_, state) => DebtDetailScreen(
              debtId: int.tryParse(state.pathParameters['id'] ?? '') ?? -1,
            ),
          ),
        ],
      ),
      GoRoute(
        path: '/loans',
        builder: (_, _) => const LoanListScreen(),
        routes: [
          GoRoute(
            path: ':id',
            builder: (_, state) => LoanDetailScreen(
              loanId: int.tryParse(state.pathParameters['id'] ?? '') ?? -1,
            ),
          ),
        ],
      ),
      GoRoute(
        path: '/tracker',
        builder: (_, _) => const PayScreen(),
        routes: [
          GoRoute(path: 'heads', builder: (_, _) => const HeadListScreen()),
          GoRoute(path: 'all', builder: (_, _) => const PaySheetScreen()),
          GoRoute(
            path: 'sheet/:id',
            builder: (_, state) => PaySheetScreen(
              sheetId: int.tryParse(state.pathParameters['id'] ?? '') ?? -1,
            ),
          ),
        ],
      ),
      GoRoute(
        path: '/dps',
        builder: (_, _) => const DpsListScreen(),
        routes: [
          GoRoute(
            path: ':id',
            builder: (_, state) => DpsDetailScreen(
              dpsId: int.tryParse(state.pathParameters['id'] ?? '') ?? -1,
            ),
          ),
        ],
      ),
      GoRoute(
        path: '/fd',
        builder: (_, _) => const FdListScreen(),
        routes: [
          GoRoute(
            path: ':id',
            builder: (_, state) => FdDetailScreen(
              depositId: int.tryParse(state.pathParameters['id'] ?? '') ?? -1,
            ),
          ),
        ],
      ),
      GoRoute(
        path: '/cards',
        builder: (_, _) => const CreditCardListScreen(),
        routes: [
          GoRoute(
            path: ':id',
            builder: (_, state) => CreditCardDetailScreen(
              cardId: int.tryParse(state.pathParameters['id'] ?? '') ?? -1,
            ),
            routes: [
              GoRoute(
                path: 'bills/:billId',
                builder: (_, state) => CreditCardBillScreen(
                  cardId: int.tryParse(state.pathParameters['id'] ?? '') ?? -1,
                  billId:
                      int.tryParse(state.pathParameters['billId'] ?? '') ?? -1,
                ),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/wallets',
        builder: (_, _) => const WalletsScreen(),
        routes: [
          GoRoute(
            path: ':id',
            builder: (_, state) => WalletDetailScreen(
              accountId: int.tryParse(state.pathParameters['id'] ?? '') ?? -1,
            ),
          ),
        ],
      ),
      GoRoute(
        path: '/config/recurring',
        builder: (_, _) => const RecurringListScreen(),
      ),
      GoRoute(
        path: '/config/currencies',
        builder: (_, _) => const ExchangeRatesScreen(),
      ),
      GoRoute(path: '/config/tags', builder: (_, _) => const TagListScreen()),
      GoRoute(path: '/tags/report', builder: (_, _) => const TagReportScreen()),
      GoRoute(path: '/setup', builder: (_, _) => const SetupGuideScreen()),
      GoRoute(
        path: '/help',
        builder: (_, state) => UserManualScreen(
          initialTopicId: state.uri.queryParameters['topic'],
        ),
      ),
      GoRoute(
        path: '/settings/security',
        builder: (_, _) => const SecuritySettingsScreen(),
      ),
      GoRoute(
        path: '/settings/preferences',
        builder: (_, _) => const PreferencesScreen(),
      ),
      GoRoute(
        path: '/notifications/schedule',
        builder: (_, _) => const NotificationScheduleScreen(),
      ),
      GoRoute(
        path: '/settings/notifications',
        builder: (_, _) => const NotificationSettingsScreen(),
      ),
      GoRoute(
        path: '/settings/import',
        builder: (_, _) => const CsvImportScreen(),
      ),
      GoRoute(
        path: '/settings/backup',
        builder: (_, _) => const BackupScreen(),
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});
