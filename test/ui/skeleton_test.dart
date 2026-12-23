import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:extended_image/extended_image.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/article/article.dart';
import 'package:quax/article/entities/entity_value.dart';
import 'package:quax/constants.dart';
import 'package:quax/profile/media_grid/media_grid_skeleton.dart';
import 'package:quax/tweet/_photo.dart';
import 'package:quax/tweet/tweet_actions.dart';
import 'package:quax/tweet/tweet_skeleton.dart';
import 'package:quax/ui/image_skeleton.dart';
import 'package:quax/ui/paged_results.dart';
import 'package:quax/ui/skeleton.dart';
import 'package:skeletonizer/skeletonizer.dart';

import '../tweet/pump_tweets.dart';
import 'pump_app.dart';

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
    testWidgets('Should show as soon as a load starts', (tester) async {
      const key = Key('skeleton');
      Future<Uint8List> pixelsAtStart(Widget child) async {
        await pumpInApp(tester, RepaintBoundary(key: key, child: child), settle: false);
        return _pixels(tester, key);
      }

      final empty = await pixelsAtStart(const SizedBox(width: 300, height: 20));
      final skeleton = await pixelsAtStart(const LoadingSkeleton(child: Bone(width: 300, height: 20)));

      expect(skeleton, isNot(empty), reason: 'The page should not look empty when a load starts');
    });

    testWidgets('Should not move when the animations are disabled', (tester) async {
      await pumpInApp(
        tester,
        const LoadingSkeleton(child: Bone(width: 10, height: 10)),
        prefs: {optionDisableAnimations: true},
      );

      expect(tester.hasRunningAnimations, isFalse, reason: 'No light should sweep across the shapes');
    });
  });

  group('SkeletonLight', () {
    testWidgets('Should come in from the left as soon as a load starts, then move', (tester) async {
      const key = Key('skeleton');
      final loading = ValueNotifier(true);
      addTearDown(loading.dispose);
      await pumpInApp(
        tester,
        ValueListenableBuilder(
          valueListenable: loading,
          builder: (_, shown, _) => RepaintBoundary(
            key: key,
            child: SizedBox(
              width: 300,
              height: 20,
              child: shown ? const LoadingSkeleton(child: Bone(width: 300, height: 20)) : null,
            ),
          ),
        ),
        settle: false,
      );

      loading.value = false;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 900));
      loading.value = true;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final start = await _pixels(tester, key);
      int alphaAt(int x) => start[(10 * 300 + x) * 4 + 3];
      expect(alphaAt(10), lessThan(alphaAt(290)), reason: 'The light, more transparent, should show on the left');

      await tester.pump(const Duration(milliseconds: 300));
      expect(await _pixels(tester, key), isNot(start), reason: 'The light should move');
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

  group('FadeFromSkeleton', () {
    testWidgets('Should show the content at once when the animations are disabled', (tester) async {
      await pumpInApp(
        tester,
        const FadeFromSkeleton(skeleton: Text('skeleton'), child: Text('content')),
        settle: false,
        prefs: {optionDisableAnimations: true},
      );

      expect(find.text('skeleton'), findsNothing, reason: 'Nothing should fade');
      expect(find.text('content'), findsOneWidget, reason: 'The content should show');
    });
  });

  group('PagedResults', () {
    for (final disabled in [false, true]) {
      testWidgets('Should ${disabled ? 'not ' : ''}fade with the animations ${disabled ? 'dis' : 'en'}abled', (
        tester,
      ) async {
        final controller = PagingController<int, String>(getNextPageKey: (_) => null, fetchPage: (_) => []);
        addTearDown(controller.dispose);
        await pumpInApp(
          tester,
          PagedResults<String>(
            controller: controller,
            itemBuilder: (_, item) => Text(item),
            skeleton: const Text('skeleton'),
            errorPrefix: (l10n) => '',
          ),
          settle: false,
          prefs: {optionDisableAnimations: disabled},
        );

        controller.value = PagingState(
          pages: const [
            ['content'],
          ],
          keys: const [1],
          hasNextPage: false,
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        expect(find.text('content'), findsOneWidget, reason: 'The content is loaded');
        expect(
          find.byType(SkeletonPage),
          disabled ? findsNothing : findsOneWidget,
          reason: 'The skeleton should fade out only when animations are allowed',
        );
      });
    }
  });

  group('TweetsSkeleton', () {
    testWidgets('Should be drawn in a list that has no height of its own, such as an opened post', (tester) async {
      await pumpInApp(
        tester,
        withAppModels(const SingleChildScrollView(child: LoadingSkeleton(child: TweetsSkeleton(count: 2)))),
        settle: false,
      );

      expect(tester.takeException(), isNull, reason: 'The posts should be laid out at their own height');
    });

    testWidgets('Should fit a small screen with a big text', (tester) async {
      tester.view
        ..physicalSize = const Size(320, 640)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpInApp(
        tester,
        const MediaQuery(
          data: MediaQueryData(size: Size(320, 640), textScaler: TextScaler.linear(2)),
          child: TweetsSkeletonPage(),
        ),
        settle: false,
      );

      expect(tester.takeException(), isNull, reason: 'No shape should overflow');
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
      testWidgets('Should ${loading ? '' : 'not '}show a skeleton for its text when loading is $loading', (
        tester,
      ) async {
        final article = Article('Title', '', [], {}, null);
        await pumpInApp(
          tester,
          SingleChildScrollView(
            child: ArticleWidget(article: article, expand: true, loading: loading, onTap: null),
          ),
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
