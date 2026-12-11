import SwiftUI
import SwiftData

/// Screen D (iPhone): the Scoreboard. A "Next hand" card (round, cards to
/// deal, dealer, hands left) sits above the standings; each standings row
/// carries that player's running story or score gap under the name, the
/// last hand's delta, and the total. The commentary button is the hero
/// below the standings, and the pinned action names what the table needs
/// next ("Start Bidding", "Resume Bidding", "Enter Tricks"). Swaps to
/// `FinalResultsView` once the game is complete.
struct GameView: View {
    @Bindable var game: Game
    @State private var navigateToRoundEntry = false
    @State private var showUndoConfirm = false
    @State private var showAllRounds = false
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.modelContext) private var modelContext
    @ObservedObject private var themeManager = ThemeManager.shared

    /// Drives the Trends section's Announce/Stop toggle button — observed
    /// so the label/icon flip live as the broadcast plays and finishes.
    @ObservedObject private var announcer = AnnouncerPlayer.shared

    @ScaledMetric(relativeTo: .body) private var allRoundsLabelSize: CGFloat = 15
    @ScaledMetric(relativeTo: .subheadline) private var allRoundsCountSize: CGFloat = 14

    var body: some View {
        Group {
            if game.status == .completed {
                FinalResultsView(game: game)
            } else if horizontalSizeClass == .regular {
                // iPad (iPhone is portrait-locked, so regular width means iPad):
                // the full-history scorepad grid replaces the standings list.
                ScorepadGridView(game: game)
            } else {
                inProgressBody
            }
        }
        // The device is the table's shared scoreboard — never let the
        // screen sleep mid-game (covers the iPad grid branch too).
        .keepsScreenAwake()
    }

    private var completedRoundCount: Int {
        game.orderedRounds.filter { $0.phase == .complete }.count
    }

    /// Same derivation `ScorepadGridView`'s iPad standings panel uses — see
    /// `StandingsCalculator` in `Theme.swift`.
    private var standings: [GameStanding] {
        StandingsCalculator.standings(for: game)
    }

    /// The line under each player's name: a running story when there is
    /// one, score math against the leader otherwise. See
    /// `GameTrends.standingSubtexts`.
    private var standingSubtexts: [UUID: String] {
        GameTrends.standingSubtexts(for: game, standings: standings, in: modelContext)
    }

    /// Completed rounds in seating order, oldest first — feeds the Rounds
    /// section below Standings.
    private var completedRounds: [Round] {
        game.orderedRounds.filter { $0.phase == .complete }
    }

    /// The most recently completed round, if any — Undo reopens exactly
    /// this one, per `Game.reopenLastCompletedRound`.
    private var lastCompletedRoundNumber: Int? {
        completedRounds.last?.roundNumber
    }

    /// What the commentary covers: pregame framing before round 1's first
    /// entry, the engine's ranked insights from then on. No longer listed
    /// on screen (each player's story now sits under their name in the
    /// standings); this feeds the announcer only. Shared with
    /// `ScorepadGridView` via `GameTrends` so both always agree.
    private var displayedInsights: [GameInsights.Insight] {
        GameTrends.displayed(for: game, in: modelContext).insights
    }

    /// Toggles the single table-wide broadcast: reads the
    /// persisted announcer voice/style and plays (or stops) the sequence
    /// for whichever insights `displayedInsights` currently shows, via
    /// `AnnouncerPlayer`. Missing clips (generation may still be running)
    /// are skipped silently by `AnnouncerPlayer`.
    private func toggleAnnounce() {
        guard let settings = try? AppSettings.fetchOrCreate(in: modelContext) else { return }
        if completedRoundCount == 0 {
            // Round zero gets the short call: champ nod, one joke, "deal!"
            // — the full broadcast was too long with nothing yet to say.
            let champName = GameTrends.displayed(for: game, in: modelContext).champName
            announcer.togglePregame(
                champName: champName,
                voice: settings.announcerVoiceSelection,
                extraLines: settings.announcerExtraLines
            )
        } else {
            // Standings are already sorted best to worst (see
            // `StandingsCalculator`) — the Score Rundown broadcast reads
            // them in that exact order, so it never disagrees with what's
            // on screen.
            announcer.toggleRoundUpdate(
                roundNumber: completedRoundCount,
                standings: standings.map { (name: $0.name, total: $0.total) },
                insights: displayedInsights,
                voice: settings.announcerVoiceSelection,
                extraLines: settings.announcerExtraLines
            )
        }
    }

    private var inProgressBody: some View {
        let subtexts = standingSubtexts
        return List {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    ScreenHeader(eyebrow: nil, title: String(localized: "Scoreboard"))
                    NextHandCard(game: game)
                }
            }
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)

            Section {
                ForEach(standings) { standing in
                    StandingRow(standing: standing, subtext: subtexts[standing.id])
                }
            } header: {
                // Section headers sit on the page background, so they use
                // the theme-tracking muted ink: system `.secondary` dies
                // against the dark-page themes' felt/walnut.
                HStack(alignment: .firstTextBaseline) {
                    Text("Standings")
                        .foregroundStyle(Color.paperSecondary)
                    Spacer()
                    if completedRoundCount > 0 {
                        StandingsColumnsCaption()
                    }
                }
            }

            // The commentary button: the app's signature feature, so it
            // keeps the hero treatment directly under the standings.
            // Full-width, pulses while idle. Same component
            // ScorepadGridView's iPad panel uses (see `AnnounceHeroButton`).
            if !displayedInsights.isEmpty {
                Section {
                    AnnounceHeroButton(isPlaying: announcer.isPlaying, roundNumber: completedRoundCount, action: toggleAnnounce)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }
            }

            // "Share the Call" for the commentary just played lives in the
            // Game Options menu (the three dots), not under this button.

            // A plain line on the page, not a card: as a cream card it read
            // like a second call to action next to the commentary button.
            if !completedRounds.isEmpty {
                Section {
                    Button {
                        showAllRounds = true
                    } label: {
                        HStack(spacing: 6) {
                            Text("All Rounds")
                                .font(.system(size: allRoundsLabelSize, weight: .semibold))
                                .foregroundStyle(Color.espressoInk)
                            Spacer()
                            Text("\(completedRoundCount) played")
                                .font(.system(size: allRoundsCountSize, weight: .medium))
                                .foregroundStyle(Color.paperSecondary)
                            Image(systemName: "chevron.right")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(Color.paperSecondary)
                                .accessibilityHidden(true)
                        }
                        .padding(.horizontal, 4)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("allRounds")
                    .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(.compact)
        .paperBackground()
        .safeAreaInset(edge: .bottom) {
            ScoreboardDock(game: game) {
                navigateToRoundEntry = true
            }
            .padding(.horizontal)
            .padding(.top, 8)
            .padding(.bottom, 10)
            // `paperBase`, not `.bar`: the system material renders as a
            // light gray band that clashes with the dark-page themes; a
            // near-opaque page-color wash blends into every theme.
            .background(Color.paperBase)
        }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                AppearanceToggleButton()
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                GameOptionsMenu(game: game)
            }
            if lastCompletedRoundNumber != nil {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        showUndoConfirm = true
                    } label: {
                        Image(systemName: "arrow.uturn.backward")
                            .toolbarInk()
                    }
                    .accessibilityLabel("Reopen last round")
                }
            }
        }
        .confirmationDialog(
            "Reopen Round \(lastCompletedRoundNumber ?? 0)?",
            isPresented: $showUndoConfirm,
            titleVisibility: .visible
        ) {
            Button("Reopen Round", role: .destructive) {
                game.reopenLastCompletedRound()
                modelContext.saveNow()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("You'll be able to re-enter its bids and tricks. Totals update automatically.")
        }
        .navigationDestination(isPresented: $showAllRounds) {
            RoundsListView(game: game)
        }
        .navigationDestination(isPresented: $navigateToRoundEntry) {
            RoundEntryView(game: game, roundNumber: game.currentRoundNumber)
        }
    }

    /// One standings row: rank badge, name, the player's story or score
    /// gap underneath, last-hand delta chip, and the running total (the
    /// biggest text on screen).
    private struct StandingRow: View {
        let standing: GameStanding
        /// Line under the name; `nil` before the first hand is scored.
        let subtext: String?
        @ObservedObject private var themeManager = ThemeManager.shared

        @ScaledMetric(relativeTo: .body) private var rankCircleSize: CGFloat = 30
        @ScaledMetric(relativeTo: .caption) private var rankNumberSize: CGFloat = 14
        @ScaledMetric(relativeTo: .body) private var nameSize: CGFloat = 18
        @ScaledMetric(relativeTo: .caption) private var starSize: CGFloat = 10
        @ScaledMetric(relativeTo: .subheadline) private var subtitleSize: CGFloat = 13.5
        @ScaledMetric(relativeTo: .caption) private var deltaSize: CGFloat = 13
        @ScaledMetric(relativeTo: .largeTitle) private var totalSize: CGFloat = 32

        private var spokenSummary: String {
            standing.spokenSummary(subtext: subtext)
        }

        var body: some View {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(standing.isLeader ? Color.brassGold.opacity(0.22) : Color.warmDisabled.opacity(0.55))
                    Text("\(standing.rank)")
                        .font(.system(size: rankNumberSize, weight: .bold))
                        .foregroundStyle(standing.isLeader ? Color.brassGold : .secondary)
                }
                .frame(width: rankCircleSize, height: rankCircleSize)

                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 5) {
                        Text(standing.name)
                            .font(.system(size: nameSize, weight: .bold))
                            .lineLimit(1)
                        if standing.isLeader {
                            Image(systemName: "star.fill")
                                .font(.system(size: starSize))
                                .foregroundStyle(Color.brassGold)
                        }
                    }
                    if let subtext {
                        Text(subtext)
                            .font(.system(size: subtitleSize, weight: .medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(3)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                Spacer(minLength: 6)

                HStack(spacing: 8) {
                    if let delta = standing.delta {
                        Text(ScoreFormat.delta(delta))
                            .font(.system(size: deltaSize, weight: .bold))
                            .monospacedDigit()
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(delta >= 0 ? Color.feltGreen.opacity(0.14) : Color.terracotta.opacity(0.13))
                            .foregroundStyle(delta >= 0 ? Color.feltGreen : Color.terracotta)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    Text(ScoreFormat.score(standing.total))
                        .font(.system(size: totalSize, weight: .heavy))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .layoutPriority(1)
            }
            .padding(.vertical, 2)
            .frame(minHeight: 56)
            .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
            .listRowBackground(Color.cardSurface)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spokenSummary)
        }
    }
}
