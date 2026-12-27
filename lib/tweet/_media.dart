import 'dart:math' as math;

import 'package:async_button_builder/async_button_builder.dart';
import 'package:dart_twitter_api/twitter_api.dart';
import 'package:extended_image/extended_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/tweet/tweet_context_scope.dart';
import 'package:quax/ui/sensitive_notice.dart';
import 'package:quax/constants.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/tweet/attachment_block.dart';
import 'package:quax/tweet/_photo.dart';
import 'package:quax/tweet/_video.dart';
import 'package:quax/tweet/_video_controls.dart';
import 'package:quax/tweet/tweet_action_display.dart';
import 'package:quax/tweet/tweet_actions.dart';
import 'package:quax/ui/errors.dart';
import 'package:quax/utils/downloads.dart';
import 'package:path/path.dart' as path;
import 'package:pref/pref.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

class _TweetMediaItem extends StatefulWidget {
  final int index;
  final int mediaIndex;
  final int total;
  final Media media;
  final String username;
  final String? tweetId;

  const _TweetMediaItem(
      {required this.index,
      required this.mediaIndex,
      required this.total,
      required this.media,
      required this.username,
      this.tweetId});

  @override
  State<_TweetMediaItem> createState() => _TweetMediaItemState();
}

class _TweetMediaItemState extends State<_TweetMediaItem> {
  bool _showMedia = false;

  @override
  void initState() {
    super.initState();

    var disableAutoload = PrefService.of(context, listen: false).get<bool>(optionMediaDisableAutoload) ?? false;
    if (disableAutoload) {
      // If the image is cached already, show the media
      cachedImageExists(widget.media.mediaUrlHttps!).then((value) {
        if (mounted) {
          setState(() {
            _showMedia = value;
          });
        }
      });
    } else {
      setState(() {
        _showMedia = true;
      });
    }
  }

  String getMediaType(String? type) {
    switch (type) {
      case 'animated_gif':
        return 'GIF';
      case 'photo':
        return 'photo';
      case 'video':
        return 'video';
      default:
        return 'media';
    }
  }

  @override
  Widget build(BuildContext context) {
    var prefs = PrefService.of(context, listen: false);
    var size = prefs.get(optionImageQuality);

    Widget media;

    var item = widget.media;

    if (_showMedia) {
      media = _TweetMediaThing(
          item: item,
          username: widget.username,
          size: size,
          pullToClose: false,
          inPageView: false,
          tweetId: widget.tweetId,
          mediaIndex: widget.mediaIndex);
    } else {
      media = GestureDetector(
        child: ColoredBox(
          color: Theme.of(context).colorScheme.surfaceContainerHigh,
          child: Center(
            child: Text(
              L10n.of(context).tap_to_show_getMediaType_item_type(getMediaType(item.type)),
            ),
          ),
        ),
        onTap: () => setState(() {
          _showMedia = true;
        }),
      );
    }

    // If there's only one item in this media collection, don't show the page counter
    if (widget.total == 1) {
      return media;
    }

    return Stack(
      children: [
        Center(child: media),
        // The buttons of a video are at the top right
        Align(
          alignment: item.type == 'video' ? Alignment.topLeft : Alignment.topRight,
          child: Container(
            margin: const EdgeInsets.all(8),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(12)),
            child: Text(
              '${widget.index} / ${widget.total}',
              style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
        )
      ],
    );
  }
}

class TweetMedia extends StatefulWidget {
  final bool? sensitive;
  final List<Media> media;
  final String username;
  final int initialMediaIndex;
  // Used (with the media index) to cache/reuse video controllers across screens.
  final String? tweetId;
  final EdgeInsetsGeometry margin;
  final BorderRadius borderRadius;
  final ValueChanged<int>? onPageChanged;

  /// What the user goes through full screen, when it is more than [media]. It holds the same objects as [media].
  final List<Media>? fullScreenMedia;

  const TweetMedia(
      {super.key,
      required this.sensitive,
      required this.media,
      required this.username,
      this.initialMediaIndex = 0,
      this.tweetId,
      this.margin = attachmentMargin,
      this.borderRadius = cardRadius,
      this.onPageChanged,
      this.fullScreenMedia});

  @override
  State<TweetMedia> createState() => _TweetMediaState();
}

class _TweetMediaState extends State<TweetMedia> {
  late final PageController _controller;

  @override
  void initState() {
    super.initState();
    _controller = PageController(initialPage: widget.initialMediaIndex);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    var largestAspectRatio =
    widget.media.map((e) => ((e.sizes!.large!.w) ?? 1) / ((e.sizes!.large!.h) ?? 1)).reduce(math.min);

    return Consumer<TweetContextState>(builder: (context, model, child) {
      if (model.hideSensitive && (widget.sensitive ?? false)) {
        return SensitiveNotice(details: L10n.of(context).possibly_sensitive_tweet, margin: widget.margin);
      }

      return Container(
        margin: widget.margin,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: widget.borderRadius,
          color: AttachmentBlock.isIn(context) ? colors.surfaceContainerHigh : colors.surfaceContainerLow,
        ),
        child: AspectRatio(
          aspectRatio: largestAspectRatio,
          child: PageView.builder(
            controller: _controller,
            scrollDirection: Axis.horizontal,
            onPageChanged: widget.onPageChanged,
            itemCount: widget.media.length,
            itemBuilder: (context, index) {
              var item = widget.media[index];
              final fullScreenMedia = widget.fullScreenMedia ?? widget.media;

              // A video has its own tap controls and must never open the
              // fullscreen media viewer. Photos and GIFs still open it.
              final isVideo = item.type == 'video';

              final tile = GestureDetector(
                onTap: isVideo
                    ? null
                    : () => Navigator.push(
                        context,
                        MediaViewRoute(
                            builder: (context) => TweetMediaView(
                                initialIndex: fullScreenMedia.indexOf(item),
                                media: fullScreenMedia,
                                username: widget.username,
                                tweetId: widget.tweetId))),
                child: _TweetMediaItem(
                    media: item,
                    index: index + 1,
                    mediaIndex: index,
                    total: widget.media.length,
                    username: widget.username,
                    tweetId: widget.tweetId),
              );
              return isVideo ? tile : Semantics(button: true, label: L10n.of(context).image, child: tile);
            },
          ),
        ),
      );
    });
  }
}

/// Opens a [TweetMediaView].
class MediaViewRoute extends MaterialPageRoute<void> {
  MediaViewRoute({required super.builder});
}

class TweetMediaView extends StatefulWidget {
  final int initialIndex;
  final List<Media> media;
  final String username;
  final bool tweetMedia;  // True if the media comes from a tweet
  final String? tweetId;

  const TweetMediaView(
      {super.key,
      required this.initialIndex,
      required this.media,
      required this.username,
      this.tweetMedia = true,
      this.tweetId});

  @override
  State<TweetMediaView> createState() => _TweetMediaViewState();
}

Media createMediaFromUrl(String? url) {
  Media media = Media();
  if (url != null) {
    media.url = url;
    media.mediaUrlHttps = url;
    media.displayUrl = url;
    media.expandedUrl = url;
    media.type = 'photo';
  }
  return media;
}

String _originalMediaUrl(Media media, {required bool tweetMedia}) =>
    (tweetMedia ? '${media.mediaUrlHttps}:orig' : media.mediaUrlHttps) ?? '';

Future<void> downloadTweetMedia(BuildContext context, Media media, String username, {bool tweetMedia = true}) async {
  if (_isVideo(media)) {
    var urls = await TweetVideoMetadata.fromMedia(media).streamUrlsBuilder();
    if (context.mounted) {
      await downloadTweetVideo(context, username, urls.downloadUrl);
    }
    return;
  }

  var fileName = _photoFileName(username, media);
  var uri = Uri.parse(_originalMediaUrl(media, tweetMedia: tweetMedia));

  await downloadUriToPickedFile(
    context,
    uri,
    fileName,
    prefs: PrefService.of(context, listen: false),
    onStart: () {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(L10n.of(context).downloading_media),
      ));
    },
    onSuccess: () {
      ScaffoldMessenger.of(context).hideCurrentSnackBar(reason: SnackBarClosedReason.hide);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(L10n.of(context).successfully_saved_the_media),
      ));
    },
  );
}

String _photoFileName(String username, Media media) => '$username-${path.basename(media.mediaUrlHttps!)}';

bool _isVideo(Media media) => media.type == 'animated_gif' || media.type == 'video';

Future<MediaDownload?> _mediaDownload(Media media, String username) async {
  if (!_isVideo(media)) {
    return MediaDownload(Uri.parse(_originalMediaUrl(media, tweetMedia: true)), _photoFileName(username, media));
  }

  final downloadUrl = (await TweetVideoMetadata.fromMedia(media).streamUrlsBuilder()).downloadUrl;
  if (downloadUrl == null) {
    return null;
  }
  final uri = Uri.parse(downloadUrl);
  return MediaDownload(uri, videoFileName(username, uri));
}

Future<List<MediaDownload>> mediaDownloads(List<Media> media, String username) async =>
    (await Future.wait(media.map((m) => _mediaDownload(m, username)))).nonNulls.toList();

/// Saves every photo, video and GIF of a post into a single folder.
Future<void> downloadAllTweetMedia(BuildContext context, List<Media> media, String username) async {
  final messenger = ScaffoldMessenger.of(context);
  final l10n = L10n.of(context);

  try {
    final save = await pickBatchDestination(PrefService.of(context, listen: false));
    if (save == null) {
      return;
    }

    messenger.showSnackBar(SnackBar(content: Text(l10n.downloading_all_media)));
    final downloads = await mediaDownloads(media, username);
    final saved = await downloadAll(downloads, save);

    messenger.hideCurrentSnackBar(reason: SnackBarClosedReason.hide);
    messenger.showSnackBar(SnackBar(content: Text(l10n.saved_media_count(saved, media.length))));
  } catch (e) {
    if (context.mounted) {
      showSnackBar(context, icon: '🙊', message: e.toString());
    }
  }
}

class _TweetMediaViewState extends State<TweetMediaView> {
  late final _controller = ExtendedPageController(initialPage: widget.initialIndex);
  late Media _media;

  @override
  void initState() {
    super.initState();

    _media = widget.media[widget.initialIndex];
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        actions: [
          AsyncButtonBuilder(
            child: const Icon(Icons.download),
            builder: (context, child, callback, buttonState) {
              return IconButton(onPressed: callback, icon: Semantics(label: L10n.of(context).download, child: child));
            },
            onPressed: () => downloadTweetMedia(context, _media, widget.username, tweetMedia: widget.tweetMedia),
          ),
          if (widget.tweetMedia && widget.media.length > 1)
            AsyncButtonBuilder(
              child: Icon(tweetActionIcon(TweetAction.downloadAll)),
              builder: (context, child, callback, buttonState) {
                return IconButton(
                    onPressed: callback, icon: Semantics(label: L10n.of(context).download_all, child: child));
              },
              onPressed: () => downloadAllTweetMedia(context, widget.media, widget.username),
            ),
          AsyncButtonBuilder(
            showSuccess: false,
            builder: (context, child, callback, buttonState) {
              return IconButton(onPressed: callback, icon: Semantics(label: L10n.of(context).share, child: child));
            },
            onPressed: () async {
              var uri = Uri.parse(_originalMediaUrl(_media, tweetMedia: widget.tweetMedia));

              var fileBytes = await downloadFile(context, uri);

              SharePlus.instance.share(ShareParams(files: [XFile.fromData(fileBytes, mimeType: 'image/jpeg')]));
            },
            child: const Icon(Icons.ios_share),
          ),
        ],
      ),
      body: ExtendedImageGesturePageView.builder(
        scrollDirection: Axis.horizontal,
        itemCount: widget.media.length,
        itemBuilder: (BuildContext context, int index) {
          var item = widget.media[index];

          return _TweetMediaThing(
              item: item,
              username: widget.username,
              size: null,
              pullToClose: true,
              inPageView: true,
              tweetId: widget.tweetId,
              mediaIndex: index);
        },
        controller: _controller,
        onPageChanged: (index) => setState(() {
          _media = widget.media[index];
        }),
      ),
    );
  }
}

class _TweetMediaThing extends StatelessWidget {
  final Media item;
  final String username;
  final String? size;
  final bool pullToClose;
  final bool inPageView;
  final String? tweetId;
  final int mediaIndex;

  const _TweetMediaThing(
      {required this.item,
      required this.username,
      required this.size,
      required this.pullToClose,
      required this.inPageView,
      this.tweetId,
      this.mediaIndex = 0});

  @override
  Widget build(BuildContext context) {
    // The media of an article belong to no post, so their own id tells their players apart
    final (videoId, videoIndex) = tweetId == null ? (item.idStr, 0) : (tweetId, mediaIndex);
    Widget media;
    if (item.type == 'animated_gif') {
      media = TweetVideo(
          metadata: TweetVideoMetadata.fromMedia(item),
          loop: true,
          username: username,
          alwaysPlay: true,
          disableControls: true,
          tweetId: videoId,
          mediaIndex: videoIndex);
    } else if (item.type == 'video') {
      media = TweetVideo(
          metadata: TweetVideoMetadata.fromMedia(item),
          loop: false,
          username: username,
          tweetId: videoId,
          mediaIndex: videoIndex);
    } else if (item.type == 'photo') {
      media = TweetPhoto(
          size: size, uri: item.mediaUrlHttps!, fit: BoxFit.contain, pullToClose: pullToClose, inPageView: inPageView);
    } else {
      media = Text(L10n.of(context).unknown);
    }

    return media;
  }
}
