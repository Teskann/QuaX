# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

**QuaX** (formerly Quacker) is a privacy-focused Flutter/Dart client for X (formerly Twitter), forked from Quacker/Fritter. It has no external trackers, stores all data locally in SQLite, and uses reverse-engineered X API endpoints.

## Build & Development Commands

Use `fvm flutter` instead of raw `flutter` to enforce the pinned SDK version (3.50.4).

```bash
# Install the pinned Flutter SDK and activate it for this project
fvm install
fvm use

# Generate the icons, fetch the dependencies and generate the sources
fvm exec ./build.sh sources

# Build a debug APK
fvm flutter build apk --debug --no-tree-shake-icons
```

[`build.sh`](./build.sh) holds the build steps that the CI, the releases and F-Droid all run. `fvm exec ./build.sh release` builds the release APKs into `build/app/outputs/release`: they are left unsigned without a signing key (`android/key.properties` or the `KEY_*` variables of `android/app/build.gradle`).

### F-Droid (reproducible build)

F-Droid builds each release from source with the recipe in `fdroid/com.teskann.quax.yml` (copy of the one in fdroiddata), one ABI at a time, and publishes the APK of the GitHub release only if its own build is identical byte for byte. To keep it so:
- the compiled Dart code holds the path of the project, so `release.yml` builds in F-Droid's, `/home/vagrant/build/com.teskann.quax` (Flutter 3.50.4 cannot map it: its Gradle plugin reads `filesystem-roots` but never forwards it to the compiler);
- an APK lists the ABIs built with it, so `build.sh` builds each ABI alone, like F-Droid;
- the recipe checks out the Flutter version of `.fvmrc`, so bumping Flutter needs no change in fdroiddata. It puts the checkout on a branch named `stable`, as Flutter turns some options on outside that channel;
- native libraries are linked without build id (`android/build.gradle`), as it hashes their paths;
- no prebuilt binary may end up in the APK (F-Droid refuses them): `sqlite3` uses the system library on Android (`hooks` in `pubspec.yaml`);
- the versionCode of an APK is the build number of `pubspec.yaml` × 10, plus 1, 2 or 3 for x86_64, armeabi-v7a and arm64-v8a (`android/app/build.gradle`);
- the build steps live in `build.sh`, which the CI, `release.yml` and the recipe all run: a new build step goes there, never in one of them alone. The recipe only sets up what F-Droid prepares before it (JDK, NDK, Flutter).

F-Droid shows the changelog of `fastlane/metadata/android/en-US/changelogs/<versionCode>.txt`: `generate_changelog_and_release_notes.py` writes the three of each release in the version bump commit.

## Architecture

### State Management

All state is managed with **flutter_triple** `Store<T>` objects. Each feature has a `*_model.dart` that extends `Store` and uses `execute()` for async operations. UI widgets observe these stores via `ScopedBuilder` / `TripleBuilder`. **Do not use setState or ChangeNotifier** — use the Store pattern throughout.

### Feature-based Structure (`lib/`)

Each feature folder contains its screen(s) and its model:

| Folder | Description |
|---|---|
| `client/` | X API client wrappers (authenticated + unauthenticated) |
| `database/` | SQLite repository, entity classes, schema migrations |
| `home/` | Home screen with tab navigation |
| `profile/` | User profile view |
| `community/` | X communities: their page, its header, About tab and search tile |
| `lists/` | X lists: their page, its header and the tile of the search and profiles |
| `space/` | X Spaces: the card of a shared Space, its page and its player |
| `tweet/` | Tweet card rendering, threads, video playback |
| `search/` | Search for tweets and users |
| `trends/` | Trending topics |
| `subscriptions/` | Followed users management |
| `group/` | Subscription groups (custom feeds) |
| `saved/` | Offline saved tweets |
| `settings/` | App preferences |
| `ui/` | Widgets shared by features: error cards, the members page, paged results, banners, counts |
| `utils/` | Shared helpers (downloads, caching, deep linking) |
| `generated/` | Auto-generated localization — do not edit manually |

### API Layer (`lib/client/`)

The X API is **reverse-engineered** — endpoints, tokens, and headers may change without notice. Always use safe null-coalescing access when parsing JSON responses:

```dart
// Good — safe against missing fields
final text = result["data"]?["text"] as String?;
final count = result["legacy"]?["favorite_count"] as int? ?? 0;

// Bad — will throw if field is absent
final text = result["data"]["text"] as String;
```

`client.dart` wraps `dart_twitter_api` and adds caching via `FFCache`. `client_unauthenticated.dart` uses a hardcoded bearer token from `constants.dart`; `client_regular_account.dart` uses stored OAuth credentials.

To run the app without an X account (automated QA), use the mock of X described in `tool/mock_x/README.md`. It answers only requests identical to the recorded fixtures, so a request change in `client.dart` needs a fresh capture.

Every request to x.com, api.x.com and t.co must send `chromeHeaders` (`lib/client/chrome.dart`), so that X sees the Chrome on Android that logged in: spread them into any new request. The webviews of the login and of the appeal use the same user agent and brands. Media from X's CDN does not send them yet. `tool/update_chrome.py` sets `chromeFullVersion` at each release; to bump it by hand, change only that line.

When requests fail because of the `x-client-transaction-id` header (e.g. `Couldn't find the sign module`), follow `docs/fix-client-transaction-id.md`.

**Account selection strategy.** Every request of `Twitter` goes through `RegulatedFetch` (`regulated_fetch.dart`). It asks `AccountSelector` (`account_selector.dart`, a pure/testable policy) for an account with credits left, waits for the turn the regulator gives, and retries on another account on a 429. Only rate limits count: any other error is surfaced without trying another account. Accounts are keyed by `accountKey()`, their lowercase screen name, as their id is the CSRF token, which changes at each login. The refresh of the feeds picks its account itself and sends with `sendAs()`.

**Pace.** X suspends the accounts that search too often: one was suspended within 15 minutes when the feeds sent a search every 29 s, with bursts. So `RequestRegulator` (`request_regulator.dart`) spaces the requests of an account like a person would, and the feeds follow these rules:
- a refresh searches one chunk only, the one never asked for or asked for longest ago (`chunksByPriority()`), never the whole feed at once;
- a pull always sends one search, or joins the one on its way, and shows the new posts once X answered. New posts never show without a pull;
- a feed that opens sends one search if none of its chunks was asked for 10 minutes;
- while the user reads a feed of several chunks, a loop sends one search per account at the interval of the settings (a minute by default, and at least; `refresh_interval.dart`), and stops after 2 minutes without a touch. It leaves the last 10 credits of a window to the user;
- when the user picked Never, no feed refreshes without a pull or a retry: no loop, no search when a feed opens (the bottom of the list still loads its next page), and a feed never loaded tells to pull it (`awaitingPull`, as with any interval of 2 minutes or more);
- a feed of one chunk has no loop once it loaded: only a pull refreshes it;
- after a pull, an opening, a launch or an edit of the feed, the loop waits its interval: do not send a search on each of these events.

`BackgroundRefreshModel` (`group/refresh/background_refresh_model.dart`) applies them to the feed on screen (`ShownFeedId`). It only writes to the cache, and publishes the errors (`RefreshErrors`), which `BackgroundRefreshErrorCards` shows above the posts without moving them. An error belongs to the account, except a 404, which belongs to the chunk (`isChunkError()`): X answers `ProductDisabled` to every search of a suspended account. An account X refused is not used by the loop anymore, until a request of the user works or it logs in again.

**Rate limit (`429`)** is **per-endpoint** (X rate-limits per endpoint, not per account). `AccountEndpointStatus` (`account_endpoint_status.dart`) tracks it **in memory**, by account and endpoint, from the `x-rate-limit-*` headers of **every** response, and counts down one credit when a request leaves, so that requests sent together never exceed the quota. An unknown quota counts as available. The reset time is read against the `date` header, as the clock of the phone may be wrong. It also records the accounts X refused: a 401 on every endpoint, a 403 on its own. `RateLimitedException` carries the earliest reset time, shown in the error card.

`AccountSelector.pick()` draws at random among the untried accounts with a credit left, those X did not refuse first. Rate limits **short-circuit**: an account with no credit left on the endpoint is never picked, and when no untried account has a credit, `RateLimitedException` is thrown without sending anything. Errors surface through the single `ErrorCard` in `ui/errors.dart` (wrapped by `FullPageErrorWidget` when it takes the page), which gives each of these its own title and actions:
- every account is out of credits, or got a 429, on the endpoint → `RateLimitedException`;
- X answered 401, i.e. it no longer accepts the session of the account → `SessionRejectedException`, whose card offers to log in again. Logging in with an account already saved replaces it (`saveAccount()` in `accounts.dart`);
- X answered 403 with the code 64, or 200 with an error that names the gate `DenySuspendedUsers` (`isSuspension()`), i.e. it suspended the account → `AccountSuspendedException`, which carries the account and the answer of X. Its card names the account, and offers to appeal (`openAppeal()`), to open the accounts and to report it (`reportSuspension()`): the report opens the issue #422 and copies statistics that the user can paste there, numbers and the message of X, without any name nor the trace ids of X (`utils/suspension_report.dart`). The app sends nothing itself;
- X answered 404, which happens now and then in normal use → `NotFoundException` (thrown in `get()`), whose card only offers retry, as its primary action;
- there is no account at all → an unauthenticated (guest) request is attempted first; `NoAccountAvailableException` is thrown only if that guest request also fails.

Any other error response is surfaced as-is via `HttpException`, and the card then shows the message of X if there is one, and offers to report it as a prefilled GitHub issue. Retry simply sends the request again through `RegulatedFetch`.

`AccountStatusTracker` (`account_status.dart`) remembers in memory, per endpoint like the rate limits, which accounts X refused because they are suspended or their session expired, until the same endpoint answers them again (any endpoint, for an expired session), or until the app restarts for a suspension found at login. The accounts page (`settings/_account.dart`) shows it with the matching action.

Group feeds cache each chunk's tweets in `feed_group_chunk`, through `FeedCache` (`group/feed_cache.dart`). A first page goes on top of the cache of its chunk if they share a post, and replaces it otherwise, as posts may be missing in between. Compare posts there, never chains: the id of a chain is its conversation, which may get replies. The cache keeps about 100 posts per chunk, and `purgeOrphans()` drops the chunks no feed is made of anymore.

The list on screen is a `ShownFeed` (`group/shown_feed.dart`), built from the cache, which later writes do not change: only a pull builds it again, or new posts when it is empty. It holds back the posts older than the oldest one loaded of a chunk that still has pages, so that no post shows above a gap. At the bottom, one request loads the next page of the chunk that holds the others back. `ShownFeedModel` is its store, kept by the page of the feed (`ShownFeedHolder`), as an edit of the group draws the feed anew.

With the "Keep the feed position" option, a feed opens on the tweet stored in `subscription_group.feed_position`, or at the top when the list no longer has it. `FeedTweetList` remembers the highest tweet whose top is on the screen after each scroll, and lays the list out from that tweet (`CustomScrollView.center`), the newer tweets above it only once scrolled to, so opening there costs nothing. Scrolling to the top goes through `FeedScrollController.scrollToTop()`, as `FeedTweetList` first lays the list out from its newest tweet again: `animateTo(0)` alone would stop on the remembered tweet.

### Loading skeletons

What loads from X shows a skeleton (`ui/skeleton.dart`): the real widget with made-up content, except for posts, which are too slow to build: `tweet/tweet_skeleton.dart` copies their layout, so change both together. Videos, buttons, full-screen photos and real progress keep their indicator.

### Search filters (`lib/search/`)

A search is a `SearchQuery`: the words left in the bar plus `SearchFilters`, written in X's advanced search syntax by `compose()` in the order of X's own advanced search, so the request matches what the website sends for the same filters. `SearchQuery.parse()` reads a raw query back (a saved search, a link, what the user typed) and moves to the filters only the operators the filters page can show. A quoted phrase is what the user searches for (a trend of several words comes quoted), so it stays in the bar, like anything else the page cannot show, as typed. The chips of the filters hide while the results scroll down. Typed operators move to the filters when the search is sent. `test/search/search_filters_x_test.dart` checks on recorded searches that X really applies each operator. A search loads only the tab shown, like X: People loads when it is opened.

### Database (`lib/database/`)

`repository.dart` is the single access point for SQLite (via `sqflite`). The database is in WAL mode, so that the screens can read while the refresh writes: sqflite runs every transaction as `BEGIN EXCLUSIVE`. Schema changes must go through `sqflite_migration_plan` migrations — never alter the schema outside of a migration. Key entities: `Subscription`, `SubscriptionGroup`, `SavedTweet`.

Accounts hold the authentication cookies, so they are not in SQLite: `accounts.dart` is their single access point, and keeps them in `flutter_secure_storage`, encrypted by a key the Android Keystore holds. Their keys are named after a hash of the account id, which is the CSRF token. It caches them in memory, as every request to X reads them. `accountsChanged` tells when accounts were saved, deleted or copied out of the database, once `knownAccounts` (readable without waiting) has them. An account also keeps the name and picture X gave at login; the accounts page asks once for those of the accounts saved without them. Migration 34 copies them out of the old `accounts` table, then drops it even if the copy failed, so that no cookie stays in the database: the user then logs in again. Android backups leave the secure storage out (`res/xml/*_rules.xml`, named after the files of flutter_secure_storage 11): its key never leaves the device, so after a restore the user logs in again. The pages of X in a WebView, the login and the appeal of a suspended account (`appeal_webview.dart`, the only one given the session of an account), forget their cookies when they open and close, and when an account is deleted (`forgetLoginSession()`). `QuaxApplication` deletes at launch what is left when Android closed the app with such a page. Backups leave their files out too, so that the cookies are kept in the secure storage only.

Exported backups hold the accounts under `encryptedAccounts` (`settings/encrypted_accounts.dart`): Argon2id derives a key from a password the user picks, and AES-256-GCM encrypts them. The file states its Argon2id settings, so they can change without breaking older backups, and the import caps them, as anyone can hand over a backup. Backups made before hold them in clear under `accounts`.

An import first opens `ImportScreen`, where the user picks an `ImportMode` for each part of the backup: skip, merge or replace. Nothing is written before.

### Look

`ui/app_theme.dart` builds the light, dark and true black themes: neutral grays, plus one accent the user picks (`ui/theme_color_picker.dart`). Widgets take their colors from `Theme.of(context).colorScheme` and never check which theme is on.

- Posts have no card. What a post holds (link, quote, poll) sits in one gray `AttachmentBlock` (`tweet/_card_frame.dart`), which draws nothing when it is already inside another one.
- Pages scroll behind the navigation bar of Android: the page transitions add `SystemBarFade` to every route, and scrolling content ends with the padding of `MediaQuery.paddingOf(context).bottom`.
- Lists loading page by page go through `ui/paged_results.dart`, and first loads show a skeleton through `SkeletonBuilder`.

### Navigation

Routes are defined as constants in `constants.dart` (`routeHome`, `routeProfile`, etc.) and registered in `main.dart`. Deep links from x.com URLs are parsed in `utils/urls.dart` into sealed `ProfileUriInfo` / `PostUriInfo` / `CommunityUriInfo` / `ListUriInfo` classes, then navigated in `main.dart`.

### Localization

Strings live in `lib/l10n/*.arb` files. The `L10n` class in `lib/generated/l10n.dart` is auto-generated — run `fvm dart run intl_utils:generate` after editing ARB files. Access via `L10n.of(context).someKey`.

### Coding Style

- Prefer functional patterns: immutable data, pure functions, `map`/`where`/`fold` over imperative loops. Avoid mutable state outside of Store objects.
- Always split responsibilities
- Avoid functions of more than 30 lines (except for some widget builders)
- NEVER insert raw strings in the code if they are displayed on the UI, always use translated strings in arb files
- Anytime when you are about to copy/paste code from somewhere, think about refactoring instead. Ask me first what to do in such cases.
- No timers or made-up durations. Never hide, delay or postpone something on the screen, never use a duration as a
  threshold to guess a state, and never fix a glitch by waiting: react to the event itself (the data is in, the widget
  is shown). Ask before adding any `Timer`, `Future.delayed` or animation; an approved animation has a single duration
  and starts at once.
- Go easy on comments. Avoid comments that are obvious or redundant, or that simply describe the code you're about to write.
- Put a comment right above the line it explains. The documentation of a function is optional, but it must document the function, not just a special case or a detail of its implementation.

## Custom Skills

Do not rush into a task. Before reading or editing any code, check the skills below (and the skills listed by the session) and load every one that matches the task. Only then start working.

- `/parse-api` — guidance for safely parsing reverse-engineered X API responses
- `/port-from-squawker` — port a bug fix or feature from the Squawker codebase
- `/translate` — user asked anything about translation, or you tried to add/remove/edit a text that appears in the UI

## Writing tests

When writing tests:
- Use the Should convention, and always use a concise `reason` message in assertions to make it
  perfectly clear what's broken when a test fails
  Look at other tests to mimicate the style.