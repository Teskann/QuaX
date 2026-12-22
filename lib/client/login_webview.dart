import 'dart:async';

import 'package:flutter/services.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/client/chrome.dart';
import 'package:quax/client/login_session.dart';
import 'package:quax/client/accounts.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/subscriptions/_import.dart' show SubscriptionImportScreen;
import 'package:quax/ui/errors.dart';
import 'package:webview_cookie_manager_plus/webview_cookie_manager_plus.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

final _log = Logger('login_webview');

/// Logs in to X, then closes with the account. When [guided], another screen already explained the login and offers
/// the next steps, so no dialog is shown.
class TwitterLoginWebview extends StatefulWidget {
  final bool guided;

  const TwitterLoginWebview({super.key, this.guided = false});

  @override
  State<TwitterLoginWebview> createState() => _TwitterLoginWebviewState();
}

class _TwitterLoginWebviewState extends State<TwitterLoginWebview> {
  static const _channel = MethodChannel('browser_resolver');

  final _webviewCookieManager = WebviewCookieManager();
  final _webviewController = WebViewController();

  // X can report reaching its home page twice in a row. Handling both would save the account twice and close this
  // page twice, the second time closing the screen under it too.
  bool _loggingIn = false;

  @override
  void initState() {
    super.initState();
    unawaited(_setUpWebview());
    if (widget.guided) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(L10n.of(context).logging_in_quax),
          content: Text(L10n.of(context).logging_in_quax_information),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(context);
              },
              child: Text(L10n.of(context).ok),
            ),
          ],
        ),
      );
    });
  }

  @override
  void dispose() {
    unawaited(forgetLoginSession(_webviewController));
    super.dispose();
  }

  /// A setting that fails is only logged, so that the login page still loads.
  Future<void> _setUpWebview() async {
    // Another account, or a login left halfway, may still be logged in there
    await forgetLoginSession();
    try {
      await setUpAsChrome(_webviewController);
      await _webviewController.setNavigationDelegate(_navigationDelegate());
    } catch (error) {
      _log.warning('Could not set up the login page', error);
    }
    if (!mounted) return;
    // Last, so that the page loads with the user agent and metadata of Chrome
    await _webviewController.loadRequest(Uri.https("x.com", "i/flow/login"));
  }

  NavigationDelegate _navigationDelegate() => NavigationDelegate(
    // Lets "Sign in with Google" open its popup, which webview_flutter does not support
    onPageStarted: (_) => _channel.invokeMethod<void>('enableWebViewPopups'),
    onUrlChange: (change) async {
      if (_isHome(change.url)) await _logIn();
    },
  );

  bool _isHome(String? url) {
    final uri = Uri.tryParse(url ?? '');
    return uri?.host == 'x.com' && uri?.path == '/home';
  }

  /// Whether the user has not left the page, which stays mounted while it slides away.
  bool get _isOpen => mounted && (ModalRoute.of(context)?.isActive ?? false);

  /// Saves the account that just logged in, then closes the page.
  Future<void> _logIn() async {
    if (_loggingIn) return;
    _loggingIn = true;
    var retry = false;
    try {
      final cookies = await _webviewCookieManager.getCookies("https://x.com/i/flow/login");
      // X may pass by its home page before asking to log in
      if (cookies.any((cookie) => cookie.name == 'auth_token')) {
        final account = await accountOf(cookies);
        if (!_isOpen) return;
        await saveAccount(account);
        if (_isOpen) await _close(account);
        return;
      }
    } catch (error, stackTrace) {
      _log.severe('Could not save the account that logged in', error, stackTrace);
      if (_isOpen) retry = await _offerRetry(error, stackTrace);
    }
    _loggingIn = false;
    if (retry && _isOpen) await _logIn();
  }

  Future<bool> _offerRetry(Object error, StackTrace stackTrace) async =>
      await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (context) => AlertErrorWidget(
          error: error,
          stackTrace: stackTrace,
          prefix: (l10n) => l10n.unable_to_load_the_profile,
          onRetry: () => Navigator.pop(context, true),
        ),
      ) ??
      false;

  Future<void> _close(Account account) async {
    if (widget.guided) return Navigator.pop(context, account);
    Navigator.pop(context);
    final screenName = account.screenName;
    if (screenName == null) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(L10n.of(context).import_subscriptions),
        content: Text(L10n.of(context).import_subscriptions_text(screenName)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(L10n.of(context).no)),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => SubscriptionImportScreen(screenName: screenName)),
              );
            },
            child: Text(L10n.of(context).yes),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(toolbarHeight: 50),
      body: SafeArea(top: false, child: WebViewWidget(controller: _webviewController)),
    );
  }
}

/// Makes [controller] look to X like the Chrome that the requests of the app imitate.
Future<void> setUpAsChrome(WebViewController controller) async {
  await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
  await controller.setUserAgent(chromeUserAgent);
  await _setUserAgentMetadata(controller);
}

Future<void> _setUserAgentMetadata(WebViewController controller) async {
  try {
    final webViewIdentifier = (controller.platform as AndroidWebViewController).webViewIdentifier;
    final applied = await const MethodChannel(
      'webview_user_agent_metadata',
    ).invokeMethod<bool>('set', _userAgentMetadataArguments(webViewIdentifier));
    if (applied != true) _log.warning('This WebView cannot take the user agent metadata of Chrome');
  } catch (error) {
    // Pages work without it
    _log.warning('Could not set the user agent metadata of a page', error);
  }
}

/// Clears the cookies and the local storage X left in the WebView, after leaving the page of [controller] if any.
Future<void> forgetLoginSession([WebViewController? controller]) async {
  // The cookies belong in the secure storage only: the files of the WebView are not encrypted, and outlive the account
  try {
    // A page still loading would get new cookies once they are cleared
    await controller?.loadRequest(Uri.parse('about:blank'));
  } catch (error) {
    _log.warning('Could not leave a page of X', error);
  }
  try {
    await WebviewCookieManager().clearCookies();
    await (controller ?? WebViewController()).clearLocalStorage();
  } catch (error) {
    _log.warning('Could not clear the session of a page of X', error);
  }
}

/// The user agent metadata of Chrome for the WebView [webViewIdentifier], as WebViewUserAgentMetadata.kt reads it.
Map<String, Object> _userAgentMetadataArguments(int webViewIdentifier) => {
  'webViewIdentifier': webViewIdentifier,
  'brands': [
    for (final brand in chromeBrands(chromeFullVersion))
      {'name': brand.name, 'majorVersion': brand.majorVersion, 'fullVersion': brand.fullVersion},
  ],
  'fullVersion': chromeFullVersion,
};
