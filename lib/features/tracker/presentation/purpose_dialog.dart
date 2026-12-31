import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_exception.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/providers/core_providers.dart';
import '../domain/tracker_models.dart';
import '../providers/tracker_providers.dart';

/// Creates a purpose, or renames [existing]. Returns the purpose id.
Future<int?> showPurposeDialog(BuildContext context, {FlowPurpose? existing}) =>
    showDialog<int>(
      context: context,
      builder: (_) => _PurposeDialog(existing: existing),
    );

class _PurposeDialog extends ConsumerStatefulWidget {
  const _PurposeDialog({this.existing});
  final FlowPurpose? existing;

  @override
  ConsumerState<_PurposeDialog> createState() => _PurposeDialogState();
}

class _PurposeDialogState extends ConsumerState<_PurposeDialog> {
  late final _name = TextEditingController(text: widget.existing?.name);
  bool _setAside = false;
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
    final repo = ref.read(trackerRepositoryProvider);
    try {
      var id = widget.existing?.id;
      if (id == null) {
        id = await repo.addPurpose(pid, _name.text, isSetAside: _setAside);
      } else {
        await repo.renamePurpose(pid, id, _name.text);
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
      title: Text(
        creating ? l10n.trackerNewPurpose : l10n.trackerRenamePurpose,
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _name,
            autofocus: true,
            maxLength: 40,
            decoration: InputDecoration(
              labelText: l10n.trackerPurpose,
              errorText: _error,
              errorMaxLines: 3,
            ),
          ),
          if (creating) ...[
            Wrap(
              spacing: 8,
              children: [
                for (final (name, setAside) in [
                  (l10n.trackerCommonBudget, true),
                  (l10n.trackerCommonMother, false),
                  (l10n.trackerCommonWife, false),
                  (l10n.trackerCommonRent, false),
                ])
                  ActionChip(
                    label: Text(name),
                    onPressed: () => setState(() {
                      _name.text = name;
                      _setAside = setAside;
                    }),
                  ),
              ],
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.trackerSetAsideSwitch),
              value: _setAside,
              onChanged: (v) => setState(() => _setAside = v),
            ),
          ],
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
