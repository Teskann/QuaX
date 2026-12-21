# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

**QuaX** (formerly Quacker) is a privacy-focused Flutter/Dart client for X (formerly Twitter), forked from Quacker/Fritter. It has no external trackers, stores all data locally in SQLite, and uses reverse-engineered X API endpoints.

## Build & Development Commands

Use `fvm flutter` instead of raw `flutter` to enforce the pinned SDK version (3.50.3).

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
- the compiled Dart code holds the path of the project, so `release.yml` builds in F-Droid's, `/home/vagrant/build/com.teskann.quax` (Flutter 3.50.3 cannot map it: its Gradle plugin reads `filesystem-roots` but never forwards it to the compiler);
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
| `lists/` | X lists: their page, its header and search tile |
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

Every request to x.com, api.x.com and t.co must send `chromeHeaders` (`lib/client/chrome.dart`), so that X sees the Chrome on Android that logged in: spread them into any new request. The login webview uses the same user agent and brands. Media from X's CDN does not send them yet. `tool/update_chrome.py` sets `chromeFullVersion` at each release; to bump it by hand, change only that line.

When requests fail because of the `x-client-transaction-id` header (e.g. `Couldn't find the sign module`), follow `docs/fix-client-transaction-id.md`.

**Account selection strategy.** Every request of `Twitter` goes through `RegulatedFetch` (`regulated_fetch.dart`, `_QuackerTwitterClient.get()` delegates to `RegulatedFetch.instance`). It asks `AccountSelector` (`account_selector.dart`, a pure/testable policy) for an account with credits left, waits for the start time the `RequestRegulator` reserves for it, checks the account is still there with a credit (with its latest session, should it have logged in again meanwhile), sends, and retries on another account on a 429. Only rate limits count: any other error is surfaced without trying another account. The 30 s timeout counts from the moment the request leaves, not from the call. `Twitter.searchTweets`, `Twitter.getCommunityTweets` and `fetchChunkPage()` (`group/feed_chunk_page.dart`) take a `send` function to send the request in place of the client.

**Pace.** `RequestRegulator` (`request_regulator.dart`) makes an account browse at a human pace: two requests of an account on the same endpoint are spaced by `sameEndpointGap` (2 s plus a log-normal extra of about 1 s, 10 s at most, `utils/random_delay.dart`), a request of the user waits `userAfterBackgroundGap` after a background request of the same account (the requests of one gesture then leave together), and each request of the user pushes the next background request back by `sameEndpointGap`. Two background requests of an account are spaced by `sameEndpointGap` too, whatever their endpoint. Each gap is drawn once, when the request before it is reserved. `RegulatedFetch` reads its times from `appTime()`, the clock of the phone at launch followed by a stopwatch, so setting the clock of the phone changes no wait and no quota window. Its state is in memory, keyed by account and endpoint. The regulator and `AccountEndpointStatus` key an account by `accountKey()`, its lowercase screen name: its id is its CSRF token, which changes at each login. Guest requests use the key `guest`. The pacer (`group/refresh/background_refresh_pacer.dart`) gives the background refresh of the feeds its pace, from the quota of X: at most one request of an account every 29 s plus the jitter the regulator drew (`lastBackground()`), the credits left spread over the rest of the window, the last 10 credits of each window left to the user, and at most 15 catch-up requests per account and endpoint over a window (`CatchUpBudget`, a provisional window of 15 minutes until X tells its end). `planNextRefresh()` (`group/refresh/background_refresh_scheduler.dart`) picks its next request: the late chunks of the shown feed first (never loaded first), then those of the other feeds in tabs, then the chunk refreshed longest ago. A chunk is late when it was never loaded, or when it was neither refreshed nor tried for 10 minutes. The chunks of a catch-up (`lateChunksOf()`) go at the pace of the regulator while the budget lasts, the others at the normal rhythm. It takes the account that can send first, then the one with most credits, never an account already sending or refused on the endpoint. The shown feed is `ShownFeedId` (`group/refresh/shown_feed_id.dart`): the home tab on screen writes it, the main feed tells whether it shows Following or For you, and the group opened last over the tabs is on screen until it closes, whatever order the others close in. A screen opened over a feed does not change it. The screens and the refresh load the chunks `loadedChunksOf()` gives (`group/feed_source.dart`), `readLoadedChunks()` those of every feed. Tests replace `RegulatedFetch.instance` with the `ScriptedX` of `test/helpers/regulated_fetch.dart`. A few requests stay outside: the guest token, the pages read for `x-client-transaction-id`, the login, the translation and the t.co links.

**Rate limit (`429`)** is **per-endpoint** (X rate-limits per endpoint, not per account). It is tracked **in memory** by `AccountEndpointStatus` (`account_endpoint_status.dart`), keyed by `AccountEndpoint` (account key + `uri.path`), from the `x-rate-limit-remaining` / `x-rate-limit-reset` headers of **every** response. The reset time is read relative to the `date` header of the same response, so a wrong clock on the phone does not matter. Within a window the count only goes down, an answer from an older window is ignored, and a newer window starts only once the known one is over. A 429 spends the window (`rateLimitFallback` when X sends no headers). `RegulatedFetch` counts down one credit locally (`consume`) right when a request leaves, so requests sent together never exceed the quota. An unknown quota counts as available. `AccountEndpointStatus` also records the accounts X refused (`isRefused()`): a 401 on every endpoint, a 403 on its endpoint only, until a success sent after the failure (each request sent gets a growing number) or a new login of the account. A request of the user takes a refused account only when no other is left, also when X refuses it during its wait. The answer for an account deleted meanwhile is not recorded, and its 401 asks nobody to log in again. `RateLimitedException` carries the earliest reset time, shown in the error card.

`AccountSelector.pick()` draws at random among the untried accounts with a credit left, those X did not refuse first. Rate limits **short-circuit**: an account with no credit left on the endpoint is never picked, and when no untried account has a credit, `RateLimitedException` is thrown without sending anything. Errors surface through the single `ErrorCard` in `ui/errors.dart` (wrapped by `FullPageErrorWidget` when it takes the page), which gives each of these its own title and actions:
- every account is out of credits, or got a 429, on the endpoint → `RateLimitedException`;
- X answered 401, i.e. it no longer accepts the session of the account → `SessionRejectedException`, whose card offers to log in again. Logging in with an account already saved replaces it (`saveAccount()` in `accounts.dart`);
- X answered 404, which happens now and then in normal use → `NotFoundException` (thrown in `get()`), whose card only offers retry, as its primary action;
- there is no account at all → an unauthenticated (guest) request is attempted first; `NoAccountAvailableException` is thrown only if that guest request also fails.

Any other error response is surfaced as-is via `HttpException`, and the card then offers to report it as a prefilled GitHub issue. Retry simply sends the request again through `RegulatedFetch`.

Group feeds cache each chunk's tweets in `feed_group_chunk`: on open, the cache fills the list that loads the next pages, then a refresh reloads every chunk from scratch and replaces a chunk's cache only once X answered, so offline or rate-limited chunks keep theirs; each chunk then goes on from the `cursor_bottom` of its own last stored page. An empty page is stored without a cursor, and a chunk without a cursor is not searched again until the next refresh. `TweetFeedController.softRefresh()` stops loading next pages until the refreshed first page is in. A tweet already listed is not added again. `FeedCache.storeFirstPage()` (`group/feed_cache.dart`) merges a first page into that cache in a transaction, with `mergeFirstPage()`. When the page shares a post with the cache, its new posts become a page on top; otherwise the page replaces the cache. It keeps about 100 posts per chunk and announces the ids it added on `stored`, as a first page. `storeNextPage()` adds a next page below the cache, with no limit until the next first page, only if the cache still ends at the cursor the page came from, and announces it as a next page. `cachedPageAfter()` gives the next page when the cache has it, and `cachedPagesByChunk()` reads several chunks in one query. At startup, and on each `FeedChunksChanged` (emitted once groups, members, filters or subscriptions are saved), `FeedCache.purgeOrphans()` drops the cache and the refresh times of the chunks no feed is made of anymore, and `FeedCache` stores no page for them afterwards. They send one search per chunk in parallel, which the regulator spaces like any other searches of an account, and a failing chunk must not block the others: `_listTweets()` (`group/_feed.dart`) keeps what X answered and the stored tweets of the failed chunks, and the error goes to `TweetFeedController.partialError`, shown above the tweets. When part of the feed loaded, a rate limit there becomes a `FeedRateLimitedException`, whose card says the whole feed could not be loaded, when to retry, and how many subscriptions loaded out of the total. When nothing loaded, the plain `RateLimitedException` is shown. The page only fails when every chunk did.

With the "Keep the feed position" option, a feed opens on its cache without reloading it, on the tweet stored in `subscription_group.feed_position`. `PaginatedTweetList` remembers the highest tweet whose top is on the screen after each scroll, and lays the list out from that tweet (`CustomScrollView.center`), the newer tweets above it only once scrolled to, so opening there costs nothing. Scrolling to the top goes through `FeedScrollController.scrollToTop()`, which first lays the list out from its newest tweet again: `animateTo(0)` alone would stop on the remembered tweet.

### Search filters (`lib/search/`)

A search is a `SearchQuery`: the words left in the bar plus `SearchFilters`, written in X's advanced search syntax by `compose()` in the order of X's own advanced search, so the request matches what the website sends for the same filters. `SearchQuery.parse()` reads a raw query back (a saved search, a link, what the user typed) and moves to the filters only the operators the filters page can show. A quoted phrase is what the user searches for (a trend of several words comes quoted), so it stays in the bar, like anything else the page cannot show, as typed. The chips of the filters hide while the results scroll down. Typed operators move to the filters when the search is sent. `test/search/search_filters_x_test.dart` checks on recorded searches that X really applies each operator. A search loads only the tab shown, like X: People loads when it is opened.

### Database (`lib/database/`)

`repository.dart` is the single access point for SQLite (via `sqflite`). Schema changes must go through `sqflite_migration_plan` migrations — never alter the schema outside of a migration. Key entities: `Subscription`, `SubscriptionGroup`, `SavedTweet`. `feed_group_chunk_refresh` keeps, for each feed chunk, when X last answered it (`refreshed_at`), when it was last asked for (`attempted_at`), and whether its last answer held unrelated posts (`has_unrelated_posts`).

Accounts hold the authentication cookies, so they are not in SQLite: `accounts.dart` is their single access point, and keeps them in `flutter_secure_storage`, encrypted by a key the Android Keystore holds. Their keys are named after a hash of the account id, which is the CSRF token. It caches them in memory, as every request to X reads them. `accountsChanged` tells when accounts were saved, deleted or copied out of the database, once `knownAccounts` (readable without waiting) has them. Migration 34 copies them out of the old `accounts` table, then drops it even if the copy failed, so that no cookie stays in the database: the user then logs in again. Android backups leave the secure storage out (`res/xml/*_rules.xml`, named after the files of flutter_secure_storage 11): its key never leaves the device, so after a restore the user logs in again. The login webview forgets its cookies when it opens and closes, and when an account is deleted (`forgetLoginSession()`), and backups leave its files out too, so that the cookies are kept in the secure storage only.

Exported backups hold the accounts under `encryptedAccounts` (`settings/encrypted_accounts.dart`): Argon2id derives a key from a password the user picks, and AES-256-GCM encrypts them. The file states its Argon2id settings, so they can change without breaking older backups, and the import caps them, as anyone can hand over a backup. Backups made before hold them in clear under `accounts`.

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
- Go easy on comments. Avoid comments that are obvious or redundant, or that simply describe the code you're about to write.
- Put a comment right above the line it explains. A comment above a function, a class or a field describes it as a whole, never one detail of how it works.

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