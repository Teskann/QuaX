import 'package:flutter/services.dart';
import 'package:flutter_triple/flutter_triple.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/subscriptions/_import_progress.dart';
import 'package:quax/subscriptions/subscription_import_model.dart';

/// Imports the subscriptions of any X account, whose username the user types.
class OtherAccountImport extends StatefulWidget {
  final SubscriptionImportModel importModel;

  /// Replaces the import button once the import is over.
  final Widget finishedAction;

  final Widget Function({required bool busy, required List<Widget> content, required Widget action}) pageBuilder;

  const OtherAccountImport({
    super.key,
    required this.importModel,
    required this.finishedAction,
    required this.pageBuilder,
  });

  @override
  State<OtherAccountImport> createState() => _OtherAccountImportState();
}

class _OtherAccountImportState extends State<OtherAccountImport> {
  // Back on this page with a choice still pending, the username it is about is shown again
  late final _username = ValueNotifier(switch (widget.importModel.state) {
    ImportTooLarge(screenName: final screenName) => screenName,
    _ => '',
  });

  @override
  void dispose() {
    _username.dispose();
    super.dispose();
  }

  void _import() {
    if (_username.value.isNotEmpty) {
      widget.importModel.prepare(_username.value);
    }
  }

  Widget _action() {
    if (widget.importModel.state is ImportFinished) return widget.finishedAction;
    return ValueListenableBuilder(
      valueListenable: _username,
      builder: (context, username, _) => FilledButton(
        onPressed: widget.importModel.canStart && username.isNotEmpty ? _import : null,
        child: Text(L10n.of(context).import),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final importModel = widget.importModel;
    return TripleBuilder<SubscriptionImportModel, SubscriptionImportProgress>(
      store: importModel,
      builder: (_, _) => widget.pageBuilder(
        busy: importModel.isRunning,
        content: [
          _UsernameField(
            initialValue: _username.value,
            enabled: importModel.state is ImportNotStarted && !importModel.isRunning,
            onChanged: (value) => _username.value = value,
            onSubmitted: (_) => _import(),
          ),
          const SizedBox(height: 16),
          ImportProgress(importModel),
        ],
        action: _action(),
      ),
    );
  }
}

/// The username of the X account to import the subscriptions of
class _UsernameField extends StatelessWidget {
  final String initialValue;
  final bool enabled;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;

  const _UsernameField({
    required this.initialValue,
    required this.enabled,
    required this.onChanged,
    required this.onSubmitted,
  });

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      initialValue: initialValue,
      enabled: enabled,
      textAlignVertical: TextAlignVertical.center,
      decoration: InputDecoration(
        prefixIcon: const Icon(Icons.alternate_email),
        hintText: L10n.of(context).username,
        counterText: '',
      ),
      maxLength: 15,
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^[a-zA-Z0-9_]+'))],
      textInputAction: TextInputAction.go,
      onChanged: onChanged,
      onFieldSubmitted: onSubmitted,
    );
  }
}
