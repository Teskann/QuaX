import 'dart:convert';
import 'dart:io' hide HttpException;

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:quax/catcher/exceptions.dart';
import 'package:quax/client/x_client_transaction_id/client_transaction.dart';
import 'package:quax/client/x_client_transaction_id/client_transaction_id_exception.dart';

const _fixtures = 'test/fixtures/XClientTransactionId';

/// A transaction id is a random byte followed by the payload XORed with it, so
/// two ids for the same request only compare equal once that byte is removed.
List<int> _payloadOf(String transactionId) {
  final bytes = base64.decode(base64.normalize(transactionId));
  return bytes.skip(1).map((byte) => byte ^ bytes.first).toList();
}

/// Replays the files recorded by tool/record/transaction_id.dart.
Future<String> _replay(Uri uri) async {
  final index = jsonDecode(File('$_fixtures/sources.json').readAsStringSync()) as Map<String, dynamic>;
  final name = index['$uri'] as String?;
  if (name == null) {
    throw StateError('The app asked for $uri, which Chrome never downloaded on x.com, so the app no longer '
        'follows the path Chrome takes. Files Chrome downloaded: ${index.keys.join(', ')}. '
        'Fix ClientTransaction._findSignFileUrl / constants.dart to follow them');
  }
  return File('$_fixtures/$name').readAsStringSync();
}

Future<ClientTransaction> _recordedTransaction() async {
  final sources = await ClientTransaction.fetchSources(fetch: _replay);
  return ClientTransaction.fromSources(homePageHtml: sources.homePageHtml, signFileText: sources.signFileText);
}

const _home = 'https://x.com/home';
const _entry = 'https://abs.twimg.com/x-web/entry-client-abc.js';
const _assets = 'https://abs.twimg.com/x-web/assets';
const _entryTag = '<script type="module" src="$_entry"></script>';

String _importOf(String signModule) => 'import("$signModule").then(e=>e.default())';

/// Serves [files], and a 404 for anything else.
TextFetcher _serve(Map<String, String> files) => (uri) async =>
    files['$uri'] ?? (throw HttpException(http.Response('<html>Not here</html>', 404, request: http.Request('GET', uri))));

void main() {
  test('Should raise a ClientTransactionIdException when x.com serves nothing the generator can be built from', () {
    expect(
      () => ClientTransaction.fromSources(homePageHtml: '', signFileText: ''),
      throwsA(isA<ClientTransactionIdException>()),
      reason: 'Bug reports about this failure are recognised by the type of the exception',
    );
  });

  test('Should raise a ClientTransactionIdException when the page no longer has the shape the generator reads', () async {
    final sources = await ClientTransaction.fetchSources(fetch: _replay);
    expect(
      () => ClientTransaction.fromSources(
        homePageHtml: sources.homePageHtml.replaceAll('loading-x-anim', 'gone'),
        signFileText: sources.signFileText,
      ),
      throwsA(isA<ClientTransactionIdException>()),
      reason: 'A RangeError would not carry the marker that starts the fix, although X changed the page',
    );
  });

  for (final (name, answer, cause) in [
    ('answers an error page', (http.Request _) async => http.Response('<html>Oops</html>', 503), isA<HttpException>()),
    ('cannot be reached', (http.Request _) async => throw const SocketException('No network'), isA<SocketException>()),
  ]) {
    test('Should raise a ClientTransactionIdException that keeps its cause when x.com $name', () async {
      await expectLater(
        http.runWithClient(ClientTransaction.fetchSources, () => MockClient(answer)),
        throwsA(isA<ClientTransactionIdException>().having((error) => error.cause, 'cause', cause)),
        reason: 'Any failure on the way to the transaction id must be reported as such',
      );
    });
  }

  test('Should follow the import map of the page', () async {
    final sources = await ClientTransaction.fetchSources(
      fetch: _serve({
        _home: '<script type="importmap">{"imports":{"$_assets/old.js":"$_assets/new.js",'
            '"$_assets/oldSign.js":"$_assets/sign.js"}}</script>$_entryTag',
        _entry: 'import{a}from"./assets/old.js";',
        '$_assets/new.js': _importOf('./oldSign.js'),
        '$_assets/sign.js': 'the sign module',
      }),
    );
    expect(sources.signFileText, 'the sign module',
        reason: 'X no longer serves the files its modules name, only those the import map gives (#516)');
  });

  test('Should follow the import map for a bare module name', () async {
    final sources = await ClientTransaction.fetchSources(
      fetch: _serve({
        _home: '<script type="importmap">{"imports":{"dep.js":"$_assets/new.js"}}</script>$_entryTag',
        _entry: 'import{a}from"dep.js";',
        '$_assets/new.js': _importOf('./sign.js'),
        '$_assets/sign.js': 'the sign module',
      }),
    );
    expect(sources.signFileText, 'the sign module',
        reason: 'A bare name is looked up as it is, whatever the file that imports it');
  });

  test('Should keep a lost connection as the cause when another module failed before', () async {
    final serve = _serve({
      _home: _entryTag,
      _entry: 'import{a}from"./assets/missing.js";import{b}from"./assets/b.js";',
    });
    await expectLater(
      ClientTransaction.fetchSources(
          fetch: (uri) => '$uri' == '$_assets/b.js' ? throw const SocketException('No network') : serve(uri)),
      throwsA(isA<ClientTransactionIdException>()
          .having((error) => error.cause, 'cause', isA<SocketException>())
          .having((error) => error.message, 'message', contains('$_assets/missing.js: HTTP 404'))),
      reason: 'The card must tell the user about the connection, and the report about every module',
    );
  });

  test('Should ignore a malformed import map', () async {
    final sources = await ClientTransaction.fetchSources(
      fetch: _serve({
        _home: '<script type="importmap">{oops</script>$_entryTag',
        _entry: 'import{a}from"./assets/a.js";',
        '$_assets/a.js': _importOf('./sign.js'),
        '$_assets/sign.js': 'the sign module',
      }),
    );
    expect(sources.signFileText, 'the sign module', reason: 'Browsers ignore a malformed import map too');
  });

  test('Should find the sign module behind missing modules, deeper imports and import cycles', () async {
    final sources = await ClientTransaction.fetchSources(
      fetch: _serve({
        _home: _entryTag,
        _entry: 'import{a}from"./assets/missing.js";import{b}from"./assets/b.js";',
        '$_assets/b.js': 'import{c}from"./c.js";import{b}from"./b.js";',
        '$_assets/c.js': _importOf('./sign.js'),
        '$_assets/sign.js': 'the sign module',
      }),
    );
    expect(sources.signFileText, 'the sign module',
        reason: 'One module out of reach, or one more step to the sign module, must not break every request');
  });

  test('Should name the modules that failed when none leads to the sign module', () async {
    await expectLater(
      ClientTransaction.fetchSources(
          fetch: _serve({_home: _entryTag, _entry: 'import{a}from"./assets/missing.js";'})),
      throwsA(isA<ClientTransactionIdException>()
          .having((error) => error.message, 'message', contains('$_assets/missing.js: HTTP 404'))
          .having((error) => error.cause, 'cause', isA<HttpException>())),
      reason: 'The report must tell which file X no longer serves',
    );
  });

  test('Should find the sign module by following the recorded x.com files', () async {
    await expectLater(ClientTransaction.fetchSources(fetch: _replay), completes,
        reason: 'The chain page -> entry script -> importer -> sign module no longer leads to the sign module: '
            'read the recorded files and fix ClientTransaction._findSignFileUrl / constants.dart');
  });

  final expected = jsonDecode(File('$_fixtures/expected.json').readAsStringSync()) as Map<String, dynamic>;
  final now = DateTime.fromMillisecondsSinceEpoch(expected['nowMs'] as int);

  for (final testCase in (expected['cases'] as List).cast<Map<String, dynamic>>()) {
    final method = testCase['method'] as String;
    final path = testCase['path'] as String;

    test('Should sign $method $path exactly like x.com does', () async {
      final transaction = await _recordedTransaction();
      expect(
        _payloadOf(transaction.generateTransactionId(method, path, now: now)),
        _payloadOf(testCase['transactionId'] as String),
        reason: 'X rejects a request whose transaction id differs from what its own sign module '
            'computes. If the fixtures were just recorded, X changed its algorithm',
      );
    });
  }
}
