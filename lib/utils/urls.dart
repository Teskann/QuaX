import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:pref/pref.dart';
import 'package:quax/client/chrome.dart';
import 'package:quax/constants.dart';
import 'package:quax/profile/profile.dart' show profileTabs;
import 'package:quax/search/search.dart' show SearchTab;
import 'package:url_launcher/url_launcher_string.dart';

import 'package:flutter/services.dart';
import 'package:android_intent_plus/android_intent.dart';

const _channel = MethodChannel('browser_resolver');

Future<void> openInDefaultBrowser(String url) async {
  final packageName = await _channel.invokeMethod<String>('getDefaultBrowser');
  final intent = AndroidIntent(
    action: 'android.intent.action.VIEW',
    data: url,
    package: packageName,
  );
  await intent.launch();
}

/// The site shared links point to: the one chosen in the settings, or x.com.
String shareBaseUrlOf(BasePrefService prefs) {
  final chosen = prefs.get<String>(optionShareBaseUrl);
  return chosen == null || chosen.isEmpty ? 'https://x.com' : chosen;
}

/// Whether [uri] opens a web page. A link of a post, or of a post from an imported backup, could otherwise launch any
/// app that handles its scheme
bool isWebLink(String uri) => const {'http', 'https'}.contains(Uri.tryParse(uri)?.scheme.toLowerCase());

/// Opens [uri] in the browser, unless it is no web link
Future<void> openUri(BuildContext context, String uri) async {
  if (!isWebLink(uri)) {
    return;
  }
  final embedded = PrefService.of(context).get(optionOpenLinksInEmbeddedBrowser) == true;
  await launchUrlString(
    uri,
    mode: embedded ? LaunchMode.inAppBrowserView : LaunchMode.externalApplication,
  );
}

sealed class UriParseResult {}

enum ProfileTabs {
  posts,
  postsAndReplies,

  /// The videos. Its name is the one the settings kept while the photos were in the same tab
  media,
  photos,
  saved,
  lists,
}

class ProfileUriInfo extends UriParseResult {
  String screenName;
  int? profileTabIndex;

  ProfileUriInfo(this.screenName, ProfileTabs? tab) {
    if (tab != null) {
      profileTabIndex = profileTabs.indexWhere((e) => e.id == tab);
    }
  }
}

ProfileUriInfo? _parseAsProfileLink(List<String> parts) {
  if (parts.isEmpty) return null;

  // https://x.com/i/... does not refer to a profile
  if (parts[0] == "i") {
    return null;
  }

  // https://x.com/DogsTrust
  if (parts.length == 1) {
    return ProfileUriInfo(parts.first, null);
  }

  const Map<String, ProfileTabs?> supportedProfileSubpaths = {
    "with_replies": ProfileTabs.postsAndReplies, // https://x.com/DogsTrust/with_replies
    "media": ProfileTabs.media, // https://x.com/DogsTrust/media
    "lists": ProfileTabs.lists, // https://x.com/DogsTrust/lists
    // All following sublinks are not supported by QuaX, but remain valid for an account link
    "highlights": null, // https://x.com/DogsTrust/highlights
    "affiliates": null, // https://x.com/DogsTrust/affiliates
    "about": null, // https://x.com/DogsTrust/about
    "topics": null, // https://x.com/DogsTrust/topics
  };

  if (supportedProfileSubpaths.containsKey(parts[1])) {
    return ProfileUriInfo(parts.first, supportedProfileSubpaths[parts[1]]);
  }

  // The URI is not an account link
  return null;
}

class PostUriInfo extends UriParseResult {
  String? screenName;
  String id;
  bool direct = false;
  int? photoNumber;

  PostUriInfo(this.screenName, this.id, {this.photoNumber}) {
    direct = id.endsWith(".jpg") || id.endsWith(".mp4");
    // In case of FX Twitter links
    // https://github.com/FxEmbed/FxEmbed?tab=readme-ov-file#direct-media-links
    id = id.replaceAll(RegExp(r'\.(?:jpg|mp4)$'), '');
  }
}

int? extractPhotoNumber(List<String> parts, int index) {
  if (parts.length < index + 2) return null;
  if (parts[index] != "photo") return null;
  return int.tryParse(parts[index + 1]);
}

PostUriInfo? _parseAsPostLink(List<String> parts) {
  if (parts.length < 3) return null;

  // /user/article/ is followed by the id of a post, but /i/article/ by the id of the article itself
  final isArticleOfPost = parts[1] == "article" && parts[0] != "i";
  if (parts[1] == "status" || isArticleOfPost) {
    return PostUriInfo(parts[0], parts[2], photoNumber: extractPhotoNumber(parts, 3));
  }

  if (parts.length < 4) return null;

  if (parts[0] == "i" && parts[1] == "topics" && parts[2] == "tweet") {
    return PostUriInfo(null, parts[3], photoNumber: extractPhotoNumber(parts, 4));
  }

  // The URI is not a post link
  return null;
}

/// Reads a post link without resolving it, so not for t.co links
PostUriInfo? parsePostLink(Uri link) => _parseAsPostLink(link.pathSegments);

/// Reads a community link of X without resolving it, so not for t.co links
CommunityUriInfo? parseCommunityLink(Uri link) =>
    _xHost.hasMatch(link.host) ? _parseAsCommunityLink(link.pathSegments) : null;

/// Wayback Machine list of the captures of a post. Most predate x.com, and the trailing star also matches the
/// variants with a query
Uri waybackSearchUri(String screenName, String id) =>
    Uri.parse('https://web.archive.org/web/*/twitter.com/$screenName/status/$id*');

/// Where a t.co link leads, or null when t.co could not be reached
Future<String?> _resolveShortUrl(Uri shortUrl) async {
  // Android refuses plain HTTP, and t.co answers the same over HTTPS
  final request = http.Request('GET', shortUrl.replace(scheme: 'https'))
    ..followRedirects = false
    ..headers.addAll(chromeHeaders);

  try {
    final response = await request.send();
    if (response.isRedirect || response.statusCode == 301 || response.statusCode == 302) {
      return response.headers['location'];
    }
    return response.request?.url.toString();
  } catch (_) {
    return null;
  }
}

// The sites whose links QuaX opens, as listed in AndroidManifest.xml, with any of their subdomains
final _xHost = RegExp(r'^(?:[\w-]+\.)*(?:x\.com|twitter\.com|fxtwitter\.com|vxtwitter\.com|fixupx\.com)$');

class CommunityUriInfo extends UriParseResult {
  final String id;
  final bool about;

  CommunityUriInfo(this.id, {this.about = false});
}

// https://x.com/i/communities/1472249315724771329, and its /about page
CommunityUriInfo? _parseAsCommunityLink(List<String> parts) {
  if (parts.length < 3 || parts[0] != "i" || parts[1] != "communities") return null;
  if (int.tryParse(parts[2]) == null) return null;
  return CommunityUriInfo(parts[2], about: parts.length > 3 && parts[3] == "about");
}

class ListUriInfo extends UriParseResult {
  final String id;
  final bool members;

  ListUriInfo(this.id, {this.members = false});
}

// https://x.com/i/lists/1273859202318864390, and its /members page
ListUriInfo? _parseAsListLink(List<String> parts) {
  if (parts.length < 3 || parts[0] != "i" || parts[1] != "lists") return null;
  if (int.tryParse(parts[2]) == null) return null;
  return ListUriInfo(parts[2], members: parts.length > 3 && parts[3] == "members");
}

class SpaceUriInfo extends UriParseResult {
  final String id;

  SpaceUriInfo(this.id);
}

// https://x.com/i/spaces/1nxeLMgMZVEJX, and its /peek page
SpaceUriInfo? _parseAsSpaceLink(List<String> parts) =>
    parts.length < 3 || parts[0] != "i" || parts[1] != "spaces" ? null : SpaceUriInfo(parts[2]);

class SearchUriInfo extends UriParseResult {
  final String? query;
  final SearchTab tab;

  SearchUriInfo(this.query, this.tab);
}

// https://x.com/search?q=flutter&f=live
SearchUriInfo? _parseAsSearchLink(Uri link) {
  final parts = link.pathSegments;
  if (parts.length != 1 || parts[0] != "search") return null;

  // Uri.queryParameters throws on a badly encoded link
  final parameters = Uri.splitQueryString(link.query, encoding: const Utf8Codec(allowMalformed: true));
  final tab = switch (parameters["f"]) {
    "live" => SearchTab.latest,
    "media" => SearchTab.media,
    "user" => SearchTab.people,
    "list" => SearchTab.lists,
    _ => SearchTab.top,
  };
  return SearchUriInfo(parameters["q"], tab);
}

class UnknownResult extends UriParseResult {}

Future<UriParseResult> parseUri(Uri link) async {
  if (link.host == 't.co') {
    String? lnk = await _resolveShortUrl(link);
    if (lnk == null) return UnknownResult();
    final parsed = Uri.tryParse(lnk);
    if (parsed != null && parsed.host != 't.co') {
      return parseUri(parsed);
    }
    return UnknownResult();
  }
  if (!_xHost.hasMatch(link.host)) {
    return UnknownResult();
  }
  link = link.replace(path: link.path.replaceAll(RegExp(r'/$'), ''));
  final parts = link.pathSegments;

  // The search must come before the profiles, as /search also looks like a profile link
  return _parseAsSearchLink(link) ??
      _parseAsProfileLink(parts) ??
      _parseAsPostLink(parts) ??
      _parseAsCommunityLink(parts) ??
      _parseAsListLink(parts) ??
      _parseAsSpaceLink(parts) ??
      UnknownResult();
}
