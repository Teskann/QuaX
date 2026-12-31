// ignore_for_file: avoid_print

import 'dart:convert';
import 'dart:io';

import 'package:collection/collection.dart';
import 'package:puppeteer/puppeteer.dart';
import 'chrome.dart';

/// Written by this script, not by capture.dart, which must leave it alone.
final transactionIdFixtures = Directory('test/fixtures/XClientTransactionId');

const _requests = [
  ('GET', '/i/api/graphql/lSMmQoIyV1rw8qoyU9pQ5g/SearchTimeline'),
  ('POST', '/i/api/graphql/6fDZvDa5qNz7RBq-iK4cXQ/FavoriteTweet'),
];

const _origin = 'https://quax.test';


const _signInPage = '''
async (html, nowMs, requests, signModulePath) => {
  const parsed = new DOMParser().parseFromString(html, 'text/html');
  parsed.querySelectorAll('script').forEach((script) => script.remove());
  document.replaceChild(document.adoptNode(parsed.documentElement), document.documentElement);
  Date.now = () => nowMs;
  const module = await import(signModulePath);
  const sign = await module.default();
  const ids = [];
  for (const [method, path] of requests) ids.push(await sign(path, method));
  return ids;
}
''';

/// Every script Chrome downloads: X names them by a hash only, so the files
/// to keep are told apart by their content.
final _recordedScripts = RegExp(r'^https://abs\.twimg\.com/.*\.js$');

final _entryScript = RegExp(r'/entry-client[\w-]*\.js$');

final _importMap = RegExp(r'<script type="importmap"[^>]*>(.*?)</script>', dotAll: true);

final _staticImport = RegExp(r'''from\s*["'](\.[./\w-]*\.js)["']''');

/// The sign module reads its key bytes as hexadecimal numbers, e.g. `(t[39],16)`.
final _signModuleCode = RegExp(r'\(\w\[\d{1,2}\],\s*16\)');

const _port = 9334;
const _loadTimeout = Duration(seconds: 20);
const _homePage = 'https://x.com/home';

Future<void> main() async {
  transactionIdFixtures.createSync(recursive: true);
  print('Loading x.com in Chrome and recording the files it downloads…');
  final sources = await _recordInChrome();
  sources.writeTo(transactionIdFixtures);
  print('Recorded ${sources.files.length} file(s): ${sources.files.keys.join(', ')}');

  final signUrl = sources.files.keys.firstWhereOrNull((url) => _isSignModule(url, sources.files[url]!));
  if (signUrl == null) {
    print('\nChrome downloaded no sign module. Read the recorded files in ${transactionIdFixtures.path}/ to see how');
    print('X loads it now, then adapt _signModuleCode.');
    return;
  }
  await _recordSignedIds(sources.files[_homePage]!, sources.scripts, Uri.parse(signUrl).pathSegments.last);
}

/// A real, logged-out Chrome: the app gets the same page, and X refuses a
/// browser started by puppeteer's launcher.
Future<_Sources> _recordInChrome() async {
  final profile = Directory.systemTemp.createTempSync('quax-transaction-id');
  final chrome = await startChrome(profile: profile, port: _port);
  final browser = await connectChrome(_port);
  try {
    final page = (await browser.pages).first;
    final bodies = <String, String>{};
    page.onResponse.listen((response) {
      final isPage = response.request.resourceType == ResourceType.document && response.status == 200;
      final url = isPage && response.url.startsWith('https://x.com/') ? _homePage : response.url;
      if (url == _homePage || _recordedScripts.hasMatch(url)) {
        response.text.then((text) => bodies[url] = text, onError: (_) => bodies[url] = '');
      }
    });
    // Never Until.networkIdle: x.com keeps polling, so "idle" may never come.
    try {
      await page.goto(_homePage, wait: Until.domContentLoaded, timeout: _loadTimeout);
    } on Exception catch (error) {
      print('Page did not finish loading ($error), keeping what arrived.');
    }
    await _waitFor(() => bodies.entries.any((file) => _isSignModule(file.key, file.value)));
    return _Sources(_onTheWayToSignModule(Map.of(bodies)));
  } finally {
    browser.disconnect();
    chrome.kill();
    await chrome.exitCode;
    profile.deleteSync(recursive: true);
  }
}

bool _isSignModule(String url, String text) => url != _homePage && _signModuleCode.hasMatch(text);

/// The files the app may read to reach the sign module: the page, the entry
/// script and the sign module, with every module they load, directly or not.
Map<String, String> _onTheWayToSignModule(Map<String, String> files) {
  final redirects = _redirectsOf(files[_homePage] ?? '');
  Iterable<String> importsOf(String module) => _staticImport
      .allMatches(files[module]!)
      .map((match) => Uri.parse(module).resolve(match.group(1)!).toString())
      .map((url) => redirects[url] ?? url)
      .where(files.containsKey);
  Set<String> closureOf(Set<String> modules) {
    final all = {...modules, ...modules.expand(importsOf)};
    return all.length == modules.length ? all : closureOf(all);
  }

  final entries = files.keys.where(_entryScript.hasMatch);
  final signModules = files.keys.where((url) => _isSignModule(url, files[url]!));
  return {
    _homePage: ?files[_homePage],
    for (final url in closureOf({...entries, ...signModules})) url: files[url]!,
  };
}

/// The files Chrome loads in place of those the modules name, as the import map of the page tells it.
/// Chrome ignores a malformed map.
Map<String, String> _redirectsOf(String html) {
  final importMap = _importMap.firstMatch(html)?.group(1);
  if (importMap == null) return const {};
  try {
    return switch (jsonDecode(importMap)) {
      {'imports': final Map<String, dynamic> imports} => {
        for (final MapEntry(:key, :value) in imports.entries)
          if (value is String) key: value,
      },
      _ => const {},
    };
  } on FormatException {
    return const {};
  }
}

/// The sign module is imported lazily, a moment after the page itself.
Future<void> _waitFor(bool Function() condition) async {
  final deadline = DateTime.now().add(_loadTimeout);
  while (!condition() && DateTime.now().isBefore(deadline)) {
    await Future.delayed(const Duration(milliseconds: 250));
  }
}

class _Sources {
  const _Sources(this.files);

  /// URL -> content. The x.com page is stored under the URL the app asks for.
  final Map<String, String> files;

  /// File name -> content of every recorded script.
  Map<String, String> get scripts => {
        for (final url in files.keys.where((url) => url != _homePage)) Uri.parse(url).pathSegments.last: files[url]!,
      };

  /// Replaces the files of an earlier recording, except `expected.json`.
  void writeTo(Directory directory) {
    directory
        .listSync()
        .whereType<File>()
        .where((file) => !file.path.endsWith('/expected.json'))
        .forEach((file) => file.deleteSync());
    final names = {for (final url in files.keys) url: url == _homePage ? 'home.html' : Uri.parse(url).pathSegments.last};
    names.forEach((url, name) => File('${directory.path}/$name').writeAsStringSync(files[url]!));
    File('${directory.path}/sources.json').writeAsStringSync(const JsonEncoder.withIndent('  ').convert(names));
  }
}

Future<void> _recordSignedIds(String homePageHtml, Map<String, String> scripts, String signModule) async {
  final nowMs = DateTime.now().millisecondsSinceEpoch;
  print('Signing ${_requests.length} requests in Chrome…');
  final ids = await _signInChrome(homePageHtml, scripts, signModule, nowMs);
  File('${transactionIdFixtures.path}/expected.json').writeAsStringSync(const JsonEncoder.withIndent('  ').convert({
    'nowMs': nowMs,
    'cases': [
      for (final ((method, path), id) in _requests.indexed.map((e) => (e.$2, ids[e.$1])))
        {'method': method, 'path': path, 'transactionId': id},
    ],
  }));
  print('Written to ${transactionIdFixtures.path}. Now run:\n  fvm flutter test test/client/x_client_transaction_id/');
}

/// Serves the recorded scripts side by side, as the sign module imports others.
Future<List<String>> _signInChrome(String html, Map<String, String> scripts, String signModule, int nowMs) async {
  String pathOf(String url) => '/${Uri.parse(url).pathSegments.last}';
  final importMap = jsonEncode({
    'imports': _redirectsOf(html).map((from, to) => MapEntry(pathOf(from), pathOf(to))),
  });
  final browser = await puppeteer.launch(executablePath: installedChrome());
  try {
    final page = await browser.newPage();
    await page.setRequestInterception(true);
    page.onRequest.listen((request) {
      final script = scripts[Uri.parse(request.url).pathSegments.lastOrNull];
      request.respond(contentType: script == null ? 'text/html' : 'text/javascript', body: script ?? '<script type="importmap">$importMap</script>');
    });
    await page.goto('$_origin/');
    final ids = await page.evaluate<List<dynamic>>(_signInPage, args: [
      html,
      nowMs,
      [for (final (method, path) in _requests) [method, path]],
      '/$signModule',
    ]);
    return ids.cast<String>();
  } finally {
    await browser.close();
  }
}
