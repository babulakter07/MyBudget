import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/utils/date_keys.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/report_ui.dart';
import '../../../core/widgets/widgets.dart';
import '../../../l10n/l10n.dart';
import '../../reports/presentation/period_presets.dart';
import '../domain/ledger_models.dart';
import '../providers/ledger_providers.dart';
import 'ledger_table.dart';
import 'ledger_view_toggle.dart';

class AccountLedgerTab extends ConsumerStatefulWidget {
  const AccountLedgerTab({super.key});

  @override
  ConsumerState<AccountLedgerTab> createState() => _AccountLedgerTabState();
}

class _AccountLedgerTabState extends ConsumerState<AccountLedgerTab> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _pickRange() async {
    final filter = ref.read(accountLedgerFilterProvider);
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      initialDateRange: DateTimeRange(
        start: parseDateKey(filter.from),
        end: parseDateKey(filter.to),
      ),
    );
    if (picked != null) {
      ref
          .read(accountLedgerFilterProvider.notifier)
          .setRange(dateKey(picked.start), dateKey(picked.end));
    }
  }

  @override
  Widget build(BuildContext context) {
    final accountsAsync = ref.watch(ledgerAccountsProvider);
    final filter = ref.watch(accountLedgerFilterProvider);
    final effectiveId = ref.watch(effectiveLedgerAccountIdProvider);

    return accountsAsync.when(
      loading: () => const LoadingView(),
      error: (e, _) => ErrorState(error: e),
      data: (accounts) {
        if (accounts.isEmpty) {
          return EmptyState(
            icon: Icons.account_balance_wallet_outlined,
            message: context.l10n.ledgerNoAccounts,
          );
        }
        final ledgerAsync = ref.watch(accountLedgerProvider);
        final asTable = ref.watch(ledgerTableViewProvider);
        return LayoutBuilder(
          builder: (context, constraints) => Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Column(
                  children: [
                    DropdownButtonFormField<int>(
                      key: ValueKey('acc-$effectiveId'),
                      initialValue: effectiveId,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: context.l10n.ledgerAccount,
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: [
                        for (final a in accounts)
                          DropdownMenuItem(
                            value: a.id,
                            child: Text(
                              a.isActive
                                  ? a.name
                                  : context.l10n.ledgerAccountInactive(a.name),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (v) {
                        if (v != null) {
                          ref
                              .read(accountLedgerFilterProvider.notifier)
                              .selectAccount(v);
                        }
                      },
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _search,
                            decoration: InputDecoration(
                              hintText: context.l10n.ledgerSearchHint,
                              prefixIcon: const Icon(Icons.search),
                              isDense: true,
                              border: const OutlineInputBorder(),
                              suffixIcon: filter.search.isEmpty
                                  ? null
                                  : IconButton(
                                      tooltip: context.l10n.ledgerClearSearch,
                                      icon: const Icon(Icons.clear),
                                      onPressed: () {
                                        _search.clear();
                                        ref
                                            .read(
                                              accountLedgerFilterProvider
                                                  .notifier,
                                            )
                                            .setSearch('');
                                      },
                                    ),
                            ),
                            onChanged: (v) => ref
                                .read(accountLedgerFilterProvider.notifier)
                                .setSearch(v),
                          ),
                        ),
                        const LedgerViewToggle(),
                      ],
                    ),
                    const SizedBox(height: 4),
                    // Hidden when the keyboard leaves little room.
                    if (constraints.maxHeight >= 420)
                      PeriodChips(
                        from: filter.from,
                        to: filter.to,
                        today: ref.watch(ledgerClockProvider)(),
                        onSelected: (from, to) => ref
                            .read(accountLedgerFilterProvider.notifier)
                            .setRange(from, to),
                        onCustom: _pickRange,
                      ),
                  ],
                ),
              ),
              Expanded(
                child: ledgerAsync.when(
                  loading: () => const LoadingView(),
                  error: (e, _) => ErrorState(error: e),
                  data: (ledger) => ledger == null
                      ? const LoadingView()
                      : asTable
                      ? _LedgerBody(ledger: ledger)
                      : _LedgerList(
                          ledger: ledger,
                          searching: filter.search.isNotEmpty,
                        ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _LedgerBody extends StatelessWidget {
  const _LedgerBody({required this.ledger});
  final AccountLedger ledger;

  static List<LedgerColumn> _columns(AppLocalizations l) => [
    LedgerColumn(l.ledgerColDate, 96),
    LedgerColumn(l.ledgerColDescription, 190),
    LedgerColumn(l.ledgerColIncome, 104, numeric: true),
    LedgerColumn(l.ledgerColExpense, 104, numeric: true),
    LedgerColumn(l.ledgerColTransferIn, 104, numeric: true),
    LedgerColumn(l.ledgerColTransferOut, 104, numeric: true),
    LedgerColumn(l.ledgerColBalance, 120, numeric: true),
  ];

  Widget _amount(BuildContext context, int minor, {Color? color}) => minor == 0
      ? const SizedBox.shrink()
      : Text(formatMinor(minor), style: TextStyle(color: color));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rows = ledger.rows;
    return Column(
      children: [
        if (!ledger.hasMovements)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              context.l10n.ledgerNoTransactions,
              style: theme.textTheme.bodyMedium,
            ),
          ),
        Expanded(
          child: LedgerTable(
            columns: _columns(context.l10n),
            rowCount: rows.length,
            onRowTap: (i) {
              final r = rows[i];
              if (!r.isOpening) context.push('/transactions/${r.id}');
            },
            rowBuilder: (context, i) {
              final r = rows[i];
              return [
                Text(r.date),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      r.isOpening
                          ? context.l10n.ledgerOpeningBalance
                          : r.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: r.isOpening
                          ? const TextStyle(fontWeight: FontWeight.w600)
                          : null,
                    ),
                    if (r.detail.isNotEmpty)
                      Text(
                        r.detail,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall,
                      ),
                  ],
                ),
                _amount(context, r.incomeMinor, color: AppColors.income),
                _amount(context, r.expenseMinor, color: AppColors.expense),
                _amount(context, r.transferInMinor, color: AppColors.income),
                _amount(context, r.transferOutMinor, color: AppColors.expense),
                Text(
                  formatMinor(r.balanceMinor),
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: r.balanceMinor < 0 ? theme.colorScheme.error : null,
                  ),
                ),
              ];
            },
            footer: [
              const SizedBox.shrink(),
              Text(
                context.l10n.ledgerTotal,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              Text(formatMinor(ledger.totalIncomeMinor)),
              Text(formatMinor(ledger.totalExpenseMinor)),
              Text(formatMinor(ledger.totalTransferInMinor)),
              Text(formatMinor(ledger.totalTransferOutMinor)),
              Text(
                formatMinor(ledger.closingBalanceMinor),
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Phone-friendly statement: totals first, then the entries day by day.
class _LedgerList extends StatelessWidget {
  const _LedgerList({required this.ledger, required this.searching});
  final AccountLedger ledger;
  final bool searching;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final rows = ledger.rows;
    final totals = Card(
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          children: [
            StatRow(
              tiles: [
                StatTile(
                  label: l.ledgerMoneyIn,
                  value: formatMinor(
                    ledger.totalIncomeMinor + ledger.totalTransferInMinor,
                  ),
                  color: AppColors.income,
                  icon: Icons.south_west,
                ),
                StatTile(
                  label: l.ledgerMoneyOut,
                  value: formatMinor(
                    ledger.totalExpenseMinor + ledger.totalTransferOutMinor,
                  ),
                  color: AppColors.expense,
                  icon: Icons.north_east,
                ),
              ],
            ),
            const Divider(),
            StatRow(
              tiles: [
                StatTile(
                  label: l.reportsOpening,
                  value: formatMinor(ledger.openingBalanceMinor),
                ),
                StatTile(
                  label: l.reportsClosing,
                  value: formatMinor(ledger.closingBalanceMinor),
                  color: ledger.closingBalanceMinor < 0
                      ? theme.colorScheme.error
                      : null,
                ),
              ],
            ),
            if (searching)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  l.ledgerSearchTotalsNote,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall,
                ),
              ),
          ],
        ),
      ),
    );
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
      itemCount: rows.length + 2,
      itemBuilder: (context, i) {
        if (i == 0) return totals;
        if (i == rows.length + 1) {
          return ledger.hasMovements
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    l.ledgerNoTransactions,
                    textAlign: TextAlign.center,
                  ),
                );
        }
        final index = i - 1;
        final r = rows[index];
        if (r.isOpening) {
          return ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 8),
            leading: const Icon(Icons.flag_outlined),
            title: Text(l.ledgerOpeningBalance),
            subtitle: Text(friendlyDate(l, r.date)),
            trailing: Text(
              formatMinor(r.balanceMinor),
              style: theme.textTheme.titleSmall,
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (index == 1 || r.date != rows[index - 1].date)
              DayHeader(friendlyDate(l, r.date)),
            _EntryCard(row: r),
          ],
        );
      },
    );
  }
}

class _EntryCard extends StatelessWidget {
  const _EntryCard({required this.row});
  final AccountLedgerRow row;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final r = row;
    final transfer = r.transferInMinor != 0 || r.transferOutMinor != 0;
    final inMinor = r.incomeMinor + r.transferInMinor;
    final incoming = inMinor != 0;
    final amount = incoming ? inMinor : r.expenseMinor + r.transferOutMinor;
    final color = incoming ? AppColors.income : AppColors.expense;
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 3),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push('/transactions/${r.id}'),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              Icon(
                transfer
                    ? Icons.swap_horiz
                    : (incoming ? Icons.south_west : Icons.north_east),
                color: color,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      r.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyLarge,
                    ),
                    if (r.detail.isNotEmpty)
                      Text(
                        r.detail,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall,
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${incoming ? '+' : '-'}${formatMinor(amount)}',
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: color,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${l.ledgerColBalance}: ',
                        style: theme.textTheme.bodySmall,
                      ),
                      Text(
                        formatMinor(r.balanceMinor),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: r.balanceMinor < 0
                              ? theme.colorScheme.error
                              : null,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
