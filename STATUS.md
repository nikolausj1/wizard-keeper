---
title: "STATUS - Wizard Keeper"
created: 2026-07-24
modified: 2026-12-10
version: 5.1
author: Claude Fable 5.2 (claude-fable-5-2)
tags:
---

# Wizard Keeper - Status

## Project

Wizard Keeper is a SwiftUI/SwiftData iOS scorekeeper family for trick-taking games, three apps from one codebase: Wizard Keeper (13+, the one going to the App Store), Oh Hell Keeper (all-ages, parked) and Trash Talk (18+, parked). Hero feature: a pre-recorded Australian announcer that reads every player's name and score each round with one punchline, in Classic, Cheeky and Savage styles.

## Stage

Active Development

## Health

🟡 At-risk - Wizard Keeper 1.0 is built, verified in the simulator and pushed to GitHub, but Justin has not tested it, nobody has heard the new announcer lines, and this Mac's disk is nearly full (about 2 GB free on 2026-12-10).

**Built 2026-12-10, on Justin's go.** His decisions that day: rate the app 13+, put "scorekeeper" in the listing name, do the German pass, move the Custom Name Pack to 1.1, let a dimmed 0 be tapped for a zero bid, and fall back to score math ("30 pts behind leader") when a player has no trend. What now exists, all on `main`:

- The five screen changes from the design review (Scoreboard, Place Bids, Game Format, New Game, Final Results), on iPhone and iPad.
- The announcer for 13+: the Fun tier rewritten as Cheeky (clean Australian banter), a new Savage tier (mild language, harder roasts) bundled only in Wizard Keeper, and 539 more first names (297 German, 242 English including Australian nicknames), 920 in all. New installs start on Cheeky.
- German: the whole interface, with correct plurals in both languages.
- Hardening: Photos permission string, version 1.0 (1) read from the bundle, a store that cannot be opened is backed up and the app starts fresh, a privacy manifest, VoiceOver labels, and contrast fixes in the Card Table and Walnut themes.
- Store material: listing copy in English and German (`App Store Listing.md`), and landing, privacy and support pages drafted in the site repository (not deployed).

Checked the same day: all three targets build; the test harnesses pass (125, 59 and 73 checks); the screens were reviewed in simulator screenshots in English and German, light and dark, on iPhone and iPad, and at the largest standard text size. A final pass then confirmed: the Release configuration builds for the simulator and compiles unsigned for a device (43 MB); a Release build ignores every sample-data and screen-hook launch argument; the bundle guard passes (Wizard Keeper carries 143 Savage clips and nothing from the 18+ pack, Oh Hell Keeper has no third tier, Trash Talk keeps Spicy); every clip of a round broadcast resolves in all three styles, including names with umlauts; and the app links no networking, ads, analytics, StoreKit or location framework. Sample data now uses invented names (Emma, Oscar, Max, Lena).

Store screenshots are staged in `_review/app-store/`: six iPhone 6.9-inch and four iPad 13-inch images in each language, captioned, 1320 x 2868 and 2064 x 2752, no alpha. The Place Bids image was re-shot with three bids entered, using a new Debug-only `-demoBids` launch argument instead of taps. Two known blemishes on the iPad images: the German ones show the simulator's English date in the status bar, and the raw masters show the iPadOS window grip in the bottom-right corner.

**State of the repository.** Committed and pushed to `main` on 2026-12-10, on Justin's word, in two commits: the November work (bidding-order fix, new Home screens, Change Game Format), then the 1.0 work above. The GitHub repository is public, so this file, the PRD and the listing notes are readable by anyone. The `/wizard` site pages are still uncommitted in the JustinNikolaus.com repository. The rejected-redesign question is closed: that code is on GitHub as `wip/home-redesign` (commit `e0bd2d8`) and the Dropbox copy of this project no longer exists.

The November 26 Wizard Keeper update installed and launched on Justin's iPhone 16 Pro Max. **Change Game Format** on the scoreboard and hand-entry screens previews how many hands remain and the cards in each upcoming deal. The table can end at a chosen top or count down to one. Upgrade testing preserved six scored hands, the dealer rotation, and a bid already entered for hand seven.

Justin's iPhone now shows **Let’s get started** above **New Game** on the empty Home screen. The updated app launched on the phone. A simulator test verified the heading, removal of the subtitle, and navigation into setup. Five proposed changes to bidding, the scoreboard, game format, seating, and results are available for review in `_review/game-night-design-review.html`.

Justin chose **Felt, Refined** for a game in progress and **Ready to deal** between games. Both shipped to his iPhone 16 Pro Max in the November 25 development build, alongside the bidding-order fix. Simulator UI tests covered both states, starting and resuming, canceling game replacement, and opening History, Players, and Settings.

The bidding screen now learns from later hands. The scorekeeper can accept the order of one hand immediately, and confirming two hands that show the same new rotation corrects the first bidder and dealer automatically. The local build passed a four-player iPhone simulator game started in the previous version, including both correction paths and a relaunch partway through bidding.

The announcer overhaul executed overnight 2026-07-25: new score-rundown broadcast, full 3-tier corpus rewrite (760 clips regenerated, 0 failures), and the new 18+ Trash Talk app built and deployed to Justin's iPhone. None of it has been heard by human ears yet.

A same-day UI design pass followed and **Justin rejected it on 2026-08-28**: a Home screen redesign (hero banner + one primary CTA + quieter secondary nav) across all three apps, a reusable `InstructionCallout` component, and a dark-mode contrast fix for the Parchment, Card Table and Walnut themes. All three schemes built clean and the engine smoke suite passed 109/109, but his verdict on the screenshots was: "The redesign does not look good. It looks too generic, too AI-generated. New concepts need to be explored before making any of those changes. Looks sloppy." **Do not commit it and do not build on it.** See Waiting on Me for what happens to the code.

**Shadow-copy divergence resolved 2026-08-28.** This file is now authoritative. From 2026-08-13 to 2026-08-28 the Dropbox copy at `_Projects/Wizard Keeper/STATUS.md` was v3.0 while this one was v2.0, so the portfolio board was reading the older file and the migration's "`~/_Developer` wins" rule pointed the wrong way for this project. The v3.0 content has been folded in here and Justin's rejection applied on top. The Dropbox copy is left frozen at v3.0 as a historical artifact; do not read it for status. (updated via Oracle at Justin's direction, 2026-08-28)

## Waiting on Me

- [ ] **Free at least 10 GB on this Mac's disk** (~15 min)
      - unblocks: the TestFlight archive and any further build work. The disk dropped to 115 MB free of 460 GB during the 2026-12-10 session and ended at 1.3 GB. That session's own temporary folders hold about 950 MB under `/private/tmp/claude-501/` and are safe to delete; `~/Library/Developer/CoreSimulator/Devices` holds 9.7 GB.
- [ ] **Test the 1.0 build and listen to the announcer in all three styles** (~30 min)
      - unblocks: submission. The 286 new lines and 539 new names have never been heard. Listen especially to the German names most likely to come out anglicised: Jürgen, Jörg, Björn, Günter, Jan, Jana, Käthe, Bärbel, Hans-Joachim.
- [ ] **Choose the listing name: "Wizard Keeper: Scorekeeper" or "Wizard Scorekeeper"** (~1 min)
      - unblocks: creating the App Store Connect record. The home-screen name stays Wizard Keeper either way.
- [ ] **Sign in to App Store Connect in Chrome** (~2 min)
      - unblocks: creating the app record for `com.levelup.wizardkeeper` and the TestFlight upload. Chrome was signed out on 2026-12-10. The API key still answers, and the bundle ID is already registered.
- [x] ~~**Say go on committing and pushing**~~ Done 2026-12-10: two commits on `main`, pushed.
- [ ] **Say go on deploying the `/wizard` pages** (~1 min)
      - unblocks: live Support and Privacy URLs, which the listing needs before submission. The site checkout is 13 commits behind `origin/main`, so it must be updated through git first.
- [ ] **Drag the screenshot sets from `_review/app-store/` into App Store Connect** (~10 min)
      - unblocks: submission. Uploads need your hands; the folders are named by language (`en-US`, `de-DE`) and slot (`iphone-6.9`, `ipad-13`).
- [x] ~~**Say whether the clean app may be rated 13+ or must stay at 9+**~~ Decided 2026-12-10: 13+.
- [x] ~~**Sign off on how the Custom Name Pack is built**~~ Moved to 1.1 on 2026-12-10; the sign-off comes back then (see Deferred).
- [x] ~~**In App Store Connect: accept any pending license agreement, confirm the Paid Apps agreement and banking are active, and create the Wizard Keeper app record**~~ Replaced 2026-12-10 by the name and sign-in items above. 1.0 is free, so Paid Apps is not needed until 1.1.
- [x] ~~**Review the five screen comparisons in `_review/game-night-design-review.html`**~~ Done 2026-12-10, see Design Review Decisions below.
- [x] ~~**Decide what happens to the rejected redesign code**~~ Resolved: the code is on GitHub as `wip/home-redesign` and the Dropbox folder is gone (checked 2026-12-10).
- [x] ~~**Review the Home screen redesign screenshots and commit if approved**~~ **REJECTED 2026-08-28**, see Health for his words. (updated via Oracle at Justin's direction, 2026-08-28)

## Next Up

1. Justin frees disk space, then tests the build and listens to the announcer; fix what he finds.
2. On his go: deploy the `/wizard` pages, create the app record, upload to TestFlight.
3. Fill in the listing, age rating and privacy answers from `App Store Listing.md`, attach the screenshots, submit.

## Ideas Shelf

- **Sound effects** (S) - quick polish layered onto the voice pack system
- **Two-man booth** (L) - play-by-play + color commentator trading lines; backlogged by Justin 2026-07-24 as a future headline update
- **Trump-suit memory aid** (S) - small UI helper on the bid/trick entry screens
- **Richer stats/charts** (M) - win streaks and scoring trends across game nights
- **iCloud sync** (M) - cross-device history/stats

## Biggest Risk

The announcer is the reason to download this app and no person has heard the rewritten lines or the new names, so tone and pronunciation problems can only surface in Justin's test.

---

## Deferred

- Trash Talk (18+) and its icon decision: parked 2026-12-10 when Justin chose to focus on Wizard Keeper. Its Spicy pack stays its own; Wizard Keeper's Savage tier was written fresh in an Australian voice instead of reusing it.
- Oh Hell Keeper as its own listing: parked. The Build Guide records a Guideline 4.3(a) duplicate flag on sibling apps from one codebase in this portfolio, so Wizard Keeper goes to review alone.
- Custom Name Pack: planned for 1.1, after 1.0 clears review (Justin, 2026-12-10). Still needs his sign-off on how it is built: generating any typed name on demand needs a small backend and a runtime ElevenLabs call, which the Build Guide forbids without it; the alternative is a larger pre-generated library with no backend.
- German announcer (jokes written in German, German delivery): later, a possible headline update. 1.0 localizes the UI and listing only.
- Kids' iPad rollout: structurally solved (clean apps no longer contain any Spicy clip, verified by `tools/check_clean_bundle.sh`); deploy whenever Justin says go (Ad Hoc recipe)
- Splitting announcer lines per-game (Wizard vs Oh Hell) if any shared line feels off for one game
- The rejected Home screen redesign (hero banner, single primary CTA, `InstructionCallout`, dark-mode theme contrast fix), 2026-08-28. Rejected as a design, not as an idea: the contrast fix in particular may be worth revisiting on its own once a new Home direction exists.

## Design Review Decisions (2026-12-10)

Justin's exported feedback on `_review/game-night-design-review.html`:

- **Place bids:** use the proposed layout, keep the status line under each player's name from the current screen, drop the dash placeholder and the separate 0 button.
- **Scoreboard:** use the proposed layout, keep the "Play Round N Commentary" button (the feature that sets the app apart), remove the Trends section, and show each player's trend as the line under their name in Standings.
- **Game format:** approved as proposed.
- **New game:** use the proposed layout, with a container around Add Player.
- **Final results:** use the proposed layout, add an exclamation mark and a star to the winner line, and style Hear the Call like the commentary button.

## App Store Readiness

- Scope for 1.0 (Justin, 2026-12-10): Wizard Keeper only, free, no in-app purchase, English and German, rated 13+ (Profanity or Crude Humor: frequent). `Wizard Keeper PRD.md` section 13 records the decisions.
- Account: individual paid account, team `6A4J2GTB6F`, distribution certificate valid to 2027-07, App Store Connect API key on this Mac. Checked 2026-12-10 through the API: six apps on the account, none for Wizard Keeper yet, bundle ID `com.levelup.wizardkeeper` registered. Creating the record and uploading screenshots need Justin.
- Fixed 2026-12-10: Photos permission string in all targets; version 1.0 (1) plumbed from `project.yml` to the Info.plist and Settings; a failed store open now backs the store up and starts fresh (tested by corrupting a real store in the simulator); privacy manifest with no tracking and no collected data; VoiceOver labels; plural-correct text.
- Not done: SwiftData versioned schema. Left out on purpose because it cannot be verified against Justin's real device store; the backup-and-start-fresh path covers the failure case.
- Privacy: no networking, no analytics, no UserDefaults, no required-reason APIs. The label is Data Not Collected.
- Guard before any upload: `tools/check_clean_bundle.sh <WizardKeeper.app> 13plus` fails if the 18+ Spicy pack, or any clip identical to one of its clips, is in the bundle.
- Listing: `App Store Listing.md` holds names, subtitles, keywords, descriptions, captions, the age rating worksheet and review notes in both languages. Proposed names: "Wizard Keeper: Scorekeeper" (US) and "Wizard Keeper: Punkteblock" (Germany).
- Site pages drafted, not deployed: `site/wizard/` in the JustinNikolaus.com repository (landing, privacy, support, plus German privacy and support). The listing needs `https://justinnikolaus.com/wizard/support.html` and `https://justinnikolaus.com/wizard/privacy.html` live first.
- Name research 2026-12-10 (App Store search, US and Germany): no live app named "Wizard Keeper". About 15 Wizard score apps exist, ten launched since 2025 with at most 11 ratings each. The leader, Scorepad for Wizard, has 97 US and 175 German ratings, so Germany is the larger market.
- Name: Justin decided to keep "Wizard Keeper" (2026-12-10). The listing, site and review notes carry a non-affiliation line.
- `ITSAppUsesNonExemptEncryption` is false in `project.yml` for all targets.

## Showcase Assets

Headed to App Review 2026-12-10. Hero moment: tapping Play Round Commentary and hearing the Australian announcer call the standings and roast the table.

- [x] Sample-data mode and key-screen hooks
- [ ] Hero moment recording (needs sound; wait until Justin has heard the new lines)
- [ ] Key flow recordings
- [x] Key screen stills (38 masters on 2026-12-10: iPhone and iPad, English and German, plus dark and the two other themes)
- [x] `showcase/MANIFEST.md` current (version 1.1, 2026-12-10)

## Lessons

- **`~/.secrets/api-keys.env` does not export its variables.** The Build Guide says to source it at runtime, but `source ~/.secrets/api-keys.env && python3 script.py` leaves the script without the key. Use `set -a; source ~/.secrets/api-keys.env; set +a`. The file also has one malformed line. (Wizard Keeper, 2026-12-10)
- **Check product claims against the code before briefing a copywriter.** Two claims in the lead's own briefs were wrong (the announcer has an off switch; an unknown name gets a generic call) and both were faithfully repeated in the listing and the web pages, in two languages, before review caught them. (Wizard Keeper, 2026-12-10)
- **Stage generated assets outside the repo when another agent is building it.** The clip generator got an `ANNOUNCER_STAGE` folder, a force list for clips whose text changed, and a dry run that needs no key. Generation ran alongside the build work and the 825 clips were copied in afterwards in one step. (Wizard Keeper, 2026-12-10)
- **String Catalogs with XcodeGen need two settings:** `developmentLanguage: en` under `options`, and `SWIFT_EMIT_LOC_STRINGS: YES`. Strings passed through a `String` parameter are not localized until wrapped in `String(localized:)`; only literals handed straight to SwiftUI are. (Wizard Keeper, 2026-12-10)
- **A subagent cannot use the simulator tap tool on a device the main session has not been granted,** so a capture that depends on tapping fails late and quietly. The Build Guide already asks for every key screen to open in a representative state from a launch argument; Place Bids opened only in its empty state, and its store screenshot came out empty until a `-demoBids` hook was added. Give each key screen a filled-in state hook, not just an open-the-screen hook. (Wizard Keeper, 2026-12-10)
- **Check free disk space before a build-and-capture run.** This one dropped to 115 MB free on a 460 GB disk. At that point the Bash tool cannot start at all, because it cannot create its output file. A second derived-data folder for Release, full-resolution captures and four simulators cost about 1.5 GB. (Wizard Keeper, 2026-12-10)
- **A test script that keeps globs in a variable works in bash and fails in zsh,** which does not split or expand them, and the stale binary then reports the old pass count. Run harness scripts with `bash`, and treat an unchanged check count after adding a test as a failure. (Wizard Keeper, 2026-12-10)
