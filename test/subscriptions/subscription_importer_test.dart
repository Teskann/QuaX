import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' show Response;
import 'package:pref/pref.dart';
import 'package:quax/client/client.dart';
import 'package:quax/constants.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/group/group_model.dart';
import 'package:quax/import_data_model.dart';
import 'package:quax/subscriptions/subscription_import_model.dart';
import 'package:quax/subscriptions/subscription_importer.dart';
import 'package:quax/subscriptions/users_model.dart';

import '../client/fresh_accounts.dart';
import '../group/open_feed.dart';
import 'fixtures.dart' show follow;
import 'followed_accounts_client.dart';

/// Answers the first page only.
class _LimitedClient extends FollowedAccountsClient {
  _LimitedClient() : super(pageCount: 3);

  @override
  Future<Response> get(Uri uri, {Map<String, String>? headers, Duration? timeout}) {
    if (pageRequests.isNotEmpty) throw Exception('rate limited');
    return super.get(uri, headers: headers, timeout: timeout);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('import()', () {
    useFreshDatabase();
    useFreshAccounts();

    test('Should read the profile once, however many pages the import takes', () async {
      final x = FollowedAccountsClient(pageCount: 3);
      Twitter.client = x;
      final groups = GroupsModel(PrefServiceCache());
      final subscriptions = SubscriptionsModel(PrefServiceCache(defaults: subscriptionPrefDefaults), groups);
      final model = SubscriptionImportModel(SubscriptionImporter(ImportDataModel(), groups, subscriptions));

      await model.prepare('quax_tests');

      expect(model.error, isNull, reason: 'The import should go through');
      expect(subscriptions.state.length, x.followed, reason: 'The accounts of every page should be imported');
      expect(x.pageRequests, List.filled(3, '2095909295913103360'),
          reason: 'Each page should be asked once, for the account the user typed');
      expect(x.profileRequests, 1, reason: 'The id of the account does not change from one page to the next');
    });

    test('Should leave an account already followed as the user set it', () async {
      Twitter.client = FollowedAccountsClient(pageCount: 1);
      final hidden = UserSubscription(
        id: '1',
        screenName: 'followed_1',
        name: 'Followed 1',
        profileImageUrlHttps: null,
        verified: false,
        createdAt: DateTime(2024),
        inFeed: false,
      );
      await follow([hidden]);
      final groups = GroupsModel(PrefServiceCache());
      final subscriptions = SubscriptionsModel(PrefServiceCache(defaults: subscriptionPrefDefaults), groups);
      await subscriptions.reloadSubscriptions();

      await SubscriptionImporter(ImportDataModel(), groups, subscriptions).import('42', 2).drain<void>();

      expect(subscriptions.state, hasLength(2), reason: 'The other account should be imported');
      final kept = subscriptions.state.singleWhere((s) => s.id == '1');
      expect((kept.inFeed, kept.createdAt), (false, DateTime(2024)),
          reason: 'The import should neither show it in the main feed again nor make it look newly followed');
    });

    test('Should show the accounts imported before X stopped the import', () async {
      Twitter.client = _LimitedClient();
      final groups = GroupsModel(PrefServiceCache());
      final subscriptions = SubscriptionsModel(PrefServiceCache(defaults: subscriptionPrefDefaults), groups);

      await expectLater(
        SubscriptionImporter(ImportDataModel(), groups, subscriptions).import('42', 10).drain<void>(),
        throwsException,
        reason: 'The user should know that the import stopped',
      );

      expect(subscriptions.state, hasLength(2), reason: 'The accounts of the first page are followed already');
    });
  });

  group('subscriptionLimit()', () {
    test('Should round the limit down to the ten', () {
      expect(subscriptionLimit(1) % 10, 0, reason: 'A round number reads as the guideline it is');
      expect(subscriptionLimit(1), lessThanOrEqualTo(maxSubscriptionsPerAccount),
          reason: 'Rounding up would offer to import more than X lets the feeds load');
      expect(maxSubscriptionsPerAccount - subscriptionLimit(1), lessThan(10),
          reason: 'Only the units should be dropped, not a whole ten');
    });

    test('Should grow with the number of accounts', () {
      expect(subscriptionLimit(3), (maxSubscriptionsPerAccount * 3) ~/ 10 * 10,
          reason: 'Each account brings its own quota, so the limit is the quotas together, then rounded');
    });

    test('Should count as one account when there is none', () {
      expect(subscriptionLimit(0), subscriptionLimit(1),
          reason: 'Requests without an account still have a quota, so the limit should not drop to 0');
    });
  });
}
