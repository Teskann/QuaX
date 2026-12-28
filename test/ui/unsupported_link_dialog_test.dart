import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:quax/constants.dart';
import 'package:quax/ui/unsupported_link_dialog.dart';

import 'link_mock.dart';
import 'pump_app.dart';

void main() {
  testWidgets('Should prefill an issue in English with the link QuaX could not open', (tester) async {
    PackageInfo.setMockInitialValues(
        appName: 'QuaX', packageName: 'com.teskann.quax', version: '5.0.0', buildNumber: '1', buildSignature: '');
    final opened = recordOpenedLinks();
    await pumpInApp(tester, UnsupportedLinkDialog(link: Uri.parse('https://x.com/i/bookmarks')),
        locale: const Locale('fr'), prefs: {optionOpenLinksInEmbeddedBrowser: false});

    await tester.tap(find.text('Signaler'));
    await tester.pumpAndSettle();

    final issue = Uri.parse(opened.single);
    expect('$issue', startsWith('$issuesUrl/new?'), reason: 'Report should open a new issue, not the list of issues');
    expect(issue.queryParameters['title'], 'Unsupported link: https://x.com/i/bookmarks',
        reason: 'The title should tell which link failed');
    expect(
      issue.queryParameters['body'],
      startsWith('### Unable to open link\n\nVersion: 5.0.0\n\n```\nUnsupported link: https://x.com/i/bookmarks\n'),
      reason: 'The issue should be formatted like the other reports, in English whatever the language of the app',
    );
  });
}
