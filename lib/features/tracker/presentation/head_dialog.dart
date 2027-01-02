import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_exception.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/providers/core_providers.dart';
import '../domain/pay_models.dart';
import '../providers/pay_providers.dart';

/// Creates an earning or deduction type, or renames [existing]. Returns its id.
Future<int?> showHeadDialog(
  BuildContext context, {
  required bool isDeduction,
  PayHead? existing,
}) => showDialog<int>(
  context: context,
  builder: (_) => _HeadDialog(isDeduction: isDeduction, existing: existing),
);

class _HeadDialog extends ConsumerStatefulWidget {
  const _HeadDialog({required this.isDeduction, this.existing});
  final bool isDeduction;
  final PayHead? existing;

  @override
  ConsumerState<_HeadDialog> createState() => _HeadDialogState();
}

class _HeadDialogState extends ConsumerState<_HeadDialog> {
  late final _name = TextEditingController(text: widget.existing?.name);
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final pid = ref.read(activeProfileIdProvider);
    if (pid == null || _saving) return;
    setState(() => _saving = true);
    final repo = ref.read(payRepositoryProvider);
    try {
      var id = widget.existing?.id;
      if (id == null) {
        id = await repo.addHead(
          pid,
          _name.text,
          isDeduction: widget.isDeduction,
        );
      } else {
        await repo.renameHead(pid, id, _name.text);
      }
      if (mounted) Navigator.of(context).pop(id);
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
    final creating = widget.existing == null;
    final suggestions = widget.isDeduction
        ? [
            l10n.trackerCommonTax,
            l10n.trackerCommonProvidentFund,
            l10n.trackerCommonLoan,
            l10n.trackerCommonRent,
          ]
        : [
            l10n.trackerCommonSalary,
            l10n.trackerCommonBusiness,
            l10n.trackerCommonInterest,
            l10n.trackerCommonBonus,
            l10n.trackerCommonRentIncome,
          ];
    return AlertDialog(
      scrollable: true,
      title: Text(creating ? l10n.trackerNewHead : l10n.trackerRenameHead),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _name,
            autofocus: true,
            maxLength: 40,
            decoration: InputDecoration(
              labelText: l10n.trackerHead,
              errorText: _error,
              errorMaxLines: 3,
            ),
          ),
          if (creating)
            Wrap(
              spacing: 8,
              children: [
                for (final name in suggestions)
                  ActionChip(
                    label: Text(name),
                    onPressed: () => _name.text = name,
                  ),
              ],
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(onPressed: _save, child: Text(l10n.commonSave)),
      ],
    );
  }
}
