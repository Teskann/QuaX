import 'package:flutter_triple/flutter_triple.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/settings/backup_part.dart';
import 'package:quax/ui/action_row.dart';
import 'package:quax/ui/stacked_buttons.dart';

enum ImportMode { skip, merge, replace }

typedef ImportModes = Map<BackupPart, ImportMode>;

List<ImportMode> _availableModes(BackupPart part) => switch (part) {
  // A setting has a single value, so there is nothing to merge
  BackupPart.settings => const [ImportMode.skip, ImportMode.replace],
  // Replacing would log the user out
  BackupPart.accounts => const [ImportMode.skip, ImportMode.merge],
  _ => ImportMode.values,
};

class _ImportModesModel extends Store<ImportModes> {
  _ImportModesModel(List<BackupPart> parts)
    : super({for (final part in parts) part: part == BackupPart.settings ? ImportMode.replace : ImportMode.merge});

  void choose(BackupPart part, ImportMode mode) => update({...state, part: mode});
}

/// Asks what to do with each of the [parts] of a backup. Closes with the [ImportModes], or null if the user goes back.
class ImportScreen extends StatefulWidget {
  final List<BackupPart> parts;

  const ImportScreen({super.key, required this.parts});

  @override
  State<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends State<ImportScreen> {
  late final _model = _ImportModesModel(widget.parts);

  @override
  void dispose() {
    _model.destroy();
    super.dispose();
  }

  String _label(L10n l10n, ImportMode mode) => switch (mode) {
    ImportMode.skip => l10n.import_mode_skip,
    ImportMode.merge => l10n.import_mode_merge,
    ImportMode.replace => l10n.import_mode_replace,
  };

  Widget _row(L10n l10n, BackupPart part, ImportMode picked) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Text(part.title(l10n), style: rowTitleStyle),
        SegmentedButton<ImportMode>(
          showSelectedIcon: false,
          segments: [
            for (final mode in _availableModes(part))
              ButtonSegment(
                value: mode,
                label: FittedBox(fit: BoxFit.scaleDown, child: Text(_label(l10n, mode))),
              ),
          ],
          selected: {picked},
          onSelectionChanged: (modes) => _model.choose(part, modes.single),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.import_backup)),
      body: SafeArea(
        child: TripleBuilder<_ImportModesModel, ImportModes>(
          store: _model,
          builder: (context, triple) => Column(
            children: [
              Expanded(
                child: ListView(
                  children: [for (final MapEntry(:key, :value) in triple.state.entries) _row(l10n, key, value)],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: StackedButtons(
                  children: [
                    FilledButton(
                      onPressed: triple.state.values.every((mode) => mode == ImportMode.skip)
                          ? null
                          : () => Navigator.pop(context, triple.state),
                      child: Text(l10n.import),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
