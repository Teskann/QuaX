import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:extended_image/extended_image.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/article/article.dart';
import 'package:quax/article/entities/entity_value.dart';
import 'package:quax/constants.dart';
import 'package:quax/profile/media_grid/media_grid_skeleton.dart';
import 'package:quax/tweet/_photo.dart';
import 'package:quax/tweet/tweet_actions.dart';
import 'package:quax/tweet/tweet_skeleton.dart';
import 'package:quax/ui/image_skeleton.dart';
import 'package:quax/ui/skeleton.dart';
import 'package:skeletonizer/skeletonizer.dart';

import '../tweet/pump_tweets.dart';
import 'pump_app.dart';

double _opacity(WidgetTester tester) => tester
    .widget<Opacity>(find.descendant(of: find.byType(LoadingSkeleton), matching: find.byType(Opacity)).first)
    .opacity;

// extended_image draws the spinner of Flutter itself, not the one of material_ui
final _spinner = find.byWidgetPredicate((widget) => '${widget.runtimeType}' == 'CircularProgressIndicator');

Future<Uint8List> _pixels(WidgetTester tester, Key key) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
  final bytes = await tester.runAsync(() async {
    final image = await boundary.toImage();
    return image.toByteData(format: ui.ImageByteFormat.rawRgba);
  });
  return bytes!.buffer.asUint8List();
}

Future<void> _pumpImage(WidgetTester tester, {required bool fullScreen}) => pumpInApp(
  tester,
  TweetPhoto(uri: 'https://example.com/$fullScreen.jpg', size: null, pullToClose: fullScreen, inPageView: false),
  settle: false,
);

void main() {
  group('LoadingSkeleton', () {
    testWidgets('Should stay hidden at first, so that a quick load does not flash', (tester) async {
      await pumpInApp(tester, const LoadingSkeleton(child: Bone(width: 10, height: 10)), settle: false);
      expect(_opacity(tester), 0, reason: 'Nothing should show during the first moments of a load');

      await tester.pump(const Duration(milliseconds: 400));
      expect(_opacity(tester), 1, reason: 'A load that lasts should show the shapes');
    });

    testWidgets('Should not move when the animations are disabled', (tester) async {
      await pumpInApp(
        tester,
        const LoadingSkeleton(child: Bone(width: 10, height: 10)),
        prefs: {optionDisableAnimations: true},
      );

      expect(_opacity(tester), 1, reason: 'The shapes should show without any animation');
      expect(tester.hasRunningAnimations, isFalse, reason: 'No light should sweep across the shapes');
    });
  });

  group('SkeletonLight', () {
    testWidgets('Should light together the skeletons that appear at different times', (tester) async {
      final showSecond = ValueNotifier(false);
      addTearDown(showSecond.dispose);
      Widget skeleton(String key) => RepaintBoundary(
        key: Key(key),
        child: const LoadingSkeleton(child: Bone(width: 300, height: 20)),
      );
      await pumpInApp(
        tester,
        ValueListenableBuilder(
          valueListenable: showSecond,
          builder: (_, shown, _) => Column(children: [skeleton('first'), if (shown) skeleton('second')]),
        ),
        settle: false,
      );
      await tester.pump(const Duration(milliseconds: 700));
      showSecond.value = true;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));

      final first = await _pixels(tester, const Key('first'));
      expect(await _pixels(tester, const Key('second')), first, reason: 'The light should be at the same place in both');

      await tester.pump(const Duration(milliseconds: 300));
      expect(await _pixels(tester, const Key('first')), isNot(first), reason: 'The light should move');
    });
  });

  group('SkeletonPage', () {
    testWidgets('Should still show when the content above it fills the screen', (tester) async {
      await pumpInApp(
        tester,
        const CustomScrollView(
          slivers: [
            SliverToBoxAdapter(child: SizedBox(height: 550)),
            SliverFillRemaining(hasScrollBody: false, child: SkeletonPage(Bone(height: 20))),
          ],
        ),
        settle: false,
      );

      expect(
        tester.getSize(find.byType(SkeletonPage)).height,
        greaterThanOrEqualTo(200),
        reason: 'Long release notes above a feed should not hide that it loads',
      );
    });
  });

  group('TweetsSkeleton', () {
    testWidgets('Should be drawn in a list that has no height of its own, such as an opened post', (tester) async {
      await pumpInApp(
        tester,
        withAppModels(
          const SingleChildScrollView(child: LoadingSkeleton(child: TweetsSkeleton(count: 2))),
        ),
        settle: false,
      );

      expect(tester.takeException(), isNull, reason: 'The posts should be laid out at their own height');
    });

    testWidgets('Should show the buttons the user chose under each post', (tester) async {
      const chosen = [TweetAction.like, TweetAction.share];
      final config = TweetActionsConfig(
        TweetAction.values.map((action) => TweetActionSetting(action, chosen.contains(action))).toList(),
      );
      await pumpInApp(
        tester,
        withAppModels(const TweetsSkeletonPage()),
        settle: false,
        prefs: {optionTweetActions: config.encode()},
      );

      expect(find.byIcon(Icons.favorite_border), findsWidgets, reason: 'A chosen button should have its shape');
      expect(find.byIcon(Icons.repeat), findsNothing, reason: 'A button turned off should have no shape');
    });
  });

  group('MediaGridSkeleton', () {
    testWidgets('Should have as many columns as the user chose', (tester) async {
      await pumpInApp(
        tester,
        const SkeletonPage(MediaGridSkeleton(), count: 1),
        settle: false,
        prefs: {optionMediaGridColumns: 4},
      );

      final shapes = find.byWidgetPredicate((widget) => widget is Bone).evaluate();
      final lefts = shapes.map((shape) => (shape.renderObject! as RenderBox).localToGlobal(Offset.zero).dx);
      expect(lefts.toSet(), hasLength(4), reason: 'The shapes should be laid out in the 4 columns of the settings');
    });
  });

  group('ArticleWidget', () {
    for (final loading in [true, false]) {
      testWidgets('Should ${loading ? '' : 'not '}show a skeleton for its text when loading is $loading', (tester) async {
        final article = Article('Title', '', [], {}, null);
        await pumpInApp(
          tester,
          SingleChildScrollView(child: ArticleWidget(article: article, expand: true, loading: loading, onTap: null)),
          settle: false,
        );

        expect(
          find.byType(LoadingSkeleton),
          loading ? findsOneWidget : findsNothing,
          reason: 'Feeds only have the title of an article, so its text loads once opened',
        );
        expect(find.text('Title'), findsOneWidget, reason: 'The title already known should stay readable');
      });
    }
  });

  group('Images', () {
    final original = ExtendedImage.globalStateWidgetBuilder;
    setUp(useSkeletonsForImages);
    tearDown(() => ExtendedImage.globalStateWidgetBuilder = original);

    testWidgets('Should show a skeleton while a photo loads', (tester) async {
      await _pumpImage(tester, fullScreen: false);

      expect(find.byType(LoadingSkeleton), findsOneWidget, reason: 'The photo should have its shape while it loads');
      expect(_spinner, findsNothing, reason: 'No spinner should show in a post');
    });

    testWidgets('Should show a skeleton for an image of an article, whose height is unknown', (tester) async {
      await pumpInApp(
        tester,
        SingleChildScrollView(
          child: Builder(builder: const ImageEntity(imageUrl: 'https://example.com/article.jpg').toWidget),
        ),
        settle: false,
      );

      expect(tester.takeException(), isNull, reason: 'The skeleton should not ask for an infinite height');
      expect(tester.getSize(find.byType(LoadingSkeleton)).height, 200, reason: 'The skeleton should have a height');
    });

    testWidgets('Should keep the spinner of a photo opened full screen', (tester) async {
      await _pumpImage(tester, fullScreen: true);

      expect(_spinner, findsOneWidget, reason: 'A full screen photo keeps its spinner');
      expect(find.byType(LoadingSkeleton), findsNothing, reason: 'A shape as big as the screen would be a nuisance');
    });
  });
}
