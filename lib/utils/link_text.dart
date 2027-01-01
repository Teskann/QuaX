import 'package:dart_twitter_api/twitter_api.dart';
import 'package:flutter/widgets.dart';
import 'package:pref/pref.dart';
import 'package:quax/constants.dart';

const _ellipsis = '…';

bool fullLinksEnabled(BuildContext context) => PrefService.of(context).get<bool>(optionShowFullLinks) ?? false;

/// The text shown for [url]. X cuts off the end of long links: [full] puts it back.
String? linkText(Url url, {required bool full}) {
  final shown = url.displayUrl;
  return full ? _restoreEnd(shown, url.expandedUrl) : shown;
}

String? _restoreEnd(String? shown, String? fullUrl) {
  if (shown == null || fullUrl == null || !shown.endsWith(_ellipsis)) return shown;
  final start = fullUrl.indexOf(shown.substring(0, shown.length - _ellipsis.length));
  return start == -1 ? shown : fullUrl.substring(start);
}
