import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/report_ui.dart';
import '../../../core/widgets/widgets.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/providers/core_providers.dart';
import '../domain/pay_models.dart';
import '../providers/pay_providers.dart';
import 'pay_entry_sheet.dart';
import 'pay_totals_row.dart';
import 'sheet_dialog.dart';

enum _Action { rename, toggle, merge }

/// One sheet's Add and Deduction lines and its balance. Without [sheetId] it
/// shows all sheets together.
class PaySheetScreen extends ConsumerStatefulWidget {
  const PaySheetScreen({super.key, this.sheetId});
  final int? sheetId;

  @override
  ConsumerState<PaySheetScreen> createState() => _PaySheetScreenState();
}

class _PaySheetScreenState extends ConsumerState<PaySheetScreen> {
  // One sheet may be a single salary spent over months, so it opens unfiltered.
  late PayPeriod _period = PayPeriod.monthOf(DateTime.now())
      .withRange(widget.sheetId == null ? PayRange.month : PayRange.all);

  Future<void> _remove(PayEntry entry) async {
    final l10n = context.l10n;
    final pid = ref.read(activeProfileIdProvider);
    if (pid == null) return;
    final repo = ref.read(payRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    await repo.removeEntry(pid, entry.id);
    messenger.showSnackBar(
      SnackBar(
        content: Text(l10n.trackerRemoved),
        persist: false,
        action: SnackBarAction(
          label: l10n.trackerUndo,
          onPressed: () => repo.restoreEntry(pid, entry.id),
        ),
      ),
    );
  }

  Future<void> _act(
    _Action action,
    PaySheet sheet,
    List<PaySheet> others,
  ) async {
    final pid = ref.read(activeProfileIdProvider);
    if (pid == null) return;
    final repo = ref.read(payRepositoryProvider);
    try {
      switch (action) {
        case _Action.rename:
          await showSheetDialog(context, existing: sheet);
        case _Action.toggle:
          await repo.setSheetActive(pid, sheet.id, !sheet.isActive);
        case _Action.merge:
          final into = await _pickTarget(others);
          if (into == null) return;
          await repo.mergeSheets(pid, sheet.id, into);
          if (mounted) Navigator.of(context).pop();
      }
    } on AppException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<int?> _pickTarget(List<PaySheet> others) => showDialog<int>(
    context: context,
    builder: (context) => SimpleDialog(
      title: Text(context.l10n.trackerMerge),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
          child: Text(context.l10n.trackerMergeMessage),
        ),
        for (final s in others)
          SimpleDialogOption(
            onPressed: () => Navigator.of(context).pop(s.id),
            child: Text(s.name),
          ),
        SimpleDialogOption(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.l10n.commonCancel),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final sheetsAsync = ref.watch(paySheetsProvider);
    final entriesAsync = ref.watch(payEntriesProvider);
    final sheets = sheetsAsync.value ?? const <PaySheet>[];
    final sheet = sheets.where((s) => s.id == widget.sheetId).firstOrNull;
    final combined = widget.sheetId == null;
    final others = [
      for (final s in sheets)
        if (s.isActive && s.id != widget.sheetId) s,
    ];
    final canAdd = combined
        ? sheets.any((s) => s.isActive)
        : sheet?.isActive ?? false;

    Widget addButton(bool deduction) => Expanded(
      child: FilledButton.icon(
        style: deduction
            ? FilledButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.error,
                foregroundColor: Theme.of(context).colorScheme.onError,
              )
            : null,
        onPressed: () => showPayEntrySheet(
          context,
          isDeduction: deduction,
          sheetId: widget.sheetId,
        ),
        icon: Icon(deduction ? Icons.remove : Icons.add),
        label: Text(deduction ? l10n.trackerDeduction : l10n.trackerAdd),
      ),
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(
          combined ? l10n.trackerAllSheets : sheet?.name ?? l10n.trackerTitle,
        ),
        actions: [
          if (sheet != null)
            PopupMenuButton<_Action>(
              onSelected: (a) => _act(a, sheet, others),
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: _Action.rename,
                  child: Text(l10n.trackerRenameSheet),
                ),
                PopupMenuItem(
                  value: _Action.toggle,
                  child: Text(
                    sheet.isActive
                        ? l10n.trackerDeactivate
                        : l10n.trackerActivate,
                  ),
                ),
                if (others.isNotEmpty)
                  PopupMenuItem(
                    value: _Action.merge,
                    child: Text(l10n.trackerMerge),
                  ),
              ],
            ),
        ],
      ),
      bottomNavigationBar: canAdd
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: Row(
                  spacing: 12,
                  children: [addButton(false), addButton(true)],
                ),
              ),
            )
          : null,
      body: entriesAsync.isLoading || sheetsAsync.isLoading
          ? const LoadingView()
          : entriesAsync.hasError
          ? ErrorState(error: entriesAsync.error!)
          : !combined && sheet == null
          ? EmptyState(message: l10n.trackerSheetNotFound)
          : _body([
              for (final e in entriesAsync.value ?? const <PayEntry>[])
                if ((combined || e.sheetId == widget.sheetId) &&
                    _period.contains(e.date))
                  e,
            ]),
    );
  }

  Widget _body(List<PayEntry> shown) {
    final l10n = context.l10n;
    final combined = widget.sheetId == null;
    final earnings = shown.where((e) => !e.isDeduction);
    final deductions = shown.where((e) => e.isDeduction);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        _periodBar(),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: PayTotalsRow(PayTotals(shown)),
          ),
        ),
        _sums(
          'add',
          '${l10n.trackerAdd} · ${l10n.trackerByHead}',
          Icons.add_circle_outline,
          sumBy(earnings, (e) => e.headName),
        ),
        _sums(
          'deduction',
          '${l10n.trackerDeduction} · ${l10n.trackerByHead}',
          Icons.remove_circle_outline,
          sumBy(deductions, (e) => e.headName),
        ),
        _sums(
          'source',
          l10n.trackerBySource,
          Icons.business_outlined,
          sumBy(earnings, (e) => e.party),
        ),
        _sums(
          'paid',
          l10n.trackerByPaidTo,
          Icons.person_outline,
          sumBy(deductions, (e) => e.party),
        ),
        if (combined) _sheetBalances(shown),
        if (_period.range != PayRange.month) _monthBalances(shown),
        if (shown.isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Text(l10n.trackerNoEntries, textAlign: TextAlign.center),
          )
        else ...[
          DayHeader(l10n.trackerEntries),
          for (final e in shown) _row(e),
        ],
      ],
    );
  }

  Widget _sheetBalances(List<PayEntry> shown) {
    final names = {for (final e in shown) e.sheetId: e.sheetName};
    return _sums('sheet', context.l10n.trackerBySheet, Icons.folder_outlined, [
      for (final s in names.entries)
        MapEntry(
          s.value,
          PayTotals(shown.where((e) => e.sheetId == s.key)).netMinor,
        ),
    ]);
  }

  Widget _monthBalances(List<PayEntry> shown) {
    final months = {for (final e in shown) e.date.substring(0, 7)}.toList()
      ..sort((a, b) => b.compareTo(a));
    return _sums(
      'month',
      context.l10n.trackerByMonth,
      Icons.calendar_month_outlined,
      [
        for (final m in months)
          MapEntry(
            m,
            PayTotals(shown.where((e) => e.date.startsWith(m))).netMinor,
          ),
      ],
    );
  }

  Widget _periodBar() {
    final l10n = context.l10n;
    final label = switch (_period.range) {
      PayRange.month => MaterialLocalizations.of(
        context,
      ).formatMonthYear(DateTime(_period.year, _period.month)),
      PayRange.year => '${_period.year}',
      PayRange.all => l10n.trackerAllTime,
    };
    return Column(
      children: [
        SegmentedButton<PayRange>(
          segments: [
            ButtonSegment(
              value: PayRange.month,
              label: Text(l10n.trackerMonth),
            ),
            ButtonSegment(value: PayRange.year, label: Text(l10n.trackerYear)),
            ButtonSegment(
              value: PayRange.all,
              label: Text(l10n.trackerAllTime),
            ),
          ],
          selected: {_period.range},
          onSelectionChanged: (s) =>
              setState(() => _period = _period.withRange(s.first)),
        ),
        if (_period.range != PayRange.all)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                tooltip: l10n.trackerPrevious,
                icon: const Icon(Icons.chevron_left),
                onPressed: () => setState(() => _period = _period.shift(-1)),
              ),
              Text(label, style: Theme.of(context).textTheme.titleMedium),
              IconButton(
                tooltip: l10n.trackerNext,
                icon: const Icon(Icons.chevron_right),
                onPressed: () => setState(() => _period = _period.shift(1)),
              ),
            ],
          )
        else
          const SizedBox(height: 8),
      ],
    );
  }

  Widget _sums(
    String id,
    String title,
    IconData icon,
    List<MapEntry<String, int>> sums,
  ) => sums.isEmpty
      ? const SizedBox.shrink()
      : SectionCard(
          id: 'pay-$id',
          title: title,
          icon: icon,
          children: [
            for (final s in sums)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Expanded(child: Text(s.key)),
                    Text(formatMinor(s.value)),
                  ],
                ),
              ),
          ],
        );

  Widget _row(PayEntry e) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final color = e.isDeduction
        ? theme.colorScheme.error
        : theme.colorScheme.primary;
    return Card(
      child: ListTile(
        leading: Icon(
          e.isDeduction ? Icons.remove_circle : Icons.add_circle,
          color: color,
          semanticLabel: e.isDeduction
              ? l10n.trackerDeduction
              : l10n.trackerAdd,
        ),
        title: Text(
          e.party == null ? e.headName : '${e.headName} · ${e.party}',
        ),
        subtitle: Text(
          [
            e.date,
            if (widget.sheetId == null) e.sheetName,
            ?e.note,
          ].join(' · '),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${e.isDeduction ? '-' : '+'}${formatMinor(e.amountMinor)}',
              style: theme.textTheme.titleMedium?.copyWith(color: color),
            ),
            IconButton(
              tooltip: l10n.trackerRemove,
              icon: const Icon(Icons.delete_outline),
              onPressed: () => _remove(e),
            ),
          ],
        ),
        onTap: () =>
            showPayEntrySheet(context, isDeduction: e.isDeduction, existing: e),
      ),
    );
  }
}
