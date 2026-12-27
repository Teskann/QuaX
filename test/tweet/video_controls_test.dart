// ignore_for_file: implementation_imports
import 'package:better_player_plus/better_player_plus.dart';
import 'package:better_player_plus/src/video_player/video_player.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/tweet/_video_controls.dart';

import '../ui/pump_app.dart';

class _FakeVideo extends Fake implements VideoPlayerController {
  @override
  final VideoPlayerValue value;

  _FakeVideo(Duration position)
    : value = VideoPlayerValue(duration: const Duration(minutes: 2), position: position, size: const Size(16, 9));
}

/// Records what it is asked, and never confirms it, like a player that takes its time.
class _FakePlayer extends Fake implements BetterPlayerController {
  final bool playing;
  final bool buffering;
  final calls = <String>[];

  _FakePlayer({required this.playing, required this.buffering, required Duration position}) : videoPlayerController = _FakeVideo(position);

  @override
  final VideoPlayerController videoPlayerController;

  @override
  bool get isFullScreen => false;

  @override
  bool? isPlaying() => playing;

  @override
  bool? isBuffering() => buffering;

  @override
  void addEventsListener(Function(BetterPlayerEvent) eventListener) {}

  @override
  void removeEventsListener(Function(BetterPlayerEvent) eventListener) {}

  @override
  Future<void> play() async => calls.add('play');

  @override
  Future<void> pause() async => calls.add('pause');

  @override
  Future<void> setVolume(double volume) async => calls.add('volume $volume');

  @override
  Future<void> seekTo(Duration moment) async => calls.add('seek ${moment.inSeconds}');
}

Future<_FakePlayer> _pumpControls(
  WidgetTester tester, {
  bool playing = true,
  bool buffering = false,
  Duration position = const Duration(minutes: 1),
}) async {
  final player = _FakePlayer(playing: playing, buffering: buffering, position: position);
  await pumpInApp(
    tester,
    QuaxControls(controller: player, username: 'user', qualities: const [], downloadUrl: null),
    settle: false,
  );
  return player;
}

/// The one [control] has or is fading to.
double _opacityOf(WidgetTester tester, Finder control) =>
    tester.widget<AnimatedOpacity>(find.ancestor(of: control, matching: find.byType(AnimatedOpacity)).first).opacity;

bool _controlsShown(WidgetTester tester) => _opacityOf(tester, _pause) == 1;

final _pause = find.byWidgetPredicate((widget) => widget is Semantics && widget.properties.label == 'Pause');

/// A tap waits to know that it is not a double one.
Future<void> _tapVideo(WidgetTester tester, Offset position) async {
  await tester.tapAt(position);
  await tester.pump(kDoubleTapTimeout);
}

/// Lets the controls hide, so that no timer is left.
Future<void> _finish(WidgetTester tester) => tester.pump(const Duration(seconds: 4));

void main() {
  testWidgets('Should answer the buttons at once', (tester) async {
    final player = await _pumpControls(tester, playing: false);

    await tester.tap(find.bySemanticsLabel('Mute'));
    expect(player.calls, ['volume 0.0'], reason: 'The sound should be cut without waiting for a second tap');

    await _tapVideo(tester, const Offset(100, 100));
    await tester.tap(find.bySemanticsLabel('Play'));
    await tester.pump();
    expect(player.calls.last, 'play', reason: 'The video should play without waiting for a second tap');
    expect(
      find.bySemanticsLabel('Pause'),
      findsOneWidget,
      reason: 'The button should change without waiting for the player',
    );
    await _finish(tester);
  });

  testWidgets('Should show and hide the controls with a tap on the video', (tester) async {
    final player = await _pumpControls(tester);
    expect(_controlsShown(tester), isFalse, reason: 'The video should start without its controls');

    // The last one is on the progress line, which only answers to a swipe
    for (final (tap, shown) in [
      (const Offset(100, 100), true),
      (const Offset(100, 100), false),
      (const Offset(400, 595), true),
    ]) {
      await _tapVideo(tester, tap);
      expect(_controlsShown(tester), shown, reason: 'A tap at $tap should change the controls');
      await tester.pump(const Duration(milliseconds: 700));
    }
    expect(player.calls, isEmpty, reason: 'Single taps should not move the video');
    await _finish(tester);
  });

  testWidgets('Should show the time at the start of the video, then with the controls only', (tester) async {
    for (final (seconds, shown) in [(0, true), (4, true), (6, false)]) {
      await tester.pumpWidget(const SizedBox());
      await _pumpControls(tester, position: Duration(seconds: seconds));
      expect(
        _opacityOf(tester, find.byType(VideoTime)),
        shown ? 1 : 0,
        reason: 'The time should ${shown ? '' : 'not '}be shown at $seconds seconds',
      );
    }
    expect(
      _opacityOf(tester, find.byIcon(Icons.fullscreen_rounded)),
      0,
      reason: 'The full screen button should wait for a tap',
    );

    await _tapVideo(tester, const Offset(100, 100));
    for (final control in [find.byType(VideoTime), find.byIcon(Icons.fullscreen_rounded)]) {
      expect(_opacityOf(tester, control), 1, reason: 'A tap should show $control');
    }
    await _finish(tester);
  });

  testWidgets('Should fade the controls in, and take taps on them meanwhile', (tester) async {
    final player = await _pumpControls(tester);

    await _tapVideo(tester, const Offset(100, 100));
    await tester.pump(const Duration(milliseconds: 50));
    final fade = tester.widget<FadeTransition>(find.ancestor(of: _pause, matching: find.byType(FadeTransition)).first);
    expect(fade.opacity.value, inExclusiveRange(0, 1), reason: 'The controls should not appear all at once');

    await tester.tap(_pause);
    expect(player.calls, ['pause'], reason: 'The button should not wait for the end of the fade');
    await _finish(tester);
  });

  testWidgets('Should show the loading once, in the play button while it is there', (tester) async {
    await _pumpControls(tester, buffering: true);
    final inButton = find.descendant(of: _pause, matching: find.byType(VideoSpinner));
    final alone = find.byType(VideoSpinner).last;

    expect(_opacityOf(tester, inButton), 0, reason: 'The button is hidden while the video plays');
    expect(_opacityOf(tester, alone), 1, reason: 'The user should know why the picture does not move');

    await _tapVideo(tester, const Offset(100, 100));
    expect(_opacityOf(tester, inButton), 1, reason: 'The button should say that the video loads');
    expect(_opacityOf(tester, alone), 0, reason: 'Two loadings would overlap');
    await _finish(tester);
  });

  testWidgets('Should let play a stopped video without showing its controls', (tester) async {
    await _pumpControls(tester, playing: false);

    expect(find.bySemanticsLabel('Play'), findsOneWidget, reason: 'A stopped video should have its play button');
  });

  testWidgets('Should move the video with a double tap, leaving the controls as they were', (tester) async {
    final player = await _pumpControls(tester);

    for (final (x, position) in [(700.0, 70), (100.0, 50)]) {
      await tester.tapAt(Offset(x, 100));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tapAt(Offset(x, 100));
      await tester.pump();
      expect(player.calls.last, 'seek $position', reason: 'A double tap at $x should move the video by 10 seconds');
      expect(_controlsShown(tester), isFalse, reason: 'A double tap should not touch the controls');
      await tester.pump(const Duration(milliseconds: 700));
    }
    expect(player.calls, hasLength(2), reason: 'Each double tap should move the video once');
    await _finish(tester);
  });

  testWidgets('Should move the video from where it is with a swipe on the line', (tester) async {
    final player = await _pumpControls(tester);
    final swipe = await tester.startGesture(const Offset(200, 595));
    await swipe.moveBy(const Offset(kTouchSlop + 1, 0));
    await swipe.moveBy(const Offset(200, 0));
    await tester.pump();
    expect(player.calls, isEmpty, reason: 'The video should wait for the end of the swipe');
    expect(find.textContaining(' / 2:00'), findsOneWidget, reason: 'The swipe should show where it goes');

    await swipe.up();
    await tester.pump();
    final seconds = int.parse(player.calls.single.split(' ').last);
    expect(seconds, inInclusiveRange(88, 93), reason: 'A quarter of the width should be a quarter of the video');
    await _finish(tester);
  });

  testWidgets('Should draw nothing more while the video is paused', (tester) async {
    await _pumpControls(tester, playing: false);
    await tester.pump(const Duration(seconds: 1));

    expect(tester.binding.hasScheduledFrame, isFalse, reason: 'A still picture should not use the battery');
  });
}
