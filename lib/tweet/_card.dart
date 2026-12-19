import 'dart:convert';
import 'dart:math';

import 'package:dart_twitter_api/twitter_api.dart';
import 'package:extended_image/extended_image.dart';
import 'package:material_ui/material_ui.dart';

import 'package:quax/client/client.dart';
import 'package:quax/community/community.dart';
import 'package:quax/community/community_card.dart';
import 'package:quax/constants.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/space/space_card.dart';
import 'package:quax/tweet/_card_frame.dart';
import 'package:quax/tweet/_carousel_card.dart';
import 'package:quax/tweet/_grok_card.dart';
import 'package:quax/tweet/_media.dart';
import 'package:quax/tweet/_video.dart';
import 'package:quax/ui/errors.dart';
import 'package:quax/utils/urls.dart';
import 'package:intl/intl.dart';
import 'package:quax/ui/locale_fallback.dart';
import 'package:logging/logging.dart';
import 'package:pref/pref.dart';
import 'package:timeago/timeago.dart' as timeago;

class TweetCard extends StatelessWidget {
  static final log = Logger('TweetCard');

  final TweetWithCard tweet;
  final Map<String, dynamic>? card;

  const TweetCard({super.key, required this.tweet, required this.card});

  Widget _createCard(String? url, Widget child) => CardFrame(url: url, child: child);

  String get _tweetUrl => 'https://x.com/${tweet.user?.screenName}/status/${tweet.idStr}';

  Widget _createUnsupportedCard(BuildContext context) {
    final l10n = L10n.of(context);
    return StatusCard(
      icon: Icons.web_asset_off_outlined,
      title: l10n.unsupported_card_title,
      details: l10n.unsupported_card,
      actions: [
        TextButton(
          onPressed: () => openInDefaultBrowser(_tweetUrl),
          child: Text(l10n.open_in_browser),
        ),
        FilledButton(
          onPressed: () => reportBug(context,
              prefix: (l10n) => l10n.unsupported_card_title, error: 'Unsupported card on $_tweetUrl', stackTrace: null),
          child: Text(l10n.report),
        ),
      ],
    );
  }

  Widget _createImage(String size, Map<String, dynamic>? image, BoxFit fit, {double? aspectRatio}) {
    if (image == null) {
      return Container();
    }

    Widget child;

    if (size == 'disabled') {
      child = Container();
    } else {
      child = ExtendedImage.network(
        image['url'],
        cache: true,
        fit: fit,
      );
    }

    return AspectRatio(
      aspectRatio: aspectRatio ?? image['width'] / image['height'],
      child: child,
    );
  }

  Widget _createListTile(String title, String? description, String? uri) =>
      CardDetails(title: title, description: description, uri: uri);

  Widget _createVoteBar(BuildContext context, String label, double count, double total, bool isLeading,
      {Widget? leading}) {
    var colorScheme = Theme.of(context).colorScheme;
    var fillColor = isLeading ? colorScheme.primaryContainer : colorScheme.secondaryContainer;
    var textStyle = TextStyle(
      color: isLeading ? colorScheme.onPrimaryContainer : colorScheme.onSurface,
      fontWeight: isLeading ? FontWeight.w600 : FontWeight.normal,
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Stack(children: [
          Positioned.fill(
            child: LinearProgressIndicator(
              value: total == 0 ? 0 : count / total,
              color: fillColor,
              backgroundColor: colorScheme.surfaceContainerHighest,
            ),
          ),
          Container(
            constraints: const BoxConstraints(minHeight: 40),
            padding: leading == null
                ? const EdgeInsets.symmetric(horizontal: 12, vertical: 8)
                : const EdgeInsets.fromLTRB(6, 6, 12, 6),
            child: Row(children: [
              if (leading != null) ...[
                SizedBox.square(
                    dimension: 48, child: ClipRRect(borderRadius: BorderRadius.circular(8), child: leading)),
                const SizedBox(width: 12),
              ],
              if (isLeading) ...[
                Icon(Icons.check_circle, size: 18, color: colorScheme.onPrimaryContainer),
                const SizedBox(width: 8),
              ],
              Expanded(child: Text(label, style: textStyle)),
              const SizedBox(width: 8),
              Text('${(total == 0 ? 0 : 100 * count / total).toStringAsFixed(1)}%', style: textStyle),
            ]),
          ),
        ]),
      ),
    );
  }

  dynamic _createWebsiteCard(Map<String, dynamic> unifiedCard, String uri, Widget media) {
    final details = unifiedCard['component_objects']['details_1']['data'];
    return WebsiteCard(
        uri: uri, media: media, title: details['title']['content'], subtitle: details['subtitle']['content']);
  }

  Map<String, dynamic>? _extractUnifiedCard(dynamic bindingValues) {
    final dynamic entry = switch (bindingValues) {
      Map() => bindingValues['unified_card'],
      List() => bindingValues.whereType<Map>().where((e) => e['key'] == 'unified_card').map((e) => e['value']).firstOrNull,
      _ => null,
    };
    final json = entry is Map ? entry['string_value'] : null;
    return json is String ? jsonDecode(json) as Map<String, dynamic> : null;
  }

  dynamic _createUnifiedCard(BuildContext context, Map<String, dynamic> card, String imageKey, String imageSize) {
    final Map<String, dynamic>? unifiedCard = _extractUnifiedCard(card['binding_values']);

    if (unifiedCard == null) {
      return _createUnsupportedCard(context);
    }

    switch (unifiedCard['type']) {
      case 'image_website':
        var media = unifiedCard['media_entities'][unifiedCard['component_objects']['media_1']['data']['id']];
        var uri = unifiedCard['destination_objects']['browser_1']['data']['url_data']['url'];

        var child = _createImage(
            imageSize,
            {
              'url': media['media_url_https'],
              'width': media['original_info']['width'],
              'height': media['original_info']['height'],
            },
            BoxFit.contain);
        return _createWebsiteCard(unifiedCard, uri, child);
      case 'video_website':
        // https://twitter.com/yenisafak/status/1560244349451096064
        var media = unifiedCard['media_entities'][unifiedCard['component_objects']['media_1']['data']['id']];
        var uri = unifiedCard['destination_objects']['browser_with_docked_media_1']['data']['url_data']['url'];

        var child = TweetMedia(media: [Media.fromJson(media)], username: tweet.user!.screenName!, sensitive: false);
        return _createWebsiteCard(unifiedCard, uri, child);
      case 'video_app':
        // ad to install the Grok app, eg https://x.com/grok/status/2114225197637070993
        return const SizedBox.shrink();
      case 'image_carousel_website':
        return ImageCarouselCard.fromUnifiedCard(unifiedCard, tweet.user!.screenName!) ??
            _createUnsupportedCard(context);
      case null:
        // some cards don't have a type, we have to search for it in the component_objects.
        // we can have unifiedCard['component_object']['details_1'], with ['type'] and ['data']
        switch (unifiedCard['component_objects']?['details_1']?['type']) {
          case 'grok_share':
            // grok response embed, eg https://x.com/elonmusk/status/2098507671083036843
            final share = GrokShare.fromUnifiedCard(unifiedCard);
            return share == null ? _createUnsupportedCard(context) : GrokShareCard(share: share);
          case 'community_details':
            // shared community, eg https://x.com/quax_tests/status/2134309559581708582
            final community = Community.fromUnifiedCard(unifiedCard);
            return community == null
                ? _createUnsupportedCard(context)
                : CommunityCard(community: community, showBanner: imageSize != 'disabled');
          default:
            return _createUnsupportedCard(context);
        }
      default:
        return _createUnsupportedCard(context);
    }
  }

  Widget _createImagePollCard(BuildContext context, Map<String, dynamic> card, String imageKey, String? imageSize) {
    final values = card['binding_values'] as Map<String, dynamic>? ?? const {};
    final numberOfChoices = int.tryParse(values['choice_count']?['string_value'] as String? ?? '');
    if (numberOfChoices == null) {
      return _createUnsupportedCard(context);
    }
    final images =
        imageSize == 'disabled' ? const <Widget?>[] : _createChoiceImages(context, values, numberOfChoices, imageKey);
    return _createVoteCard(context, card, numberOfChoices, images: images);
  }

  /// The image of each choice of a poll, null for a choice without one. Tapping one opens all of them
  List<Widget?> _createChoiceImages(
      BuildContext context, Map<String, dynamic> values, int numberOfChoices, String imageKey) {
    String? url(int index, String size) => values['choice${index + 1}_image$size']?['image_value']?['url'] as String?;
    final thumbnails = List.generate(numberOfChoices, (index) => url(index, imageKey));
    final gallery = List.generate(numberOfChoices, (index) => url(index, '_original') ?? thumbnails[index])
        .nonNulls
        .map((original) => createMediaFromUrl(original, null))
        .toList();

    return List.generate(numberOfChoices, (index) {
      final thumbnail = thumbnails[index];
      return thumbnail == null
          ? null
          : Semantics(
              button: true,
              label: L10n.of(context).image,
              child: GestureDetector(
                onTap: () => _openImages(context, gallery, thumbnails.take(index).nonNulls.length),
                child: ExtendedImage.network(thumbnail, cache: true, fit: BoxFit.cover),
              ),
            );
    });
  }

  void _openImages(BuildContext context, List<Media> media, int index) => Navigator.push(
      context,
      MaterialPageRoute(
          builder: (context) => TweetMediaView(
              initialIndex: index, media: media, username: tweet.user?.screenName ?? '', tweetMedia: false)));

  Container _createVoteCard(BuildContext context, Map<String, dynamic> card, int numberOfChoices,
      {List<Widget?> images = const []}) {
    var numberFormat = NumberFormat.decimalPattern(formattingLocale());

    var counts = List.generate(
        numberOfChoices, (index) => double.parse(card['binding_values']['choice${index + 1}_count']['string_value']));
    var total = counts.reduce((value, element) => value + element);
    var maxCount = counts.reduce(max);

    String endsAtText;

    var endsAt = DateTime.parse(card['binding_values']['end_datetime_utc']['string_value']);
    if (endsAt.isBefore(DateTime.now())) {
      endsAtText = L10n.of(context).ended_timeago_format_endsAt_allowFromNow_true(
        timeago.format(endsAt, allowFromNow: true, locale: Intl.shortLocale(formattingLocale())),
      );
    } else {
      endsAtText = L10n.of(context).ends_timeago_format_endsAt_allowFromNow_true(
        timeago.format(endsAt, allowFromNow: true, locale: Intl.shortLocale(formattingLocale())),
      );
    }

    return Container(
        margin: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(
          children: [
            ...List.generate(
                numberOfChoices,
                (index) => _createVoteBar(
                    context,
                    card['binding_values']['choice${index + 1}_label']['string_value'],
                    counts[index],
                    total,
                    counts[index] > 0 && counts[index] == maxCount,
                    leading: images.elementAtOrNull(index))),
            Container(
              alignment: Alignment.centerRight,
              margin: const EdgeInsets.only(top: 8),
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(
                    text: L10n.of(context).numberFormat_format_total_votes(
                      total,
                      numberFormat.format(total),
                    ),
                  ),
                  const TextSpan(text: ' • '),
                  TextSpan(text: endsAtText)
                ]),
              ),
            )
          ],
        ));
  }

  String? _findCardUrl(Map<String, dynamic> card) {
    var link = card['url'];
    var urls = tweet.entities?.urls ?? [];

    // Match up the card's URL with the link in the tweet entities, otherwise just use the card's URL
    var url = urls.firstWhere((element) => element.url == link, orElse: () => Url.fromJson({'expanded_url': link}));

    return url.expandedUrl;
  }

  @override
  Widget build(BuildContext context) {
    var card = this.card;
    if (card == null) {
      return Container();
    }

    var imageKey = '';
    var imageSize = PrefService.of(context, listen: false).get(optionImageQuality);
    if (imageSize == 'thumb') {
      imageKey = '_small';
    } else if (imageSize == 'medium') {
      imageKey = '_large';
    } else if (imageSize == 'large') {
      imageKey = '_x_large';
    }

    switch (card['name']) {
      case 'summary':
        var image = card['binding_values']['thumbnail_image$imageKey']?['image_value'];

        return _createCard(
            _findCardUrl(card),
            Row(
              children: [
                Expanded(flex: 1, child: _createImage(imageSize, image, BoxFit.contain)),
                Expanded(
                    flex: 4,
                    child: _createListTile(
                        card['binding_values']['title']['string_value'],
                        card['binding_values']?['description']?['string_value'],
                        card['binding_values']?['vanity_url']?['string_value']))
              ],
            ));
      case 'summary_large_image':
        var image = card['binding_values']['thumbnail_image$imageKey']?['image_value'];

        return _createCard(
            _findCardUrl(card),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _createImage(imageSize, image, BoxFit.contain),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 0, vertical: 10),
                  child: _createListTile(
                      card['binding_values']['title']['string_value'],
                      card['binding_values']?['description']?['string_value'],
                      card['binding_values']?['vanity_url']?['string_value']),
                ),
              ],
            ));
      case 'player':
        var image = card['binding_values']['player_image$imageKey']?['image_value'];

        return _createCard(
            _findCardUrl(card),
            Row(
              children: [
                Expanded(flex: 1, child: _createImage(imageSize, image, BoxFit.cover, aspectRatio: 1)),
                Expanded(
                    flex: 4,
                    child: _createListTile(
                        card['binding_values']['title']['string_value'],
                        card['binding_values']?['description']?['string_value'],
                        card['binding_values']?['vanity_url']?['string_value']))
              ],
            ));
      case 'poll2choice_text_only':
        return _createVoteCard(context, card, 2);
      case 'poll3choice_text_only':
        return _createVoteCard(context, card, 3);
      case 'poll4choice_text_only':
        return _createVoteCard(context, card, 4);
      case String name when name.endsWith(':poll_choice_images'):
        return _createImagePollCard(context, card, imageKey, imageSize);
      case 'promo_website':
        // https://twitter.com/CMEGroup/status/1573288572647612416
        var url = card['binding_values']['website_url']['string_value'];
        var image = card['binding_values']['promo_image$imageKey']?['image_value'];
        var title = card['binding_values']['title']['string_value'];
        var vanityUrl = card['binding_values']['vanity_url']['string_value'];

        return _createCard(
            url,
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _createImage(imageSize, image, BoxFit.contain),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 0, vertical: 10),
                  child: _createListTile(title, null, vanityUrl),
                ),
              ],
            ));
      case 'unified_card':
        try {
          return _createUnifiedCard(context, card, imageKey, imageSize);
        } catch (e) {
          log.severe('Unable to render the unified card');
          return _createUnsupportedCard(context);
        }
      case '745291183405076480:live_event':
        // https://twitter.com/Erdoanz11/status/1573765738032152577
        var url = card['binding_values']['card_url']['string_value'];
        var image = card['binding_values']['event_thumbnail$imageKey']?['image_value'];

        // TODO: This opens the URL externally. Create a screen for it in QuaX
        return _createCard(
            url,
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _createImage(imageSize, image, BoxFit.contain),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 0, vertical: 10),
                  child: _createListTile(card['binding_values']['event_title']['string_value'],
                      card['binding_values']['event_subtitle']?['string_value'], null),
                ),
              ],
            ));
      case '745291183405076480:broadcast':
        // https://twitter.com/KwasiKwarteng/status/1573229010779516929
        var uri = card['binding_values']['card_url']['string_value'];
        var image = card['binding_values']['broadcast_thumbnail$imageKey']?['image_value']['url'];
        var key = card['binding_values']['broadcast_media_key']['string_value'];

        var width = double.parse(card['binding_values']['broadcast_width']['string_value']);
        var height = double.parse(card['binding_values']['broadcast_height']['string_value']);

        var aspectRatio = width / height;

        var child = TweetVideo(
            username: 'username',
            loop: false,
            metadata: TweetVideoMetadata(aspectRatio, image, () async {
              var broadcast = await Twitter.getBroadcastDetails(key);

              return TweetVideoUrls(broadcast['source']['noRedirectPlaybackUrl'], null);
            }));

        var username = card['binding_values']['broadcaster_username']['string_value'];
        var title = card['binding_values']['broadcast_title']['string_value'];

        // TODO: Figure out what states we can receive
        //var state = card['binding_values']['broadcast_state']['string_value'];

        // TODO: This opens the URL externally. Create a screen for it in QuaX
        return _createCard(
            uri,
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                child,
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 0, vertical: 10),
                  child: _createListTile(title, '@$username', null),
                ),
              ],
            ));
      case '3691233323:audiospace':
        final id = card['binding_values']?['id']?['string_value'] as String?;
        return id == null ? _createUnsupportedCard(context) : SpaceCard(id: id);
      default:
        return _createUnsupportedCard(context);
    }
  }
}

class UnknownCardType implements Exception {
  final String? tweet;
  final String type;

  UnknownCardType(this.tweet, this.type);

  @override
  String toString() {
    return 'UnknownCardType{tweet: $tweet, type: $type}';
  }
}

class UnknownUnifiedCardType implements Exception {
  final String? tweet;
  final String type;

  UnknownUnifiedCardType(this.tweet, this.type);

  @override
  String toString() {
    return 'UnknownUnifiedCardType{tweet: $tweet, type: $type}';
  }
}
