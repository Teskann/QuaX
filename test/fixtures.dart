import 'dart:convert';
import 'dart:io';

/// One recorded X response, with the scenario that produced it.
class Fixture {
  Fixture(this.path, Map<String, dynamic> json)
      : scenario = json['scenario'] as String? ?? path,
        sourceUrl = json['sourceUrl'] as String? ?? '',
        queryId = json['queryId'] as String? ?? '',
        unstable = json['unstable'] as bool? ?? false,
        status = json['status'] as int? ?? 200,
        variables = json['variables'] is Map<String, dynamic> ? json['variables'] : const {},
        // An error X answered (a 503 and its empty body) is recorded as it came
        body = json['body'] is Map<String, dynamic> ? json['body'] : const {};

  final String path;
  final String scenario;
  final String sourceUrl;
  final String queryId;

  /// Its content changes from one capture to the next, see tool/record/README.md.
  final bool unstable;
  final int status;

  /// The variables of the request the website sent, such as the cursor of a next page.
  final Map<String, dynamic> variables;
  final Map<String, dynamic> body;

  @override
  String toString() => scenario;
}

Fixture _read(File file) => Fixture(file.path, jsonDecode(file.readAsStringSync()) as Map<String, dynamic>);

/// Every answer recorded for [operation]. An error X answered while recording
/// is left out: the app never parses one, it fails on the status first.
List<Fixture> fixturesOf(String operation) {
  final directory = Directory('test/fixtures/$operation');
  if (!directory.existsSync()) {
    return const [];
  }
  final files = directory.listSync().whereType<File>().where((f) => f.path.endsWith('.json')).toList()
    ..sort((a, b) => a.path.compareTo(b.path));
  return files.map(_read).where((fixture) => fixture.status == 200).toList();
}

/// The fixture recorded as `test/fixtures/<operation>/<name>.json`.
///
/// An [unstable] fixture changes with every capture, so a test that reads one
/// says so with [unstable], and checks its shape only, never a name, a text or
/// a count written in the test.
Fixture fixture(String operation, String name, {bool unstable = false}) {
  final read = _read(File('test/fixtures/$operation/$name.json'));
  if (read.unstable && !unstable) {
    throw StateError('${read.path} changes with every capture: pass unstable: true and check its shape only');
  }
  return read;
}

/// A copy of [body] where X also listed [error], as it can along with the data it still sends.
Map<String, dynamic> withXError(Map<String, dynamic> body, Map<String, dynamic> error) =>
    jsonDecode(jsonEncode({...body, 'errors': [error]})) as Map<String, dynamic>;

/// An error of X that says nothing about the request, so QuaX has no way to know it is not its fault.
const internalXError = {
  'message': 'Dependency: Unspecified',
  'kind': 'Operational',
  'path': ['search_by_raw_query', 'search_timeline', 'timeline'],
};

/// [recorded] as if X had answered [body] to the same request.
Fixture answering(Fixture recorded, Map<String, dynamic> body) => Fixture(recorded.path, {
      'scenario': recorded.scenario,
      'sourceUrl': recorded.sourceUrl,
      'queryId': recorded.queryId,
      'unstable': recorded.unstable,
      'status': recorded.status,
      'variables': recorded.variables,
      'body': body,
    });

/// The recorded [pages], in the order their cursors chain them: the first page is the one asked without a cursor.
List<Fixture> chainPages(Iterable<Fixture> pages, String? Function(Fixture page) nextCursor) {
  final chain = <Fixture>[];
  String? cursor;
  do {
    final next = pages.where((page) => page.variables['cursor'] == cursor).firstOrNull;
    if (next == null) return chain;
    chain.add(next);
    cursor = nextCursor(next);
  } while (cursor != null);
  return chain;
}

/// The ids of the posts of a recorded [timeline], in the order X sent them.
List<String> sentPostIds(Map<String, dynamic> timeline) => (timeline['instructions'] as List)
    .expand((instruction) => instruction['entries'] as List? ?? const [])
    .map((entry) => entry['entryId'] as String)
    .where((id) => id.startsWith('tweet-'))
    .map((id) => id.substring('tweet-'.length))
    .toList();
