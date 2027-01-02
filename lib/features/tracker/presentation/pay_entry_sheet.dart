import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/utils/date_keys.dart';
import '../../../core/utils/money.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/providers/core_providers.dart';
import '../domain/pay_models.dart';
import '../providers/pay_providers.dart';
import 'head_dialog.dart';

/// Adds an earning or a deduction, or edits [existing].
Future<void> showPayEntrySheet(
  BuildContext context, {
  required bool isDeduction,
  int? sheetId,
  PayEntry? existing,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => _PayEntrySheet(
    isDeduction: isDeduction,
    sheetId: sheetId,
    existing: existing,
  ),
);

class _PayEntrySheet extends ConsumerStatefulWidget {
  const _PayEntrySheet({
    required this.isDeduction,
    this.sheetId,
    this.existing,
  });
  final bool isDeduction;

  /// Preselected sheet for a new entry.
  final int? sheetId;
  final PayEntry? existing;

  @override
  ConsumerState<_PayEntrySheet> createState() => _PayEntrySheetState();
}

class _PayEntrySheetState extends ConsumerState<_PayEntrySheet> {
  late final _amount = TextEditingController(
    text: widget.existing == null
        ? ''
        : '${widget.existing!.amountMinor ~/ 100}.'
              '${(widget.existing!.amountMinor % 100).toString().padLeft(2, '0')}',
  );
  late final _party = TextEditingController(text: widget.existing?.party);
  late final _note = TextEditingController(text: widget.existing?.note);
  late int? _headId = widget.existing?.headId;
  late int? _sheetId = widget.existing?.sheetId ?? widget.sheetId;
  late String _date = widget.existing?.date ?? dateKey(DateTime.now());
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    _party.dispose();
    _note.dispose();
    super.dispose();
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

  Future<void> _save(int? sheetId, int? headId) async {
    final l10n = context.l10n;
    final pid = ref.read(activeProfileIdProvider);
    final amount = parseMajorToMinor(_amount.text.trim());
    if (pid == null || _saving) return;
    if (sheetId == null) {
      setState(() => _error = l10n.trackerChooseSheet);
      return;
    }
    if (headId == null) {
      setState(() => _error = l10n.trackerChooseHead);
      return;
    }
    if (amount == null || amount <= 0) {
      setState(() => _error = l10n.trackerInvalidAmount);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final repo = ref.read(payRepositoryProvider);
    try {
      final e = widget.existing;
      if (e == null) {
        await repo.addEntry(
          profileId: pid,
          sheetId: sheetId,
          headId: headId,
          amountMinor: amount,
          date: _date,
          party: _party.text,
          note: _note.text,
        );
      } else {
        await repo.updateEntry(
          profileId: pid,
          entryId: e.id,
          sheetId: sheetId,
          headId: headId,
          amountMinor: amount,
          date: _date,
          party: _party.text,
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
    final deduction = widget.isDeduction;
    final heads = [
      for (final h in ref.watch(payHeadsProvider).value ?? const <PayHead>[])
        if (h.isDeduction == deduction && (h.isActive || h.id == _headId)) h,
    ];
    final headId = heads.any((h) => h.id == _headId) ? _headId : null;
    final sheets = [
      for (final s in ref.watch(paySheetsProvider).value ?? const <PaySheet>[])
        if (s.isActive || s.id == widget.existing?.sheetId) s,
    ];
    // With a single sheet there is nothing to choose.
    final sheetId = sheets.any((s) => s.id == _sheetId)
        ? _sheetId
        : sheets.length == 1
        ? sheets.single.id
        : null;
    // Names used before (newest first), so an employer is typed only once.
    final parties = <String>{
      for (final e in ref.watch(payEntriesProvider).value ?? const <PayEntry>[])
        if (e.isDeduction == deduction) ?e.party,
    }.take(6);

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
              widget.existing != null
                  ? l10n.trackerEditEntry
                  : deduction
                  ? l10n.trackerDeduction
                  : l10n.trackerAdd,
              style: theme.textTheme.titleLarge,
            ),
            if (sheets.length > 1)
              DropdownButtonFormField<int>(
                key: ValueKey('sheet-$sheetId-${sheets.length}'),
                initialValue: sheetId,
                isExpanded: true,
                decoration: InputDecoration(labelText: l10n.trackerSheet),
                items: [
                  for (final s in sheets)
                    DropdownMenuItem(
                      value: s.id,
                      child: Text(s.name, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) => setState(() => _sheetId = v),
              ),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<int>(
                    key: ValueKey('head-$headId-${heads.length}'),
                    initialValue: headId,
                    isExpanded: true,
                    decoration: InputDecoration(labelText: l10n.trackerHead),
                    items: [
                      for (final h in heads)
                        DropdownMenuItem(
                          value: h.id,
                          child: Text(h.name, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: (v) => setState(() => _headId = v),
                  ),
                ),
                IconButton(
                  tooltip: l10n.trackerNewHead,
                  icon: const Icon(Icons.add),
                  onPressed: () async {
                    final id = await showHeadDialog(
                      context,
                      isDeduction: deduction,
                    );
                    if (id != null && mounted) setState(() => _headId = id);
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
            TextField(
              controller: _party,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                labelText: deduction
                    ? l10n.trackerPaidTo
                    : l10n.trackerReceivedFrom,
              ),
            ),
            if (parties.isNotEmpty)
              Wrap(
                spacing: 8,
                children: [
                  for (final p in parties)
                    ActionChip(
                      label: Text(p),
                      onPressed: () => _party.text = p,
                    ),
                ],
              ),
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
              onPressed: _saving ? null : () => _save(sheetId, headId),
              child: Text(l10n.commonSave),
            ),
          ],
        ),
      ),
    );
  }
}
