import 'package:material_ui/material_ui.dart';
import 'package:pref/pref.dart';
import 'package:quax/ui/list_sheet.dart';

/// A setting with several choices: its row shows the current one, and opens the list of all of them.
class ChoicePref<T> extends StatelessWidget {
  final String title;
  final String? subtitle;
  final String pref;
  final Map<T, String> choices;

  const ChoicePref({super.key, required this.title, this.subtitle, required this.pref, required this.choices});

  Future<void> _pick(BuildContext context, T? current) async {
    final prefs = PrefService.of(context, listen: false);
    final picked = await showListSheet<T>(
      context,
      (_) => ListSheetChoices(title: title, choices: choices, selected: current),
    );
    if (picked != null) prefs.set(pref, picked);
  }

  @override
  Widget build(BuildContext context) {
    final T? current = PrefService.of(context).get(pref);
    final subtitle = this.subtitle;
    return ListTile(
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle),
      trailing: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 130),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(choices[current] ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: _valueStyle),
            ),
            const Icon(Icons.chevron_right, size: 20),
          ],
        ),
      ),
      onTap: () => _pick(context, current),
    );
  }
}

const _valueStyle = TextStyle(fontSize: 14);
