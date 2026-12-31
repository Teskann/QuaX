## QuaX v5.0.1

What's new in QuaX v5.0.1:
  - Links to articles open in QuaX, and reporting an unsupported link prefills the issue (fixed #506) <sup>[[view modified code]](https://github.com/teskann/quax/commit/a92b1b1c01c4a7a62597c242c759967d194c69fe)</sup>
  - CodeRabbit reviews the pull requests, and the unused Claude review fix workflow is gone <sup>[[view modified code]](https://github.com/teskann/quax/commit/d775d973c8336521dcc0cacc6d7f0f4827f116b8)</sup>
  - Improved the automatic review of the changes made to QuaX <sup>[[view modified code]](https://github.com/teskann/quax/commit/63a45a74ad67e2d224a6617369bfe77636bc5af5)</sup>
  - Posts no longer display the wrong video after a refresh (fixed #510) <sup>[[view modified code]](https://github.com/teskann/quax/commit/6bb2e82b51e2853946a609ed6f074c258b0c86ca)</sup>
  - Links to X searches open in the search screen (fixed #477) <sup>[[view modified code]](https://github.com/teskann/quax/commit/66c1acc483dd6d55eb78440faf1f7dbd04b725be)</sup>
  - Made the Saved tab open on the first tab set in Manage folders (fixed #387) <sup>[[view modified code]](https://github.com/teskann/quax/commit/6ca14ca4c4b8f4a429793d1c089acef74e62869e)</sup>
  - Community posts can be sorted by date or by likes (fixed #374) <sup>[[view modified code]](https://github.com/teskann/quax/commit/a3fc3ce6176f18065b78998c0ea9480671d30a11)</sup>
  - Added a Lists tab to profiles (fixed #414) <sup>[[view modified code]](https://github.com/teskann/quax/commit/af37bd174a1cbd75623ed1007408ebb2cefde54a)</sup>
  - Fixed feeds, profiles and trends failing to load with an error 404 (fixed #516) <sup>[[view modified code]](https://github.com/teskann/quax/commit/ae0ba2919416fc0ea58e0a02f60f7105c8dc3014)</sup>

## QuaX v5.0.0

What's new in QuaX v5.0.0:
  - Translating a post works again (fixed #468) <sup>[[view modified code]](https://github.com/teskann/quax/commit/e5268b20bfc02a98049a051f5930ae24c713a474)</sup>
  - The onboarding asks whether to check for updates (fixed #472) <sup>[[view modified code]](https://github.com/teskann/quax/commit/7b26e71a3c8315e2767ca9ceb5c8fdce6f6a2823)</sup>
  - Updated API calls to match X website version <sup>[[view modified code]](https://github.com/teskann/quax/commit/bda1a458f969a414f9902f3a438f5cd703f68c76)</sup>
  - A post that shares a community shows its card (fixed #471) <sup>[[view modified code]](https://github.com/teskann/quax/commit/7799b1a42e8469e7de8a8715368ba05ba60d5b53)</sup>
  - Upgraded Flutter to 3.50.4 and refreshed the dependencies <sup>[[view modified code]](https://github.com/teskann/quax/commit/37e32333d4c7f16b1bcf0eeba2eb9d62b7912f5f)</sup>
  - Importing subscriptions reads the profile once, not before every page (fixed #491) <sup>[[view modified code]](https://github.com/teskann/quax/commit/9f4676b84300428c4f3ea0d341f13a6077643553)</sup>
  - Errors now say when X suspended your account, and let you appeal easily <sup>[[view modified code]](https://github.com/teskann/quax/commit/8108be1a1285d4e47c63d25c9125a62fc6cbe1b5)</sup>
  - Redesigned the accounts page. It now shows your profile pictures and which accounts are suspended (fixed #494) <sup>[[view modified code]](https://github.com/teskann/quax/commit/cea1c25f355331be8a1a185a41dd92f83a90e6bc)</sup>
  - Pages now show the shape of their content while they load (fixed #497) <sup>[[view modified code]](https://github.com/teskann/quax/commit/f83e9013070c4e4f6267190843a01b170fba2d3e)</sup>
  - 🎉 FEEDS ARE BACK! Feeds have been redesigned to avoid rate limits and account suspensions, while still providing a smooth experience. <sup>[[view modified code]](https://github.com/teskann/quax/commit/d8cb7f960fd67f2de4cdeb77e4685e98adbc0d6c)</sup>
  - Fixed several UI issues <sup>[[view modified code]](https://github.com/teskann/quax/commit/989b55c69bd3f45b9e1b12aa489914fa59a71d1f)</sup>
  - Backups no longer lose data, and the home page loads as soon as you log in <sup>[[view modified code]](https://github.com/teskann/quax/commit/2a43a2f3991bd71e2509d24be1433c03afe4d5d1)</sup>
  - QuaX has a new look <sup>[[view modified code]](https://github.com/teskann/quax/commit/2516179e4786ec265a999957aeaecd0f74c22984)</sup>
  - Articles are easier to read and show the posts they embed <sup>[[view modified code]](https://github.com/teskann/quax/commit/2a633fb7d8206ee38c0585eb2fb9b00a7df9b30b)</sup>

## QuaX v4.24.5

What's new in QuaX v4.24.5:
  - Fix profile tab reset on dependency changes (by @adem482p) <sup>[[view modified code]](https://github.com/teskann/quax/commit/da8343e3b8ed3a58a13553ce736835aff56f5885)</sup>
  - The onboarding now stays open until a backup is fully restored (fixed #458) <sup>[[view modified code]](https://github.com/teskann/quax/commit/e0052595b7ab9d51534b4e26a6d08e1869cc0064)</sup>
  - Made QuaX ready for F-Droid as a reproducible build <sup>[[view modified code]](https://github.com/teskann/quax/commit/e1df579dbe83bf895743ce40bb86eb2843de3ec5)</sup>
  - Emulator QA videos are smoother: screenrecord at 4 Mb/s instead of 8 <sup>[[view modified code]](https://github.com/teskann/quax/commit/fbfe0c5046648dc82bd4feb68a4c3d1fc6494ce5)</sup>

## QuaX v4.24.4

What's new in QuaX v4.24.4:
  - Fixed 8 security and privacy issues from an audit by Claude Fable 5.2. Those were at most medium. Please see the commit details for more information. <sup>[[view modified code]](https://github.com/teskann/quax/commit/9641427f71ffc072a430f74b2557674e220e0d97)</sup>

## QuaX v4.24.3

What's new in QuaX v4.24.3:
  - Upgraded Flutter to 3.50.1 and refreshed the dependencies <sup>[[view modified code]](https://github.com/teskann/quax/commit/6a67d3a1898ac50104880fb40ddad8ffa3711056)</sup>
  - Upgraded Flutter to 3.50.2 and refreshed the dependencies <sup>[[view modified code]](https://github.com/teskann/quax/commit/f6bd8d859aa16d355f643a141b7ead15f7f8b4e4)</sup>
  - Upgraded Flutter to 3.50.3 and refreshed the dependencies <sup>[[view modified code]](https://github.com/teskann/quax/commit/192850f7c179ba5b3397c279151976f2d7efc7e3)</sup>
  - Fixed logging in with X's new interface (fixed #341) <sup>[[view modified code]](https://github.com/teskann/quax/commit/799abdea168e7714add3ca4d2b68cd85ab4f9dc6)</sup>

## QuaX v4.24.2

What's new in QuaX v4.24.2:
  - Fixed requests failing because of a change in how X signs them (Fixed #435) (#438) <sup>[[view modified code]](https://github.com/teskann/quax/commit/f20b11d22eae0f18ae0536a0e34b0032a6bc2bf8)</sup>

## QuaX v4.24.1

What's new in QuaX v4.24.1:
  - Feeds only load part of their subscriptions for now, to lower the risk of X suspending your account <sup>[[view modified code]](https://github.com/teskann/quax/commit/b1f763c9ed790514bf0f8aebe59c9e668191f0c7)</sup>

## QuaX v4.24.0

What's new in QuaX v4.24.0:
  - Moved the Flutter update routine out of the repository <sup>[[view modified code]](https://github.com/teskann/quax/commit/81bde3684637d36b483c968173bea48bc9abea1c)</sup>
  - Restoring backups keeps the order saved posts were saved in (fixed #409) <sup>[[view modified code]](https://github.com/teskann/quax/commit/f60d7fdff64e35fdfc8e9bc2209784d4026b2d52)</sup>
  - Bug reports for errors returned by X now include every detail X gave about them, for better context <sup>[[view modified code]](https://github.com/teskann/quax/commit/6762aac9f7eafa78cb83aa85290b3507c6e09c87)</sup>
  - Attempted to reduce the risk of your account being suspended for using it with QuaX (#422) <sup>[[view modified code]](https://github.com/teskann/quax/commit/689db2c9c2b8c332e3c533dfa1e5490d91c6ad5b)</sup>
  - Authentication cookies are now stored encrypted, with a key that never leaves the device <sup>[[view modified code]](https://github.com/teskann/quax/commit/a5f3f5adae4681bb3d67aee226e30669fdc0f973)</sup>
  - Exported accounts are now encrypted with a password chosen by the user <sup>[[view modified code]](https://github.com/teskann/quax/commit/1015ead14345dc8025623b6a284ad8f5c7b09330)</sup>

## QuaX v4.23.1

What's new in QuaX v4.23.1:
  - The "Save to folder" list now follows the custom order (fixed #394) <sup>[[view modified code]](https://github.com/teskann/quax/commit/c83687ff111f304b964827b867ce6db30e0c9d7e)</sup>
  - Upgraded Flutter to 3.50.0 and refreshed the dependencies <sup>[[view modified code]](https://github.com/teskann/quax/commit/d09b3dae835877b24581ca2676675470ca207300)</sup>
  - Added an action button to download all the media of a post at once (fixed #381). It's disabled by default, you can enable it in Settings > Posts > Customize action bar. <sup>[[view modified code]](https://github.com/teskann/quax/commit/0f80cecace5b3a9b808bd97856183548e67f35e3)</sup>

## QuaX v4.23.0

What's new in QuaX v4.23.0:
  - Posts show their own time after a feed refresh (fixed #368) <sup>[[view modified code]](https://github.com/teskann/quax/commit/b48d4160a94c364f506e13a042b470c8ef6b42a1)</sup>
  - Added support for X lists (fixed #360) <sup>[[view modified code]](https://github.com/teskann/quax/commit/2d5030315eb9dc36840155f8d66abef7cd76e2d5)</sup>
  - Fixed some reposts shown as normal posts <sup>[[view modified code]](https://github.com/teskann/quax/commit/8863c71c82908573be865efebef8cbfbebd8ba64)</sup>
  - You can now subscribe to a list (fixed #372) <sup>[[view modified code]](https://github.com/teskann/quax/commit/4a8604f75149bdd80fdee0fa580594a1594ae846)</sup>
  - Long press on a link copies it (fixed #376) <sup>[[view modified code]](https://github.com/teskann/quax/commit/c02b451f96c5a3896533057314b91911763bf649)</sup>
  - Recorded spaces can now be downloaded <sup>[[view modified code]](https://github.com/teskann/quax/commit/bb5d1f063f0aeedf266ef773a2d3f7d9fb98ede6)</sup>

## QuaX v4.22.0

What's new in QuaX v4.22.0:
  - Publish the SHA-256 checksum of each APK in releases (fixed #353) <sup>[[view modified code]](https://github.com/teskann/quax/commit/d27c7b0c904a1dab769dae7d827599f2fcb9b1ce)</sup>
  - Overhauled the subscriptions page and the group editor (fixed #72, fixed #282) <sup>[[view modified code]](https://github.com/teskann/quax/commit/765ebde32e814994abf4e5208059c10b52304deb)</sup>
  - Improved X requests capture capabilities to fasten the development (by @quax-bot) <sup>[[view modified code]](https://github.com/teskann/quax/commit/a66631ac0b8e996b853423e879997cf62f142a8f)</sup>
  - Updated API calls to match X website version <sup>[[view modified code]](https://github.com/teskann/quax/commit/2206e863b7bcfebe7648f3d6d64653be68c068b9)</sup>
  - Communities can be followed and put in groups (fixed #359) <sup>[[view modified code]](https://github.com/teskann/quax/commit/b7504072a9fed8aeed315a1c448a43c9d9ef17bd)</sup>

## QuaX v4.21.1

What's new in QuaX v4.21.1:
  - Mentions, hashtags and links take the theme color right after a restart or a theme change (fixed #335) <sup>[[view modified code]](https://github.com/teskann/quax/commit/038635b5bd55bcf0e0f33289d73040e126258678)</sup>
  - Fixed "couldn't find the sign module importer" errors because of changes on X side. Implemented a more robust solution that should avoid recurring failures (Fixed #348) <sup>[[view modified code]](https://github.com/teskann/quax/commit/6bfe9d857f6323ddb075287c36b848247eb19f99)</sup>

## QuaX v4.21.0

What's new in QuaX v4.21.0:
  - Grok ads are now hidden instead of displaying an error (fixed #312) <sup>[[view modified code]](https://github.com/teskann/quax/commit/7cc3ba01c36b9c44af9bb44915d0f49c5cff5de4)</sup>
  - Subscriptions profile pics & names are now automatically updated (fixed #283) <sup>[[view modified code]](https://github.com/teskann/quax/commit/239fe2fa8d2cd6c0c85858d4413df191a8942e79)</sup>
  - The logo of the splash screen is now sharp (fixed #324) <sup>[[view modified code]](https://github.com/teskann/quax/commit/5eb25cba4ccaa61c8ab31c6e87c4c2cf62ae4d33)</sup>
  - Searches X rejects, like min_faves:10000 alone on the Top tab, now say so instead of failing (fixed #290) <sup>[[view modified code]](https://github.com/teskann/quax/commit/9050d13c5f30f7f2175e0b2b88587850168cbc7f)</sup>
  - Community notes holding a hashtag no longer break the posts that carry them (fixed #320) <sup>[[view modified code]](https://github.com/teskann/quax/commit/7370b5b6784cf89a81665cbd1be65e1f3fd541b9)</sup>
  - Upgraded Flutter to 3.47.9 and refreshed the dependencies (by @github-actions[bot]) <sup>[[view modified code]](https://github.com/teskann/quax/commit/c9f8cb41f93f7a5388d6234f02aeaab80748cdf3)</sup>
  - Added support for spaces (fixed #55) <sup>[[view modified code]](https://github.com/teskann/quax/commit/8520d627942a2fe7b23738929772dd96400cd5d8)</sup>
  - Explain that X logged an account out, and replace it when logging in again (fixed #322) <sup>[[view modified code]](https://github.com/teskann/quax/commit/f4e30d956fbfc3cfc01e6d4345dd249c2950fef4)</sup>
  - After an update, the feeds start with the release notes of the versions installed since last time <sup>[[view modified code]](https://github.com/teskann/quax/commit/8d935f7d1f637b13b65557bcf9fb09d79c7fe7ac)</sup>
  - Added an option to save the feed position across restarts (Settings > Posts > Keep the feed position) (fixed #113) <sup>[[view modified code]](https://github.com/teskann/quax/commit/5e125253f7091f01def1a8bf48a4e4aa548326fb)</sup>
  - Mentions, hashtags and links follow the theme color, in posts, descriptions and articles (fixed #330) <sup>[[view modified code]](https://github.com/teskann/quax/commit/41adad201f37926ccee13ab1eeac8df7c81d8b41)</sup>

## QuaX v4.20.1

What's new in QuaX v4.20.1:
  - Opening a community shows a progress indicator instead of an empty page <sup>[[view modified code]](https://github.com/teskann/quax/commit/afa32d3c96fe61dd123d01796d2239a3117de189)</sup>
  - Search results scroll smoothly again while the filter chips hide (fixed #311) <sup>[[view modified code]](https://github.com/teskann/quax/commit/e981164a29cf4105a2246cb9b1cae20ae942d5af)</sup>
  - Updated API calls to match X website version (by @quax-bot) <sup>[[view modified code]](https://github.com/teskann/quax/commit/45648849cb85f3a016adf7ab6d6262839440f0c7)</sup>
  - Tapping the repost button of a post opens its quotes <sup>[[view modified code]](https://github.com/teskann/quax/commit/748be4f4f30d2b6f23e00674661db4a50d7453b9)</sup>

## QuaX v4.20.0

What's new in QuaX v4.20.0:
  - QuaX has a new icon: a cleaner ℚ that fits every launcher shape <sup>[[view modified code]](https://github.com/teskann/quax/commit/eec42b793aae676af1b8475781f0226d1411a790)</sup>
  - Accents on bold or italic Unicode letters no longer show as boxes (fixed #305) <sup>[[view modified code]](https://github.com/teskann/quax/commit/c2ced5728539b19f38a5b0c3d24cfbbde991004f)</sup>
  - Upgraded Flutter to 3.47.8 and refreshed the dependencies (by @github-actions[bot]) <sup>[[view modified code]](https://github.com/teskann/quax/commit/cca8460b124be3d818656f152cb1b9d33b361cb3)</sup>
  - Added support for communities. You can now search and browse communities <sup>[[view modified code]](https://github.com/teskann/quax/commit/03d01f9c1cd4b0c438c553d6b0baa95932d0cb9b)</sup>
  - Photos and videos in tweets now have rounded corners, like the cards <sup>[[view modified code]](https://github.com/teskann/quax/commit/3fcdf4d8e611273734adb0559f9fbe907c0ef06e)</sup>

## QuaX v4.19.2

What's new in QuaX v4.19.2:
  - Groups now show the latest posts of a saved search that uses operators like list: or from: (fixed #136) <sup>[[view modified code]](https://github.com/teskann/quax/commit/9f6540543f1dbf5696e83682891f3497a4b36965)</sup>
  - Increased the number of subscriptions before reaching rate limitations in the feed by about 35% (by @uptivuptiz) <sup>[[view modified code]](https://github.com/teskann/quax/commit/6da67b7bd7f2206cbc8357311f2f3d64a919ec0e)</sup>
  - Requests no longer keep failing with an x-client-transaction-id error after x.com was briefly unavailable (Fixed #295) <sup>[[view modified code]](https://github.com/teskann/quax/commit/f4845129024b928d086baee0df6076509b1e4f1a)</sup>
  - Requests no longer fail with an x-client-transaction-id error after x.com changed how it loads its scripts (Fixed #298) <sup>[[view modified code]](https://github.com/teskann/quax/commit/a7568312a2b5cdc05687c02f182d57db919c3162)</sup>

## QuaX v4.19.1

What's new in QuaX v4.19.1:
  - Fixed some UX/UI issues from previous version (by @quax-bot) <sup>[[view modified code]](https://github.com/teskann/quax/commit/9f2bb93007f6d9e51b2b547515705649e4c3bf0e)</sup>

## QuaX v4.19.0

What's new in QuaX v4.19.0:
  - The main feed can filter accounts added to a group (fixed #177) (by @quax-bot) <sup>[[view modified code]](https://github.com/teskann/quax/commit/190e71c9e4d86b123c5393e5f62acab903e184bb)</sup>
  - Skip the client transaction id fix for reports from outdated versions <sup>[[view modified code]](https://github.com/teskann/quax/commit/beadd146ad2097cc341124adf504721e8f4699ac)</sup>
  - The feed warns about posts from people you don't follow in a card instead of a popup, without false alarms on keywords or renamed accounts (fixed #214) <sup>[[view modified code]](https://github.com/teskann/quax/commit/3476d67d48639234bbffcaaa0841fa1e8ed102ac)</sup>
  - TalkBack names every icon button, image, video control and settings switch (fixed #125) <sup>[[view modified code]](https://github.com/teskann/quax/commit/ba0ec7fb9defc445516734a15719f4ed4b947400)</sup>
  - You can now customize the posts action bar in Settings > Posts > Customize action bar (fixed #138) <sup>[[view modified code]](https://github.com/teskann/quax/commit/64788ecbdc6c032b06ce6dc537e2a2c9d3d21876)</sup>
  - You can now filter a search by language, words, accounts, replies, links, media, likes and dates with the filters button next to the search bar (fixed #288) <sup>[[view modified code]](https://github.com/teskann/quax/commit/bafaa8b14f2f6df1109c49fc5da3ebf05ffb307f)</sup>

## QuaX v4.18.1

What's new in QuaX v4.18.1:
  - Long Grok questions can be expanded and no blank is left above a Grok conversation (fixed #210) <sup>[[view modified code]](https://github.com/teskann/quax/commit/1bcfbe6cc94c81ae335e270461e8d62580eed5d7)</sup>
  - Fixed requests failing because X changed how it loads the transaction id sign module (Fixed #272) <sup>[[view modified code]](https://github.com/teskann/quax/commit/bd867a10ad006716679f0d6d702e4a602e4e12bb)</sup>

## QuaX v4.18.0

What's new in QuaX v4.18.0:
  - New version workflow now bumps major/minor/patch from the latest tag <sup>[[view modified code]](https://github.com/teskann/quax/commit/d84a103c9444f9bca3e7277bbc6bc4bf1b6dee81)</sup>
  - Errors about the X client transaction id are now fixed automatically by an AI, within the hour <sup>[[view modified code]](https://github.com/teskann/quax/commit/4b1595f48a259d8ef0b45c654d238a8f758a5850)</sup>
  - Added a way to use QuaX with a mocked X server that serves what was recorded for test suite. This will allow CI QA testing. <sup>[[view modified code]](https://github.com/teskann/quax/commit/d66297f8c01b26f27a91f37d6f902e967b2ed9b4)</sup>
  - Added support for polls with images (fixed #216) <sup>[[view modified code]](https://github.com/teskann/quax/commit/b5c1fd7c654294af39b5e4222080b376fbcb0ebc)</sup>
  - Fixed the poll text display on light themes <sup>[[view modified code]](https://github.com/teskann/quax/commit/530cc5cee2d07869caf80ffe3ba73a1e430f9136)</sup>
  - Setup QuaX to run Maestro tests including in Github Action runners. Cloud AI agents can now do QA testing easily and record videos of their work as a proof. <sup>[[view modified code]](https://github.com/teskann/quax/commit/dfe22e527cd7cb502dccdef6fe9ae9d46e33f315)</sup>
  - Protected profiles say their posts are protected instead of showing an error (fixed #253) (by @quax-bot) <sup>[[view modified code]](https://github.com/teskann/quax/commit/57393f0e193b4f36fd990eea7dff38fd71f31a01)</sup>
  - Enabling the Search tab in the home settings no longer crashes the home screen (fixed #213) <sup>[[view modified code]](https://github.com/teskann/quax/commit/0fbc04e727f6068bc8f210f2275f10c8e7eeaefe)</sup>
  - Fixed error when dragging a subscription to reorder it (fixed #163) (by @evandrodevbr) <sup>[[view modified code]](https://github.com/teskann/quax/commit/d3997ed84c3c696ce6796fd30349ec75b2f12c10)</sup>
  - Fixed the crash when the language is Esperanto (fixed #217) <sup>[[view modified code]](https://github.com/teskann/quax/commit/e0b919a084baeb02a231ca8ede36ad2f63d43561)</sup>
  - The screen no longer turns off while a video plays (fixed #178) <sup>[[view modified code]](https://github.com/teskann/quax/commit/d310651edc72587f305af14d522973c75a5cf71f)</sup>
  - Importing a backup now restores the home tabs, group tabs included (fixed #209) <sup>[[view modified code]](https://github.com/teskann/quax/commit/657ba269f7a5709e650aa01d42c0295d2fdad713)</sup>

## QuaX v4.17.0

What's new in QuaX v4.17.0:
  - Fixed #219 "Couldn't find the sign module" issues <sup>[[view modified code]](https://github.com/teskann/quax/commit/a05afe0c4a644b2aca41d3b9a9b8b5841de1d52c)</sup>
  - Upgraded Flutter to 3.47.7 and refreshed the dependencies (#218) (by @github-actions[bot]) <sup>[[view modified code]](https://github.com/teskann/quax/commit/ced462d92a94dbef1e32959150a79bc58eec8349)</sup>
  - Fixed broken fullscreen on some videos <sup>[[view modified code]](https://github.com/teskann/quax/commit/f0e035086c1a8988723f0c98f081696f1a860bbe)</sup>

## QuaX v4.16.0

What's new in QuaX v4.16.0:
  - Fixed "Get it on Obtainium" button link <sup>[[view modified code]](https://github.com/teskann/quax/commit/d267d7fbfaa4e8aeb8db3489ec0e87231888d35d)</sup>
  - Improved CI automation <sup>[[view modified code]](https://github.com/teskann/quax/commit/5ac39a458a62bec3b1b66298b41bf6ddd9f3fe7e)</sup>
  - Setup an automated workflow for bug triage and support <sup>[[view modified code]](https://github.com/teskann/quax/commit/4b203dd88e835f2b5592da2812b3919b379bca80)</sup>
  - Added an onboarding wizard for new users <sup>[[view modified code]](https://github.com/teskann/quax/commit/e3961afefced320f8b24a38798391b17d353acfc)</sup>
  - Refactored Github Actions <sup>[[view modified code]](https://github.com/teskann/quax/commit/cc213b12cd185fce5a5add3724fa78344d954b26)</sup>
  - Fixed login with Google and other login issues <sup>[[view modified code]](https://github.com/teskann/quax/commit/ece7270a7170263df8a42fe5ef4ce8a5321825dd)</sup>
  - Upgraded Flutter to 3.47.6 and refreshed the dependencies (by @github-actions[bot]) <sup>[[view modified code]](https://github.com/teskann/quax/commit/153e90da9442c0e85dd61a14a46973fd67df3c0e)</sup>
  - Added support for image carousel websites and grok share (#186) (by @AdNenio) <sup>[[view modified code]](https://github.com/teskann/quax/commit/49e9d8fa16cfe420057e7c05543fdad7aa072964)</sup>
  - Increased the default text size a bit (for fresh installs) <sup>[[view modified code]](https://github.com/teskann/quax/commit/df62b1c1d8ff4b00ede0f8ccaf300d57c4d7b6fa)</sup>
  - Introduced @quax-bot to manage issues <sup>[[view modified code]](https://github.com/teskann/quax/commit/f0a82b3d64fab690b7cd54ab0fad37a13f56efe4)</sup>
  - Made QuaX use the latest X APIs (fixed #204). As a consequence, the *Media* tab is now split into videos / photos. <sup>[[view modified code]](https://github.com/teskann/quax/commit/b6248b967fbdb73e3a5045ca9abd4a46854ffc4d)</sup>
  - QuaX now appears in the Android share menu (fixed #84) <sup>[[view modified code]](https://github.com/teskann/quax/commit/a3d26506621d097b6664cac618e66e3c169cef52)</sup>
  - Downloading a video now saves the quality you are watching (fixed #135) <sup>[[view modified code]](https://github.com/teskann/quax/commit/0ed96cf419a459b750dd713603cc5e1d3c37a03d)</sup>

## QuaX v4.15.0

What's new in QuaX v4.15.0:
  - Fixed minor issues in the error reporting widget <sup>[[view modified code]](https://github.com/teskann/quax/commit/19412aaff4fbecf9bc72f7ee9efb1e74a5dd7937)</sup>
  - Someone deleted their tweet ? You can now open deleted tweets in one click on web.archive.org <sup>[[view modified code]](https://github.com/teskann/quax/commit/119b76f1beffdcdaa6947c777081b21596e1f452)</sup>
  - Fixed parsing issues when opening tweets reserved for subscribers (fixed #188), improved test coverage <sup>[[view modified code]](https://github.com/teskann/quax/commit/a49059357d734399fac253f1bc1be181a763fac6)</sup>
  - Bug reports now include links to profiles, not simply the username <sup>[[view modified code]](https://github.com/teskann/quax/commit/ab15bb64e7bf1b3865c772728f0bc2d544630f09)</sup>
  - Better management of rate limitations <sup>[[view modified code]](https://github.com/teskann/quax/commit/6dca79698b5a9e7d4c779c06920cf2cbf38dd83c)</sup>
  - Fixed some UI issues (including #183) and redesigned poll results <sup>[[view modified code]](https://github.com/teskann/quax/commit/0cee4489bccfcc781ad2e7c52121331df8a77841)</sup>
  - Fixed #106, login issues when animations are disabled <sup>[[view modified code]](https://github.com/teskann/quax/commit/a99badcbf582627ec12b9737aa1fe7e6952c32b6)</sup>
  - GIFs are now downloaded as a MP4 video instead of a JPEG (on X, GIFs are videos) (fixed #182) <sup>[[view modified code]](https://github.com/teskann/quax/commit/3cb280753d294675b239ac359b158f5167b7cbe3)</sup>
  - Fixed crashes when too many videos are opened with a better memory management system <sup>[[view modified code]](https://github.com/teskann/quax/commit/325eebc6a642958bca8a0fbdf4bc50d2094be031)</sup>

## QuaX v4.14.0

What's new in QuaX v4.14.0:
  - Upgraded Flutter to 3.47.5 and refreshed the dependencies (by @github-actions[bot]) <sup>[[view modified code]](https://github.com/teskann/quax/commit/8db43304983ae3e59b34c273102dc34691cc20ce)</sup>
  - Improved errors display in the app. Now you can report bugs in one click <sup>[[view modified code]](https://github.com/teskann/quax/commit/525fb68435b89ea6e8c54c7b06ec2d0243c45e9a)</sup>
  - **Fixed on demand file index issues, caused by a change in X servers (fixed #155)** <sup>[[view modified code]](https://github.com/teskann/quax/commit/d913af18c03da30bbd5181f3c847c497cc4d3e40)</sup>

## QuaX v4.13.4

What's new in QuaX v4.13.4:
  - Upgraded Flutter to 3.47.4 and refreshed the dependencies (by @github-actions[bot]) <sup>[[view modified code]](https://github.com/teskann/quax/commit/ff8bb2a0e89bf8e8f956ffd96beff94297a14e9d)</sup>

## QuaX v4.13.3

What's new in QuaX v4.13.3:
  - Fixed dart issues and some minor bugs <sup>[[view modified code]](https://github.com/teskann/quax/commit/271ffcab4850e67e9964d877e0774279d5428d45)</sup>
  - Fixed #187 - Adding new account to group will throw error <sup>[[view modified code]](https://github.com/teskann/quax/commit/8294c05d95b02ff321c8daef21ed0ebcdbfec6a5)</sup>
  - QuaX now opens links in its own task (fixed #184) <sup>[[view modified code]](https://github.com/teskann/quax/commit/353316cf0419b08bdcfce8abf32e89a7f13c4f18)</sup>
  - Improved CI automation and safety <sup>[[view modified code]](https://github.com/teskann/quax/commit/28f4e04aefc1e198b3eaa25a2b90d1321984a92b)</sup>

## QuaX v4.13.2

What's new in QuaX v4.13.2:
  - Fixed display of some deleted tweets that lead to errors <sup>[[view modified code]](https://github.com/teskann/quax/commit/486111982963c25b027ed45f8e8da39dc4cf98c9)</sup>

## QuaX v4.13.1

What's new in QuaX v4.13.1:
  - Migrated to Flutter 3.47.2, migrated dependencies, migrated to Java 25, Gradle 9.3.1 <sup>[[view modified code]](https://github.com/teskann/quax/commit/9dbbc84831820b1b75af4c47cf5d12a0f9d3f898)</sup>
  - Added automated tests to improve QuaX stability over time. <sup>[[view modified code]](https://github.com/teskann/quax/commit/3b8d37280d79c5a83f6dbbd98d5f7bdb72669a39)</sup>
  - Added tests for X API response parsing, with data that is automatically extracted from a regular x.com browsing session. This will improve a lot the maintainability and reduce the time needed to release an update in case X breaks their APIs, which happens often. This will also help us a lot to provide a reliable solution for the **feed issues** that have been reported lately. <sup>[[view modified code]](https://github.com/teskann/quax/commit/081106c407dcc689c0eff5b0a4dfb6db9a95f50e)</sup>
  - Fixed #178 - Keep screen awake while a video is playing <sup>[[view modified code]](https://github.com/teskann/quax/commit/ff0277779d888ae0167e89ba17eeb1277ac966dc)</sup>
  - Fixed #173 - Hide retweets and replies if asked in the feed/groups <sup>[[view modified code]](https://github.com/teskann/quax/commit/9b54768fa6650f2480be1c2d1906b9cfc081d70f)</sup>
  - Fixed UI issues that have been introduced by the migration to `material_ui` <sup>[[view modified code]](https://github.com/teskann/quax/commit/6897bf874dcee903d9f14c122203d850f83de9d2)</sup>
  - Hot fixed a crash at startup on release builds <sup>[[view modified code]](https://github.com/teskann/quax/commit/15b7f32eff920db963dc37e81088934cc4e09c84)</sup>

## QuaX v4.13.0

What's new in QuaX v4.13.0:
  - Migrated the video player to `better_player_plus`. Previous implementation with `media_kit`, introduced in 4.10.0, lead to several regressions on the video player. It also produced memory corruption issues that often lead to the app crashing and lowered the app's security. You're welcome to provide feedback on Discord <sup>[[view modified code]](https://github.com/teskann/quax/commit/80c2c0dfebc3d4ea0e3020a61c4af04cc39855e0)</sup>
  - Added an invitation to join the QuaX Discord at startup and updated the Discord link <sup>[[view modified code]](https://github.com/teskann/quax/commit/1ced56396ebe62f2ac33fd87fb7100090883cf58)</sup>

## QuaX v4.12.1

What's new in QuaX v4.12.1:
  - 📁 Made the "save to folder" list scrollable so it no longer overflows when you have many folders <sup>[[view modified code]](https://github.com/teskann/quax/commit/ffea8688769b0bba0a8a4008e3ac051ae7c0a4f3)</sup>
  -  👥 Fixed group popup buttons overflowing off-screen in some languages; "toggle all" is now a discreet button above the list (fixed #167) <sup>[[view modified code]](https://github.com/teskann/quax/commit/7012ff8fd003282980128a0ab1cd30f7879df8be)</sup>
  - 🔗 Added an option to open links inside the app instead of your default browser. Enable it in Settings → General → "Open links in the app". Off by default. (fixed #42) <sup>[[view modified code]](https://github.com/teskann/quax/commit/cb5927c23e4cf588026540a46b62342021597288)</sup>
  - 💬 Introducing the QuaX Discord community ! 🎉 It has never been easier to get support, discuss features, and give feedback ! → [https://discord.gg/K7UHuywPWD](https://discord.gg/K7UHuywPWD) <sup>[[view modified code]](https://github.com/teskann/quax/commit/8f0a961ac0bea29d72696a56bb51332f4c1c6c01)</sup>
  - Upgraded Flutter to 3.44.8 <sup>[[view modified code]](https://github.com/teskann/quax/commit/e48813ad5ec3656401161fa24fd8b0aafb01b869)</sup>

## QuaX v4.12.0

What's new in QuaX v4.12.0:
  - 🔗 Added intent filters for fixupx.com URLs (#164) (by @uptivuptiz) <sup>[[view modified code]](https://github.com/teskann/quax/commit/8ccdcd2ee57708318127a9f832fd0f7c0077fa22)</sup>
  - 📶🎬 You can now save data by customizing the video pre-fetching duration. ➡️ `Settings` > `Medias` > `Video prefetch duration` <sup>[[view modified code]](https://github.com/teskann/quax/commit/88057e0ed7bffc13828e329d21d3be10ccf6cbe9)</sup>
  - 🎬 Improved video player stability and limited the number of GIFs that can be played simultaneously on a media grid to avoid lags and freezes <sup>[[view modified code]](https://github.com/teskann/quax/commit/5b2328ea83e4b61dc860d335471ad481f1f64f3c)</sup>
  - 🔖📁 Introducing folders for saved posts ! Long press on the "save" button of a post to select a folder. <sup>[[view modified code]](https://github.com/teskann/quax/commit/6403a1ba157c892bd263e0f22abc610d45a62210)</sup>
  - ❤️ You can now like posts ! Likes stay on your device. X cannot know what you like. You can find liked posts in the "Likes" folder of the *Saved* tab. (Fixed #143) <sup>[[view modified code]](https://github.com/teskann/quax/commit/8921f4024ff26804cdee9b4e3011a73135e6bb30)</sup>
  - ⚙️ Split options to select the media quality for images and videos. Now they are independent <sup>[[view modified code]](https://github.com/teskann/quax/commit/4984b4e0a254b6839d0b8b0463faf5e8cccdffa5)</sup>

## QuaX v4.11.0

What's new in QuaX v4.11.0:
  - 👤 You can now **import more than 70 subscriptions** per account (fixed #153, #109, #37). ⚠️ Be careful that too many subscriptions might lead to rate limitations ! <sup>[[view modified code]](https://github.com/teskann/quax/commit/787906b3a6ea165b64d57c547d507a2e75034824)</sup>
  - 📜 Infinite scroll is now supported for *Followers* / *Following* lists (fixed #150) <sup>[[view modified code]](https://github.com/teskann/quax/commit/71367f3caf1258aa9a43c08f9544f0713e75d4c1)</sup>
  - ⚙️ Added an option to select the default tab for the home feed (*Following* / *For You*). Defaults to *Following* <sup>[[view modified code]](https://github.com/teskann/quax/commit/21404ad8e0d53bd7946b4dcd68bfbfea9ade1c5e)</sup>
  - 📱 Fixed UI components being hidden behind the Android navigation bar (fixed #161) <sup>[[view modified code]](https://github.com/teskann/quax/commit/aa897da608633c1d2237e96407253792e44a4292)</sup>
  - ⚙️ You can now customize the number of columns in the media grids (for both search & profile medias) ➡️ `Settings` > `Media` > `Media grid columns` (addressed #151) <sup>[[view modified code]](https://github.com/teskann/quax/commit/409dba6a35290f5c3983ed5377f75201ba6e2ea1)</sup>
  - 🎬 Fixed an issue in GIFs that introduced a small lag before looping (regression from 4.10.0) <sup>[[view modified code]](https://github.com/teskann/quax/commit/abca5d833a5680a5de0fc8a545f52e7a9760d7c5)</sup>

## QuaX v4.10.0

What's new in QuaX v4.10.0:
  - 🎬 Fully reimplemented the **video player**. This should address most of video-related issues, especially the unability to replay videos. This should also fix video playback on some devices without system codecs (#140, #126) as now ffmpeg is embedded in the apk. This implements subtitles support, an option to select video quality, better stability for background playing and double tap to go forward/backward. Technically, it now depends on <sup>[[view modified code]](https://github.com/teskann/quax/commit/c8e33d90f3f588fdad06fb02db2316724b3ec0a6)</sup>
  - Fixed an issue when some tweets are sometimes truncated <sup>[[view modified code]](https://github.com/teskann/quax/commit/649d0d2a9434fe2649f61ef9ca6d8ce4bd1e9985)</sup>
  - 🧵 Redesigned how threads look. The thick-colored band on the left is gone. Tweets of a thread now sit in a single card, linked by a subtle connector line between profile pictures (like on X). Threads are much cleaner to read,   and two threads following each other in the timeline are no longer mistaken for one. <sup>[[view modified code]](https://github.com/teskann/quax/commit/3fc4b81eae1cdfb9bf1da3a887997e1ab9c00472)</sup>
  - Added a **"Media"** tab to search <sup>[[view modified code]](https://github.com/teskann/quax/commit/4c3ade6b5a296cb3cb5612a6e67438e0f1825acf)</sup>
  - ⚙️ Reorganized and classified settings more precisely <sup>[[view modified code]](https://github.com/teskann/quax/commit/0f30df264dde5c601cccd0cde2fa0f9bbde7d345)</sup>

## QuaX v4.9.3

What's new in QuaX v4.9.3:
  - Upgraded Flutter to 3.44.4, upgraded dependencies and fixed Dart issues <sup>[[view modified code]](https://github.com/teskann/quax/commit/24d80713fd142338b5abd2fe6208214cc3c49de7)</sup>
  - Added health-aware account selection to mitigate 404/429 errors. Replaced the random per-request account selection with a strategy that tracks each account's health and retries on another account when X returns an error. This addresses #147, #148, #149, #156 and #154 <sup>[[view modified code]](https://github.com/teskann/quax/commit/9debe26101269342edba3bb467984ffe6a7bfbae)</sup>
  - Fixed #154 - `"type 'Null' is not a subtype of type 'Map<String, dynamic>'"` <sup>[[view modified code]](https://github.com/teskann/quax/commit/cde65d107637b4d5174d26ac546d8e5282f133bd)</sup>

## QuaX v4.9.2

What's new in QuaX v4.9.2:
  - Fixed on demand file issues regarding x-client-transaction-id (many thanks you @clintonalee for the solution) (#155) <sup>[[view modified code]](https://github.com/teskann/quax/commit/861f8048165444baf048544846f399020a687a9d)</sup>

## QuaX v4.9.1

What's new in QuaX v4.9.1:
  - Upgraded Flutter to 3.44.1 and updated dependencies. Migrated to infinite_scroll_pagination v5. This is a major change in terms of implementation. Please report any issue with infinite scroll you could face with this release. <sup>[[view modified code]](https://github.com/teskann/quax/commit/16ccde98d3a54beb3e1f01a5f588ca71c0cb6d5d)</sup>

## QuaX v4.9.0

What's new in QuaX v4.9.0:
  - Fixed #141 - Some tweets don't appear in feeds and search results <sup>[[view modified code]](https://github.com/teskann/quax/commit/327114fe16ae2cba50bb8e9eb64b65acd01fd148)</sup>
  - Feeds now stay visible while they are being refreshed <sup>[[view modified code]](https://github.com/teskann/quax/commit/f41fcb7a9d70b433d4afc3acd681af13073a248b)</sup>
  - Seamless tweet opening: show opened tweet instantly while loading replies <sup>[[view modified code]](https://github.com/teskann/quax/commit/b1e47d605a8987ff7f3667471cbdadad7a6d8e74)</sup>
  - Fixed content being hidden behind the Android Navigation Bar when opening a tweet <sup>[[view modified code]](https://github.com/teskann/quax/commit/9e949cbff6d25705367c495f85652ed5e1ecf6f1)</sup>
  - Added video support for seamless tweet opening <sup>[[view modified code]](https://github.com/teskann/quax/commit/5ad1efa4ec67c1d8195ad2e8bf6018ab7833dd49)</sup>

## QuaX v4.8.2

What's new in QuaX v4.8.2:
  - Fixed #144 - Can't load posts on 4.8.1 <sup>[[view modified code]](https://github.com/teskann/quax/commit/16c851d33a5ef92650650660e212849439f81897)</sup>

## QuaX v4.8.1

What's new in QuaX v4.8.1:
  - Display impressions count on posts (by @lebakassemmerl) <sup>[[view modified code]](https://github.com/teskann/quax/commit/75fd7f8ea288c5535a6147cb398e903859645ab7)</sup>

## QuaX v4.8.0

What's new in QuaX v4.8.0:
  - Search results in the *Top* and *Latest* tabs **now support infinite scroll**, instead of stopping after the first results (implemented #44) <sup>[[view modified code]](https://github.com/teskann/quax/commit/409570115425c4ed7b66577b16e6c0746f96b455)</sup>

## QuaX v4.7.1

What's new in QuaX v4.7.1:
  - Removed all unused strings from translation files. Translation files are now sorted by key and are fully covered. <sup>[[view modified code]](https://github.com/teskann/quax/commit/b4034a251ea55ae58eac8866d6056bb2fbb3b7db)</sup>
  - Implemented #17 - Keep position in group feeds after actions <sup>[[view modified code]](https://github.com/teskann/quax/commit/d801551137d38cc1f3d1d6052ef7c798e38b6b04)</sup>
  - Upgraded Flutter to 3.41.9, updated dependencies <sup>[[view modified code]](https://github.com/teskann/quax/commit/d4cf1bac40a976810bf0a8b27cc9d1842c024b06)</sup>
  - Fixed posts not being shown on some profiles (Tweets / Tweets & Replies tabs) <sup>[[view modified code]](https://github.com/teskann/quax/commit/c9ec545020db0b07bc72f48950fa4ffcca157a8c)</sup>
  - Added a search bar to the subscriptions list, making it easier to find a followed account when you have many of them <sup>[[view modified code]](https://github.com/teskann/quax/commit/c9d40f2e3d70654d122e824370a11f1f280020a1)</sup>

## QuaX v4.7.0

What's new in QuaX v4.7.0:
  - Cleaned repository, removed unused files <sup>[[view modified code]](https://github.com/teskann/quax/commit/52076e4cd19f3ee48cc6b8e8816fd735d26ac808)</sup>
  - Prepare reproducible build for future F-Droid publication. QuaX now recommends using `fvm` instead of raw `flutter` to force a specific flutter version for the build. Removed flavor-based behavior that led to differences between GitHub builds and F-Droid builds. <sup>[[view modified code]](https://github.com/teskann/quax/commit/cf3732208ed933b8e84011bd70cc0158ecf0e337)</sup>
  - Fixed #92 - Media tab stops loading new posts at one point - Inspired by @j-fbriere's fix on Squawker <sup>[[view modified code]](https://github.com/teskann/quax/commit/125f1a518fd99e8c83970c2d98b8979981186d7a)</sup>
  - [UI Improvement] Brand new view for the "Media" tab on profiles ! Now, medias are displayed in a staggered grid. This fully completed #20. <br/> <img width="360" height="800" alt="image" src="https://github.com/user-attachments/assets/2fe7ba1f-2306-4369-a90c-f5fd3dd137e6" /> <sup>[[view modified code]](https://github.com/teskann/quax/commit/4a0f803b13f9a1e5d48b03e841729bd8ae2289ee)</sup>

## QuaX v4.6.1

What's new in QuaX v4.6.1:
  - Updated readme and documentation <sup>[[view modified code]](https://github.com/teskann/quax/commit/0fdef571759745e852aa54bd0b95a20080958379)</sup>
  - Upgraded Android SDK to 37 (Android 17) and upgraded android NDK to 29.0.14206865. <sup>[[view modified code]](https://github.com/teskann/quax/commit/ae2b8855f7ef1e1508e90ed544ef6a86f2121216)</sup>
  - Upgraded Flutter to 3.41.7, upgraded dependencies <sup>[[view modified code]](https://github.com/teskann/quax/commit/c5b264b34ac6177488ab5cd0421d990b05df895e)</sup>
  - Fixed medias not appearing in the gallery after download <sup>[[view modified code]](https://github.com/teskann/quax/commit/fc471839cac5394fa56fbf18a35967ee1ade03bc)</sup>
  - QuaX is now fully translated in the following languages: 🇸🇦 Arabic, 🇧🇾 Belarusian, 🇧🇾 Belarusian Latin, 🇪🇸 Catalan, 🇨🇿 Czech, 🇩🇪 German, 🇬🇧 English, Esperanto, 🇪🇸 Spanish, 🇪🇪 Estonian, 🇪🇸 Basque, 🇫🇷 French, 🇮🇳 Hindi, 🇮🇩 Indonesian, 🇮🇹 Italian, 🇯🇵 Japanese, 🇰🇷 Korean, 🇮🇳 Malayalam, 🇳🇴 Norwegian Bokmål, 🇳🇱 Dutch, 🇵🇱 Polish, 🇵🇹 Portuguese, 🇧🇷 Portuguese (Brazil), 🇷🇴 Romanian, 🇷🇺 Russian, 🇹🇷 Turkish, 🇺🇦 Ukrainian, 🇻🇳 Vietnamese, 🇨🇳 Chinese (Simplified), 🇹🇼 Chinese (Traditional). The missing translations have been generated with AI, feel free to fix them if they are inaccurate. <sup>[[view modified code]](https://github.com/teskann/quax/commit/a22b2975bf071ef553564adbb6e2eac0bab30480)</sup>

## QuaX v4.6.0

What's new in QuaX v4.6.0:
  - [PRIVACY IMPROVEMENT] Removed dependency on external [x-client-transaction-id generator](https://github.com/Teskann/x-client-transaction-id-generator) to compute `x-client-transaction-id` HTTPS headers. Now, everything is computed locally, inside QuaX itself. Done porting [XClientTransaction](https://github.com/iSarabjitDhiman/XClientTransaction/) to Dart. <sup>[[view modified code]](https://github.com/teskann/quax/commit/95ed1684bbd35690ebb8aee1972fd2d9189b2ca7)</sup>
  - Fixed #134 - "Oops! Something went wrong 🥲" when opening some profiles <sup>[[view modified code]](https://github.com/teskann/quax/commit/40a975ca06fafdfc52cbeff72140e9d418e2e7a2)</sup>
  - Fixed #95 - Prevented fetching videos automatically before playing if autoplay is disabled <sup>[[view modified code]](https://github.com/teskann/quax/commit/f0d68cc21c985fa54b5bf152ff19d024d84a7c10)</sup>

## QuaX v4.5.0

What's new in QuaX v4.5.0:
  - Upgraded Flutter and packages <sup>[[view modified code]](https://github.com/teskann/quax/commit/4e46170054a12a55d6496d74ca2701e859c1e99e)</sup>
  - Added support for articles. Supported article content: text, images, videos, code blocks, quotes, links, mentions, titles, ordered lists, unordered lists, bold text, italic text, dividers. Translation is not supported in articles, so "Translate" button is removed on tweets that contain an article. The same way, "Share tweet content" options are not available for articles (text remains selectable). Articles are displayed as a preview when the tweet is not opened. Open the tweet to see the full content. Articles can be saved, but for complexity reasons, only the preview is saved for offline access, network is required to read the full content of a saved article. Please report any issue related to this new feature. It has been implemented by reverse-engineering x.com's APIs based on examples I had access to, some contents might not be parsed correctly. (#53) <sup>[[view modified code]](https://github.com/teskann/quax/commit/a2b47a7b9ede7fe150a0c4207535aea1fa970451)</sup>
  - Updated Vietnamese translation (#124) (by @chemchetchagio) <sup>[[view modified code]](https://github.com/teskann/quax/commit/4f4d03f53bbdc1a34024bc7a7a0f34a9af9e2cf2)</sup>

## QuaX v4.4.1

What's new in QuaX v4.4.1:
  - Fixed #115 replies being included when they shouldn't (by @AdNenio) <sup>[[view modified code]](https://github.com/teskann/quax/commit/1570379868eb929e1c5c0bed7bc1b067add89410)</sup>

## QuaX v4.4.0

What's new in QuaX v4.4.0:
  - Ported "share tweet as image" feature from Squawker with higher quality rendering (implemented #64) (#118) (by @AdNenio) <sup>[[view modified code]](https://github.com/teskann/quax/commit/7353e6ae05f20d7a0d28d48d0be5ecebe5f3886f)</sup>
  - Improved the "share" menu (when sharing a tweet) <sup>[[view modified code]](https://github.com/teskann/quax/commit/29e5a2c45356c4b0c9cb16b242566df8f4f90e3e)</sup>
  - Rolled back `webview_flutter` version to fix login issues on some devices (fixed #106) <sup>[[view modified code]](https://github.com/teskann/quax/commit/07f7b1906c7e554244260f32ece5b13803546aec)</sup>
  - Added an option to hide subscriptions from main feed (implemented #54) <sup>[[view modified code]](https://github.com/teskann/quax/commit/7ba60b0a49cc91d75017ea950350c4ea4c7ae3d1)</sup>

## QuaX v4.3.0

What's new in QuaX v4.3.0:
  - Added support of community notes (#114) <sup>[[view modified code]](https://github.com/teskann/quax/commit/769b2bc850c4d166df3ecfcca3d7027f5bffbfa5)</sup>

## QuaX v4.2.8

What's new in QuaX v4.2.8:
  - Added the possibility to view and save user profile picture and banner (fixed #94) <sup>[[view modified code]](https://github.com/teskann/quax/commit/f4f5fcd58f2fdaaff19bde182436e44ba5b0293d)</sup>

## QuaX v4.2.7

What's new in QuaX v4.2.7:
  - Fixed a bug leading to stack traces appearing in app and improved display of quoted tweets (PR #108) (by @AdNenio) <sup>[[view modified code]](https://github.com/teskann/quax/commit/ec527cdb026cd63df904ec1605fbb55b6a422d17)</sup>
  - Enabled text selection within tweets (fixed #107) <sup>[[view modified code]](https://github.com/teskann/quax/commit/e9d549dd113ae53a963b3569710c8f8c5e1e1a34)</sup>

## QuaX v4.2.6

What's new in QuaX v4.2.6:
  - Re-enabled Impeller, as Flutter 3.41.1 [fixed the /e/OS issue with the WebView](https://github.com/flutter/flutter/issues/172622) (see #45) <sup>[[view modified code]](https://github.com/teskann/quax/commit/389fc2bd88d474730f1a5d781f5b8de4beee0bcb)</sup>
  - Added an option to open the link in the default browser in case it could not be opened by QuaX <sup>[[view modified code]](https://github.com/teskann/quax/commit/9a327d49403670d92596205caebd2a8780b2d47b)</sup>
  - Fixed issues with event posts (fixed #105) <sup>[[view modified code]](https://github.com/teskann/quax/commit/4b9bf10b9b68bbd96dce2d6ba5d7c111197f2b20)</sup>
  - Fixed support of `t.co` links <sup>[[view modified code]](https://github.com/teskann/quax/commit/737291c6ae99a207514ec2ccc0a2c6b711f2e2f8)</sup>

## QuaX v4.2.5

What's new in QuaX v4.2.5:
  - Updated Vietnamese (#97) (by @chemchetchagio) <sup>[[view modified code]](https://github.com/teskann/quax/commit/3e4d2bbaa4aab54db9888c069fb6647594de8ab1)</sup>
  - Fixed #103 - Broadcast posts errors <sup>[[view modified code]](https://github.com/teskann/quax/commit/022ef84b07a097f8a5d9aafdafaa5152d7f22e57)</sup>
  - Removed "refresh subscriptions" button, as it relied on an X API that is not accessible without authentification, closing #14 and #102 <sup>[[view modified code]](https://github.com/teskann/quax/commit/98379427782d6dc370c79c09ba97962e65d1f183)</sup>
  - Added popups to explain why logging in is required. Inform users that this does not enable interacting with posts, which is misleading for newcomers (see #99 and forum posts) <sup>[[view modified code]](https://github.com/teskann/quax/commit/081d7725854b70479c49efc645a65df6957086fd)</sup>
  - Updated Flutter to 3.41.1 and updated dependencies <sup>[[view modified code]](https://github.com/teskann/quax/commit/aac070531fd8f80cacf0315fa62e8386cff21e34)</sup>
  - Fixed and improved changelog and release notes generation <sup>[[view modified code]](https://github.com/teskann/quax/commit/b81d765f60ef3bfddad19aff55a15a3caa8fc494)</sup>

## QuaX v4.2.4

What's new in QuaX v4.2.4:
  - Fixed #91 - Opening the x.com post/profile link with QuaX redirects to main menu <sup>[[view modified code]](https://github.com/teskann/quax/commit/5933535307cb35decca53ed251e9bc8fa53539b3)</sup>

## QuaX v4.2.3

What's new in QuaX v4.2.3:
  - Updated dependencies <sup>[[view modified code]](https://github.com/teskann/quax/commit/7ce5620e2127d76d63bc533296f101624fec2e54)</sup>
  - Improved link handling (fixed #89 and fixed #67) and added an option to set the default tab for profiles (fixed #62) <sup>[[view modified code]](https://github.com/teskann/quax/commit/c0642f908a850dc90a2b533f9aee7c00749bb5ef)</sup>
  - Implemented a more robust way to tag contributors in release notes <sup>[[view modified code]](https://github.com/teskann/quax/commit/a399d4b50ff797ed6c5cd7d2fe0fdafcce6893e1)</sup>

## QuaX v4.2.2

What's new in QuaX v4.2.2:
  - Untracked files that could be generated, updated the documentation <sup>[[view modified code]](https://github.com/teskann/quax/commit/afe396ab73713908a77d0bfe98640c6e43e27978)</sup>
  - Untracked files that could be generated, updated the documentation <sup>[[view modified code]](https://github.com/teskann/quax/commit/36ad1ae28282e8e4e200e2771650480fc1d58469)</sup>
  - Added an option to always show full tweet content (#85) (by @micahmo) <sup>[[view modified code]](https://github.com/teskann/quax/commit/5f3590caa249465f833c9f88e0d8516101aab705)</sup>
  - Fixed a bug with how entities are handled that was sometimes deleting text in the middle of a tweet (#87) (by @AdNenio) <sup>[[view modified code]](https://github.com/teskann/quax/commit/98b97694edd12433b850f1e2767a4f8dc3632371)</sup>

## QuaX v4.2.1

What's new in QuaX v4.2.1:
  - Added APK certificate fingerprints to repository and to release notes. (Fixed #83) <sup>[[view modified code]](https://github.com/teskann/quax/commit/3c8443aa28d1c63f16033302667362453145c3da)</sup>
  - Fixed a bug preventing translation of tweet replies (#82) (by @AdNenio) <sup>[[view modified code]](https://github.com/teskann/quax/commit/06007fe61a4a1ac32d22e1e5d1c8d354776948c3)</sup>

## QuaX v4.2.0

What's new in QuaX v4.2.0:
  - Fixed #20 - Re-implemented basic support for the media tab (#78) (by @lebakassemmerl) <sup>[[view modified code]](https://github.com/teskann/quax/commit/4b0f1b2d59fdfead00637b0aa6d9bc6d50ddc8f8)</sup>
  - Removed dependencies from git repositories that don't exist <sup>[[view modified code]](https://github.com/teskann/quax/commit/a43fd16bbd1f8c1b530c2d557e991a19353a2398)</sup>
  - Fixed error when tweets are hidden due to local laws and age estimation <sup>[[view modified code]](https://github.com/teskann/quax/commit/c407789c4ae7798e79fde4cc4eca7112310bae64)</sup>
  - Simplified release notes <sup>[[view modified code]](https://github.com/teskann/quax/commit/30924fd64faf0f87e9521e65d7525163197a7f4c)</sup>
  - Updated vietnamese and fixed some typos (#79) (by @giua1nganvisaoanhchithayminhemtrongbongdem) <sup>[[view modified code]](https://github.com/teskann/quax/commit/c331fee9283cc2c1c5a3cfcb887ad168be08afd7)</sup>
  - Made links in bio clickable (fixed #23) (#56) (by @AdNenio) <sup>[[view modified code]](https://github.com/teskann/quax/commit/dfe05d4b45f7ccfa84a74fd1483d5b926832bbce)</sup>
  - Added settings button on groups, subscriptions and saved tabs (fixed #70) <sup>[[view modified code]](https://github.com/teskann/quax/commit/facf9340f55f1e35d1ea6902906d63fe8b7b8479)</sup>
  - Fixed issues when loading some tweets <sup>[[view modified code]](https://github.com/teskann/quax/commit/79f375b8254290e81ad24e1e6344db9f48df605d)</sup>
  - Upgraded Flutter to 3.38.5 <sup>[[view modified code]](https://github.com/teskann/quax/commit/b4cf6711397c96b1fdd3b49bd06f8ac6d80c7383)</sup>

## QuaX 4.1.0

What's new in QuaX 4.1.0:
  - Updated Japanese translation (#76) (by @ScratchBuild) <sup>[[view modified code]](https://github.com/teskann/quax/commit/43c769d16fdad197f1a29fbedb92a5a68362be91)</sup>
  - Fixed #74 - Display absolute timestamp of tweets in local timezone (#77) (by @lebakassemmerl) <sup>[[view modified code]](https://github.com/teskann/quax/commit/22e0d70824fa6bed0c2cbe1cbf7e573345270dee)</sup>
  - Usernames are now available in the "Accounts" page in settings, instead of account ID. You need to log in again to see your username. <sup>[[view modified code]](https://github.com/teskann/quax/commit/74f16a2ae9c2110d78243dfe4eee88ec56a1d987)</sup>
  - Better management of "Show more" for long posts (fixed #39) <sup>[[view modified code]](https://github.com/teskann/quax/commit/de28bb9d9fb53414a8ba3e51c93ddd44f6454c45)</sup>
  - Subscriptions are now reorderable (ported from Squawker) - Fixed #63 <sup>[[view modified code]](https://github.com/teskann/quax/commit/d21c217e162cae828b67a81e4bc2fd283e25ad9b)</sup>
  - Added a badge to install QuaX with Obtainium <sup>[[view modified code]](https://github.com/teskann/quax/commit/1a824a8c048f96ef7ea0b53520ad31f7ffae3a4e)</sup>

## QuaX 4.0.20

What's new in QuaX 4.0.20:
  - Fixed opening a link in QuaX if QuaX is not running (#75) (by @micahmo) <sup>[[view modified code]](https://github.com/teskann/quax/commit/b4f91186fa070cafc60eaef3a26ffcb506061631)</sup>

## QuaX 4.0.19

What's new in QuaX 4.0.19:
  - Fix link handling (by @micahmo) <sup>[[view modified code]](https://github.com/teskann/quax/commit/e0194147b22cf9130f4e2e2fe245b34da14de8e2)</sup>
  - Added an option to display the absolute timestamp of all tweets (#73) (by @lebakassemmerl) <sup>[[view modified code]](https://github.com/teskann/quax/commit/f19666bade881c468607c7aaa736924107f5ec3f)</sup>
  - Automatic generation of release notes for new releases <sup>[[view modified code]](https://github.com/teskann/quax/commit/eadca45df9f5adff1690b867046a73ef6b478ebb)</sup>