import Foundation
import SwiftData

var checks = 0
var failures = 0

func check<T: Equatable>(_ name: String, _ actual: T, _ expected: T) {
    checks += 1
    if actual != expected {
        failures += 1
        print("FAIL: \(name) — got \(actual), expected \(expected)")
    }
}

func newGame(tracksDealer: Bool = false) -> Game {
    let players = ["Justin", "Kelly", "Dave", "Nan"].enumerated().map { seat, name in
        Participant(playerId: UUID(), displayNameSnapshot: name, colorIdSnapshot: seat)
    }
    return Game(participants: players, totalRounds: 15,
                rulesSnapshot: RulesSnapshot(hookRuleEnabled: false, trickTotalCheckEnabled: true,
                                             dealerRotationEnabled: tracksDealer))
}

func startRound(_ number: Int, in game: Game) -> Round {
    let entries = game.participants.map { RoundEntry(playerId: $0.playerId) }
    let round = Round(roundNumber: number, entries: entries)
    game.rounds.append(round)
    return round
}

func enterBids(_ seats: [Int], in round: Round, game: Game) {
    for seat in seats {
        game.recordBid(0, forSeat: seat, in: round)
    }
}

func finishBidding(_ round: Round, game: Game, useEnteredOrder: Bool = false) {
    game.confirmBidOrder(in: round, useEnteredOrder: useEnteredOrder)
    round.phase = .results
}

func playFirstHand(_ seats: [Int], game: Game) {
    let round = startRound(1, in: game)
    enterBids(seats, in: round, game: game)
    finishBidding(round, game: game)
    round.phase = .complete
}

let seats = [0, 1, 2, 3]
let secondHandCalls = [3, 0, 2, 1]
let thirdHandCalls = [0, 2, 1, 3]
let fourthHandCalls = [2, 1, 3, 0]

// Round one learns every player's first bid, including an explicitly entered zero.
do {
    let game = newGame()
    let round = startRound(1, in: game)
    check("setup order before bids", game.bidOrder(forRound: 1), seats)
    check("before inference on later hands", game.bidOrder(forRound: 2), seats)
    check("dealer unknown before bids", game.dealerSeat(forRound: 1), nil)

    enterBids([2, 3], in: round, game: game)
    game.recordBid(1, forSeat: 2, in: round)
    check("bid value correction saved", round.entries[2].bid, 1)
    check("partial first hand", game.bidOrderInferenceComplete, false)
    check("partial first hand has no dealer", game.dealerSeat(forRound: 1), nil)
    check("partial round one retains initial fallback", game.bidOrder(forRound: 1), [2, 3, 0, 1])

    enterBids([1, 0], in: round, game: game)
    check("round one learned as soon as all bids are in", game.bidOrderInferenceComplete, true)
    check("explicit zero counts as a bid", round.entries[3].bid, 0)
    check("last first-time bidder deals", game.dealerSeat(forRound: 1), 0)
    finishBidding(round, game: game)
    round.phase = .complete
    check("round one entry order", game.bidOrder(forRound: 1), [2, 3, 1, 0])
    check("next bidder and dealer rotate", game.bidOrder(forRound: 2), [3, 1, 0, 2])
    check("third hand", game.bidOrder(forRound: 3), [1, 0, 2, 3])
    check("full rotation", game.bidOrder(forRound: 5), [2, 3, 1, 0])
    let second = startRound(2, in: game)
    enterBids([3, 1, 0, 2], in: second, game: game)
    check("a matching hand needs no correction", game.bidOrderCorrection(for: second), .none)
}

// A scorer can adopt a new order immediately. Finishing or revisiting the hand
// must keep the agreed dealer and leave the earlier hand's rotation intact.
do {
    let game = newGame(tracksDealer: true)
    playFirstHand(seats, game: game)
    let round = startRound(2, in: game)
    round.dealerPlayerId = game.dealer(forRound: 2)?.playerId
    check("tracked dealer before correction", round.dealerPlayerId, game.participants[0].playerId)
    enterBids([3, 0], in: round, game: game)
    check("partial taps cannot correct", game.bidOrderCorrection(for: round), .none)
    game.recordBid(1, forSeat: 3, in: round)
    enterBids([2, 1], in: round, game: game)
    check("mismatch suggests first-tap order", game.bidOrderCorrection(for: round), .suggest(secondHandCalls))
    check("suggestion leaves rows stable before confirmation", game.bidOrder(forRound: 2), [1, 2, 3, 0])
    finishBidding(round, game: game, useEnteredOrder: true)
    check("accepted dealer this hand", game.dealerSeat(forRound: 2), 1)
    check("tracked dealer updated at confirmation", round.dealerPlayerId, game.participants[1].playerId)
    check("accepted row order", game.bidOrder(forRound: 2), secondHandCalls)
    check("next hand rotates from accepted order", game.bidOrder(forRound: 3), thirdHandCalls)
    check("original dealer preserved", game.dealerSeat(forRound: 1), 3)
    check("original hand order preserved", game.bidOrder(forRound: 1), seats)

    round.phase = .bidding
    game.recordBid(2, forSeat: 1, in: round)
    finishBidding(round, game: game)
    check("back to bids and reconfirm is idempotent", game.bidOrder(forRound: 3), thirdHandCalls)
}

// Entering everyone's bids from memory in fixed list order is insufficient
// evidence that the table's rotation changed.
do {
    let game = newGame()
    playFirstHand(seats, game: game)
    let second = startRound(2, in: game)
    enterBids(secondHandCalls, in: second, game: game)
    finishBidding(second, game: game)
    second.phase = .complete
    let third = startRound(3, in: game)
    enterBids(secondHandCalls, in: third, game: game)
    check("same batch order twice requires a choice", game.bidOrderCorrection(for: third), .suggest(secondHandCalls))
    finishBidding(third, game: game)
    check("fixed batch entry preserves rotation", game.bidOrder(forRound: 4), [3, 0, 1, 2])
}

// Returning from tricks to the bid screen can intentionally revisit a skipped
// suggestion. Returning only to edit the bid amount keeps the earlier decision.
do {
    let game = newGame()
    playFirstHand(seats, game: game)
    let second = startRound(2, in: game)
    enterBids(secondHandCalls, in: second, game: game)
    finishBidding(second, game: game)
    second.phase = .bidding
    game.recordBid(2, forSeat: 2, in: second)
    finishBidding(second, game: game)
    check("reconfirm after editing keeps earlier decision", game.dealerSeat(forRound: 2), 0)
    second.phase = .bidding
    check("returning to bids can revisit the earlier suggestion", game.bidOrderCorrection(for: second), .suggest(secondHandCalls))
    finishBidding(second, game: game, useEnteredOrder: true)
    check("reopened hand can adopt observed dealer", game.dealerSeat(forRound: 2), 1)
    check("reopened correction updates next rotation", game.bidOrder(forRound: 3), thirdHandCalls)
}

// An older game can contain bids already entered before this version could
// observe them. Editing those values cannot reconstruct their original order.
do {
    let game = newGame()
    game.firstBidderSeat = 2
    check("legacy single-seat rotation", game.bidOrder(forRound: 2), [3, 0, 1, 2])
    let second = startRound(2, in: game)
    var savedEntries = second.entries
    savedEntries[3].bid = 1
    second.entries = savedEntries
    enterBids([3, 0, 2, 1], in: second, game: game)
    check("editing a legacy bid cannot supply missing evidence", game.bidOrderCorrection(for: second), .none)
    finishBidding(second, game: game)
    check("incomplete observation keeps fallback", game.bidOrder(forRound: 3), [0, 1, 2, 3])
}

// Three players had bid before the upgrade. The final tap reveals neither
// the original seat sequence nor which of those three players went first.
for savedFirstSeat: Int? in [2, nil] {
    let game = newGame()
    game.firstBidderSeat = savedFirstSeat
    let first = startRound(1, in: game)
    for seat in [2, 0, 1] { first.entries[seat].bid = 0 }
    game.recordBid(1, forSeat: 2, in: first)
    game.recordBid(0, forSeat: 3, in: first)
    check("partial legacy hand preserves saved first bidder", game.firstBidderSeat, savedFirstSeat)
    check("one remaining first tap cannot establish round-one order", game.bidOrderInferenceComplete, false)
    check("partial legacy sequence cannot confirm a new order", game.bidOrderCorrection(for: first), .none)
    finishBidding(first, game: game)
    first.phase = .complete
    check("incomplete first hand has no accepted rotation", first.confirmedBidOrder, nil)

    let second = startRound(2, in: game)
    if savedFirstSeat != nil {
        check("partial legacy first hand preserves existing rotation", game.bidOrder(forRound: 2), [3, 0, 1, 2])
    } else {
        check("partial legacy hand cannot predict next dealer", game.dealerSeat(forRound: 2), nil)
        enterBids(secondHandCalls, in: second, game: game)
        check("first fully observed later hand can establish order", game.bidOrderCorrection(for: second), .automatic(secondHandCalls))
        finishBidding(second, game: game)
        check("freshly learned rotation", game.bidOrder(forRound: 3), thirdHandCalls)
    }
}

// One recorded bidder and their single saved bid give a complete prefix.
do {
    let game = newGame()
    game.firstBidderSeat = 2
    let first = startRound(1, in: game)
    first.entries[2].bid = 0
    enterBids([1, 3, 0], in: first, game: game)
    finishBidding(first, game: game)
    check("unambiguous legacy first bid remains the start", game.bidOrder(forRound: 1), [2, 1, 3, 0])
    check("fully recovered legacy hand rotates normally", game.bidOrder(forRound: 2), [1, 3, 0, 2])
}

// New seats participate in future rounds without becoming the dealer of a hand
// that finished before they joined.
do {
    let game = newGame()
    playFirstHand([2, 3, 1, 0], game: game)
    game.participants.append(Participant(playerId: UUID(), displayNameSnapshot: "Mae", colorIdSnapshot: 4))
    check("join preserves historical dealer", game.dealerSeat(forRound: 1), 0)
    check("joined player is present in the next rotation", game.bidOrder(forRound: 2), [3, 1, 0, 4, 2])
    check("rotation wraps with the fifth player", game.bidOrder(forRound: 6), [2, 3, 1, 0, 4])
}

// Reopen the disk store between stages as if the app was closed between taps,
// between hands, and immediately after accepting an automatic correction.
func withStore(at url: URL, _ action: (ModelContext) throws -> Void) throws {
    let schema = Schema([Game.self, Round.self])
    let configuration = ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
    let container = try ModelContainer(for: schema, configurations: [configuration])
    let context = ModelContext(container)
    try action(context)
    try context.save()
}

func persistedGame(_ context: ModelContext) throws -> Game {
    guard let game = try Game.fetchInProgress(in: context) else {
        throw CocoaError(.fileReadCorruptFile)
    }
    return game
}

do {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appendingPathComponent("game.store")

    try withStore(at: url) { context in
        let game = newGame()
        context.insert(game)
        playFirstHand(seats, game: game)
        let second = startRound(2, in: game)
        enterBids([3, 0], in: second, game: game)
    }
    try withStore(at: url) { context in
        let game = try persistedGame(context)
        let second = game.orderedRounds[1]
        game.recordBid(1, forSeat: 3, in: second)
        enterBids([2, 1], in: second, game: game)
        check("relaunch preserves partial order and ignores edits", game.bidOrderCorrection(for: second), .suggest(secondHandCalls))
        finishBidding(second, game: game)
        second.phase = .complete
    }
    try withStore(at: url) { context in
        let game = try persistedGame(context)
        let third = startRound(3, in: game)
        enterBids(thirdHandCalls, in: third, game: game)
        check("matching rotation across two hands automatically corrects", game.bidOrderCorrection(for: third), .automatic(thirdHandCalls))
        check("automatic correction waits for bid confirmation", game.bidOrder(forRound: 3), [2, 3, 0, 1])
        finishBidding(third, game: game)
    }
    try withStore(at: url) { context in
        let game = try persistedGame(context)
        check("corrected dealer survives relaunch", game.dealerSeat(forRound: 3), 3)
        check("corrected order survives relaunch", game.bidOrder(forRound: 4), fourthHandCalls)
        check("first-round history survives relaunch", game.bidOrder(forRound: 1), seats)
        check("unaccepted second-round change preserved as played", game.bidOrder(forRound: 2), [1, 2, 3, 0])
    }
} catch {
    failures += 1
    print("FAIL: persistent rotation checks — \(error)")
}

print(failures == 0 ? "OK — all \(checks) bid-order checks passed" : "FAILED — \(failures) failures across \(checks) bid-order checks")
exit(failures == 0 ? 0 : 1)
