import 'dart:ui' as ui;
import 'dart:io' show Platform;
import 'package:auto_direction/auto_direction.dart';
import 'package:flutter_triple/flutter_triple.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:dart_twitter_api/twitter_api.dart';
import 'package:quax/client/client.dart';
import 'package:quax/community/community_screen.dart';
import 'package:quax/constants.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/profile/profile.dart';
import 'package:quax/saved/folder_picker.dart';
import 'package:quax/search/search.dart';
import 'package:quax/search/search_filters.dart';
import 'package:quax/saved/liked_tweet_model.dart';
import 'package:quax/tweet/_footer_button.dart';
import 'package:quax/tweet/_like_button.dart';
import 'package:quax/saved/saved_tweet_model.dart';
import 'package:quax/status.dart';
import 'package:quax/tweet/_expandable_tweet_text.dart';
import 'package:quax/tweet/_card.dart';
import 'package:quax/tweet/_media.dart';
import 'package:quax/tweet/_more_actions_sheet.dart';
import 'package:quax/tweet/tweet_action_display.dart';
import 'package:quax/tweet/tweet_actions.dart';
import 'package:quax/tweet/tweet_card_style.dart';
import 'package:quax/tweet/unavailable_tweet.dart';
import 'package:quax/article/article_widget.dart';
import 'package:quax/ui/app_theme.dart';
import 'package:quax/ui/errors.dart';
import 'package:quax/ui/link_style.dart';
import 'package:quax/utils/rich_text.dart';
import 'package:quax/utils/clipboard.dart';
import 'package:quax/utils/urls.dart';
import 'package:quax/utils/translation.dart';
import 'package:intl/intl.dart';
import 'package:quax/ui/locale_fallback.dart';
import 'package:pref/pref.dart';
import 'package:provider/provider.dart';
import 'package:quax/tweet/attachment_block.dart';
import 'package:quax/tweet/_community_note.dart';
import 'package:quax/tweet/_post_author.dart';
import 'package:quax/tweet/_post_banners.dart';
import 'package:share_plus/share_plus.dart';

class TweetTile extends StatefulWidget {
  final String? currentUsername;
  final TweetWithCard tweet;
  final bool isPinned;
  final bool isQuotedTweet;

  // Whether to draw a connector line above/below the avatar, linking this tile to the
  // previous/next tweet of the same thread.
  final bool threadConnectTop;
  final bool threadConnectBottom;

  final bool tweetOpened;
  final bool large;
  final bool articleLoading;
  final bool isBirdwatchQuote;
  final int initialMediaIndex;

  const TweetTile(
      {super.key,
      this.currentUsername,
      required this.tweet,
      this.isPinned = false,
      this.tweetOpened = false,
      this.large = false,
      this.articleLoading = false,
      this.isQuotedTweet = false,
      this.isBirdwatchQuote = false,
      this.threadConnectTop = false,
      this.threadConnectBottom = false,
      this.initialMediaIndex = 0});

  @override
  TweetTileState createState() => TweetTileState();
}

class TweetTileState extends State<TweetTile> {
  String? get currentUsername => widget.currentUsername;
  TweetWithCard get tweet => widget.tweet;
  bool get isPinned => widget.isPinned;
  bool get isQuotedTweet => widget.isQuotedTweet;
  bool get isBirdwatchQuote => widget.isBirdwatchQuote;

  TranslationStatus _translationStatus = TranslationStatus.original;

  List<RichTextPart> _originalParts = [];
  List<RichTextPart> _displayParts = [];
  List<RichTextPart> _translatedParts = [];

  bool _isInitialized = false;

  final GlobalKey _globalKey = GlobalKey(); // needed for "share tweet as image"

  late int _mediaIndex = widget.initialMediaIndex;

  @override
  void didUpdateWidget(TweetTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A list can give this tile another tweet when it reuses it
    if (oldWidget.tweet.idStr != widget.tweet.idStr) {
      _translationStatus = TranslationStatus.original;
      _translatedParts = [];
      _mediaIndex = widget.initialMediaIndex;
      _originalParts = _displayParts = _tweetParts();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    if (!_isInitialized) {
      _originalParts = _displayParts = _tweetParts();
      _isInitialized = true;
    }
  }

  List<RichTextPart> _tweetParts() {
    // An unavailable post is drawn as such, often without any text to prepare
    if (tweet.isTombstone ?? false) {
      return [];
    }

    // Get the text to display from the actual tweet, i.e. the retweet if there is one, otherwise we end up with "RT @" crap in our text
    var actualTweet = tweet.retweetedStatusWithCard ?? tweet;
    // get the longest tweet between legacy (still used most of the time) and noteText (mostly ny premium users?)
    var tweetTextFinal = actualTweet.noteText ?? actualTweet.fullText ?? actualTweet.text!;
    var entitiesFinal = actualTweet.noteEntities ?? actualTweet.entities;

    return _richText(tweetTextFinal, entitiesFinal);
  }

  /// Leaves out the link that the card of the post already shows.
  List<RichTextPart> _richText(String text, dynamic entities) {
    final card = (tweet.retweetedStatusWithCard ?? tweet).card;
    return buildRichText(
      context,
      text,
      entities,
      cardUrl: card?['url'] as String?,
      cardPreviewsLink: isLinkPreview(card?['name']),
    );
  }

  Future<void> onClickTranslate(BuildContext context, Locale locale) async {
    // If we've already translated this text before, use those results instead of translating again
    if (_translatedParts.isNotEmpty) {
      return setState(() {
        _displayParts = _translatedParts;
        _translationStatus = TranslationStatus.translated;
      });
    }

    setState(() {
      _translationStatus = TranslationStatus.translating;
    });

    var originalText = _originalParts.map((e) => e.toString()).toList();
    var res = await TranslationAPI.translate(locale, tweet.idStr!, originalText, tweet.lang ?? "");
    if (res.success) {
      if (!context.mounted) return;
      final translatedParts = _richText(res.body['result']['text'], res.body['result']['entities']);

      // We cache the translated parts in a property in case the user swaps back and forth
      return setState(() {
        _displayParts = translatedParts;
        _translatedParts = translatedParts;
        _translationStatus = TranslationStatus.translated;
      });
    } else {
      return showTranslationError(res.errorMessage ?? 'An unknown error occurred while translating');
    }
  }

  void showTranslationError(String message) {
    setState(() {
      _translationStatus = TranslationStatus.translationFailed;
    });

    showSnackBar(context, icon: '💥', message: message);
  }

  Future<void> onClickShowOriginal() async {
    setState(() {
      _displayParts = _originalParts;
      _translationStatus = TranslationStatus.original;
    });
  }

  bool _hasVisibleText() => _displayParts.any((part) => (part.plainText ?? part.entity!.toPlainText()).trim().isNotEmpty);

  void onClickOpenTweet(TweetWithCard tweet) {
    Navigator.pushNamed(context, routeStatus,
        arguments: StatusScreenArguments(
            id: tweet.idStr!, username: tweet.user!.screenName!, initialTweet: tweet));
  }

  void _openQuotes(TweetWithCard tweet) {
    Navigator.pushNamed(context, routeSearch,
        arguments: SearchArguments(SearchTab.top, filters: SearchFilters(quotedTweetId: tweet.idStr)));
  }

  /// Shows a one-time hint teaching the long-press-to-file gesture after the first save.
  void _maybeShowFolderHint(BuildContext context) {
    var prefs = PrefService.of(context, listen: false);
    if (prefs.get<bool>(optionSavedFolderHintShown) ?? false) {
      return;
    }

    prefs.set(optionSavedFolderHintShown, true);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(L10n.of(context).long_press_folder_hint)));
  }

  /// Shows a one-time notice, on the very first like, that likes never leave the device.
  void _maybeShowLikeToast(BuildContext context) {
    var prefs = PrefService.of(context, listen: false);
    if (prefs.get<bool>(optionLikedFirstToastShown) ?? false) {
      return;
    }

    prefs.set(optionLikedFirstToastShown, true);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(L10n.of(context).likes_stay_on_device_notice),
      duration: const Duration(seconds: 6),
    ));
  }

  Widget _footerButton(IconData icon, String name, {String? label, Color? color, VoidCallback? onPressed}) =>
      FooterButton(
        icon: Icon(icon, size: postActionIconSize, color: color, semanticLabel: name),
        label: label,
        color: color,
        onPressed: onPressed,
      );

  Widget _buildTranslateButton(Locale locale) {
    final l10n = L10n.of(context);
    Widget translate(Color color) => _footerButton(
      Icons.translate,
      l10n.translate,
      color: color,
      onPressed: () => onClickTranslate(context, locale),
    );
    return switch (_translationStatus) {
      TranslationStatus.original => translate(buttonsColor(context)),
      TranslationStatus.translating => const FooterButton(
        icon: SizedBox.square(dimension: postActionIconSize, child: CircularProgressIndicator(strokeWidth: 2)),
      ),
      TranslationStatus.translationFailed => translate(Theme.of(context).colorScheme.error),
      TranslationStatus.translated => _footerButton(
        Icons.translate,
        l10n.show_original,
        color: Theme.of(context).colorScheme.primary,
        onPressed: onClickShowOriginal,
      ),
    };
  }

  TweetActionsConfig get _actionsConfig =>
      parseTweetActions(PrefService.of(context).get<String>(optionTweetActions));

  /// Opens the actions left out of the bar.
  Widget? _buildMoreButton(_PostData data) {
    final actions = _actionsConfig.disabled.where(data.isAvailable).toList();
    if (actions.isEmpty) return null;
    return FooterButton(
      icon: Icon(Icons.more_horiz, size: 20, color: buttonsColor(context), semanticLabel: L10n.of(context).more),
      padding: const EdgeInsetsDirectional.only(start: 12, top: 2, bottom: 2),
      onPressed: () => _showMoreActions(data, actions),
    );
  }

  Widget _buildFooterBar(_PostData data) {
    final actions = _actionsConfig.enabled.where(data.isAvailable);

    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: LayoutBuilder(
        builder: (context, box) => FittedBox(
          // Shrinks the buttons rather than push the last ones off the screen
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: box.maxWidth),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: actions.map((a) => _buildFooterAction(a, data)).toList(),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFooterAction(TweetAction action, _PostData data) {
    final color = buttonsColor(context);
    final icon = tweetActionIcon(action);
    final label = tweetActionLabel(context, action);

    return switch (action) {
      TweetAction.reply || TweetAction.retweet || TweetAction.views =>
        _footerButton(icon, label, label: data.count(action), color: color, onPressed: _actionCallback(action, data)),
      TweetAction.like => _buildLikeButton(data),
      TweetAction.bookmark => _buildBookmarkButton(data.tweet),
      TweetAction.translate => _buildTranslateButton(data.locale),
      _ => _footerButton(icon, label, color: color, onPressed: _actionCallback(action, data)),
    };
  }

  VoidCallback? _actionCallback(TweetAction action, _PostData data) => switch (action) {
        TweetAction.reply => () => onClickOpenTweet(data.tweet),
        TweetAction.retweet => () => _openQuotes(data.tweet),
        TweetAction.views => null,
        TweetAction.like => () => _toggleLike(data.tweet),
        TweetAction.bookmark => () => _toggleSave(data.tweet),
        TweetAction.share => () => _showShareSheet(data),
        TweetAction.translate => () => _translationStatus == TranslationStatus.translated
            ? onClickShowOriginal()
            : onClickTranslate(context, data.locale),
        TweetAction.copyLink => () => copyToClipboard(context, data.link, L10n.of(context).link_copied),
        TweetAction.copyText => () => copyToClipboard(context, data.tweetText, L10n.of(context).text_copied),
        TweetAction.download => () => _downloadCurrentMedia(data.tweet),
        TweetAction.downloadAll => () => downloadAllTweetMedia(context, data.media, data.tweet.user!.screenName!),
      };

  /// Opens the community the post was posted in. Hidden in that community, where every post would show it.
  Widget? _communityBadge(String? communityId) {
    if (communityId == null) return null;
    final opened = ModalRoute.of(context)?.settings.arguments;
    if (opened is CommunityScreenArguments && opened.id == communityId) return null;

    return PostBanner(
      onTap: () => openCommunity(context, communityId),
      icon: Icons.groups,
      children: [TextSpan(text: L10n.of(context).community)],
    );
  }

  IconData _menuIcon(TweetAction action, TweetWithCard tweet) => switch (action) {
        TweetAction.like when context.read<LikedTweetModel>().isLiked(tweet.idStr!) => Icons.favorite,
        TweetAction.bookmark when context.read<SavedTweetModel>().isSaved(tweet.idStr!) => Icons.bookmark,
        _ => tweetActionIcon(action),
      };

  void _showMoreActions(_PostData data, List<TweetAction> actions) {
    showMoreActionsSheet(
        context,
        actions
            .map((a) => MoreActionsEntry(
                icon: _menuIcon(a, data.tweet),
                label: tweetActionLabel(context, a),
                count: data.count(a),
                onTap: _actionCallback(a, data)))
            .toList());
  }

  Widget _buildLikeButton(_PostData data) {
    final likedModel = context.read<LikedTweetModel>();
    return ScopedBuilder<LikedTweetModel, List<LikedTweet>>(store: likedModel, onState: (context, _) {
      var isLiked = likedModel.isLiked(data.tweet.idStr!);

      return LikeButton(
        isLiked: isLiked,
        label: data.count(TweetAction.like) ?? '',
        color: isLiked ? Theme.of(context).colorScheme.liked : buttonsColor(context),
        onPressed: () => _toggleLike(data.tweet),
      );
    });
  }

  Future<void> _toggleLike(TweetWithCard tweet) async {
    final likedModel = context.read<LikedTweetModel>();
    final isLiked = likedModel.isLiked(tweet.idStr!);
    if (isLiked) {
      await likedModel.unlikeTweet(tweet.idStr!);
    } else {
      await likedModel.likeTweet(tweet.idStr!, tweet.user?.idStr, tweet.toJson());
    }
    if (!isLiked && mounted) {
      _maybeShowLikeToast(context);
    }
  }

  Widget _buildBookmarkButton(TweetWithCard tweet) {
    final model = context.read<SavedTweetModel>();
    return ScopedBuilder<SavedTweetModel, List<SavedTweet>>(store: model, onState: (context, _) {
      var isSaved = model.isSaved(tweet.idStr!);
      final button = _footerButton(
        isSaved ? Icons.bookmark : Icons.bookmark_border,
        isSaved ? L10n.of(context).remove_from_saved : L10n.of(context).save,
        color: isSaved ? Theme.of(context).colorScheme.primary : buttonsColor(context),
        onPressed: () => _toggleSave(tweet),
      );

      return MergeSemantics(
        child: GestureDetector(
          onLongPress: () => showSaveToFolderSheet(context,
              tweetId: tweet.idStr!, userId: tweet.user?.idStr, content: tweet.toJson()),
          child: button,
        ),
      );
    });
  }

  Future<void> _toggleSave(TweetWithCard tweet) async {
    final model = context.read<SavedTweetModel>();
    final isSaved = model.isSaved(tweet.idStr!);
    if (isSaved) {
      await model.deleteSavedTweet(tweet.idStr!);
    } else {
      await model.saveTweet(tweet.idStr!, tweet.user?.idStr, tweet.toJson());
    }
    if (!mounted) {
      return;
    }
    setState(() {});
    if (!isSaved) {
      _maybeShowFolderHint(context);
    }
  }

  Future<void> _downloadCurrentMedia(TweetWithCard tweet) {
    final media = tweet.extendedEntities!.media!;
    return downloadTweetMedia(context, media[_mediaIndex.clamp(0, media.length - 1)], tweet.user!.screenName!);
  }

  void _showShareSheet(_PostData data) {
    createSheetButton(title, icon, onTap) => ListTile(
          onTap: onTap,
          leading: Icon(icon),
          title: Text(title),
        );

    showModalBottomSheet(
        context: context,
        builder: (context) {
          return SafeArea(
              child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!data.isArticle)
                createSheetButton(
                  L10n.of(context).share_tweet_content,
                  Icons.text_snippet,
                  () async {
                    SharePlus.instance.share(ShareParams(text: data.tweetText));
                    Navigator.pop(context);
                  },
                ),
              createSheetButton(
                  data.isArticle ? L10n.of(context).share_article_link : L10n.of(context).share_tweet_link, Icons.link,
                  () async {
                SharePlus.instance.share(ShareParams(text: data.link));
                Navigator.pop(context);
              }),
              if (!data.isArticle)
                createSheetButton(L10n.of(context).share_tweet_content_and_link, Icons.add_link, () async {
                  SharePlus.instance.share(ShareParams(text: '${data.tweetText}\n\n${data.link}'));
                  Navigator.pop(context);
                }),
              createSheetButton(
                  data.isArticle ? L10n.of(context).share_article_as_image : L10n.of(context).share_tweet_as_image,
                  Icons.screenshot, () async {
                Uint8List? imgBytes = await captureWidget();
                if (imgBytes != null) {
                  SharePlus.instance.share(ShareParams(files: [XFile.fromData(imgBytes, mimeType: 'image/png')]));
                }
                if (context.mounted) {
                  Navigator.pop(context);
                }
              }),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: Divider(
                  thickness: 1.0,
                ),
              ),
              createSheetButton(
                L10n.of(context).cancel,
                Icons.close,
                () => Navigator.pop(context),
              )
            ],
          ));
        });
  }

  Color buttonsColor(BuildContext c) => Theme.of(c).colorScheme.onSurfaceVariant;

  Future<Uint8List?> captureWidget() async {
    if (_globalKey.currentContext == null) {
      return null;
    }
    final RenderRepaintBoundary boundary = _globalKey.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final ui.Image image = await boundary.toImage(pixelRatio: 3.0);
    final ByteData? byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    if (byteData == null) {
      return null;
    }
    final Uint8List pngBytes = byteData.buffer.asUint8List();

    return pngBytes;
  }

  bool _hidesAuthor(TweetWithCard tweet) {
    // If the user is on a profile, all the shown tweets are from that profile, so it makes no sense to hide it
    final isTweetOnSameProfile = currentUsername != null && currentUsername == tweet.user?.screenName;
    return !isTweetOnSameProfile && PrefService.of(context, listen: false).get(optionNonConfirmationBiasMode);
  }

  void _openProfile(TweetWithCard tweet) {
    // If the tweet is by the currently-viewed profile, don't allow clicks as it doesn't make sense
    if (currentUsername != null && tweet.user!.screenName!.endsWith(currentUsername!)) {
      return;
    }
    Navigator.pushNamed(context, routeProfile,
        arguments: ProfileScreenArguments(tweet.user!.idStr, tweet.user!.screenName, null));
  }

  @override
  Widget build(BuildContext context) {
    final tweet = this.tweet.retweetedStatusWithCard ?? this.tweet;
    if (tweet.isTombstone ?? false) {
      return UnavailableTweetCard(reason: tweet.text);
    }

    final tweetText = tweet.fullText ?? tweet.text;
    if (tweetText == null) {
      return Text(L10n.of(context).the_tweet_did_not_contain_any_text_this_is_unexpected);
    }
    if (isBirdwatchQuote) {
      return CommunityNote(text: tweetText, parts: _displayParts);
    }

    final data = _PostData(
        tweet: tweet,
        tweetText: tweetText,
        shareBaseUrl: shareBaseUrlOf(PrefService.of(context, listen: false)),
        locale: _translationLocale(PrefService.of(context).get<String>(optionLocale)),
        numberFormat: NumberFormat.compact(locale: formattingLocale()),
        isArticle: tweet.article != null);
    return isQuotedTweet ? _buildQuoted(data) : _buildPost(data);
  }

  Widget _buildQuoted(_PostData data) {
    final tweet = data.tweet;
    final hideAuthor = _hidesAuthor(tweet);
    return AttachmentBlock(
      padding: const EdgeInsets.all(12),
      onTap: () => onClickOpenTweet(tweet),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AuthorAvatar(tweet: tweet, hidden: hideAuthor, size: _quotedAvatarSize),
              const SizedBox(width: 8),
              Expanded(child: AuthorLine(tweet: tweet, hidden: hideAuthor)),
            ],
          ),
          const SizedBox(height: 4),
          ..._buildContent(data),
        ],
      ),
    );
  }

  Widget _buildPost(_PostData data) {
    final theme = Theme.of(context);
    final tweet = data.tweet;
    final hideAuthor = _hidesAuthor(tweet);
    final avatar = Semantics(
      button: true,
      label: L10n.of(context).profile_picture,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _openProfile(tweet),
        child: AuthorAvatar(tweet: tweet, hidden: hideAuthor, size: postAvatarSize),
      ),
    );
    final header = Row(children: [
      Expanded(
        child: InkWell(
          onTap: () => _openProfile(tweet),
          child: AuthorLine(tweet: tweet, hidden: hideAuthor, handleBelow: widget.large),
        ),
      ),
      ?_buildMoreButton(data),
    ]);
    final content = _buildContent(data);

    return RepaintBoundary(
      key: _globalKey,
      child: Material(
        color: theme.colorScheme.surface,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ..._buildBanners(tweet),
            if (widget.large)
              _underAvatar(
                Row(children: [avatar, const SizedBox(width: postAvatarGap), Expanded(child: header)]),
                content,
              )
            else
              _besideAvatar(theme, avatar, [header, ...content]),
          ],
        ),
      ),
    );
  }

  /// The lines above a post, which say why it is there.
  List<Widget> _buildBanners(TweetWithCard tweet) => [
    if (this.tweet.retweetedStatusWithCard != null) RepostBanner(repost: this.tweet),
    if (!widget.threadConnectTop && tweet.inReplyToScreenName != null) ReplyBanner(reply: tweet),
    if (isPinned) PostBanner(icon: Icons.push_pin, children: [TextSpan(text: L10n.of(context).pinned_tweet)]),
    ?_communityBadge(tweet.communityId),
  ];

  /// What a post holds under the name of its author.
  List<Widget> _buildContent(_PostData data) {
    final tweet = data.tweet;
    final note = tweet.birdwatchQuotedStatus;
    final footerBar = isQuotedTweet ? null : _buildFooterBar(data);
    return [
      if (!data.isArticle && tweet.displayTextRange![1] != 0 && _hasVisibleText()) _buildText(data),
      if (tweet.isSubscriberPreview) _SubscriberPreviewNotice(screenName: tweet.user?.screenName ?? ''),
      if (data.hasMedia)
        TweetMedia(
          sensitive: tweet.possiblySensitive,
          media: data.media,
          username: tweet.user!.screenName!,
          initialMediaIndex: widget.initialMediaIndex,
          tweetId: tweet.idStr,
          onPageChanged: (index) => _mediaIndex = index,
        ),
      // don't display a nested quoted tweet if we are already building a quoted tweet
      if (!isQuotedTweet && (tweet.isQuoteStatus ?? false)) _Quote(tweet: tweet, currentUsername: currentUsername),
      TweetCard(tweet: tweet, card: tweet.card),
      if (note != null) TweetTile(tweet: note, isBirdwatchQuote: true),
      if (tweet.article case final article?)
        ArticleWidget(
          article: article,
          username: tweet.user?.screenName ?? '',
          expand: widget.tweetOpened,
          loading: widget.articleLoading,
          onTap: () => onClickOpenTweet(tweet),
          bottomBar: widget.tweetOpened ? footerBar : null,
        ),
      ?footerBar,
    ];
  }

  Widget _buildText(_PostData data) => Container(
    // Fill the width so both RTL and LTR text are displayed correctly
    width: double.infinity,
    padding: EdgeInsets.only(top: widget.large ? 10 : 2),
    child: DefaultTextStyle.merge(
      style: widget.large ? const TextStyle(fontSize: largePostTextSize, height: 1.4) : postTextStyle,
      child: AutoDirection(
        text: data.tweetText,
        child: ExpandableTweetText(
          textSpans: displayRichText(_displayParts, linkStyle(context)),
          onTap: () => !widget.tweetOpened ? onClickOpenTweet(data.tweet) : null,
          maxLines: widget.tweetOpened || PrefService.of(context).get(alwaysShowFullTweetContents) ? null : 8,
        ),
      ),
    ),
  );

  /// The layout of a large post, which takes the whole width.
  Widget _underAvatar(Widget header, List<Widget> children) => Padding(
    padding: const EdgeInsets.fromLTRB(postSideGap, postTopGap, postSideGap, 4),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [header, ...children]),
  );

  Widget _threadLine(ThemeData theme) => Container(width: _threadLineWidth, color: theme.colorScheme.outlineVariant);

  /// Lines everything up under the name, next to the avatar and to the line that joins the posts of a thread.
  Widget _besideAvatar(ThemeData theme, Widget avatar, List<Widget> children) {
    return Stack(
      children: [
        if (widget.threadConnectTop)
          PositionedDirectional(start: _threadLineX, top: 0, height: postTopGap, child: _threadLine(theme)),
        if (widget.threadConnectBottom)
          PositionedDirectional(start: _threadLineX, top: postTopGap, bottom: 0, child: _threadLine(theme)),
        PositionedDirectional(start: postSideGap, top: postTopGap, child: avatar),
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(postTextStart, postTopGap - 2, postSideGap, 4),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
        ),
      ],
    );
  }
}

const _quotedAvatarSize = 22.0;
const _threadLineWidth = 2.0;
const _threadLineX = postSideGap + (postAvatarSize - _threadLineWidth) / 2;

/// The language set in the app, which is the one posts are translated to.
Locale _translationLocale(String? preference) {
  final isSystemLocale = (preference ?? optionLocaleDefault) == optionLocaleDefault;
  final parts = (isSystemLocale ? Platform.localeName : preference!).split(RegExp(r'[-_]'));
  return Locale(parts[0], parts.elementAtOrNull(1));
}

/// The post that [tweet] quotes, or a notice when X does not show it.
class _Quote extends StatelessWidget {
  final TweetWithCard tweet;
  final String? currentUsername;

  const _Quote({required this.tweet, required this.currentUsername});

  @override
  Widget build(BuildContext context) {
    final quoted = tweet.quotedStatusWithCard;
    if (quoted != null && !(quoted.isTombstone ?? false)) {
      return TweetTile(tweet: quoted, currentUsername: currentUsername, isQuotedTweet: true);
    }
    final permalink = Uri.tryParse(tweet.quotedStatusPermalink?.expanded ?? '');
    return UnavailableTweetCard(
      reason: quoted?.text,
      screenName: permalink == null ? null : parsePostLink(permalink)?.screenName,
      id: tweet.quotedStatusIdStr,
      margin: attachmentMargin,
    );
  }
}

/// Says why a post reserved to the subscribers of its author stops short
class _SubscriberPreviewNotice extends StatelessWidget {
  final String screenName;

  const _SubscriberPreviewNotice({required this.screenName});

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).hintColor);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.only(top: 6),
      child: Row(children: [
        Icon(Icons.lock_outline, size: 14, color: style?.color),
        const SizedBox(width: 8),
        Flexible(child: Text(L10n.of(context).subscribers_only_post(screenName), style: style)),
      ]),
    );
  }
}

enum TranslationStatus { original, translating, translationFailed, translated }

class _PostData {
  final TweetWithCard tweet;
  final String tweetText;
  final String shareBaseUrl;
  final Locale locale;
  final NumberFormat numberFormat;
  final bool isArticle;

  const _PostData(
      {required this.tweet,
      required this.tweetText,
      required this.shareBaseUrl,
      required this.locale,
      required this.numberFormat,
      required this.isArticle});

  String get link => '$shareBaseUrl/${tweet.user!.screenName}/status/${tweet.idStr}';

  List<Media> get media => tweet.extendedEntities?.media ?? const [];

  bool get hasMedia => media.isNotEmpty;

  bool isAvailable(TweetAction action) => switch (action) {
        TweetAction.retweet => tweet.retweetCount != null && tweet.quoteCount != null,
        TweetAction.views => tweet.viewCount != null,
        TweetAction.translate || TweetAction.copyText => !isArticle,
        TweetAction.download => hasMedia,
        TweetAction.downloadAll => media.length > 1,
        _ => true,
      };

  String? count(TweetAction action) {
    final value = switch (action) {
      TweetAction.reply => tweet.replyCount,
      TweetAction.retweet => isAvailable(action) ? tweet.retweetCount! + tweet.quoteCount! : null,
      TweetAction.like => tweet.favoriteCount,
      TweetAction.views => tweet.viewCount,
      _ => null,
    };
    return value == null ? null : numberFormat.format(value);
  }
}
