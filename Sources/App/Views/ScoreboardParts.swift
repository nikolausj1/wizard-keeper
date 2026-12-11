import SwiftUI
import SwiftData

/// Where the table is in the hand the Scoreboard points at. Drives the
/// pinned action's label ("Start Bidding", "Resume Bidding", "Enter
/// Tricks") and the short status beside the round count, so the button
/// always names what the table needs next.
enum HandStage: Equatable {
    /// No bid has been entered for the hand yet.
    case notStarted
    /// Bidding is open and at least one bid is in.
    case bidding(entered: Int, total: Int)
    /// Bids are confirmed; the hand is being played.
    case tricks

    var actionTitle: String {
        switch self {
        case .notStarted: return String(localized: "Start Bidding")
        case .bidding: return String(localized: "Resume Bidding")
        case .tricks: return String(localized: "Enter Tricks")
        }
    }

    var statusText: String {
        switch self {
        case .notStarted: return String(localized: "Bids open")
        case .bidding(let entered, let total): return String(localized: "\(entered) of \(total) bids in")
        case .tricks: return String(localized: "Hand in play")
        }
    }
}

extension Game {
    /// The stage of `currentRoundNumber`'s hand. Rounds are created
    /// lazily, so a hand with no `Round` record yet is `.notStarted`.
    var currentHandStage: HandStage {
        guard let round = rounds.first(where: { $0.roundNumber == currentRoundNumber }) else {
            return .notStarted
        }
        switch round.phase {
        case .bidding:
            let entered = round.entries.filter { $0.bid != nil }.count
            return entered == 0 ? .notStarted : .bidding(entered: entered, total: round.entries.count)
        case .results:
            return .tricks
        case .complete:
            return .notStarted
        }
    }

    /// Hands not yet scored, the one in play included.
    var handsLeft: Int {
        max(0, totalRounds - rounds.filter { $0.phase == .complete }.count)
    }
}

extension View {
    /// A quiet panel that sits directly on the page background (the Next
    /// Hand card, the bid meter, the format preview): an ink wash with a
    /// hairline edge. Built from `espressoInk`, so it reads on parchment,
    /// felt, and walnut alike. Text inside uses the page inks
    /// (`espressoInk` / `paperSecondary`), not `.primary`.
    func pagePanel(cornerRadius: CGFloat = 14) -> some View {
        self
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Color.espressoInk.opacity(0.07))
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Color.espressoInk.opacity(0.18), lineWidth: 1)
            )
    }
}

/// The Scoreboard's "Next hand" card: which round is up, how many cards to
/// deal, who deals (once known), how many hands are left, and the way into
/// the game-format editor. One place for the person holding the cards to
/// look. Shared by `GameView` (iPhone) and `ScorepadGridView` (iPad).
struct NextHandCard: View {
    let game: Game

    // Observes the theme so this leaf re-renders on a live theme switch.
    @ObservedObject private var themeManager = ThemeManager.shared
    @State private var showingFormat = false

    @ScaledMetric(relativeTo: .caption) private var eyebrowSize: CGFloat = 11.5
    @ScaledMetric(relativeTo: .subheadline) private var metaSize: CGFloat = 14
    @ScaledMetric(relativeTo: .largeTitle) private var roundSize: CGFloat = 30
    @ScaledMetric(relativeTo: .body) private var cardsSize: CGFloat = 16
    @ScaledMetric(relativeTo: .subheadline) private var formatSize: CGFloat = 15

    private var roundNumber: Int { game.currentRoundNumber }
    private var cards: Int { game.cards(forRound: roundNumber) }
    private var dealerName: String? { game.dealer(forRound: roundNumber)?.displayNameSnapshot }
    private var inPlay: Bool { game.currentHandStage != .notStarted }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(inPlay ? String(localized: "This hand") : String(localized: "Next hand"))
                    .font(.system(size: eyebrowSize, weight: .bold))
                    .textCase(.uppercase)
                    .tracking(1.1)
                    .foregroundStyle(Color.appTint)
                Spacer(minLength: 8)
                Text("\(game.handsLeft) hands left")
                    .font(.system(size: metaSize, weight: .semibold))
                    .foregroundStyle(Color.paperSecondary)
            }

            HStack(alignment: .lastTextBaseline) {
                Text("Round \(roundNumber)")
                    .font(.system(size: roundSize, weight: .heavy))
                    .foregroundStyle(Color.espressoInk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 1) {
                    Text("\(cards) cards each")
                        .font(.system(size: cardsSize, weight: .bold))
                        .foregroundStyle(Color.espressoInk)
                    if let dealerName {
                        Text("\(dealerName) deals")
                            .font(.system(size: metaSize, weight: .medium))
                            .foregroundStyle(Color.paperSecondary)
                    }
                }
            }
            .padding(.top, 4)
            .accessibilityElement(children: .combine)

            Rectangle()
                .fill(Color.espressoInk.opacity(0.18))
                .frame(height: 1)
                .padding(.top, 10)

            Button {
                showingFormat = true
            } label: {
                HStack {
                    Label("Change Game Format", systemImage: "slider.horizontal.3")
                        .font(.system(size: formatSize, weight: .semibold))
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .bold))
                        .opacity(0.6)
                        .accessibilityHidden(true)
                }
                .foregroundStyle(Color.espressoInk)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("changeGameFormat")
        }
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .pagePanel()
        .sheet(isPresented: $showingFormat) {
            GameFormatSheet(game: game)
        }
    }
}

/// The Scoreboard's pinned footer: round progress on the left, what the
/// hand is waiting on to the right, and one button named for the next
/// action. Shared by iPhone and iPad.
struct ScoreboardDock: View {
    let game: Game
    let action: () -> Void

    @ObservedObject private var themeManager = ThemeManager.shared
    @ScaledMetric(relativeTo: .subheadline) private var statusSize: CGFloat = 14

    var body: some View {
        let stage = game.currentHandStage
        VStack(spacing: 8) {
            HStack {
                Text("Round \(game.currentRoundNumber) of \(game.totalRounds)")
                Spacer(minLength: 8)
                Text(stage.statusText)
            }
            .font(.system(size: statusSize, weight: .semibold))
            .foregroundStyle(Color.paperSecondary)
            .padding(.horizontal, 2)

            PrimaryActionButton(title: stage.actionTitle, action: action)
                .accessibilityIdentifier("scoreboardAction")
        }
    }
}

/// Right-hand column caption for the standings header: says what the two
/// numbers on every row are.
struct StandingsColumnsCaption: View {
    @ObservedObject private var themeManager = ThemeManager.shared

    var body: some View {
        Text("Last hand / Total")
            .font(.caption.weight(.medium))
            .foregroundStyle(Color.paperSecondary)
            .textCase(nil)
    }
}
