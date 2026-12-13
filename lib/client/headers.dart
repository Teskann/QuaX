import 'package:quax/client/chrome.dart';
import 'package:quax/client/x_client_transaction_id/client_transaction.dart';
import 'package:quax/constants.dart';
import 'package:quax/utils/success_cache.dart';

class TwitterHeaders {
  static final Map<String, String> _baseHeaders = {
    'accept': '*/*',
    'accept-language': 'en-US,en;q=0.9',
    'authorization': bearerToken,
    'cache-control': 'no-cache',
    'content-type': 'application/json',
    'pragma': 'no-cache',
    'priority': 'u=1, i',
    'referer': 'https://x.com/',
    ...chromeHeaders,
    'x-twitter-active-user': 'yes',
    'x-twitter-client-language': 'en',
  };

  static final _clientTransaction = SuccessCache(ClientTransaction.initialize);

  static Future<Map<String, String>?> getXClientTransactionIdHeader(Uri? uri) async {
    if (uri == null) {
      return null;
    }

    final ct = await _clientTransaction();
    return {'x-client-transaction-id': ct.generateTransactionId('GET', uri.path)};
  }

  // Chrome sends header names in lowercase, but http 1.7 keeps their case, and older accounts saved a "Cookie" header.
  static Map<String, String> _withLowercaseNames(Map<dynamic, dynamic> headers) =>
      headers.map((name, value) => MapEntry('$name'.toLowerCase(), '$value'));

  static Future<Map<String, String>> getHeaders(Uri? uri, Map<dynamic, dynamic>? authHeader) async {
    final xClientTransactionIdHeader = await getXClientTransactionIdHeader(uri);
    return {
      ..._baseHeaders,
      if (authHeader != null) ..._withLowercaseNames(authHeader),
      ...?xClientTransactionIdHeader,
    };
  }
}
