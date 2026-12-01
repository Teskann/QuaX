import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/client/client.dart';

import '../fixtures.dart';
import '../ui/fake_images.dart';
import 'pump_tweets.dart';

const _postWithLink = '2095921351106146703';

RenderEditable _textOf(WidgetTester tester, String id) => _editableIn(
      tester.renderObject(find.descendant(of: tweetTile(id), matching: find.byType(EditableText)).first),
    )!;

/// The middle of [text] in the text of the post [id].
Offset _centerOf(WidgetTester tester, String id, String text) {
  final editable = _textOf(tester, id);
  final start = editable.text!.toPlainText().indexOf(text);
  final box = editable.getBoxesForSelection(TextSelection(baseOffset: start, extentOffset: start + text.length)).first;
  return editable.localToGlobal(box.toRect().center);
}

RenderEditable? _editableIn(RenderObject node) {
  if (node is RenderEditable) return node;
  RenderEditable? found;
  node.visitChildren((child) => found ??= _editableIn(child));
  return found;
}

/// The background drawn behind the link showing [shown] in the text of the post [id].
Color? _backgroundOfLink(WidgetTester tester, String id, String shown) =>
    _styledLink(_textOf(tester, id).text!, shown)!.style?.backgroundColor;

/// The span giving its style to the link showing [shown], among [span] and its descendants.
TextSpan? _styledLink(InlineSpan span, String shown) {
  final children = span is TextSpan ? span.children ?? const <InlineSpan>[] : const <InlineSpan>[];
  if (children.any((child) => child is TextSpan && child.text == shown)) return span as TextSpan;
  return children.map((child) => _styledLink(child, shown)).nonNulls.firstOrNull;
}

void main() {
  setUpAll(() => HttpOverrides.global = FakeImageHttpOverrides());

  testWidgets('Should copy a link with a long press on it', (tester) async {
    final chains = Twitter.parseTweetDetail(fixture('TweetDetail', _postWithLink).body).chains;
    final link = tweetsOf(chains).firstWhere((tweet) => tweet.idStr == _postWithLink).entities!.urls!.single;
    String? copied;
    final platformCalls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      platformCalls.add(call.method);
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String?;
      return null;
    });
    await pumpChains(tester, chains);

    await tester.longPressAt(_centerOf(tester, _postWithLink, link.displayUrl!));
    await tester.pump();

    expect(copied, link.expandedUrl, reason: 'The full link should be copied, not the shortened one shown');
    expect(find.text('Select all'), findsNothing, reason: 'The long press should copy the link, not select text');
    expect(platformCalls, contains('HapticFeedback.vibrate'), reason: 'The phone should vibrate, as for any long press');
  });

  testWidgets('Should highlight a link only while it is pressed', (tester) async {
    final chains = Twitter.parseTweetDetail(fixture('TweetDetail', _postWithLink).body).chains;
    final link = tweetsOf(chains).firstWhere((tweet) => tweet.idStr == _postWithLink).entities!.urls!.single.displayUrl!;
    await pumpChains(tester, chains);
    Color? backgroundOf(String shown) => _backgroundOfLink(tester, _postWithLink, shown);

    final onLink = await tester.startGesture(_centerOf(tester, _postWithLink, link));
    await tester.pump(kPressTimeout * 2);
    expect(backgroundOf(link), isNotNull, reason: 'The pressed link should be highlighted, so the user sees which one they hit');

    final onHashtag = await tester.startGesture(_centerOf(tester, _postWithLink, '#QuaXRunes'));
    await tester.pump(kPressTimeout * 2);
    await onLink.cancel();
    await tester.pump();
    expect(backgroundOf('#QuaXRunes'), isNotNull,
        reason: 'The end of the press on a link should not clear the highlight of another one still pressed');

    await onHashtag.moveBy(const Offset(0, -100));
    await tester.pump();
    expect(backgroundOf('#QuaXRunes'), isNull, reason: 'The highlight should go once the finger scrolls away');
    await onHashtag.up();

    await tester.tapAt(_centerOf(tester, _postWithLink, '@jack'));
    await tester.pump();
    // The test app has no profile page for the mention to open
    tester.takeException();
    expect(backgroundOf('@jack'), isNull,
        reason: 'A tap too quick to show the highlight should not leave it on once the finger is lifted');
  });
}
