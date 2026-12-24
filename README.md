# Wizard Keeper

The family game-night scorepad for the [Wizard card game](https://en.wikipedia.org/wiki/Wizard_(card_game)) — an iPhone-first (universal iPhone + iPad) SwiftUI app that does the bid-and-trick math, keeps a live running scoreboard, and remembers who plays.

**Scorepad, not a game**: you deal and play with real cards; the app replaces the paper score sheet.

**On the App Store** since 2026-12-11 as [Wizard Scorekeeper & Announcer](https://apps.apple.com/app/id6845878308) (version 1.0, free, 13+, English and German).

## Project layout

- `project.yml` — XcodeGen source of truth (`xcodegen generate` after adding files; `WizardKeeper.xcodeproj` is generated and gitignored)
- `Sources/Engine/` — pure Foundation scoring engine, UI-independent, the single source of truth for all score math
- `Sources/Models/` — SwiftData persistence layer (scores are always derived through the engine, never stored)
- `Sources/App/` — SwiftUI app
- `Tests/SmokeTest.swift` — engine smoke test, runnable without Xcode:

```sh
xattr -cr Sources && cp Tests/SmokeTest.swift /tmp/main.swift \
  && swiftc -O Sources/Engine/*.swift /tmp/main.swift -o /tmp/t && /tmp/t
```

## Scoring (standard Wizard)

Hit your bid exactly: **+20, plus +10 per trick bid**. Miss: **−10 per trick over or under**. The standard game increases the deal from one card to 60 ÷ players (3→20, 4→15, 5→12, 6→10, 10→6). Any number of players from 2 up can play. House-rule variants are Settings toggles, snapshotted per game.

During a game, use **Change Game Format** on the scoreboard or hand-entry screen to choose the top deal. You can finish at that hand or count down to one card. The preview shows the remaining deals before you save. A hand already underway keeps its cards and bids.

## Releasing

- `tools/check_clean_bundle.sh <WizardKeeper.app> 13plus` must pass before any upload (it keeps the 18+ announcer pack out of the 13+ app).
- `ExportOptionsAppStoreManual.plist` exports and signs with the "Wizard Keeper App Store" provisioning profile, so no Apple ID is needed in Xcode; set its `destination` to `upload` and pass the App Store Connect API key flags to `xcodebuild -exportArchive` to upload.
- `tools/asc.rb` makes App Store Connect API calls (listing text, build, review details) and `tools/upload_store_screenshots.py` uploads the store screenshots. Both read `ASC_KEY_ID` and `ASC_ISSUER_ID` from the environment; the key and its IDs never go in this repository.

See `Wizard Keeper PRD.md` for the full product spec.
