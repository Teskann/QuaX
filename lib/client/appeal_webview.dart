import 'dart:async';

import 'package:flutter/services.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/client/accounts.dart';
import 'package:quax/client/login_session.dart';
import 'package:quax/client/login_webview.dart';
import 'package:quax/constants.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/utils/appeal_message.dart';
import 'package:quax/utils/iterables.dart';
import 'package:quax/utils/urls.dart';
import 'package:webview_cookie_manager_plus/webview_cookie_manager_plus.dart';
import 'package:webview_flutter/webview_flutter.dart';

final _log = Logger('appeal_webview');

/// Copies a message to appeal the suspension of [screenName], then opens the appeal form of X, logged in with that
/// account. Opens it in the browser when the account is not saved in the app.
Future<void> openAppeal(BuildContext context, String? screenName) async {
  final account = accountNamed(screenName, await getAccounts());
  await Clipboard.setData(ClipboardData(text: appealMessage(screenName)));
  if (!context.mounted) return;
  // Android may show what was copied, but not what it is for
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(L10n.of(context).appeal_message_copied)));
  if (account == null) return openUri(context, suspensionAppealUrl);
  await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => _AppealWebview(account: account)));
}

@visibleForTesting
Account? accountNamed(String? screenName, List<Account> accounts) => screenName == null
    ? null
    : accounts.firstWhereOrNull((saved) => saved.screenName?.toLowerCase() == screenName.toLowerCase());

class _AppealWebview extends StatefulWidget {
  final Account account;

  const _AppealWebview({required this.account});

  @override
  State<_AppealWebview> createState() => _AppealWebviewState();
}

class _AppealWebviewState extends State<_AppealWebview> {
  /// The login page of X, which leads to the appeal form. The form does not see the session when opened directly.
  static final _loginUri = Uri.https('x.com', '/login', {'redirect_after_login': suspensionAppealUrl});

  final _controller = WebViewController();
  bool _sentToForm = false;

  @override
  void initState() {
    super.initState();
    unawaited(_open());
  }

  /// Opens the appeal form of X, logged in with the suspended account.
  Future<void> _open() async {
    await forgetLoginSession();
    try {
      await setUpAsChrome(_controller);
      await _controller.setNavigationDelegate(NavigationDelegate(onUrlChange: (change) => _goToForm(change.url)));
      if (!mounted) return;
      // Android refuses secure cookies without an https origin
      await WebviewCookieManager().setCookies(sessionCookiesOf(widget.account), origin: 'https://x.com');
    } catch (error) {
      // The page still opens, and X asks to log in
      _log.warning('Could not log in the page of the appeal', error);
    }
    if (mounted) await _controller.loadRequest(_loginUri);
  }

  /// Loads the appeal form when [url], the page just reached, is the home page of X.
  void _goToForm(String? url) {
    // X sometimes leads there after the login, rather than to the form
    if (!mounted || _sentToForm || !const {'https://x.com/', 'https://x.com/home'}.contains(url)) return;
    _sentToForm = true;
    unawaited(_controller.loadRequest(Uri.parse(suspensionAppealUrl)));
  }

  @override
  void dispose() {
    unawaited(forgetLoginSession(_controller));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(toolbarHeight: 50),
    body: SafeArea(top: false, child: WebViewWidget(controller: _controller)),
  );
}
