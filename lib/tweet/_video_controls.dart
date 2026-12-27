import 'dart:async';

import 'package:better_player_plus/better_player_plus.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as path;
import 'package:pref/pref.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/tweet/video_quality.dart';
import 'package:quax/ui/list_sheet.dart';
import 'package:quax/ui/play_symbol.dart';
import 'package:quax/ui/skeleton.dart' show animationsEnabled;
import 'package:quax/utils/downloads.dart';
import 'package:quax/utils/iterables.dart';

const _kSeekSeconds = 10;

/// The current playback value, or a zeroed one before the data source has
/// initialized. Read fresh from the controller so it survives the underlying
/// [videoPlayerController] being swapped on a quality change.
VideoPlayerValue _valueOf(BetterPlayerController controller) =>
    controller.videoPlayerController?.value ?? VideoPlayerValue(duration: Duration.zero);

/// The gray of the labels laid over a video.
const _glassColor = Color(0x8C000000);

class QuaxControls extends StatefulWidget {
  final BetterPlayerController controller;
  final String username;
  final List<TweetVideoQuality> qualities;
  final String? downloadUrl;

  const QuaxControls({
    super.key,
    required this.controller,
    required this.username,
    required this.qualities,
    required this.downloadUrl,
  });

  @override
  State<QuaxControls> createState() => _QuaxControlsState();
}

class _QuaxControlsState extends State<QuaxControls> {
  /// Read once: the video has other controls in full screen, and these can be rebuilt while it is.
  late final bool _fullScreen = _controller.isFullScreen;
  // In a post, the video starts with only its time, its progress and the buttons always at hand
  late bool _visible = _fullScreen;
  Timer? _hideTimer;

  double _doubleTapX = 0;
  int _seekFeedback = 0;
  Timer? _feedbackTimer;

  BetterPlayerController get _controller => widget.controller;

  @override
  void initState() {
    super.initState();
    if (_visible) _scheduleHide();
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _feedbackTimer?.cancel();
    super.dispose();
  }

  void _scheduleHide() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _visible = false);
    });
  }

  void _toggle() {
    setState(() => _visible = !_visible);
    if (_visible) {
      _scheduleHide();
    } else {
      _hideTimer?.cancel();
    }
  }

  void _seekFrom(double tapX) {
    final width = context.size?.width ?? 0;
    final value = _valueOf(_controller);
    final back = tapX < width / 2;
    final delta = Duration(seconds: back ? -_kSeekSeconds : _kSeekSeconds);
    var target = value.position + delta;
    final duration = value.duration ?? Duration.zero;
    if (target < Duration.zero) target = Duration.zero;
    if (target > duration) target = duration;
    _controller.seekTo(target);

    setState(() => _seekFeedback = back ? -_kSeekSeconds : _kSeekSeconds);
    _feedbackTimer?.cancel();
    _feedbackTimer = Timer(const Duration(milliseconds: 600), () {
      if (mounted) setState(() => _seekFeedback = 0);
    });
  }

  @override
  Widget build(BuildContext context) => Listener(
    // The controls stay as long as a finger is on the video
    onPointerDown: (_) => _hideTimer?.cancel(),
    onPointerUp: (_) => _visible ? _scheduleHide() : null,
    onPointerCancel: (_) => _visible ? _scheduleHide() : null,
    child: _layers(),
  );

  Widget _layers() {
    // Away from the edge in full screen, where Android has its own gestures
    final margin = _fullScreen ? const EdgeInsets.fromLTRB(20, 20, 20, 24) : EdgeInsets.zero;

    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _toggle,
            onDoubleTapDown: (details) => _doubleTapX = details.localPosition.dx,
            onDoubleTap: () => _seekFrom(_doubleTapX),
          ),
        ),
        // The controls are above the taps on the video, not inside: theirs would wait for a double tap too.
        Positioned.fill(
          child: IgnorePointer(
            child: _WhenShown(
              shown: _visible,
              child: const ColoredBox(color: Color(0x33000000)),
            ),
          ),
        ),
        Center(
          child: _PlayPauseButton(controller: _controller, shown: _visible),
        ),
        Positioned(
          top: margin.top,
          right: margin.right,
          child: Row(
            children: [
              _WhenShown(
                shown: _visible,
                child: _MoreButton(
                  controller: _controller,
                  username: widget.username,
                  qualities: widget.qualities,
                  downloadUrl: widget.downloadUrl,
                ),
              ),
              _WhenShown(
                shown: _visible || !_fullScreen,
                child: _MuteButton(controller: _controller),
              ),
            ],
          ),
        ),
        Positioned(
          left: margin.left,
          right: margin.right,
          bottom: margin.bottom,
          child: _WhenShown(
            shown: _visible || !_fullScreen,
            child: _ProgressBar(controller: _controller, controlsShown: _visible),
          ),
        ),
        Positioned(
          right: margin.right,
          bottom: margin.bottom + 2,
          child: _WhenShown(
            shown: _visible,
            child: _FullscreenButton(controller: _controller),
          ),
        ),
        if (_seekFeedback != 0)
          Positioned.fill(
            child: IgnorePointer(
              child: Align(
                alignment: _seekFeedback < 0 ? Alignment.centerLeft : Alignment.centerRight,
                child: _seekFeedbackBadge(),
              ),
            ),
          ),
      ],
    );
  }

  Widget _seekFeedbackBadge() {
    final back = _seekFeedback < 0;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 24),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: const ShapeDecoration(color: _glassColor, shape: StadiumBorder()),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          Icon(back ? Icons.fast_rewind_rounded : Icons.fast_forward_rounded, color: Colors.white, size: 20),
          const Text(
            '$_kSeekSeconds s',
            style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w500),
          ),
        ],
      ),
    );
  }
}

/// Fades [child] in and out. It takes taps as soon as it starts to show.
class _WhenShown extends StatelessWidget {
  final bool shown;
  final Widget child;

  const _WhenShown({required this.shown, required this.child});

  @override
  Widget build(BuildContext context) => IgnorePointer(
    ignoring: !shown,
    child: AnimatedOpacity(
      opacity: shown ? 1 : 0,
      duration: animationsEnabled(context) ? const Duration(milliseconds: 200) : Duration.zero,
      curve: Curves.easeOut,
      child: child,
    ),
  );
}

/// Rebuilds [builder] whenever the player emits an event, always reading the
/// live [VideoPlayerValue] — so it keeps tracking after a quality switch swaps
/// the underlying player.
class _PlayerListenable extends StatefulWidget {
  final BetterPlayerController controller;
  final Widget Function(BuildContext, VideoPlayerValue) builder;

  const _PlayerListenable({required this.controller, required this.builder});

  @override
  State<_PlayerListenable> createState() => _PlayerListenableState();
}

class _PlayerListenableState extends State<_PlayerListenable> {
  late final void Function(BetterPlayerEvent) _listener;

  @override
  void initState() {
    super.initState();
    _listener = (_) {
      if (mounted) setState(() {});
    };
    widget.controller.addEventsListener(_listener);
  }

  @override
  void dispose() {
    widget.controller.removeEventsListener(_listener);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _valueOf(widget.controller));
}

String _playbackLabel(BuildContext context, {required bool playing, required bool finished}) {
  final l10n = L10n.of(context);
  if (finished) return l10n.replay;
  return playing ? l10n.pause : l10n.play;
}

/// Also there while the video is stopped, even if not [shown]: nothing else tells to play it. The loading shows without
/// the button too.
class _PlayPauseButton extends StatefulWidget {
  final BetterPlayerController controller;
  final bool shown;

  const _PlayPauseButton({required this.controller, required this.shown});

  @override
  State<_PlayPauseButton> createState() => _PlayPauseButtonState();
}

class _PlayPauseButtonState extends State<_PlayPauseButton> {
  late final void Function(BetterPlayerEvent) _listener;
  bool _playing = false;
  bool _completed = false;
  bool _buffering = false;

  @override
  void initState() {
    super.initState();
    _playing = widget.controller.isPlaying() ?? false;
    _buffering = widget.controller.isBuffering() ?? false;
    _listener = (event) {
      if (!mounted) return;
      switch (event.betterPlayerEventType) {
        case BetterPlayerEventType.play:
          setState(() {
            _playing = true;
            _completed = false;
          });
          break;
        case BetterPlayerEventType.pause:
          setState(() => _playing = false);
          break;
        case BetterPlayerEventType.seekTo:
          setState(() => _completed = false);
          break;
        case BetterPlayerEventType.finished:
          setState(() {
            _playing = false;
            _completed = true;
          });
          break;
        case BetterPlayerEventType.bufferingStart:
          setState(() => _buffering = true);
          break;
        case BetterPlayerEventType.bufferingEnd:
          setState(() => _buffering = false);
          break;
        case BetterPlayerEventType.progress:
          setState(() {
            _playing = widget.controller.isPlaying() ?? _playing;
            _buffering = widget.controller.isBuffering() ?? _buffering;
          });
          break;
        default:
          break;
      }
    };
    widget.controller.addEventsListener(_listener);
  }

  @override
  void dispose() {
    widget.controller.removeEventsListener(_listener);
    super.dispose();
  }

  void _onTap() {
    final playing = widget.controller.isPlaying() ?? false;
    if (_completed) widget.controller.seekTo(Duration.zero);
    playing ? widget.controller.pause() : widget.controller.play();
    // Without waiting for the player to confirm
    setState(() {
      _playing = !playing;
      _completed = false;
    });
  }

  Widget _symbol() {
    if (_buffering) return const VideoSpinner(color: Colors.black);
    if (_completed) return const Icon(Icons.replay_rounded, color: Colors.black, size: 32);
    return PlayPauseGlyph(playing: _playing, size: _playSize * _glyphScale);
  }

  @override
  Widget build(BuildContext context) {
    final shown = widget.shown || !_playing;
    return Stack(
      alignment: Alignment.center,
      children: [
        _WhenShown(shown: shown, child: _button(context)),
        if (_buffering) IgnorePointer(child: _WhenShown(shown: !shown, child: const VideoSpinner())),
      ],
    );
  }

  Widget _button(BuildContext context) => Semantics(
    button: true,
    label: _playbackLabel(context, playing: _playing, finished: _completed),
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _onTap,
      child: _Disc(
        size: _playSize,
        color: Colors.white,
        child: PlaySymbolSwitcher(child: _symbol()),
      ),
    ),
  );
}

/// Keeps the symbol of a button readable on any picture. Blurred shadows are too slow: they made the tabs of posts lag.
class _Disc extends StatelessWidget {
  final double size;
  final Color color;
  final Widget? child;

  const _Disc({required this.size, this.color = _glassColor, this.child});

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    child: child,
  );
}

const _playSize = 56.0;

/// The size of the play symbol in its disc.
const _glyphScale = 0.78;

/// The loading of a video.
class VideoSpinner extends StatelessWidget {
  final Color color;

  const VideoSpinner({super.key, this.color = Colors.white});

  @override
  Widget build(BuildContext context) =>
      SizedBox.square(dimension: 32, child: CircularProgressIndicator(color: color, strokeWidth: 3));
}

String _formatTime(Duration time) {
  final hours = time.inHours;
  final minutes = '${time.inMinutes.remainder(60)}';
  final seconds = '${time.inSeconds.remainder(60)}'.padLeft(2, '0');
  return hours > 0 ? '$hours:${minutes.padLeft(2, '0')}:$seconds' : '$minutes:$seconds';
}

class VideoTime extends StatelessWidget {
  final String text;

  VideoTime(Duration time, {super.key, Duration? outOf}) : text = [time, ?outOf].map(_formatTime).join(' / ');

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
    decoration: BoxDecoration(color: _glassColor, borderRadius: BorderRadius.circular(4)),
    child: Text(
      text,
      style: const TextStyle(
        color: Colors.white,
        fontSize: 12,
        fontWeight: FontWeight.w500,
        fontFeatures: [FontFeature.tabularFigures()],
      ),
    ),
  );
}

/// How much of the video plays with its time shown, before it hides with the other controls.
const _timeShownAtStart = Duration(seconds: 5);

/// The line on the bottom edge of the video, moved by a swipe on it or just above, with the time.
/// A tap there goes to the video.
class _ProgressBar extends StatefulWidget {
  final BetterPlayerController controller;
  final bool controlsShown;

  const _ProgressBar({required this.controller, required this.controlsShown});

  @override
  State<_ProgressBar> createState() => _ProgressBarState();
}

class _ProgressBarState extends State<_ProgressBar> with SingleTickerProviderStateMixin {
  late final void Function(BetterPlayerEvent) _listener;
  late final _ticker = createTicker(_onTick);

  Duration _base = Duration.zero; // player position at the last sync
  Duration _baseElapsed = Duration.zero; // ticker time at that sync
  Duration _elapsed = Duration.zero; // latest ticker time
  Duration _duration = Duration.zero;
  Duration _buffer = Duration.zero;
  double _rate = 1.0;
  bool _playing = false;
  bool _buffering = false;
  double? _dragFraction;

  @override
  void initState() {
    super.initState();
    _sync();
    _listener = (_) {
      if (mounted) setState(_sync);
    };
    widget.controller.addEventsListener(_listener);
  }

  // The player only samples position ~every 300ms; interpolate between samples
  // off the ticker so the played bar advances smoothly at ~60fps.
  void _onTick(Duration elapsed) {
    _elapsed = elapsed;
    if (_dragFraction == null && mounted) {
      setState(() {});
    }
  }

  void _sync() {
    final value = _valueOf(widget.controller);
    _duration = value.duration ?? Duration.zero;
    _buffer = value.buffered.isNotEmpty ? value.buffered.last.end : Duration.zero;
    _rate = value.speed <= 0 ? 1.0 : value.speed;
    _playing = value.isPlaying;
    _buffering = value.isBuffering;
    _runTicker(_playing && !_buffering);
    // Re-anchor interpolation to the real position (unless the user is dragging).
    if (_dragFraction == null) {
      _base = value.position;
      _baseElapsed = _elapsed;
    }
  }

  /// Runs the ticker only while the video moves, as each tick draws a frame.
  void _runTicker(bool moving) {
    if (moving == _ticker.isActive) return;
    moving ? _ticker.start() : _ticker.stop();
    _elapsed = _baseElapsed = Duration.zero;
  }

  @override
  void dispose() {
    _ticker.dispose();
    widget.controller.removeEventsListener(_listener);
    super.dispose();
  }

  Duration get _livePosition {
    if (!_playing || _buffering) return _base;
    var p = _base + (_elapsed - _baseElapsed) * _rate;
    if (p < Duration.zero) p = Duration.zero;
    if (_duration > Duration.zero && p > _duration) p = _duration;
    return p;
  }

  double _fraction(Duration d) {
    final total = _duration.inMilliseconds;
    return total == 0 ? 0.0 : (d.inMilliseconds / total).clamp(0.0, 1.0);
  }

  double get _playedFraction => _dragFraction ?? _fraction(_livePosition);

  void _commitSeek() {
    final f = _dragFraction;
    if (f != null) {
      final target = _duration * f;
      widget.controller.seekTo(target);
      _base = target; // hold the bar at the seeked spot until the next sample
      _baseElapsed = _elapsed;
    }
    setState(() => _dragFraction = null);
  }

  /// Moves from where the video is, wherever the finger landed.
  void _onDrag(DragUpdateDetails details) {
    final width = context.size?.width ?? 0;
    if (width == 0 || _duration == Duration.zero) return;
    setState(() => _dragFraction = (_playedFraction + details.delta.dx / width).clamp(0.0, 1.0));
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.translucent,
    onHorizontalDragUpdate: _onDrag,
    onHorizontalDragEnd: (_) => _commitSeek(),
    onHorizontalDragCancel: () => setState(() => _dragFraction = null),
    child: SizedBox(
      height: 44,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(left: 0, right: 0, bottom: 0, child: IgnorePointer(child: _line())),
          if (_duration > Duration.zero)
            Positioned(
              left: 10,
              bottom: 10,
              child: IgnorePointer(
                child: _WhenShown(shown: _timeShown, child: _time()),
              ),
            ),
        ],
      ),
    ),
  );

  bool get _timeShown => widget.controlsShown || _dragFraction != null || _livePosition < _timeShownAtStart;

  Widget _time() => switch (_dragFraction) {
    final fraction? => VideoTime(_duration * fraction, outOf: _duration),
    null => VideoTime(_duration - _livePosition),
  };

  Widget _line() {
    Widget part(double fraction, Color color) => FractionallySizedBox(
      alignment: Alignment.centerLeft,
      widthFactor: fraction,
      child: ColoredBox(color: color),
    );

    return SizedBox(
      height: _dragFraction == null ? 3 : 6,
      child: Stack(
        fit: StackFit.expand,
        alignment: Alignment.centerLeft,
        children: [
          part(1, Colors.white24),
          part(_fraction(_buffer), Colors.white38),
          part(_playedFraction, Theme.of(context).colorScheme.primary),
        ],
      ),
    );
  }
}

final _videoButtonStyle = IconButton.styleFrom(
  foregroundColor: Colors.white,
  iconSize: 18,
  fixedSize: const Size(40, 40),
  minimumSize: Size.zero,
  padding: EdgeInsets.zero,
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
).copyWith(
  backgroundBuilder: (_, _, child) => Stack(alignment: Alignment.center, children: [const _Disc(size: 30), ?child]),
);

class _MuteButton extends StatelessWidget {
  final BetterPlayerController controller;

  const _MuteButton({required this.controller});

  @override
  Widget build(BuildContext context) {
    return _PlayerListenable(
      controller: controller,
      builder: (context, value) {
        final muted = value.volume <= 0;
        return IconButton(
          style: _videoButtonStyle,
          icon: Icon(
            muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
            semanticLabel: muted ? L10n.of(context).unmute : L10n.of(context).mute,
          ),
          onPressed: () => controller.setVolume(muted ? 1.0 : 0.0),
        );
      },
    );
  }
}

class _FullscreenButton extends StatelessWidget {
  final BetterPlayerController controller;

  const _FullscreenButton({required this.controller});

  @override
  Widget build(BuildContext context) {
    return _PlayerListenable(
      controller: controller,
      builder: (context, _) => IconButton(
        style: _videoButtonStyle,
        icon: Icon(
          controller.isFullScreen ? Icons.fullscreen_exit_rounded : Icons.fullscreen_rounded,
          semanticLabel: controller.isFullScreen ? L10n.of(context).exit_full_screen : L10n.of(context).full_screen,
        ),
        onPressed: controller.toggleFullScreen,
      ),
    );
  }
}

class _MoreButton extends StatefulWidget {
  final BetterPlayerController controller;
  final String username;
  final List<TweetVideoQuality> qualities;
  final String? downloadUrl;

  const _MoreButton({
    required this.controller,
    required this.username,
    required this.qualities,
    required this.downloadUrl,
  });

  @override
  State<_MoreButton> createState() => _MoreButtonState();
}

class _MoreButtonState extends State<_MoreButton> {
  bool _subtitlesEnabled = false;

  bool get _hasSubtitles =>
      widget.controller.betterPlayerSubtitlesSourceList.any((s) => s.type != BetterPlayerSubtitlesSourceType.none);

  void _toggleSubtitles() {
    final list = widget.controller.betterPlayerSubtitlesSourceList;
    BetterPlayerSubtitlesSource? target;
    for (final source in list) {
      final isNone = source.type == BetterPlayerSubtitlesSourceType.none;
      if (_subtitlesEnabled ? isNone : !isNone) {
        target = source;
        break;
      }
    }
    if (target != null) widget.controller.setupSubtitleSource(target);
    setState(() => _subtitlesEnabled = !_subtitlesEnabled);
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      style: _videoButtonStyle,
      icon: Icon(Icons.more_horiz_rounded, semanticLabel: L10n.of(context).more_options),
      onPressed: () => _openMenu(context),
    );
  }

  Future<void> _openMenu(BuildContext context) async {
    await showPlayerSheet<void>(
      context,
      widget.controller,
      (sheetContext) => ListSheet(
        children: [
          ListTile(
            leading: const Icon(Icons.speed_rounded),
            title: Text(L10n.of(sheetContext).playback_speed),
            trailing: _SheetValue(_speedLabel(_valueOf(widget.controller).speed)),
            onTap: () {
              Navigator.of(sheetContext).pop();
              _openSpeedSheet(context, widget.controller);
            },
          ),
          if (widget.qualities.length > 1)
            ListTile(
              leading: const Icon(Icons.high_quality_outlined),
              title: Text(L10n.of(sheetContext).quality),
              trailing: _SheetValue(_qualityOf(widget.controller, widget.qualities)?.label ?? ''),
              onTap: () {
                Navigator.of(sheetContext).pop();
                _openQualitySheet(context, widget.controller, widget.qualities);
              },
            ),
          if (_hasSubtitles)
            ListTile(
              leading: Icon(_subtitlesEnabled ? Icons.closed_caption : Icons.closed_caption_off),
              title: Text(L10n.of(sheetContext).subtitles),
              trailing: _subtitlesEnabled ? const Icon(Icons.check) : null,
              onTap: () {
                Navigator.of(sheetContext).pop();
                _toggleSubtitles();
              },
            ),
          ListTile(
            leading: const Icon(Icons.download_rounded),
            title: Text(L10n.of(sheetContext).download),
            onTap: () {
              Navigator.of(sheetContext).pop();
              downloadTweetVideo(
                context,
                widget.username,
                downloadUrlFor(widget.controller.betterPlayerDataSource?.url, widget.qualities, widget.downloadUrl),
              );
            },
          ),
        ],
      ),
    );
  }
}

bool isLandscapeVideo(BetterPlayerController controller) =>
    (controller.videoPlayerController?.value.aspectRatio ?? 1.0) >= 1.0;

Future<T?> showPlayerSheet<T>(BuildContext context, BetterPlayerController controller, WidgetBuilder builder) {
  // Fullscreen turns a landscape video inside a portrait screen, so sheets must turn with it.
  if (!(controller.isFullScreen && isLandscapeVideo(controller))) {
    return showListSheet<T>(context, builder, useRootNavigator: true);
  }
  return showGeneralDialog<T>(
    context: context,
    useRootNavigator: true,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: Theme.of(context).bottomSheetTheme.modalBarrierColor!,
    transitionDuration: const Duration(milliseconds: 200),
    pageBuilder: (sheetContext, _, _) => RotatedBox(
      quarterTurns: 1,
      child: Align(
        alignment: Alignment.bottomCenter,
        child: LayoutBuilder(
          builder: (_, constraints) => ConstrainedBox(
            constraints: BoxConstraints(maxWidth: 480, maxHeight: constraints.maxHeight * 0.9),
            child: Material(
              color: Theme.of(sheetContext).bottomSheetTheme.backgroundColor,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
              clipBehavior: Clip.antiAlias,
              child: ScrollConfiguration(
                behavior: ScrollConfiguration.of(sheetContext).copyWith(overscroll: false),
                child: MediaQuery.removePadding(
                  context: sheetContext,
                  removeTop: true,
                  removeBottom: true,
                  child: Padding(padding: const EdgeInsets.only(top: 16, bottom: 8), child: listSheetTiles(builder)),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

TweetVideoQuality? _qualityOf(BetterPlayerController controller, List<TweetVideoQuality> qualities) =>
    qualities.firstWhereOrNull((quality) => quality.url == controller.betterPlayerDataSource?.url);

String _speedLabel(double speed) => '${speed.toString().replaceAll(RegExp(r'\.0$'), '')}×';

/// The current choice, at the end of a row of the menu.
class _SheetValue extends StatelessWidget {
  final String value;

  const _SheetValue(this.value);

  @override
  Widget build(BuildContext context) =>
      Text(value, style: TextStyle(fontSize: 14, color: Theme.of(context).colorScheme.onSurfaceVariant));
}

const _kSpeeds = [0.25, 0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0];

Future<void> _openSpeedSheet(BuildContext context, BetterPlayerController controller) async {
  final current = _valueOf(controller).speed;
  final chosen = await showPlayerSheet<double>(
    context,
    controller,
    (context) => ListSheetChoices(
      title: L10n.of(context).playback_speed,
      choices: {for (final speed in _kSpeeds.reversed) speed: _speedLabel(speed)},
      selected: _kSpeeds.firstWhereOrNull((speed) => (speed - current).abs() < 0.01),
    ),
  );
  if (chosen != null) {
    await controller.setSpeed(chosen);
  }
}

Future<void> _openQualitySheet(
  BuildContext context,
  BetterPlayerController controller,
  List<TweetVideoQuality> qualities,
) async {
  final chosen = await showPlayerSheet<TweetVideoQuality>(
    context,
    controller,
    (context) => ListSheetChoices(
      title: L10n.of(context).quality,
      choices: {for (final quality in qualities) quality: quality.label},
      selected: _qualityOf(controller, qualities),
    ),
  );
  if (chosen == null || chosen.url == controller.betterPlayerDataSource?.url) {
    return;
  }
  // setResolution preserves position and play/pause state but re-inits the data
  // source without re-applying volume, so a muted video would come back audible.
  final volume = _valueOf(controller).volume;
  await controller.setResolution(chosen.url);
  await controller.setVolume(volume);
}

String videoFileName(String username, Uri videoUri) => '$username-${path.basename(videoUri.path)}';

Future<void> downloadTweetVideo(BuildContext context, String username, String? downloadUrl) async {
  if (downloadUrl == null) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(L10n.current.download_media_no_url)));
    return;
  }

  final videoUri = Uri.parse(downloadUrl);
  final fileName = videoFileName(username, videoUri);

  await downloadUriToPickedFile(
    context,
    videoUri,
    fileName,
    prefs: PrefService.of(context),
    onStart: () {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(L10n.of(context).downloading_media)));
    },
    onSuccess: () {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(L10n.of(context).successfully_saved_the_media)));
    },
  );
}

/// A small "GIF" label, shown over a GIF that is displayed statically (not
/// animating — e.g. a grid cell the playback gate didn't grant, or a GIF whose
/// hardware decoder couldn't be allocated) so it's clear it's an animated GIF.
class GifBadge extends StatelessWidget {
  const GifBadge({super.key});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(color: _glassColor, borderRadius: BorderRadius.circular(8)),
    child: const Text(
      'GIF',
      style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w500),
    ),
  );
}

/// The play button over the poster of a video. Without [onPressed], a tap goes to what is behind it.
class PosterPlayButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final double size;

  const PosterPlayButton({super.key, this.onPressed, this.size = _playSize});

  @override
  Widget build(BuildContext context) {
    final icon = _Disc(
      size: size,
      color: Colors.white,
      child: PlayPauseGlyph(playing: false, size: size * _glyphScale),
    );
    if (onPressed == null) return Center(child: icon);
    return Center(
      child: Semantics(
        button: true,
        label: L10n.of(context).play,
        child: GestureDetector(onTap: onPressed, child: icon),
      ),
    );
  }
}
