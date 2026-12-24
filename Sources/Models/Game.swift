import Foundation
import SwiftData

/// The lifecycle status of a game.
///
/// Invariant: at most one `Game` may be `.inProgress` at any time — see
/// `Game.fetchInProgress`.
enum GameStatus: String, Codable {
    case inProgress
    case completed
}

enum BidOrderCorrection: Equatable {
    case none
    case suggest([Int])
    case automatic([Int])
}

enum GameFormatEnding: String, CaseIterable {
    case stopAtTop, backDown

    /// The cards-per-hand sequence for a brand-new game with this ending.
    func deals(peak: Int) -> [Int] {
        guard peak >= 1 else { return [] }
        var deals = Array(1...peak)
        if self == .backDown, peak > 1 {
            deals.append(contentsOf: (1..<peak).reversed())
        }
        return deals
    }
}

struct GameFormatPreview {
    let deals: [Int]
    /// Unscored hands, including any hand already dealt.
    let remainingDeals: [Int]
    /// Hands that have yet to be dealt.
    let futureDeals: [Int]

    var endsImmediately: Bool { remainingDeals.isEmpty }
}

/// A snapshot of a player's identity at the moment they were seated in a
/// game.
///
/// Invariant: `displayNameSnapshot` and `colorIdSnapshot` are copied from
/// the corresponding `Player` at seating time and never updated
/// afterward. This guarantees that renaming or deleting a `Player` later
/// can never corrupt the historical record of a past game.
struct Participant: Codable {
    var playerId: UUID
    var displayNameSnapshot: String
    var colorIdSnapshot: Int
}

/// A frozen snapshot of the rule toggles in effect when a game began.
///
/// Invariant: changing `AppSettings` after a game has started must never
/// retroactively change the rules that game plays by, so `Game` carries
/// its own copy captured at creation time via
/// `AppSettings.makeRulesSnapshot()`.
struct RulesSnapshot: Codable {
    var hookRuleEnabled: Bool
    var trickTotalCheckEnabled: Bool
    var dealerRotationEnabled: Bool

    /// Oh Hell house option: a missed bid still scores 1 point per trick
    /// taken (true) vs. zero on any miss (false). Ignored by Wizard's
    /// scoring.
    ///
    /// OPTIONAL BY MIGRATION NECESSITY (2026-07-25 launch-crash fix, do
    /// not "clean up" back to Bool): SwiftData flattens this Codable
    /// struct into composite attributes on the Game entity, and a
    /// composite field's Swift-side default does NOT reach the CoreData
    /// schema — a non-optional Bool here made lightweight migration fail
    /// with "missing attribute values on mandatory destination attribute"
    /// on every store written before 2026-07-18, crashing the app at
    /// launch (Justin's iPhone). `nil` means "snapshotted before this
    /// rule existed"; readers resolve it per game variant at the call
    /// site.
    var missScoresTricks: Bool?

    /// Oh Hell house option: up-AND-down schedule (1...max...1, true) vs.
    /// up-only (false). Snapshotted so a Settings change never reshapes an
    /// in-progress game's remaining rounds. Ignored by Wizard. Same
    /// optional-by-migration-necessity contract as `missScoresTricks`;
    /// `nil` resolves to true (the pre-existing default).
    var upAndDownSchedule: Bool?

    init(hookRuleEnabled: Bool, trickTotalCheckEnabled: Bool, dealerRotationEnabled: Bool,
         missScoresTricks: Bool = true, upAndDownSchedule: Bool = true) {
        self.hookRuleEnabled = hookRuleEnabled
        self.trickTotalCheckEnabled = trickTotalCheckEnabled
        self.dealerRotationEnabled = dealerRotationEnabled
        self.missScoresTricks = missScoresTricks
        self.upAndDownSchedule = upAndDownSchedule
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        hookRuleEnabled = try c.decode(Bool.self, forKey: .hookRuleEnabled)
        trickTotalCheckEnabled = try c.decode(Bool.self, forKey: .trickTotalCheckEnabled)
        dealerRotationEnabled = try c.decode(Bool.self, forKey: .dealerRotationEnabled)
        missScoresTricks = try c.decodeIfPresent(Bool.self, forKey: .missScoresTricks)
        upAndDownSchedule = try c.decodeIfPresent(Bool.self, forKey: .upAndDownSchedule)
    }
}

/// A single played (or in-progress) game of Wizard.
///
/// Invariant: scores are never stored on `Game` or `Round` — every total,
/// placement, and winner set is derived at read time from `rounds` via
/// `WizardEngine`, so there is exactly one source of truth for scoring
/// math.
@Model
final class Game {
    /// Stable identity for this game.
    @Attribute(.unique) var id: UUID

    /// When the game was created (first round dealt).
    var createdAt: Date

    /// When the game was marked complete, if it has been.
    var completedAt: Date?

    /// Backing storage for `status`.
    private var statusRaw: String

    /// Seated players, in seating order, carrying identity snapshots so
    /// past games survive player renames/deletions.
    var participants: [Participant]

    /// Number of hands in play. Shorten Game can truncate the deal schedule.
    var totalRounds: Int

    /// Cards per hand after a format change. Older saves use the variant
    /// schedule until their first edit. Optional for lightweight migration.
    var dealSchedule: [Int]?

    /// Frozen copy of the rule toggles in effect when the game began.
    var rulesSnapshot: RulesSnapshot

    /// The rounds played so far. SwiftData does not guarantee array
    /// order — always use `orderedRounds` when order matters. Deleting a
    /// game cascades to delete its rounds.
    @Relationship(deleteRule: .cascade, inverse: \Round.game)
    var rounds: [Round]

    /// Player id(s) who won, set once the game completes. An array to
    /// represent ties.
    var winnerPlayerIds: [UUID]

    /// First seat tapped in round one. Older games may have just this
    /// initial seat and no record of the rest of the table order.
    var firstBidderSeat: Int?

    /// Captured round-one order. Also supplies the initial rotation for
    /// games saved before per-round order tracking was introduced.
    var bidOrderSeats: [Int] = []

    /// The current lifecycle status of this game.
    var status: GameStatus {
        get { GameStatus(rawValue: statusRaw) ?? .inProgress }
        set { statusRaw = newValue.rawValue }
    }

    init(
        id: UUID = UUID(),
        createdAt: Date = Date(),
        completedAt: Date? = nil,
        status: GameStatus = .inProgress,
        participants: [Participant],
        totalRounds: Int,
        rulesSnapshot: RulesSnapshot,
        rounds: [Round] = [],
        winnerPlayerIds: [UUID] = [],
        firstBidderSeat: Int? = nil,
        bidOrderSeats: [Int] = []
    ) {
        self.id = id
        self.createdAt = createdAt
        self.completedAt = completedAt
        self.statusRaw = status.rawValue
        self.participants = participants
        self.totalRounds = totalRounds
        self.rulesSnapshot = rulesSnapshot
        self.rounds = rounds
        self.winnerPlayerIds = winnerPlayerIds
        self.firstBidderSeat = firstBidderSeat
        self.bidOrderSeats = bidOrderSeats
    }

    /// The one-based hand number always advances, even on a countdown.
    func cards(forRound n: Int) -> Int {
        let schedule = dealSchedule ?? defaultDealSchedule
        guard n >= 1, n <= schedule.count else { return n }
        return schedule[n - 1]
    }

    private var defaultDealSchedule: [Int] {
        AppGame.config.schedule(participants.count, rulesSnapshot.upAndDownSchedule ?? true)
    }

    private func maximumDeal(for playerCount: Int) -> Int {
        AppGame.config.schedule(playerCount, false).max() ?? 0
    }

    /// The table chose hands bigger than one deck can deal, so it is
    /// playing with extra cards and nothing should be trimmed back to one
    /// deck. A hand dealt before someone joined counts against the smaller
    /// table it was dealt to.
    private var playsBeyondOneDeck: Bool {
        guard let dealSchedule else { return false }
        return dealSchedule.prefix(totalRounds).enumerated().contains { index, cards in
            let seated = rounds.first { $0.roundNumber == index + 1 }?.entries.count ?? participants.count
            return cards > maximumDeal(for: seated)
        }
    }

    private func dealLimit(for playerCount: Int) -> Int {
        playsBeyondOneDeck ? .max : maximumDeal(for: playerCount)
    }

    private var lastDealtRound: Int {
        rounds.map(\.roundNumber).max() ?? 0
    }

    var formatAnchorCards: Int? {
        let number = lastDealtRound
        return number > 0 ? cards(forRound: number) : nil
    }

    var formatHandInProgress: Bool { rounds.contains { $0.phase != .complete } }

    // Not capped by the deck: a table with a second deck can climb higher,
    // and the format sheet shows a hint when it does. If a hand already
    // dealt exceeds the new roster's capacity, it may still be the top.
    var formatPeakRange: ClosedRange<Int> {
        let lower = max(1, formatAnchorCards ?? 1)
        return lower...max(lower, maximumDeal(for: participants.count), WizardEngine.tallestTopHand)
    }

    /// Include old games whose stored length outgrew their variant schedule
    /// after a player joined. Their existing cards(forRound:) fallback was n.
    private var fullDealSchedule: [Int] {
        let schedule = dealSchedule ?? defaultDealSchedule
        let required = max(totalRounds, lastDealtRound)
        guard required > schedule.count else { return schedule }
        return schedule + Array((schedule.count + 1)...required)
    }

    private var editableDealSequence: ArraySlice<Int> {
        fullDealSchedule.prefix(max(0, totalRounds)).dropFirst(max(0, lastDealtRound - 1))
    }

    var currentFormatPeak: Int {
        let range = formatPeakRange
        return min(max(editableDealSequence.max() ?? range.lowerBound, range.lowerBound), range.upperBound)
    }

    var currentFormatEnding: GameFormatEnding {
        let sequence = editableDealSequence
        return zip(sequence, sequence.dropFirst()).contains { $0 > $1 } ? .backDown : .stopAtTop
    }

    var savedFormatPreview: GameFormatPreview {
        preview(for: Array(fullDealSchedule.prefix(totalRounds)))
    }

    private func preview(for deals: [Int]) -> GameFormatPreview {
        let future = Array(deals.dropFirst(lastDealtRound))
        let unfinished = orderedRounds.filter { $0.phase != .complete }.map { cards(forRound: $0.roundNumber) }
        return GameFormatPreview(deals: deals, remainingDeals: unfinished + future, futureDeals: future)
    }

    func formatPreview(peak: Int, ending: GameFormatEnding) -> GameFormatPreview {
        let protected = fullDealSchedule.prefix(lastDealtRound)
        let anchor = protected.last ?? 0
        let range = formatPeakRange
        let top = min(max(peak, range.lowerBound), range.upperBound)
        var future = anchor < top ? Array((anchor + 1)...top) : []
        if ending == .backDown {
            // Choosing a new top above one deck means extra cards are in
            // play, so the way down starts right below it.
            let choseBeyondDeck = top > anchor && top > maximumDeal(for: participants.count)
            let firstDown = choseBeyondDeck ? top - 1 : min(top - 1, dealLimit(for: participants.count))
            if firstDown > 0 { future.append(contentsOf: (1...firstDown).reversed()) }
        }
        return preview(for: Array(protected) + future)
    }

    /// Recompute against live game state on Save. Choosing a completed
    /// hand as the final hand goes through the normal winner calculation.
    @discardableResult
    func applyFormat(peak: Int, ending: GameFormatEnding) -> Bool {
        guard status == .inProgress, formatPeakRange.contains(peak) else { return false }
        let plan = formatPreview(peak: peak, ending: ending)
        if plan.deals != Array(fullDealSchedule.prefix(totalRounds)) {
            dealSchedule = plan.deals
            totalRounds = plan.deals.count
        }
        if plan.endsImmediately { complete() }
        return true
    }

    /// Preserve the peak just once when an oversized middle section is
    /// cut out (e.g. 11, 12, 13, 12, 11 becomes 11, 12, 11).
    private func fittingDeals(_ deals: ArraySlice<Int>, after previous: Int? = nil, limit: Int) -> [Int] {
        var result: [Int] = []
        for deal in deals where deal <= limit && deal > 0 && deal != (result.last ?? previous) {
            result.append(deal)
        }
        return result
    }

    func dealScheduleForRematch(playerCount: Int) -> [Int]? {
        guard let dealSchedule, totalRounds > 0 else { return nil }
        let deals = fittingDeals(dealSchedule.prefix(totalRounds), limit: dealLimit(for: playerCount))
        return deals.isEmpty ? nil : deals
    }

    /// Anyone can join while the game is on; `addParticipant` finds them a
    /// hand to play.
    var canAddParticipant: Bool { status == .inProgress }

    /// Snapshot the previous table's deal sizes before changing the roster.
    /// A new player can join bidding on the current deal only if it fits.
    @discardableResult
    func addParticipant(_ participant: Participant) -> Bool {
        guard canAddParticipant, !participants.contains(where: { $0.playerId == participant.playerId }) else { return false }
        let limit = dealLimit(for: participants.count + 1)
        let schedule = fullDealSchedule
        let protected = schedule.prefix(lastDealtRound)
        let planned = schedule.prefix(totalRounds).dropFirst(protected.count)
        var remaining = fittingDeals(planned, after: protected.last, limit: limit)
        var capacity = fittingDeals(schedule.dropFirst(protected.count), after: protected.last, limit: limit)
        let joinsCurrentHand = rounds.contains { $0.phase == .bidding && cards(forRound: $0.roundNumber) <= limit }
        if remaining.isEmpty && !joinsCurrentHand {
            // Nothing left would include the new player. Keep the planned
            // number of hands at a size that goes around the bigger table,
            // or add one hand if the last one was already dealt.
            remaining = planned.isEmpty
                ? [capacity.first ?? min(protected.last ?? 1, limit)]
                : planned.map { min($0, limit) }
            if !capacity.starts(with: remaining) { capacity = remaining }
        }
        let updated = Array(protected) + capacity
        participants.append(participant)
        if dealSchedule != nil || updated != defaultDealSchedule {
            dealSchedule = updated
        }
        totalRounds = protected.count + remaining.count
        for round in rounds where round.phase == .bidding && cards(forRound: round.roundNumber) <= limit {
            round.entries.append(RoundEntry(playerId: participant.playerId, bid: nil, tricksTaken: nil))
        }
        return true
    }

    /// Rounds sorted by `roundNumber`. SwiftData relationship arrays have
    /// no guaranteed order, so all callers should read this instead of
    /// `rounds` directly whenever order matters.
    var orderedRounds: [Round] {
        rounds.sorted { $0.roundNumber < $1.roundNumber }
    }

    /// The running total for a single player, summed over all rounds
    /// whose phase is `.complete`. Delegates the per-round math to
    /// `Round.score(for:)`, which itself calls into `WizardEngine`.
    func runningTotal(for playerId: UUID) -> Int {
        orderedRounds.reduce(into: 0) { total, round in
            total += round.score(for: playerId) ?? 0
        }
    }

    /// Running totals for every seated participant, keyed by player id.
    var currentTotals: [UUID: Int] {
        var totals: [UUID: Int] = [:]
        for participant in participants {
            totals[participant.playerId] = runningTotal(for: participant.playerId)
        }
        return totals
    }

    /// The round the table should play next: the first created round that
    /// has not reached `.complete`, otherwise one past the last completed
    /// round (rounds are created lazily), clamped to `totalRounds`.
    var currentRoundNumber: Int {
        let ordered = orderedRounds
        for round in ordered where round.phase != .complete {
            return round.roundNumber
        }
        let next = (ordered.last?.roundNumber ?? 0) + 1
        return min(next, totalRounds)
    }

    /// Commits a bid and records the seat on its first entry, including a
    /// zero. A pre-existing bid in a legacy hand has no recoverable entry
    /// time, so correcting its value must never add it to the observation.
    func recordBid(_ value: Int, forSeat seat: Int, in round: Round) {
        guard round.phase == .bidding, participants.indices.contains(seat),
              let index = round.entries.firstIndex(where: { $0.playerId == participants[seat].playerId }) else { return }
        if round.entries[index].bid == nil {
            var order = round.observedBidOrder ?? (round.roundNumber == 1 ? bidOrderSeats : [])
            if round.roundNumber == 1 {
                let previousBids = round.entries.filter { $0.bid != nil }
                if previousBids.isEmpty {
                    firstBidderSeat = seat
                } else if order.isEmpty, previousBids.count == 1, let firstBidderSeat,
                          participants.indices.contains(firstBidderSeat),
                          previousBids[0].playerId == participants[firstBidderSeat].playerId {
                    // Upgrade after the first bid in an older game.
                    order = [firstBidderSeat]
                }
                // Never promote a suffix from a partially entered legacy
                // hand into the initial rotation for the entire game.
                if order.count == previousBids.count { bidOrderSeats = order + [seat] }
            }
            round.observedBidOrder = order + [seat]
        }
        round.entries[index].bid = value
    }

    /// A single mismatch can be accepted by the scorekeeper. Two successive
    /// hands entered in the same physical rotation corroborate each other.
    /// Entering a fixed list top to bottom on every hand does not qualify.
    func bidOrderCorrection(for round: Round) -> BidOrderCorrection {
        guard round.phase == .bidding, let observed = completeObservation(in: round) else { return .none }
        if let confirmed = round.confirmedBidOrder, Set(confirmed) == Set(observed) {
            return confirmed == observed ? .none : .suggest(observed)
        }
        let expected = resolvedBidOrder(forRound: round.roundNumber)
        guard expected.known else { return .automatic(observed) }
        guard expected.seats != observed else { return .none }

        if let previous = rounds.first(where: { $0.roundNumber == round.roundNumber - 1 }),
           previous.phase == .complete, let priorOrder = completeObservation(in: previous),
           rotated(priorOrder, by: 1) == observed {
            return .automatic(observed)
        }
        return .suggest(observed)
    }

    /// Call after bid validation, before moving to tricks. Reconfirming
    /// after a bid edit retains the decision already saved for this hand.
    func confirmBidOrder(in round: Round, useEnteredOrder: Bool = false) {
        guard round.phase == .bidding, !round.entries.isEmpty,
              round.entries.allSatisfy({ $0.bid != nil }) else { return }
        let order: [Int]
        switch bidOrderCorrection(for: round) {
        case .automatic(let observed):
            order = observed
        case .suggest(let observed) where useEnteredOrder:
            order = observed
        default:
            let expected = resolvedBidOrder(forRound: round.roundNumber)
            guard expected.known else { return }
            order = expected.seats
        }
        round.confirmedBidOrder = order
        if rulesSnapshot.dealerRotationEnabled, let seat = order.last {
            round.dealerPlayerId = participants[seat].playerId
        }
    }

    private func completeObservation(in round: Round) -> [Int]? {
        guard let order = round.observedBidOrder, !order.isEmpty,
              order.count == round.entries.count, Set(order).count == order.count,
              round.entries.allSatisfy({ $0.bid != nil }),
              Set(order) == Set(seats(in: round)) else { return nil }
        return order
    }

    private func seats(in round: Round) -> [Int] {
        let playerIds = Set(round.entries.map { $0.playerId })
        return participants.indices.filter { playerIds.contains(participants[$0].playerId) }
    }

    /// Bid rows need a stable order even when the dealer is still unknown.
    func bidOrder(forRound n: Int) -> [Int] {
        resolvedBidOrder(forRound: n).seats
    }

    func dealerSeat(forRound n: Int) -> Int? {
        let order = resolvedBidOrder(forRound: n)
        return order.known ? order.seats.last : nil
    }

    func dealer(forRound n: Int) -> Participant? {
        dealerSeat(forRound: n).map { participants[$0] }
    }

    private func resolvedBidOrder(forRound n: Int) -> (seats: [Int], known: Bool) {
        let round = rounds.first { $0.roundNumber == n }
        let roster = round.map(seats(in:)) ?? Array(participants.indices)
        guard n >= 1, !roster.isEmpty else { return ([], false) }

        // A late joiner can be absent from an earlier hand's entries.
        // Preserve that hand's original seats while including the joiner
        // in any upcoming rotation.
        func withCurrentSeats(_ order: [Int]) -> [Int] {
            order.filter { roster.contains($0) } + roster.filter { !order.contains($0) }
        }

        if let anchor = rounds.filter({ $0.roundNumber <= n && $0.confirmedBidOrder?.isEmpty == false })
            .max(by: { $0.roundNumber < $1.roundNumber }),
           let order = anchor.confirmedBidOrder {
            return (rotated(withCurrentSeats(order), by: n - anchor.roundNumber), true)
        }

        // Evaluate the recorded first hand against the people who actually
        // played it. Later joins do not make a complete observation partial.
        let firstRound = n == 1 ? round : rounds.first { $0.roundNumber == 1 }
        let firstRoster = firstRound.map(seats(in:)) ?? roster
        let firstRoundKnown = !firstRoster.isEmpty && firstRoster.allSatisfy(bidOrderSeats.contains)
        if !bidOrderSeats.isEmpty, firstRoundKnown || (firstRound == nil && n > 1) {
            return (rotated(withCurrentSeats(bidOrderSeats), by: n - 1), true)
        }
        guard let firstBidderSeat, let start = roster.firstIndex(of: firstBidderSeat) else {
            return (roster, false)
        }
        return (rotated(roster, by: start + n - 1), n > 1)
    }

    private func rotated(_ seats: [Int], by offset: Int) -> [Int] {
        guard !seats.isEmpty else { return [] }
        let start = offset % seats.count
        return Array(seats[start...]) + seats[..<start]
    }

    var bidOrderInferenceComplete: Bool {
        !participants.isEmpty && participants.indices.allSatisfy(bidOrderSeats.contains)
    }

    /// Locates the single in-progress game, if any.
    ///
    /// Invariant: the app never allows more than one `Game` with
    /// `status == .inProgress` to exist simultaneously, so this fetch is
    /// expected to return at most one result. Callers should treat a
    /// second in-progress game found elsewhere as a bug, not a case to
    /// handle.
    static func fetchInProgress(in context: ModelContext) throws -> Game? {
        let inProgressRaw = GameStatus.inProgress.rawValue
        var descriptor = FetchDescriptor<Game>(
            predicate: #Predicate { $0.statusRaw == inProgressRaw }
        )
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    /// Marks the game complete: stamps `completedAt`, flips `status`, and
    /// computes `winnerPlayerIds` from the final totals via
    /// `WizardEngine.winners(totals:)`.
    func complete() {
        let orderedParticipants = participants
        let totals = orderedParticipants.map { runningTotal(for: $0.playerId) }
        let winnerIndices = WizardEngine.winners(totals: totals)
        winnerPlayerIds = winnerIndices.compactMap { index in
            orderedParticipants.indices.contains(index) ? orderedParticipants[index].playerId : nil
        }
        completedAt = Date()
        status = .completed
    }

    /// Reopens the most recently completed round for correction: rewinds
    /// its phase from `.complete` back to `.results` so its bids/tricks can
    /// be edited, and — if this game had already finished — reverts
    /// completion too (`status` back to `.inProgress`, `completedAt`
    /// cleared, `winnerPlayerIds` cleared). No-op if no round is
    /// `.complete`.
    ///
    /// Invariant: scores are never stored, only derived from round entries
    /// (see the type-level doc comment), so rewinding a round's phase and
    /// letting its entries be edited is always safe — every downstream
    /// total, standing, and winner recomputes automatically with no risk of
    /// stale cached state.
    func reopenLastCompletedRound() {
        guard let round = orderedRounds.last(where: { $0.phase == .complete }) else { return }
        round.phase = .results
        if status == .completed {
            status = .inProgress
            completedAt = nil
            winnerPlayerIds = []
        }
    }

    /// Full-game narrative insights (perfect records, streaks, round-of-
    /// the-game, position fallbacks) derived from every completed round —
    /// shared by `FinalResultsView`'s "Game Story" section and
    /// `RecapCardRenderer`'s share-card story lines so both stay in
    /// lockstep. Same `PlayerLine`-construction pattern `GameView.
    /// trendInsights` uses for the in-progress Trends section, just over
    /// the whole game's rounds instead of a mid-game slice.
    var gameStoryInsights: [GameInsights.Insight] {
        let completedRounds = orderedRounds.filter { $0.phase == .complete }
        let lines = participants.map { participant -> GameInsights.PlayerLine in
            let entries = completedRounds.compactMap { round -> (bid: Int, tricksTaken: Int)? in
                guard let entry = round.entries.first(where: { $0.playerId == participant.playerId }),
                      let bid = entry.bid, let tricksTaken = entry.tricksTaken else { return nil }
                return (bid, tricksTaken)
            }
            return GameInsights.PlayerLine(name: participant.displayNameSnapshot, entries: entries)
        }
        return GameInsights.insights(players: lines, maxCount: 3, pastTense: true)
    }
}
