import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:quax/generated/l10n.dart';
import 'package:intl/intl.dart';
import 'package:quax/ui/locale_fallback.dart';
import 'package:timeago/timeago.dart' as timeago;

final absoluteDateFormat = DateFormat.yMMMd(formattingLocale()).add_Hms();

String createRelativeDate(DateTime dateTime) {
  return timeago.format(dateTime, locale: Intl.shortLocale(formattingLocale()));
}

/// "7 min", "5 h", "3 d", then the date.
String _shortDate(BuildContext context, DateTime date) {
  final l10n = L10n.of(context);
  final age = DateTime.now().difference(date);
  if (age.inMinutes < 60) return l10n.minutes_short(max(1, age.inMinutes));
  if (age.inHours < 24) return l10n.hours_short(age.inHours);
  if (age.inDays < 7) return l10n.days_short(age.inDays);
  final local = date.toLocal();
  final locale = formattingLocale();
  return (local.year == DateTime.now().year ? DateFormat.MMMd(locale) : DateFormat.yMMMd(locale)).format(local);
}

class Timestamp extends StatefulWidget {
  final DateTime? timestamp;
  final bool absoluteTimestamp;

  const Timestamp({super.key, required this.timestamp, this.absoluteTimestamp = false});

  @override
  State<Timestamp> createState() => _TimestampState();
}

class _TimestampState extends State<Timestamp> {
  late bool _showsAbsolute = widget.absoluteTimestamp;

  @override
  void didUpdateWidget(Timestamp oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The list may reuse this widget for another post, which starts on the default format again.
    if (oldWidget.timestamp != widget.timestamp || oldWidget.absoluteTimestamp != widget.absoluteTimestamp) {
      _showsAbsolute = widget.absoluteTimestamp;
    }
  }

  @override
  Widget build(BuildContext context) {
    final timestamp = widget.timestamp;
    if (timestamp == null) {
      return Container();
    }

    return GestureDetector(
      child: Text(
        _showsAbsolute ? absoluteDateFormat.format(timestamp.toLocal()) : _shortDate(context, timestamp),
        semanticsLabel: _showsAbsolute ? null : createRelativeDate(timestamp),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      onTap: () => setState(() => _showsAbsolute = !_showsAbsolute),
    );
  }
}
