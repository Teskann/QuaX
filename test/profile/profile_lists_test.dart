import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/client/client.dart';
import 'package:quax/catcher/exceptions.dart';
import 'package:quax/constants.dart';
import 'package:quax/lists/x_list.dart';
import 'package:quax/lists/x_list_screen.dart';
import 'package:quax/lists/x_list_tile.dart';
import 'package:quax/profile/_lists.dart';
import 'package:quax/user.dart';

import '../fixtures.dart';
import '../mock_x_client.dart';
import '../pump_route.dart';
import '../tweet/pump_tweets.dart';
import '../ui/fake_images.dart';
import 'pump_profile.dart';

final _recordedLists = fixture('CombinedLists', quaxTestsId, unstable: true);

XList get _firstList => Twitter.parseUserLists(_recordedLists.body).items.first;

Future<List<Route<dynamic>>> _pumpLists(
  WidgetTester tester,
  String userId,
  String screenName, {
  MockXClient? client,
}) => pumpRoute(
  tester,
  Scaffold(
    body: ProfileLists(user: UserWithExtra.fromArguments(idStr: userId, screenName: screenName)),
  ),
  const RouteSettings(name: routeProfile),
  client: client,
);

void main() {
  setUpAll(() => HttpOverrides.global = FakeImageHttpOverrides());

  test('Should read the lists of a user, on a single page', () {
    final page = Twitter.parseUserLists(_recordedLists.body);

    expect(page.items, isNotEmpty, reason: 'quax_tests made a public list');
    expect(page.items.map((list) => list.name), everyElement(isNotEmpty), reason: 'The tile shows the name of a list');
    expect(page.items.map((list) => list.owner), everyElement(isNotNull), reason: 'The tile shows who made a list');
    expect(page.nextCursor, isNull, reason: 'X ended the timeline, so its cursor leads nowhere');
  });

  test('Should read no list from an answer without a user', () {
    final page = Twitter.parseUserLists({'data': {}});

    expect(page.items, isEmpty, reason: 'X answers so for an account it cannot show, which should not throw');
  });

  test('Should throw the error of X when it comes without lists', () {
    final body = withXError({'data': {'user': null}}, internalXError);

    expect(
      () => Twitter.parseUserLists(body),
      throwsA(isA<XApiError>()),
      reason: 'The tab would otherwise say that the account has created no list',
    );
  });

  test('Should keep the lists X sent along with an error', () {
    final page = Twitter.parseUserLists(withXError(_recordedLists.body, internalXError));

    expect(page.items, isNotEmpty, reason: 'An error on a part of the answer should not hide the rest');
  });

  test('Should stop at an empty page, even when X does not end the timeline', () {
    final body = fixture('CombinedLists', quaxTests2Id, unstable: true).body;
    final timeline = body['data']['user']['result']['timeline']['timeline'];
    (timeline['instructions'] as List).removeWhere((instruction) => instruction['type'] == 'TimelineTerminateTimeline');

    expect(Twitter.parseUserLists(body).nextCursor, isNull, reason: 'Empty pages would be asked for without an end');
  });

  testWidgets('Should ask X for the lists again when pulled down', (tester) async {
    final client = mockOfX();
    await _pumpLists(tester, quaxTestsId, 'quax_tests', client: client);
    expect(client.answers, hasLength(1), reason: 'The tab loads the lists once');

    await tester.fling(find.byType(XListTile).first, const Offset(0, 400), 1000);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await pumpUntilLoaded(tester);

    expect(client.answers, hasLength(2), reason: 'A pull should load the lists made since');
    expect(find.byType(XListTile), findsWidgets, reason: 'The lists should show again after the pull');
  });

  testWidgets('Should open a list of the profile when tapped', (tester) async {
    final pushed = await _pumpLists(tester, quaxTestsId, 'quax_tests');
    final list = _firstList;

    await tester.tap(find.widgetWithText(XListTile, list.name));
    await pumpTransition(tester);

    expect(pushed.single.settings.name, routeList, reason: 'A list of the profile opens the list screen');
    expect(
      (pushed.single.settings.arguments as XListScreenArguments).id,
      list.id,
      reason: 'The list opened should be the one tapped',
    );
  });

  testWidgets('Should say that the account has created no list when X sends none', (tester) async {
    await _pumpLists(tester, quaxTests2Id, 'quax_tests_2');

    expect(
      find.text('@quax_tests_2 hasn’t created any Lists'),
      findsOneWidget,
      reason: 'The tab always shows, so an empty one should say so',
    );
    expect(
      find.text('When they do, they’ll show up here.'),
      findsOneWidget,
      reason: 'X also says that the lists will show up there',
    );
  });

  testWidgets('Should ask X for the lists only once their tab is open', (tester) async {
    final requested = <String>[];
    await openProfile(
      tester,
      'quax-tests',
      'quax_tests',
      quaxTestsId,
      more: {'CombinedLists': _recordedLists},
      requested: requested,
    );
    expect(requested, isNot(contains('CombinedLists')), reason: 'Opening a profile should not cost one more request');

    await tapTab(tester, 'Lists');
    await pumpTransition(tester);
    await pumpUntilLoaded(tester);

    expect(requested, contains('CombinedLists'), reason: 'The tab loads the lists when it opens');
    expect(find.byType(XListTile), findsWidgets, reason: 'The tab should show the lists X sent');
  });
}
