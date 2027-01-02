import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_exception.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/providers/core_providers.dart';
import '../domain/pay_models.dart';
import '../providers/pay_providers.dart';

/// Creates a sheet, or renames [existing]. Returns its id.
Future<int?> showSheetDialog(BuildContext context, {PaySheet? existing}) =>
    showDialog<int>(
      context: context,
      builder: (_) => _SheetDialog(existing: existing),
    );

class _SheetDialog extends ConsumerStatefulWidget {
  const _SheetDialog({this.existing});
  final PaySheet? existing;

  @override
  ConsumerState<_SheetDialog> createState() => _SheetDialogState();
}

class _SheetDialogState extends ConsumerState<_SheetDialog> {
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
        id = await repo.addSheet(pid, _name.text);
      } else {
        await repo.renameSheet(pid, id, _name.text);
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
    return AlertDialog(
      scrollable: true,
      title: Text(creating ? l10n.trackerNewSheet : l10n.trackerRenameSheet),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _name,
            autofocus: true,
            maxLength: 60,
            decoration: InputDecoration(
              labelText: l10n.trackerSheetName,
              errorText: _error,
              errorMaxLines: 3,
            ),
          ),
          if (creating)
            Wrap(
              spacing: 8,
              children: [
                for (final name in [
                  l10n.trackerCommonPersonal,
                  l10n.trackerCommonCompany,
                ])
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
