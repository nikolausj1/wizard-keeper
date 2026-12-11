import SwiftUI
import SwiftData
import UIKit

/// Screen E: final standings once `game.status == .completed`. A hero card
/// pairs the winner's name (star, exclamation mark and a spring scale-in:
/// the celebration stays) with the winning score and the margin over the
/// runner-up. Then the standings, the "Hear the Final Word" hero button,
/// and the Game Story. "Rematch" seats the same participants in a
/// fresh game; "Done" pops back to Home.
struct FinalResultsView: View {
    @Bindable var game: Game
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var themeManager = ThemeManager.shared

    @State private var didAppear = false
    @State private var rematchGame: Game?
    @State private var navigateToRematch = false
    @State private var showUndoConfirm = false
    @State private var hapticsEnabled = true
    @State private var recapImage: UIImage?

    /// Drives the "Hear the Final Word" hero's Play/Stop state.
    @ObservedObject private var announcer = AnnouncerPlayer.shared

    // Dynamic Type: sizes below are `@ScaledMetric`-driven rather than
    // fixed literals so this screen scales with the system text size.
    @ScaledMetric(relativeTo: .title) private var winnerStarSize: CGFloat = 28
    @ScaledMetric(relativeTo: .title) private var winnerTitleSize: CGFloat = 28
    @ScaledMetric(relativeTo: .largeTitle) private var winnerScoreSize: CGFloat = 40
    @ScaledMetric(relativeTo: .body) private var resultNameSize: CGFloat = 17.5
    @ScaledMetric(relativeTo: .title2) private var resultTotalSize: CGFloat = 23
    @ScaledMetric(relativeTo: .subheadline) private var rankSize: CGFloat = 14

    /// The most recently completed round, if any — Undo reopens exactly
    /// this one, per `Game.reopenLastCompletedRound`. Once tapped, the
    /// game's status reverts to `.inProgress` and `GameView` (this view's
    /// parent, which branches on `game.status`) swaps back to its
    /// in-progress body automatically.
    private var lastCompletedRoundNumber: Int? {
        game.orderedRounds.last { $0.phase == .complete }?.roundNumber
    }

    private struct Standing: Identifiable {
        let id: UUID
        let rank: Int
        let name: String
        let colorId: Int
        let total: Int
        let isWinner: Bool
    }

    private var standings: [Standing] {
        let participants = game.participants
        let totals = participants.map { game.runningTotal(for: $0.playerId) }
        let ranks = WizardEngine.placements(totals: totals)
        let winnerIds = Set(game.winnerPlayerIds)

        return participants.enumerated().map { index, participant in
            (seat: index, standing: Standing(
                id: participant.playerId,
                rank: ranks[index],
                name: participant.displayNameSnapshot,
                colorId: participant.colorIdSnapshot,
                total: totals[index],
                isWinner: winnerIds.contains(participant.playerId)
            ))
        }
        // Stable tie ordering: rank first, then seating order.
        .sorted { ($0.standing.rank, $0.seat) < ($1.standing.rank, $1.seat) }
        .map(\.standing)
    }

    private var winners: [Standing] { standings.filter(\.isWinner) }

    /// The best-placed player who did not win: who the margin is measured
    /// against. `nil` when everyone tied.
    private var runnerUp: Standing? { standings.first { !$0.isWinner } }

    private var winnerTitle: String {
        let names = winners.map(\.name)
        switch names.count {
        case 0: return String(localized: "Game Complete")
        case 1: return String(localized: "\(names[0]) wins!")
        default: return String(localized: "\(names.joined(separator: " & ")) win!")
        }
    }

    /// "50 points ahead of Justin", or the shared-win wording for a tie.
    private var marginText: String? {
        guard let top = winners.first else { return nil }
        guard let runnerUp else {
            return winners.count > 1 ? String(localized: "A dead heat: everybody finished level") : nil
        }
        let gap = top.total - runnerUp.total
        if winners.count > 1 {
            return String(localized: "Joint winners, \(gap) points ahead of \(runnerUp.name)")
        }
        return String(localized: "\(gap) points ahead of \(runnerUp.name)")
    }

    /// The first winner in standings order — `announceWinner` only ever
    /// calls out one name, even when multiple players tied for the win.
    private var firstWinnerName: String? {
        standings.first(where: \.isWinner)?.name
    }

    /// The worst-placed standing's name, unless that player is also a
    /// winner (e.g. everyone tied) — in which case there's no "last place"
    /// to call out.
    private var lastPlaceName: String? {
        guard let last = standings.last, !last.isWinner else { return nil }
        return last.name
    }

    /// Up to 3 full-game narrative insights (perfect records, streaks,
    /// round-of-the-game, position fallbacks) computed from every completed
    /// round of this now-finished game — see `Game.gameStoryInsights`.
    /// Feeds both the on-screen "Game Story" section and the "Hear the
    /// Final Word" wrap-up broadcast.
    private var gameStory: [GameInsights.Insight] {
        game.gameStoryInsights
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    // Inline ScreenHeader instead of the nav large title:
                    // nav titles draw in UIKit's label color and go
                    // illegible on the dark-page themes.
                    ScreenHeader(eyebrow: nil, title: String(localized: "Final Results"))
                    heroCard

                    VStack(alignment: .leading, spacing: 8) {
                        sectionHeader(String(localized: "Final Standings"), trailing: String(localized: "Points"))
                        standingsCard
                    }

                    // Between the standings and the Game Story (Justin's
                    // screen review, 2026-12-10): the table reads who won
                    // and by how much first, then hears the wrap-up.
                    // Skipped outright when there is no winner to call, so
                    // an empty stack never adds a second 18 pt gap.
                    if firstWinnerName != nil {
                      VStack(spacing: 10) {
                        hearTheCallButton
                        // "Share the Call": exports the wrap-up broadcast
                        // as a vertical MP4 once it's been played.
                        // Self-gating (see `ShareCallButton`): invisible
                        // until there's a shareable broadcast and nothing
                        // is playing.
                        ShareCallButton()
                            .frame(maxWidth: .infinity)
                      }
                    }

                    if !gameStory.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            sectionHeader(String(localized: "Game Story"), trailing: nil)
                            gameStoryCard
                        }
                    }
                }
                .padding(.horizontal)
                .padding(.top, 24)
                .padding(.bottom, 16)
            }
            .paperBackground()

            HStack(spacing: 10) {
                PrimaryActionButton(title: String(localized: "Rematch"), action: rematch)
                    .accessibilityIdentifier("rematch")

                Button {
                    dismiss()
                } label: {
                    Text("Done")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(Color.espressoInk)
                        .frame(width: 116, height: 50)
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(Color.espressoInk.opacity(0.4), lineWidth: 1.5)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal)
            .padding(.top, 10)
            .padding(.bottom, 10)
            .background(Color.paperBase)
        }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .toolbar {
            if let recapImage {
                ToolbarItem(placement: .navigationBarTrailing) {
                    ShareLink(
                        item: Image(uiImage: recapImage),
                        preview: SharePreview(String(localized: "Game Recap"), image: Image(uiImage: recapImage))
                    ) {
                        Image(systemName: "square.and.arrow.up")
                            .toolbarInk()
                    }
                    .accessibilityLabel("Share recap")
                }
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
        .onAppear {
            withAnimation(.spring(response: 0.45, dampingFraction: 0.62)) {
                didAppear = true
            }
            if recapImage == nil {
                recapImage = RecapCardRenderer.renderRecapImage(for: game)
            }
        }
        .task { hapticsEnabled = HapticsGate.isEnabled(in: modelContext) }
        .sensoryFeedback(trigger: didAppear) { _, _ in hapticsEnabled ? .success : nil }
        .navigationDestination(isPresented: $navigateToRematch) {
            if let rematchGame {
                GameView(game: rematchGame)
            }
        }
    }

    /// The winner beside the winning score, with the margin underneath.
    /// Keeps the celebration: brass star with a spring scale-in and an
    /// exclamation mark on the title.
    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 10) {
                Image(systemName: "star.fill")
                    .font(.system(size: winnerStarSize))
                    .foregroundStyle(Color.brassGold)
                    .scaleEffect(didAppear ? 1 : 0.3)
                    .rotationEffect(.degrees(didAppear ? 0 : -40))
                    .opacity(didAppear ? 1 : 0)
                    .accessibilityHidden(true)

                Text(winnerTitle)
                    .font(.system(size: winnerTitleSize, weight: .heavy))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)

                Spacer(minLength: 8)

                if let top = winners.first {
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text(ScoreFormat.score(top.total))
                            .font(.system(size: winnerScoreSize, weight: .heavy))
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                        Text("pts")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    .layoutPriority(1)
                }
            }

            if let marginText {
                Rectangle()
                    .fill(Color(.separator))
                    .frame(height: 1)
                    .padding(.top, 12)
                Text(marginText)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.top, 10)
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.cardSurface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.brassGold.opacity(0.6), lineWidth: 1.5)
        )
        .warmCardShadow()
        .accessibilityElement(children: .combine)
    }

    private func sectionHeader(_ title: String, trailing: String?) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.headline)
                .foregroundStyle(Color.espressoInk)
            Spacer()
            if let trailing {
                Text(trailing)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Color.paperSecondary)
            }
        }
        .padding(.horizontal, 4)
    }

    private var standingsCard: some View {
        VStack(spacing: 0) {
            ForEach(Array(standings.enumerated()), id: \.element.id) { index, standing in
                resultRow(standing)
                if index < standings.count - 1 {
                    Rectangle()
                        .fill(Color(.separator).opacity(0.6))
                        .frame(height: 0.5)
                        .padding(.leading, 16)
                }
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.cardSurface)
        )
        .warmCardShadow()
    }

    private func resultRow(_ standing: Standing) -> some View {
        HStack(spacing: 11) {
            Text("\(standing.rank)")
                .font(.system(size: rankSize, weight: .bold, design: .monospaced))
                .foregroundStyle(standing.isWinner ? Color.brassGold : .secondary)
                .frame(minWidth: 18, alignment: .leading)
            Circle()
                .fill(PlayerPalette.color(standing.colorId))
                .frame(width: 9, height: 9)
            Text(standing.name)
                .font(.system(size: resultNameSize, weight: .semibold))
                .lineLimit(1)
            if standing.isWinner {
                Image(systemName: "star.fill")
                    .font(.caption2)
                    .foregroundStyle(Color.brassGold)
                    .accessibilityHidden(true)
            }
            Spacer(minLength: 8)
            Text(ScoreFormat.score(standing.total))
                .font(.system(size: resultTotalSize, weight: .heavy))
                .monospacedDigit()
                .foregroundStyle(standing.isWinner ? Color.brassGold : .primary)
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 48)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([String(localized: "Place \(standing.rank)"), standing.name, Count.points(standing.total)].joined(separator: ", ")
            + (standing.isWinner ? ". " + String(localized: "Won the game") : ""))
    }

    /// "Game Story": up to 3 lines of full-game narrative in one card.
    private var gameStoryCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(gameStory.enumerated()), id: \.offset) { index, insight in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Image(systemName: insight.icon)
                        .foregroundStyle(Color.feltGreen)
                        .frame(width: 20)
                        .accessibilityHidden(true)
                    Text(insight.text)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.primary)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                if index < gameStory.count - 1 {
                    Rectangle()
                        .fill(Color(.separator).opacity(0.6))
                        .frame(height: 0.5)
                        .padding(.leading, 44)
                }
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.cardSurface)
        )
        .warmCardShadow()
    }

    /// "Hear the Final Word": plays (or stops) the game wrap-up broadcast (winner
    /// callout, up to 2 of `gameStory`'s narrative beats, and, on the
    /// roasting styles, a last-place send-off) via
    /// `AnnouncerPlayer.announceGameWrap`. Same brass hero treatment as the
    /// Scoreboard's commentary button: it is the same signature feature.
    /// Hidden entirely when there's no winner to announce.
    @ViewBuilder
    private var hearTheCallButton: some View {
        if let firstWinnerName {
            AnnounceHeroButton(
                isPlaying: announcer.isPlaying,
                idleTitleOverride: String(localized: "Hear the Final Word")
            ) {
                if announcer.isPlaying {
                    announcer.stop()
                    return
                }
                let settings = try? AppSettings.fetchOrCreate(in: modelContext)
                announcer.announceGameWrap(
                    winnerName: firstWinnerName,
                    lastPlaceName: lastPlaceName,
                    insights: gameStory,
                    voice: settings?.announcerVoiceSelection ?? .charlie,
                    extraLines: settings?.announcerExtraLines ?? false
                )
            }
            .accessibilityIdentifier("hearTheCall")
        }
    }

    private func rematch() {
        let freshRules = (try? AppSettings.fetchOrCreate(in: modelContext).makeRulesSnapshot()) ?? game.rulesSnapshot
        // A custom countdown can have more hands than the standard game.
        // Carry its deal sizes forward along with the seats.
        let customDeals = game.dealScheduleForRematch(playerCount: game.participants.count)
        let schedule = AppGame.config.schedule(game.participants.count, freshRules.upAndDownSchedule ?? true)
        let maxRounds = schedule.isEmpty ? game.totalRounds : schedule.count
        let newGame = Game(
            participants: game.participants,
            totalRounds: customDeals?.count ?? max(1, min(game.totalRounds, maxRounds)),
            rulesSnapshot: freshRules
        )
        newGame.dealSchedule = customDeals
        modelContext.insert(newGame)
        modelContext.saveNow()
        rematchGame = newGame
        navigateToRematch = true
    }
}
