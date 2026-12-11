import SwiftUI
import SwiftData
import UIKit

/// App root: a single `NavigationStack` rooted at `HomeView`, tinted with
/// the one accent color app-wide — felt green, per the "Warm Table" design
/// direction.
///
/// Sim-verify support: `simctl` can't tap, so a `-uiScreen <name>` launch
/// argument (paired with the `-demo*` seeding args, which force an
/// in-memory store) lets a screenshot land directly on any screen:
/// `newGame`, `game`, `bidding`, `results`, `final`, `history`, `players`,
/// `gameDetail` (pair with `-demoHistory`), `playerProfile` (pair with
/// `-demoHistory`), `settings`, or `editRound` (pair with `-demoMidGame`;
/// round 5 is complete in that seed, so it lands in edit mode). `game`
/// paired with `-demoFreshGame` instead of `-demoMidGame`/`-demoFinal`
/// lands on a zero-round in-progress game, showing the Trends section's
/// pregame path. `format` (pair with `-demoMidGame`) presents the Game
/// Format sheet over the demo game, and `newGameSeated` shows New Game with
/// every seeded demo player already seated (seeded like `newGame`).
/// `-demoBids` (Debug only; pair with `-uiScreen bidding -demoMidGame`) opens
/// Place Bids with the first three players in bid order already at 2, 3 and 1;
/// `-demoBidsAll` also gives the fourth player a zero bid, so every bid is in.
struct RootView: View {
    private static let uiScreen = WizardKeeperApp.launchArgumentValue(
        "-uiScreen", in: WizardKeeperApp.launchArguments
    )

    /// Sim-verify hook: `-uiLook cardTable|dark` forces a look for
    /// screenshots, overriding the persisted setting, in the same spirit
    /// as `-uiScreen`. Debug only: launch arguments are empty in Release.
    private static let uiLook: AppLook? = WizardKeeperApp
        .launchArgumentValue("-uiLook", in: WizardKeeperApp.launchArguments)
        .flatMap(AppLook.init(rawValue:))

    // Singleton `AppSettings` record — see `AppSettings.fetchOrCreate`. A
    // plain `@Query` (no predicate needed) is enough to observe it live so
    // changing "Theme" in `SettingsView` recolors the whole app
    // immediately.
    @Query private var settingsRecords: [AppSettings]

    // Observed so a theme switch (from `SettingsView`, which writes
    // straight to this singleton) re-renders this view directly — the six
    // themed `Color` statics are plain computed vars SwiftUI's diffing
    // can't see inside, so `.tint(.appTint)` below only picks up a new
    // theme once RootView itself re-evaluates its body.
    @ObservedObject private var themeManager = ThemeManager.shared

    // Only read by `fireRecapDumpIfNeeded` below (the `-recapDump`
    // sim-verify hook); every other screen in this file reaches its data
    // through `DemoGameHost`/etc.'s own `@Environment(\.modelContext)`.
    @Environment(\.modelContext) private var modelContext

    @State private var showStoreRecoveryAlert = WizardKeeperApp.didRecoverFromStoreFailure

    /// The look in force: the screenshot override, else the saved choice,
    /// else Card Table (no settings record yet on a first launch).
    private var look: AppLook {
        Self.uiLook ?? settingsRecords.first?.look ?? .cardTable
    }

    var body: some View {
        NavigationStack {
            rootContent
                // Home and the iPad score sheet draw their own backgrounds,
                // so the bar style is also set here (see `NavBarStyle`).
                .themedNavBar()
        }
        // `.appTint`, not `.feltGreen`: nav-bar chrome sits directly on the
        // page background, and the dark-page themes (Card Table, Walnut)
        // swap that accent to brass — a deep green control all but vanishes
        // on a felt or walnut page. Re-evaluated on theme change because
        // this view observes `themeManager`.
        .tint(.appTint)
        // Dark-page themes force white nav-bar titles (see
        // `ThemePalette.navBarScheme`); Parchment passes nil = system.
        .toolbarColorScheme(themeManager.theme.palette.navBarScheme, for: .navigationBar)
        // Always explicit: a look fixes its own light/dark scheme (see
        // `AppLook`), so the phone's appearance setting is not followed.
        .preferredColorScheme(look.colorScheme)
        .alert("Saved games could not be opened", isPresented: $showStoreRecoveryAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("\(AppGame.config.displayName) started fresh. Your earlier data was kept in a backup on this device.")
        }
        .onAppear(perform: fireAnnouncerTestIfNeeded)
        .onAppear(perform: fireRecapDumpIfNeeded)
        .onAppear(perform: firePoolDumpIfNeeded)
        .onAppear(perform: applyLook)
        .onChange(of: look) { _, _ in applyLook() }
    }

    /// Loads the look's palette into `ThemeManager.shared`: on appear (in
    /// case the settings record already exists) and again whenever the
    /// look changes (in case the `@Query` hadn't loaded it yet on first
    /// appear, or it changed some other way). `SettingsView`'s Theme picker
    /// and the scoreboard's toggle also write `ThemeManager.shared.theme`
    /// directly, so this is mainly what seeds the palette at launch.
    private func applyLook() {
        themeManager.theme = look.theme
    }

    /// Verification hook for the announcer feature: `-announcerTest`
    /// (combinable with any `-uiScreen`) fires a synthetic Score Rundown
    /// broadcast (round stamp + standings + one punchline) one second
    /// after launch and prints the resolved/missing segment counts, so the
    /// lead can confirm clip resolution ran from `simctl` console logs
    /// alone — no tapping required. `standings` is already sorted best to
    /// worst, same contract `GameView`/`ScorepadGridView` uphold via
    /// `StandingsCalculator`. The `.perfect` insight for Emma (the
    /// leader) is the punchline candidate; the `.freshGame` insight
    /// (empty `playerName`, no juice kind, not `.leadChange`) is there to
    /// prove a non-qualifying insight is correctly ignored for the
    /// punchline slot.
    private func fireAnnouncerTestIfNeeded() {
        guard WizardKeeperApp.launchArguments.contains("-announcerTest") else { return }
        // `-announcerCheeky` plays with the extra lines switched on (off
        // otherwise) and `-announcerNames "A,B,C"` sets the table (default
        // Emma,Oscar), so a run can prove the pack resolves and that
        // accented names ("Jürgen", "Zoë") find their clips.
        let arguments = WizardKeeperApp.launchArguments
        let extraLines = arguments.contains("-announcerCheeky")
        let names = (WizardKeeperApp.launchArgumentValue("-announcerNames", in: arguments) ?? "Emma,Oscar")
            .split(separator: ",").map { String($0).trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            let standings: [(name: String, total: Int)] = names.enumerated().map { index, name in
                (name: name, total: max(130 - index * 40, 10))
            }
            let first = names.first ?? "Emma"
            let second = names.count > 1 ? names[1] : first
            let insights = [
                GameInsights.Insight(
                    icon: "checkmark.seal.fill",
                    text: "Announcer test",
                    priority: 0,
                    kind: .perfect,
                    playerName: first,
                    value: 7
                ),
                GameInsights.Insight(
                    icon: "snowflake",
                    text: "Announcer test",
                    priority: 1,
                    kind: .coldStreak,
                    playerName: second,
                    value: 3
                ),
                GameInsights.Insight(
                    icon: "sparkles",
                    text: "Announcer test",
                    priority: 2,
                    kind: .freshGame,
                    playerName: "",
                    value: nil
                ),
            ]
            let segments = AnnouncerPlayer.shared.announceRoundUpdate(
                roundNumber: 3, standings: standings, insights: insights, voice: .charlie, extraLines: extraLines
            )
            print("announcer test fired, segments: \(segments)")
        }
    }

    /// Verification hook for the announcer's line pool: `-announcerPoolDump`
    /// prints one `POOLDUMP` line per tail kind and lead-in kind (base,
    /// extra and missing-clip counts), then totals, to the console right
    /// after launch. Debug builds only.
    private func firePoolDumpIfNeeded() {
        #if DEBUG
        guard WizardKeeperApp.launchArguments.contains("-announcerPoolDump") else { return }
        AnnouncerPlayer.shared.printPoolDump(voice: .charlie)
        #endif
    }

    /// Sim-verify hook for the recap-card chart: `-recapDump` (pair with
    /// `-demoFinal`, which seeds and completes the 15-round demo game)
    /// renders that game's recap card via `RecapCardRenderer
    /// .renderRecapImage` one second after launch and writes it as a PNG
    /// to the app container's Documents/recap-dump.png — files are the
    /// channel here, so nothing is printed. Lets the "Score Over Time"
    /// chart be inspected from a `simctl`-launched build without tapping
    /// through to Final Results.
    private func fireRecapDumpIfNeeded() {
        guard WizardKeeperApp.launchArguments.contains("-recapDump") else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            guard
                let game = try? modelContext.fetch(FetchDescriptor<Game>()).first,
                let image = RecapCardRenderer.renderRecapImage(for: game),
                let pngData = image.pngData(),
                let documentsURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            else { return }
            try? pngData.write(to: documentsURL.appendingPathComponent("recap-dump.png"))
        }
    }

    @ViewBuilder
    private var rootContent: some View {
        switch Self.uiScreen {
        case "newGame":
            NewGameView()
        case "newGameSeated":
            NewGameView(seatAllOnAppear: true)
        case "format":
            DemoGameHost { DemoFormatSheetHost(game: $0) }
        case "game", "final":
            DemoGameHost { GameView(game: $0) }
        case "bidding":
            DemoGameHost { RoundEntryView(game: $0, roundNumber: $0.currentRoundNumber) }
        case "results":
            DemoGameHost { RoundEntryView(game: $0, roundNumber: 8) }
        case "history":
            HistoryView()
        case "players":
            PlayersView()
        case "gameDetail":
            DemoCompletedGameHost { GameDetailView(game: $0) }
        case "playerProfile":
            DemoPlayerHost(name: "Emma") { PlayerProfileView(player: $0) }
        case "settings":
            SettingsView()
        case "editRound":
            DemoGameHost { RoundEntryView(game: $0, roundNumber: 5) }
        default:
            HomeView()
        }
    }
}

/// Fetches the seeded demo game (any status) and hands it to `content`.
/// Only reachable via `-uiScreen`; shows a clear fallback if seeding failed.
private struct DemoGameHost<Content: View>: View {
    @Environment(\.modelContext) private var modelContext
    @ObservedObject private var themeManager = ThemeManager.shared
    @ViewBuilder let content: (Game) -> Content

    var body: some View {
        if let game = try? modelContext.fetch(FetchDescriptor<Game>()).first {
            content(game)
        } else {
            ContentUnavailableView(
                "No demo game seeded",
                systemImage: "exclamationmark.triangle",
                description: Text("Pass -demoMidGame or -demoFinal alongside -uiScreen.")
            )
        }
    }
}

/// Sim-verify only (`-uiScreen format`): the scoreboard with the Game
/// Format sheet already presented.
private struct DemoFormatSheetHost: View {
    let game: Game
    @State private var showing = true

    var body: some View {
        GameView(game: game)
            .sheet(isPresented: $showing) { GameFormatSheet(game: game) }
    }
}

/// Fetches the most recently completed demo game (seeded via
/// `-demoHistory`) and hands it to `content`. Only reachable via
/// `-uiScreen gameDetail`; shows a clear fallback if seeding failed.
private struct DemoCompletedGameHost<Content: View>: View {
    @Environment(\.modelContext) private var modelContext
    @ObservedObject private var themeManager = ThemeManager.shared
    @ViewBuilder let content: (Game) -> Content

    var body: some View {
        let completed = (try? modelContext.fetch(FetchDescriptor<Game>()))?
            .filter { $0.status == .completed }
            .sorted { ($0.completedAt ?? .distantPast) > ($1.completedAt ?? .distantPast) }

        if let game = completed?.first {
            content(game)
        } else {
            ContentUnavailableView(
                "No completed demo game seeded",
                systemImage: "exclamationmark.triangle",
                description: Text("Pass -demoHistory alongside -uiScreen gameDetail.")
            )
        }
    }
}

/// Fetches the demo `Player` named `name` (seeded via `-demoHistory`) and
/// hands it to `content`. Only reachable via `-uiScreen playerProfile`;
/// shows a clear fallback if seeding failed or the name isn't found.
private struct DemoPlayerHost<Content: View>: View {
    @Environment(\.modelContext) private var modelContext
    @ObservedObject private var themeManager = ThemeManager.shared
    let name: String
    @ViewBuilder let content: (Player) -> Content

    var body: some View {
        let players = try? modelContext.fetch(FetchDescriptor<Player>())
        if let player = players?.first(where: { $0.name == name }) {
            content(player)
        } else {
            ContentUnavailableView(
                "No demo player named \(name)",
                systemImage: "exclamationmark.triangle",
                description: Text("Pass -demoHistory alongside -uiScreen playerProfile.")
            )
        }
    }
}

#Preview {
    RootView()
        .modelContainer(for: [Player.self, Game.self, Round.self, AppSettings.self], inMemory: true)
}
