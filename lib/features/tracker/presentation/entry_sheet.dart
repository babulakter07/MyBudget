import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/utils/date_keys.dart';
import '../../../core/utils/money.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/providers/core_providers.dart';
import '../../transactions/providers/transaction_providers.dart';
import '../domain/tracker_models.dart';
import '../providers/tracker_providers.dart';
import 'purpose_dialog.dart';

/// Adds a line to [tracker], or edits the set-aside line [existing].
Future<void> showEntrySheet(
  BuildContext context,
  TrackerSummary tracker, {
  TrackerEntry? existing,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => _EntrySheet(tracker: tracker, existing: existing),
);

class _EntrySheet extends ConsumerStatefulWidget {
  const _EntrySheet({required this.tracker, this.existing});
  final TrackerSummary tracker;
  final TrackerEntry? existing;

  @override
  ConsumerState<_EntrySheet> createState() => _EntrySheetState();
}

class _EntrySheetState extends ConsumerState<_EntrySheet> {
  final _amount = TextEditingController();
  final _note = TextEditingController();
  int? _purposeId;
  int? _categoryId;
  int? _toAccountId;
  late int _accountId = widget.tracker.accountId;
  late String _date;
  bool _transfer = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    final today = dateKey(DateTime.now());
    // Default to today, but never before the income itself.
    _date =
        e?.date ??
        (today.compareTo(widget.tracker.date) < 0
            ? widget.tracker.date
            : today);
    if (e != null) {
      _purposeId = e.purposeId;
      _amount.text = (e.amountMinor / 100).toStringAsFixed(2);
      _note.text = e.note ?? '';
    }
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _selectPurpose(int? id) async {
    setState(() {
      _purposeId = id;
      _categoryId = null;
    });
    final pid = ref.read(activeProfileIdProvider);
    if (id == null || pid == null) return;
    final last = await ref
        .read(trackerRepositoryProvider)
        .lastCategoryFor(pid, id);
    if (mounted && _purposeId == id && _categoryId == null && last != null) {
      setState(() => _categoryId = last);
    }
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: parseDateKey(_date),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => _date = dateKey(picked));
  }

  Future<void> _save(FlowPurpose? purpose, int? categoryId) async {
    final l10n = context.l10n;
    final pid = ref.read(activeProfileIdProvider);
    final amount = parseMajorToMinor(_amount.text.trim());
    if (pid == null || _saving) return;
    if (amount == null || amount <= 0) {
      setState(() => _error = l10n.trackerInvalidAmount);
      return;
    }
    final setAside = widget.existing != null || (purpose?.isSetAside ?? false);
    final target = _transfer ? _toAccountId : categoryId;
    if (purpose == null || (!setAside && target == null)) {
      setState(() => _error = l10n.trackerChooseAll);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final repo = ref.read(trackerRepositoryProvider);
    try {
      final e = widget.existing;
      if (e != null) {
        await repo.updateSetAside(
          profileId: pid,
          entryId: e.id,
          amountMinor: amount,
          date: _date,
          note: _note.text,
        );
      } else if (setAside) {
        await repo.addSetAside(
          profileId: pid,
          trackerId: widget.tracker.id,
          purposeId: purpose.id,
          amountMinor: amount,
          date: _date,
          note: _note.text,
        );
      } else {
        await repo.addSpending(
          profileId: pid,
          trackerId: widget.tracker.id,
          purposeId: purpose.id,
          accountId: _accountId,
          categoryId: _transfer ? null : categoryId,
          toAccountId: _transfer ? _toAccountId : null,
          amountMinor: amount,
          date: _date,
          note: _note.text,
        );
      }
      if (mounted) Navigator.of(context).pop();
    } on AppException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final editing = widget.existing != null;
    final purposes = [
      for (final p in ref.watch(flowPurposesProvider).value ?? const [])
        if (p.isActive || p.id == _purposeId) p,
    ];
    final purpose = purposes.where((p) => p.id == _purposeId).firstOrNull;
    final accounts = ref.watch(txnActiveAccountsProvider).value ?? const [];
    final categories = ref.watch(txnActiveCategoriesProvider).value ?? const [];
    final spending = !editing && purpose != null && !purpose.isSetAside;
    final categoryId = categories.any((c) => c.id == _categoryId)
        ? _categoryId
        : null;

    DropdownMenuItem<int> item(int id, String name) => DropdownMenuItem(
      value: id,
      child: Text(name, overflow: TextOverflow.ellipsis),
    );

    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Text(
              editing ? l10n.trackerEditEntry : l10n.trackerAddEntry,
              style: theme.textTheme.titleLarge,
            ),
            if (!editing)
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      key: ValueKey('purpose-$_purposeId-${purposes.length}'),
                      initialValue: purpose?.id,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: l10n.trackerPurpose,
                      ),
                      items: [for (final p in purposes) item(p.id, p.name)],
                      onChanged: _selectPurpose,
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.trackerNewPurpose,
                    icon: const Icon(Icons.add),
                    onPressed: () async {
                      final id = await showPurposeDialog(context);
                      if (id != null && mounted) await _selectPurpose(id);
                    },
                  ),
                ],
              ),
            TextField(
              controller: _amount,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(labelText: l10n.trackerAmount),
            ),
            if (spending) ...[
              SegmentedButton<bool>(
                segments: [
                  ButtonSegment(value: false, label: Text(l10n.trackerSpent)),
                  ButtonSegment(value: true, label: Text(l10n.trackerMoved)),
                ],
                selected: {_transfer},
                onSelectionChanged: (s) => setState(() => _transfer = s.first),
              ),
              DropdownButtonFormField<int>(
                key: ValueKey('from-$_accountId-${accounts.length}'),
                initialValue: accounts.any((a) => a.id == _accountId)
                    ? _accountId
                    : null,
                isExpanded: true,
                decoration: InputDecoration(labelText: l10n.trackerFromAccount),
                items: [for (final a in accounts) item(a.id, a.name)],
                onChanged: (v) => setState(() => _accountId = v ?? _accountId),
              ),
              if (_transfer)
                DropdownButtonFormField<int>(
                  key: ValueKey('to-${accounts.length}'),
                  initialValue: _toAccountId,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: l10n.trackerToAccount),
                  items: [
                    for (final a in accounts)
                      if (a.id != _accountId) item(a.id, a.name),
                  ],
                  onChanged: (v) => setState(() => _toAccountId = v),
                )
              else
                DropdownButtonFormField<int>(
                  key: ValueKey('category-$categoryId-${categories.length}'),
                  initialValue: categoryId,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: l10n.trackerCategory),
                  items: [for (final c in categories) item(c.id, c.name)],
                  onChanged: (v) => setState(() => _categoryId = v),
                ),
            ],
            OutlinedButton.icon(
              onPressed: _pickDate,
              icon: const Icon(Icons.event),
              label: Text('${l10n.trackerDate}: $_date'),
            ),
            TextField(
              controller: _note,
              decoration: InputDecoration(labelText: l10n.trackerNote),
            ),
            if (_error != null)
              Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
            FilledButton(
              onPressed: _saving ? null : () => _save(purpose, categoryId),
              child: Text(l10n.commonSave),
            ),
          ],
        ),
      ),
    );
  }
}
