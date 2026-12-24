import SwiftUI
import SwiftData

/// Screens C1/C2 in one view, keyed off `Round.phase`. Creates the round
/// on first appearance if it doesn't exist yet, walks bidding then trick
/// entry, and pops back to `GameView` once the round is complete.
///
/// A round already at `.complete` when this view is pushed (edit entry
/// points from `GameView`'s Rounds section and `ScorepadGridView`'s
/// completed rows, plus `-uiScreen editRound`) instead renders an editable
/// summary — see `EditRoundView` below.
struct RoundEntryView: View {
    @Bindable var game: Game
    let roundNumber: Int

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var themeManager = ThemeManager.shared

    @State private var round: Round?
    @State private var showHookAlert = false
    /// The bid-order choice waiting on the hook alert's "Keep These Bids".
    @State private var hookUsesEnteredOrder = false
    @State private var didConfirm = false
    @State private var hapticsEnabled = true

    var body: some View {
        Group {
            if let round {
                content(for: round)
            } else {
                ProgressView()
            }
        }
        .task {
            ensureRound()
            hapticsEnabled = HapticsGate.isEnabled(in: modelContext)
        }
        // Enter Tricks sits open for entire hands without a touch — the
        // table's live dashboard must not sleep mid-hand.
        .keepsScreenAwake()
        // Navigation matches the table's mental model (game-night feedback):
        // bids and tricks read as two screens, so back from Enter Tricks
        // returns to Place Bids (bids intact — fix a mis-entered bid on the
        // spot), and back from Place Bids exits to the Scoreboard. Both
        // buttons are labeled so the chevron says where it goes. Edit mode
        // (.complete) keeps the system back — it's reached from several
        // places (Scoreboard, All Rounds).
        .navigationBarBackButtonHidden((round?.phase ?? .complete) != .complete)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                if let round, round.phase == .bidding {
                    labeledBack("Scoreboard") { dismiss() }
                } else if let round, round.phase == .results {
                    labeledBack("Bids") {
                        round.phase = .bidding
                        modelContext.saveNow()
                    }
                }
            }
            if game.status == .inProgress, let round,
               round.phase != .complete, round.roundNumber == game.currentRoundNumber {
                ToolbarItem(placement: .topBarTrailing) {
                    GameFormatButton(game: game)
                }
            }
        }
        .sensoryFeedback(trigger: didConfirm) { _, _ in hapticsEnabled ? .success : nil }
        .alert("Dealer's Hook", isPresented: $showHookAlert) {
            Button("Fix Bids", role: .cancel) {}
            Button("Keep These Bids") { confirmBids(useEnteredOrder: hookUsesEnteredOrder, keepHookedBids: true) }
        } message: {
            if let round {
                Text("House rule: total bids can't equal \(game.cards(forRound: round.roundNumber)). Someone has to be wrong.")
            }
        }
    }

    /// A system-back-styled labeled button — chevron + destination name.
    private func labeledBack(_ label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: "chevron.left")
                    .fontWeight(.semibold)
                    .accessibilityHidden(true)
                Text(label)
            }
            .toolbarInk(fallback: Color.espressoInk)
        }
    }

    @ViewBuilder
    private func content(for round: Round) -> some View {
        switch round.phase {
        case .bidding:
            BiddingView(game: game, round: round, onConfirm: { confirmBids(useEnteredOrder: $0) })
        case .results:
            ResultsView(game: game, round: round, onConfirm: completeRound)
        case .complete:
            EditRoundView(game: game, round: round, onSave: saveEdits)
        }
    }

    private func ensureRound() {
        guard round == nil else { return }
        if let existing = game.orderedRounds.first(where: { $0.roundNumber == roundNumber }) {
            round = existing
            return
        }
        // Bids and tricks start untouched (nil), not a pre-seeded 0: the row
        // renders dimmed until the player taps a stepper button, at which
        // point minus explicitly commits 0 and plus commits 1 — a 0 bid is
        // still a single tap. See BiddingView/ResultsView's nil-aware
        // stepper wiring below.
        let entries = game.participants.map { RoundEntry(playerId: $0.playerId, bid: nil, tricksTaken: nil) }
        let dealerId = game.rulesSnapshot.dealerRotationEnabled
            ? game.dealer(forRound: roundNumber)?.playerId
            : nil
        let newRound = Round(roundNumber: roundNumber, phase: .bidding, entries: entries, dealerPlayerId: dealerId)
        newRound.game = game
        modelContext.insert(newRound)
        game.rounds.append(newRound)
        #if DEBUG
        // `-demoBids` (sample-data screenshots only): the first three players in
        // bid order bid 2, 3 and 1 through the same `recordBid` path the stepper
        // uses. The launch accessor is empty in Release, so this is inert there.
        // `-demoBidsAll` adds a zero bid for the fourth player, so every bid is in.
        if WizardKeeperApp.launchArguments.contains("-demoBids") || WizardKeeperApp.launchArguments.contains("-demoBidsAll") {
            let demoBids = WizardKeeperApp.launchArguments.contains("-demoBidsAll") ? [2, 3, 1, 0] : [2, 3, 1]
            for (seat, bid) in zip(game.bidOrder(forRound: roundNumber), demoBids) {
                game.recordBid(bid, forSeat: seat, in: newRound)
            }
        }
        #endif
        round = newRound
        modelContext.saveNow()
    }

    /// Validate the bids before committing either the rotation or the hand.
    private func confirmBids(useEnteredOrder: Bool, keepHookedBids: Bool = false) {
        guard let round, round.phase == .bidding else { return }
        let bids = round.entries.compactMap(\.bid)
        guard !bids.isEmpty, bids.count == round.entries.count else { return }
        if !keepHookedBids, game.rulesSnapshot.hookRuleEnabled, bids.reduce(0, +) == game.cards(forRound: round.roundNumber) {
            hookUsesEnteredOrder = useEnteredOrder
            showHookAlert = true
            return
        }
        game.confirmBidOrder(in: round, useEnteredOrder: useEnteredOrder)
        round.phase = .results
        modelContext.saveNow()
    }

    /// The trick-total check lives in `ResultsView`/`EditRoundView` as
    /// `trickMismatchAlert`: a heads-up the table can overrule, never a
    /// block (Justin, 2026-12-22). By the time this runs the table has
    /// decided, so there's nothing left to check here.
    private func completeRound() {
        guard let round else { return }
        round.phase = .complete
        let wasFinalRound = roundNumber == game.totalRounds
        if wasFinalRound {
            game.complete()
        }
        modelContext.saveNow()
        didConfirm.toggle()
        dismiss()
    }

    /// Saves edits to an already-`.complete` round: the round's phase is
    /// already `.complete` and stays there — no re-entry into
    /// `game.complete()`, since that would incorrectly re-stamp
    /// `completedAt`/winners for a game that may have finished on a
    /// *later* round than this one. See `completeRound`'s doc comment for
    /// where the trick-total check now lives.
    private func saveEdits() {
        modelContext.saveNow()
        didConfirm.toggle()
        dismiss()
    }
}

/// The trick-total heads-up shared by Enter Tricks and Edit Round. It says
/// what doesn't add up and leaves the decision to the table.
private enum TrickCheck {
    /// "Enter 1 More Trick" / "2 Too Many", or `nil` when there's nothing
    /// to say (the count matches, or the house rule is off).
    static func hint(entered: Int, cards: Int, enabled: Bool) -> String? {
        guard enabled, entered != cards else { return nil }
        return entered < cards
            ? String(localized: "Enter \(cards - entered) More Tricks")
            : String(localized: "\(entered - cards) Too Many")
    }
}

private extension View {
    func trickMismatchAlert(isPresented: Binding<Bool>, entered: Int, cards: Int, onKeep: @escaping () -> Void) -> some View {
        alert("Tricks Don't Add Up", isPresented: isPresented) {
            Button("Fix Tricks", role: .cancel) {}
            Button("Score It Anyway", action: onKeep)
        } message: {
            Text("The tricks entered add up to \(entered). This hand has \(cards).")
        }
    }
}

/// C1: place bids. A meter counts the players who have answered (separate
/// from the tricks bid, which can read zero after several zero bids), then
/// one row per player: name, a status line ("Bidding now" / "No bid yet" /
/// running points), and a `SegmentedStepper`. A bid starts nil
/// ("untouched") and shows as a dimmed 0 in a dashed slot: tapping that 0
/// records a zero bid, plus records 1 (minus records zero too). "Confirm
/// Bids" is disabled until every bid is in.
private struct BiddingView: View {
    @Bindable var game: Game
    @Bindable var round: Round
    @Environment(\.modelContext) private var modelContext
    @ObservedObject private var themeManager = ThemeManager.shared
    let onConfirm: (_ useEnteredOrder: Bool) -> Void

    /// Cards dealt THIS round, never `round.roundNumber` directly (the two
    /// diverge on a countdown schedule).
    private var cards: Int { game.cards(forRound: round.roundNumber) }

    private var range: ClosedRange<Int> { WizardEngine.validRange(roundNumber: cards) }

    /// PRD C1: the SUM of entered bids, the informational signal for an
    /// over/under-booked round (never a warning, by rule).
    private var bidTotal: Int { round.entries.compactMap(\.bid).reduce(0, +) }

    /// How many players have answered, zero bids included.
    private var bidsEntered: Int { round.entries.filter { $0.bid != nil }.count }

    @ScaledMetric(relativeTo: .body) private var nameSize: CGFloat = 17.5
    @ScaledMetric(relativeTo: .subheadline) private var statusSize: CGFloat = 14
    @ScaledMetric(relativeTo: .subheadline) private var footerSize: CGFloat = 14.5
    @ScaledMetric(relativeTo: .body) private var meterTitleSize: CGFloat = 16.5
    @ScaledMetric(relativeTo: .footnote) private var meterHintSize: CGFloat = 13.5

    /// Whether every seated participant has a bid in: gates "Confirm
    /// Bids".
    private var allBidsIn: Bool { round.entries.allSatisfy { $0.bid != nil } }

    /// Seat index of the first not-yet-bid participant in BID order (the
    /// actual turn order the table bids in, via `game.bidOrder(forRound:)`,
    /// not raw seating), or nil once every bid is in. This is also the
    /// only row that shows "Bidding now"; every other not-yet-bid row
    /// shows the neutral "No bid yet" instead, so exactly one row ever
    /// claims to be on the clock.
    private var firstWaitingSeatIndex: Int? {
        // Round 1 is where the turn order gets LEARNED (from the entry
        // sequence), so there's no order to point "Bidding now" at yet:
        // a wrong hint is worse than none.
        guard round.roundNumber > 1, dealer != nil else { return nil }
        for seatIndex in game.bidOrder(forRound: round.roundNumber) {
            guard game.participants.indices.contains(seatIndex) else { continue }
            let participant = game.participants[seatIndex]
            guard let entry = round.entries.first(where: { $0.playerId == participant.playerId }) else { continue }
            if entry.bid == nil { return seatIndex }
        }
        return nil
    }

    private var dealer: Participant? {
        game.dealer(forRound: round.roundNumber)
    }

    /// One line of guidance under the meter's count.
    private var meterHint: String {
        if allBidsIn { return String(localized: "All bids are in.") }
        if let seat = firstWaitingSeatIndex {
            return String(localized: "\(game.participants[seat].displayNameSnapshot) bids next.")
        }
        if bidsEntered == 0 { return String(localized: "Start with whoever bids first.") }
        return String(localized: "Keep going in turn order.")
    }

    @ScaledMetric(relativeTo: .body) private var ringCountSize: CGFloat = 19

    /// The bids box: a gold ring that fills as bids come in, with the count
    /// inside, beside "3 of 4 bids entered" and a hint. The ring turns into
    /// a check once every bid is in. Chosen by Justin on 2026-12-11 over a
    /// row of one dash per player, which he did not like.
    private var bidMeter: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .stroke(Color.espressoInk.opacity(0.16), lineWidth: 5)
                Circle()
                    .trim(from: 0, to: round.entries.isEmpty ? 0 : CGFloat(bidsEntered) / CGFloat(round.entries.count))
                    .stroke(Color.appTint, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                if allBidsIn {
                    Image(systemName: "checkmark")
                        .font(.system(size: ringCountSize, weight: .heavy))
                        .foregroundStyle(Color.appTint)
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: 1) {
                        Text(verbatim: "\(bidsEntered)")
                            .font(.system(size: ringCountSize, weight: .heavy))
                            .foregroundStyle(Color.espressoInk)
                        Text(verbatim: "/\(round.entries.count)")
                            .font(.system(size: meterHintSize, weight: .bold))
                            .foregroundStyle(Color.paperSecondary)
                    }
                }
            }
            .frame(width: 54, height: 54)
            .animation(.easeOut(duration: 0.25), value: bidsEntered)
            // The text beside it says the same thing.
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text(allBidsIn ? String(localized: "All bids are in.") : String(localized: "\(bidsEntered) of \(round.entries.count) bids entered"))
                    .font(.system(size: meterTitleSize, weight: .bold))
                    .foregroundStyle(Color.espressoInk)
                if !allBidsIn {
                    Text(meterHint)
                        .font(.system(size: meterHintSize, weight: .medium))
                        .foregroundStyle(Color.paperSecondary)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .pagePanel()
        .accessibilityElement(children: .combine)
    }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 10) {
                    ScreenHeader(
                        eyebrow: Count.roundOf(round.roundNumber, game.totalRounds) + " · " + Count.cardsEach(cards),
                        title: String(localized: "Place Bids"),
                        subtitle: nil
                    )
                    bidMeter
                }
            }
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)

            Section {
                // Keep rows still while bids are entered. Later hands open in
                // the order learned from previously confirmed bids.
                ForEach(round.roundNumber == 1 ? Array(game.participants.indices) : game.bidOrder(forRound: round.roundNumber), id: \.self) { seatIndex in
                    if game.participants.indices.contains(seatIndex) {
                        let participant = game.participants[seatIndex]
                        if let index = round.entries.firstIndex(where: { $0.playerId == participant.playerId }) {
                            let entry = round.entries[index]
                            let untouched = entry.bid == nil
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(participant.displayNameSnapshot)
                                            .font(.system(size: nameSize, weight: .bold))
                                            .lineLimit(1)
                                        if dealer?.playerId == participant.playerId {
                                            DealerTag()
                                        }
                                    }
                                    if untouched {
                                        if seatIndex == firstWaitingSeatIndex {
                                            Text("Bidding now")
                                                .font(.system(size: statusSize, weight: .semibold))
                                                .foregroundStyle(Color.feltGreen)
                                        } else {
                                            Text("No bid yet")
                                                .font(.system(size: statusSize, weight: .medium))
                                                .foregroundStyle(.secondary)
                                        }
                                    } else {
                                        Text(Count.pts(game.runningTotal(for: participant.playerId)))
                                            .font(.system(size: statusSize, weight: .medium))
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                Spacer()
                                SegmentedStepper(
                                    displayValue: entry.bid ?? range.lowerBound,
                                    dimmed: untouched,
                                    minusEnabled: untouched || entry.bid! > range.lowerBound,
                                    plusEnabled: untouched || entry.bid! < range.upperBound,
                                    onMinus: {
                                        if untouched {
                                            setBid(range.lowerBound, forSeat: seatIndex)
                                        } else {
                                            setBid(max(entry.bid! - 1, range.lowerBound), forSeat: seatIndex)
                                        }
                                    },
                                    onPlus: {
                                        if untouched {
                                            setBid(min(1, range.upperBound), forSeat: seatIndex)
                                        } else {
                                            setBid(min(entry.bid! + 1, range.upperBound), forSeat: seatIndex)
                                        }
                                    },
                                    onConfirmDimmed: { setBid(range.lowerBound, forSeat: seatIndex) },
                                    subject: String(localized: "\(participant.displayNameSnapshot)'s bid")
                                )
                            }
                            .padding(.vertical, 8)
                            .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                            .listRowBackground(Color.cardSurface.overlay(untouched ? Color.feltGreen.opacity(0.05) : Color.clear))
                        }
                    }
                }
            } header: {
                Text("Tap the 0 for a zero bid, or + for more.")
                    .foregroundStyle(Color.paperSecondary)
                    .textCase(nil)
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(.compact)
        .paperBackground()
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 10) {
                HStack {
                    Text(Count.tricksBid(bidTotal))
                        .fontWeight(.bold)
                        .foregroundStyle(Color.espressoInk)
                    Spacer(minLength: 8)
                    Text(Count.tricksAvailable(cards))
                        .foregroundStyle(Color.paperSecondary)
                }
                .font(.system(size: footerSize, weight: .semibold))
                .monospacedDigit()
                .padding(.horizontal, 2)
                switch game.bidOrderCorrection(for: round) {
                case .suggest(let seats):
                    Text(enteredOrderNames(seats))
                        .font(.footnote)
                        .foregroundStyle(Color.paperSecondary)
                    Button("Use Entered Order") { onConfirm(true) }
                        .buttonStyle(.bordered)
                        .accessibilityHint("Confirms bids and uses \(enteredOrderNames(seats)) for the rotation.")
                case .automatic(let seats):
                    Text("Confirming updates the order to \(enteredOrderNames(seats)).")
                        .font(.footnote)
                        .foregroundStyle(Color.paperSecondary)
                case .none:
                    EmptyView()
                }
                PrimaryActionButton(title: String(localized: "Confirm Bids"), isDisabled: !allBidsIn) { onConfirm(false) }
            }
            .padding(.horizontal)
            .padding(.top, 8)
            .padding(.bottom, 10)
            .background(Color.paperBase)
        }
    }

    private func enteredOrderNames(_ seats: [Int]) -> String {
        seats.map { game.participants[$0].displayNameSnapshot }.joined(separator: " → ")
    }

    private func setBid(_ value: Int, forSeat seat: Int) {
        game.recordBid(value, forSeat: seat, in: round)
        modelContext.saveNow()
    }
}

/// C2: enter tricks taken. A trick count starts nil ("untouched") and
/// renders dimmed with no hit/miss tag until the player taps minus (commits
/// 0) or plus (commits 1). "Confirm Round" is disabled until every trick
/// count is non-nil.
private struct ResultsView: View {
    @Bindable var game: Game
    @Bindable var round: Round
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ObservedObject private var themeManager = ThemeManager.shared
    let onConfirm: () -> Void

    /// Cards dealt THIS round — never `round.roundNumber` directly (the two
    /// diverge on Oh Hell's down-slope schedule).
    private var cards: Int { game.cards(forRound: round.roundNumber) }

    private var range: ClosedRange<Int> { WizardEngine.validRange(roundNumber: cards) }

    /// PRD C2: "Tricks entered: k of X" — k is the SUM of tricks taken and X
    /// the number of tricks that exist this round (= the round number).
    private var trickTotal: Int { round.entries.compactMap(\.tricksTaken).reduce(0, +) }

    @State private var showMismatch = false

    /// Every player needs a trick count before the round can be scored.
    private var missingCount: Int { round.entries.filter { $0.tricksTaken == nil }.count }

    /// Shown above the button once everyone is in but the tricks don't add
    /// up. Confirming still works, after a heads-up.
    private var mismatchHint: String? {
        guard missingCount == 0 else { return nil }
        return TrickCheck.hint(entered: trickTotal, cards: cards, enabled: game.rulesSnapshot.trickTotalCheckEnabled)
    }

    @ScaledMetric(relativeTo: .body) private var nameSize: CGFloat = 17.5
    // Caption-sized (not subheadline 14pt): this column's intrinsic width
    // is `max(name width, pts width)` in the leading `VStack`, and shaving
    // the "N pts" text down a notch buys the fixed chip+slot+stepper group
    // on the right a little more breathing room for a full 6-player table.
    @ScaledMetric(relativeTo: .caption) private var subInfoSize: CGFloat = 12
    @ScaledMetric(relativeTo: .subheadline) private var footerSize: CGFloat = 14.5
    @ScaledMetric(relativeTo: .body) private var needsChipSize: CGFloat = 16
    @ScaledMetric(relativeTo: .subheadline) private var outcomeDeltaSize: CGFloat = 15
    // 54pt (not the ~64pt first tried): a full row — name/pts column, chip,
    // slot, and the fixed-size `SegmentedStepper` — didn't fit on one line
    // at 64pt even at 4 players; measured empirically against the iPhone
    // 16 Pro Max sim until every row stopped wrapping. Still comfortably
    // fits "+220"/"−220", the widest deltas the engine produces.
    @ScaledMetric(relativeTo: .body) private var outcomeSlotWidth: CGFloat = 44
    @ScaledMetric(relativeTo: .subheadline) private var tricksSubtitleBaseSize: CGFloat = 17
    @ScaledMetric(relativeTo: .largeTitle) private var tricksSubtitleCountSize: CGFloat = 20

    private var dealer: Participant? {
        game.dealer(forRound: round.roundNumber)
    }

    /// "Tricks must total **N**" with the round's trick count as the hero
    /// (20pt heavy), appending " · <dealer> deals" once the dealer is
    /// known — mirrors `BiddingView.dealSubtitleText`'s enlarged deal-line
    /// treatment sibling to `ScreenHeader`. Restores the full header block
    /// this screen had before a since-reverted pass replaced it with a
    /// single compact line + nav-bar title; `BiddingView`'s equivalent
    /// header was never touched, so the two screens had drifted apart.
    private var tricksSubtitleText: Text {
        let n = cards
        // Page-level text: `paperSecondary` / `espressoInk`, not the system
        // `.secondary` / `.primary`, which stay dark gray and black and are
        // unreadable on the Card Table felt (the default look).
        // One localized sentence ("Tricks must total 8" / "Stiche müssen 8
        // ergeben"); the number is found inside it and set large, so the
        // translation can put it anywhere in the sentence.
        let sentence = String(localized: "Tricks must total \(n)")
        let digits = "\(n)"
        var text: Text
        if let range = sentence.range(of: digits) {
            text = Text(String(sentence[..<range.lowerBound]))
                .font(.system(size: tricksSubtitleBaseSize, weight: .semibold))
                .foregroundStyle(Color.paperSecondary)
                + Text(digits)
                .font(.system(size: tricksSubtitleCountSize, weight: .heavy))
                .foregroundStyle(Color.espressoInk)
                + Text(String(sentence[range.upperBound...]))
                .font(.system(size: tricksSubtitleBaseSize, weight: .semibold))
                .foregroundStyle(Color.paperSecondary)
        } else {
            text = Text(sentence)
                .font(.system(size: tricksSubtitleBaseSize, weight: .semibold))
                .foregroundStyle(Color.paperSecondary)
        }
        if let dealer {
            text = text + Text(" · \(dealer.displayNameSnapshot) deals")
                .font(.system(size: tricksSubtitleBaseSize, weight: .semibold))
                .foregroundStyle(Color.paperSecondary)
        }
        return text
    }

    /// The reserved-size outcome slot: just the round delta ("+40"/"−10"),
    /// bold and colored (felt green on a hit, terracotta on a miss) — no
    /// "Hit ·"/"Miss ·" words, since color alone carries that meaning and
    /// dropping them is what keeps the whole row (name, chip, slot,
    /// stepper) on one line for a full 6-player table. Always the same
    /// fixed-width frame, opacity-toggled rather than conditionally
    /// inserted, so no row ever changes height or shifts its stepper
    /// column depending on whether tricks have been entered yet — this is
    /// the screen that sits open all hand, so it must never jump around as
    /// players tap in their tricks.
    @ViewBuilder
    private func outcomeSlot(entry: RoundEntry) -> some View {
        let hasResult = entry.bid != nil && entry.tricksTaken != nil
        let bid = entry.bid ?? 0
        let tricks = entry.tricksTaken ?? 0
        let score = AppGame.config.roundScore(bid, tricks, game.rulesSnapshot.missScoresTricks ?? AppGame.config.missScoresTricksDefault)
        let hit = bid == tricks
        Text(ScoreFormat.delta(score))
            .font(.system(size: outcomeDeltaSize, weight: .bold))
            .monospacedDigit()
            .foregroundStyle(hit ? Color.feltGreen : Color.terracotta)
            .frame(width: outcomeSlotWidth, alignment: .trailing)
            .opacity(hasResult ? 1 : 0)
            .animation(.easeInOut(duration: 0.18), value: hasResult)
    }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 3) {
                    ScreenHeader(
                        eyebrow: Count.roundOf(round.roundNumber, game.totalRounds),
                        title: String(localized: "Enter Tricks"),
                        subtitle: nil
                    )
                    tricksSubtitleText
                        .padding(.horizontal, 4)
                        // Sibling of `ScreenHeader`, so it doesn't get that
                        // view's own bottom padding — see `BiddingView`'s
                        // matching comment on `dealSubtitleText`.
                        .padding(.bottom, 4)
                }
            }
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)

            // Rendered in `game.bidOrder(forRound:)` order — see
            // `BiddingView`'s identical row ordering above.
            Section {
                ForEach(game.bidOrder(forRound: round.roundNumber), id: \.self) { seatIndex in
                    if game.participants.indices.contains(seatIndex) {
                        let participant = game.participants[seatIndex]
                        if let index = round.entries.firstIndex(where: { $0.playerId == participant.playerId }) {
                            let entry = round.entries[index]
                            let untouched = entry.tricksTaken == nil
                            // Single line, matching `BiddingView`'s row
                            // shape: [name + pts] [flexible gap] [Needs
                            // chip] [reserved outcome slot] [stepper]. The
                            // outcome tag used to stack above the stepper
                            // in its own column — moving it inline (and
                            // dropping its "Hit ·"/"Miss ·" words, see
                            // `outcomeSlot`) is what makes room for that
                            // without wrapping to a second line on a full
                            // 6-player table.
                            // LEFT: name + running total before this
                            // round. The dealer tag sits ABOVE the name
                            // (not inline beside it) so it adds height,
                            // not width — inline, it widened this
                            // column just for the dealer's row, which
                            // shoved the "Needs" chip and stepper
                            // column out of alignment with every other
                            // row.
                            let nameBlock = VStack(alignment: .leading, spacing: 2) {
                                if dealer?.playerId == participant.playerId {
                                    DealerTag()
                                }
                                Text(participant.displayNameSnapshot)
                                    .font(.system(size: nameSize, weight: .bold))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                                Text(Count.pts(game.runningTotal(for: participant.playerId)))
                                    .font(.system(size: subInfoSize, weight: .medium))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .fixedSize()
                            }
                            .layoutPriority(1)

                            // The bid target is the visual anchor for
                            // this "live dashboard" screen — a
                            // prominent chip, not a small caption.
                            let needsChip = Text("Needs \(entry.bid ?? 0)")
                                .font(.system(size: needsChipSize, weight: .bold))
                                .foregroundStyle(Color.feltGreen)
                                .lineLimit(1)
                                .fixedSize()
                                .padding(.horizontal, 6)
                                .padding(.vertical, 5)
                                .background(Color.feltGreen.opacity(0.12))
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                            let stepper = SegmentedStepper(
                                displayValue: entry.tricksTaken ?? 0,
                                dimmed: untouched,
                                minusEnabled: untouched || entry.tricksTaken! > range.lowerBound,
                                plusEnabled: untouched || entry.tricksTaken! < range.upperBound,
                                onMinus: {
                                    if untouched {
                                        setTricks(range.lowerBound, at: index)
                                    } else {
                                        setTricks(max(entry.tricksTaken! - 1, range.lowerBound), at: index)
                                    }
                                },
                                onPlus: {
                                    if untouched {
                                        setTricks(min(1, range.upperBound), at: index)
                                    } else {
                                        setTricks(min(entry.tricksTaken! + 1, range.upperBound), at: index)
                                    }
                                },
                                onConfirmDimmed: { setTricks(range.lowerBound, at: index) },
                                subject: String(localized: "\(participant.displayNameSnapshot)'s tricks")
                            )

                            Group {
                            if dynamicTypeSize >= .xxLarge {
                                // From xxLarge up the single
                                // line is wider than the card (names and the
                                // stepper were clipped), so it splits in two:
                                // name and target on top, result and stepper
                                // below.
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack(spacing: 6) {
                                        nameBlock
                                        Spacer(minLength: 4)
                                        needsChip
                                    }
                                    HStack(spacing: 6) {
                                        Spacer(minLength: 4)
                                        outcomeSlot(entry: entry)
                                        stepper
                                    }
                                }
                            } else {
                                HStack(spacing: 6) {
                                    nameBlock
                                    Spacer(minLength: 4)
                                    needsChip
                                    outcomeSlot(entry: entry)
                                    stepper
                                }
                            }
                            }
                            .padding(.vertical, 8)
                            .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                            .listRowBackground(Color.cardSurface.overlay(untouched ? Color.feltGreen.opacity(0.05) : Color.clear))
                        }
                    }
                }
            } header: {
                Text("Players")
                    .foregroundStyle(Color.paperSecondary)
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(.compact)
        .paperBackground()
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 10) {
                (Text("Tricks entered: ") + Text("\(trickTotal) of \(cards)").fontWeight(.bold))
                    .font(.system(size: footerSize, weight: .semibold))
                    .foregroundStyle(Color.paperSecondary)
                if let mismatchHint {
                    Text(mismatchHint)
                        .font(.system(size: footerSize, weight: .bold))
                        .foregroundStyle(Color.espressoInk)
                }
                PrimaryActionButton(
                    title: missingCount > 0 ? String(localized: "Waiting on \(missingCount) players") : String(localized: "Confirm Round"),
                    isDisabled: missingCount > 0
                ) {
                    if mismatchHint == nil { onConfirm() } else { showMismatch = true }
                }
            }
            .trickMismatchAlert(isPresented: $showMismatch, entered: trickTotal, cards: cards, onKeep: onConfirm)
            .padding(.horizontal)
            .padding(.top, 8)
            .padding(.bottom, 10)
            .background(Color.paperBase)
        }
    }

    private func setTricks(_ value: Int, at index: Int) {
        var updated = round.entries
        updated[index].tricksTaken = value
        round.entries = updated
        modelContext.saveNow()
    }
}

/// Edit mode for an already-`.complete` round, reached from `GameView`'s
/// Rounds section, `ScorepadGridView`'s completed rows, or
/// `-uiScreen editRound`. One row per player with side-by-side Bid/Took
/// steppers and a live hit/miss tag; "Save Changes" leaves `round.phase`
/// at `.complete` and applies the same trick-total soft check C2 uses.
/// Scores are never written here — every total recomputes automatically
/// from the edited entries via `WizardEngine`, per `Round`'s doc comment.
private struct EditRoundView: View {
    @Bindable var game: Game
    @Bindable var round: Round
    @Environment(\.modelContext) private var modelContext
    @ObservedObject private var themeManager = ThemeManager.shared
    let onSave: () -> Void

    /// Cards dealt THIS round — never `round.roundNumber` directly (the two
    /// diverge on Oh Hell's down-slope schedule).
    private var cards: Int { game.cards(forRound: round.roundNumber) }

    private var range: ClosedRange<Int> { WizardEngine.validRange(roundNumber: cards) }

    /// A complete round's entries always have non-nil bid/tricks, but the
    /// model type allows `nil` — treated defensively as 0 here.
    private var trickTotal: Int { round.entries.reduce(0) { $0 + ($1.tricksTaken ?? 0) } }

    @State private var showMismatch = false

    /// A `.complete` round's entries are always filled in practice, so this
    /// is purely defensive here.
    private var missingCount: Int { round.entries.filter { $0.tricksTaken == nil }.count }

    /// Same heads-up as `ResultsView.mismatchHint`.
    private var mismatchHint: String? {
        guard missingCount == 0 else { return nil }
        return TrickCheck.hint(entered: trickTotal, cards: cards, enabled: game.rulesSnapshot.trickTotalCheckEnabled)
    }

    @ScaledMetric(relativeTo: .body) private var nameSize: CGFloat = 17.5
    @ScaledMetric(relativeTo: .caption) private var tagSize: CGFloat = 13
    @ScaledMetric(relativeTo: .subheadline) private var footerSize: CGFloat = 14.5
    @ScaledMetric(relativeTo: .caption) private var fieldLabelSize: CGFloat = 12

    var body: some View {
        List {
            Section {
                ScreenHeader(
                    eyebrow: Count.roundOf(round.roundNumber, game.totalRounds),
                    title: String(localized: "Edit Round"),
                    subtitle: String(localized: "Bids and tricks · deal \(cards) cards")
                )
            }
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)

            // Rendered in `game.bidOrder(forRound:)` order — see
            // `BiddingView`'s identical row ordering above.
            Section {
                ForEach(game.bidOrder(forRound: round.roundNumber), id: \.self) { seatIndex in
                    if game.participants.indices.contains(seatIndex) {
                        let participant = game.participants[seatIndex]
                        if let index = round.entries.firstIndex(where: { $0.playerId == participant.playerId }) {
                            editRow(participant: participant, index: index)
                        }
                    }
                }
            } header: {
                Text("Players")
                    .foregroundStyle(Color.paperSecondary)
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(.compact)
        .paperBackground()
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 10) {
                (Text("Tricks entered: ") + Text("\(trickTotal) of \(cards)").fontWeight(.bold))
                    .font(.system(size: footerSize, weight: .semibold))
                    .foregroundStyle(Color.paperSecondary)
                if let mismatchHint {
                    Text(mismatchHint)
                        .font(.system(size: footerSize, weight: .bold))
                        .foregroundStyle(Color.espressoInk)
                }
                PrimaryActionButton(
                    title: missingCount > 0 ? String(localized: "Waiting on \(missingCount) players") : String(localized: "Save Changes"),
                    isDisabled: missingCount > 0
                ) {
                    if mismatchHint == nil { onSave() } else { showMismatch = true }
                }
            }
            .trickMismatchAlert(isPresented: $showMismatch, entered: trickTotal, cards: cards, onKeep: onSave)
            .padding(.horizontal)
            .padding(.top, 8)
            .padding(.bottom, 10)
            .background(Color.paperBase)
        }
    }

    private func editRow(participant: Participant, index: Int) -> some View {
        let entry = round.entries[index]
        // A never-entered entry (both bid and tricksTaken nil — e.g. a
        // player backfilled into a round that closed bidding before they
        // joined) renders as untouched: an em dash instead of a fake
        // "Hit · +20" tag, and dimmed-nil steppers instead of implying a
        // real 0. An entry with only one side nil (shouldn't happen for a
        // `.complete` round) still falls back to the `?? 0` reading below.
        let untouched = entry.bid == nil && entry.tricksTaken == nil
        let bid = entry.bid ?? 0
        let tricks = entry.tricksTaken ?? 0
        let hit = bid == tricks
        let score = AppGame.config.roundScore(bid, tricks, game.rulesSnapshot.missScoresTricks ?? AppGame.config.missScoresTricksDefault)

        return VStack(alignment: .leading, spacing: 10) {
            // Dealer tag above the name (not inline beside it), matching
            // `ResultsView`'s row — see that view's comment on why inline
            // placement misaligns sibling chip/column layout.
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    if game.dealer(forRound: round.roundNumber)?.playerId == participant.playerId {
                        DealerTag()
                    }
                    Text(participant.displayNameSnapshot)
                        .font(.system(size: nameSize, weight: .bold))
                }
                Spacer()
                if untouched {
                    Text(verbatim: "\u{2014}")
                        .font(.system(size: tagSize, weight: .bold))
                        .foregroundStyle(.tertiary)
                        .accessibilityHidden(true)
                } else {
                    Text("\(hit ? String(localized: "Hit") : String(localized: "Miss")) · \(ScoreFormat.delta(score))")
                        .font(.system(size: tagSize, weight: .bold))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(hit ? Color.feltGreen.opacity(0.14) : Color.terracotta.opacity(0.13))
                        .foregroundStyle(hit ? Color.feltGreen : Color.terracotta)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
            }

            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Bid")
                        .font(.system(size: fieldLabelSize, weight: .semibold))
                        .foregroundStyle(.secondary)
                    SegmentedStepper(
                        displayValue: bid,
                        dimmed: untouched,
                        minusEnabled: untouched || bid > range.lowerBound,
                        plusEnabled: untouched || bid < range.upperBound,
                        onMinus: { setBid(untouched ? range.lowerBound : max(bid - 1, range.lowerBound), at: index) },
                        onPlus: { setBid(untouched ? min(1, range.upperBound) : min(bid + 1, range.upperBound), at: index) },
                        onConfirmDimmed: { setBid(range.lowerBound, at: index) },
                        subject: String(localized: "\(participant.displayNameSnapshot)'s bid")
                    )
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    Text("Took")
                        .font(.system(size: fieldLabelSize, weight: .semibold))
                        .foregroundStyle(.secondary)
                    SegmentedStepper(
                        displayValue: tricks,
                        dimmed: untouched,
                        minusEnabled: untouched || tricks > range.lowerBound,
                        plusEnabled: untouched || tricks < range.upperBound,
                        onMinus: { setTricks(untouched ? range.lowerBound : max(tricks - 1, range.lowerBound), at: index) },
                        onPlus: { setTricks(untouched ? min(1, range.upperBound) : min(tricks + 1, range.upperBound), at: index) },
                        onConfirmDimmed: { setTricks(range.lowerBound, at: index) },
                        subject: String(localized: "\(participant.displayNameSnapshot)'s tricks")
                    )
                }
            }
        }
        .padding(.vertical, 8)
        .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
        .listRowBackground(Color.cardSurface)
    }

    private func setBid(_ value: Int, at index: Int) {
        var updated = round.entries
        updated[index].bid = value
        round.entries = updated
        modelContext.saveNow()
    }

    private func setTricks(_ value: Int, at index: Int) {
        var updated = round.entries
        updated[index].tricksTaken = value
        round.entries = updated
        modelContext.saveNow()
    }
}
