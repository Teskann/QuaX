import 'dart:convert';

import 'package:http/http.dart';

import '../fixture_client.dart';
import '../fixtures.dart';

const _profileOperation = 'UserByScreenName';
const _pageOperation = 'Following';

/// Stands in for X with an account that follows [pageCount] pages of [_pageSize] accounts, and collects the requests.
class FollowedAccountsClient extends FixtureTwitterClient {
  static const _pageSize = 2;

  final int pageCount;

  FollowedAccountsClient({required this.pageCount}) : super(const {}, requestedUris: []);

  int get followed => pageCount * _pageSize;

  int get profileRequests => _requestsTo(_profileOperation).length;

  /// The id of the account each page was asked for.
  List<String> get pageRequests =>
      _requestsTo(_pageOperation).map((uri) => _variablesOf(uri)['userId'] as String).toList();

  Iterable<Uri> _requestsTo(String operation) => requestedUris!.where((uri) => uri.pathSegments.last == operation);

  @override
  Future<Response> get(Uri uri, {Map<String, String>? headers, Duration? timeout}) {
    requestedUris!.add(uri);
    final page = int.parse(_variablesOf(uri)['cursor'] as String? ?? '0');
    return FixtureTwitterClient({_profileOperation: _profile(), _pageOperation: _page(page)}).get(uri);
  }

  Fixture _profile() {
    final recorded = fixture(_profileOperation, 'quax-tests');
    recorded.body['data']['user']['result']['relationship_counts']['following'] = followed;
    return recorded;
  }

  Fixture _page(int page) {
    final recorded = fixture(_pageOperation, '2095909295913103360');
    final instructions = recorded.body['data']['user']['result']['timeline']['timeline']['instructions'] as List;
    final entries = instructions.singleWhere((i) => i['type'] == 'TimelineAddEntries')['entries'] as List;
    entries.firstWhere((e) => e['content']['cursorType'] == 'Bottom')['content']['value'] = '${page + 1}';
    entries.insertAll(0, [for (var i = 0; i < _pageSize; i++) _followedAccount('${page * _pageSize + i + 1}')]);
    return recorded;
  }
}

Map<String, dynamic> _variablesOf(Uri uri) => jsonDecode(uri.queryParameters['variables']!) as Map<String, dynamic>;

Map<String, dynamic> _followedAccount(String id) => {
      'entryId': 'user-$id',
      'content': {
        'itemContent': {
          'user_results': {
            'result': {
              'rest_id': id,
              'core': {'name': 'Followed $id', 'screen_name': 'followed_$id'},
            },
          },
        },
      },
    };
