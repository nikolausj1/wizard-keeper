import Foundation
import SwiftData

// Run this harness with the Models, Engine, and either ConfigWizard/AppGame.swift
// or ConfigOhHell/AppGame.swift, copying this file to main.swift for swiftc.
private var checks = 0
private var failures = 0

private func check<T: Equatable>(_ name: String, _ value: T, _ expected: T) {
    checks += 1
    if value != expected {
        failures += 1
        print("FAIL: \(name) — got \(value), expected \(expected)")
    }
}

private func gameWithFourPlayers(length: Int? = nil) -> Game {
    let players = ["Alex", "Jake", "Jeff", "Justin"].enumerated().map { seat, name in
        Participant(playerId: UUID(), displayNameSnapshot: name, colorIdSnapshot: seat)
    }
    return Game(participants: players, totalRounds: length ?? AppGame.config.schedule(4, true).count,
                rulesSnapshot: RulesSnapshot(hookRuleEnabled: false, trickTotalCheckEnabled: true,
                                             dealerRotationEnabled: true))
}

@discardableResult
private func deal(_ number: Int, in game: Game, phase: RoundPhase = .complete) -> Round {
    let handSize = game.cards(forRound: number)
    let entries = game.participants.enumerated().map { seat, participant in
        RoundEntry(playerId: participant.playerId,
                   bid: seat == 0 ? handSize : 0,
                   tricksTaken: phase == .complete ? (seat == 0 ? handSize : 0) : nil)
    }
    let round = Round(roundNumber: number, phase: phase, entries: entries)
    game.rounds.append(round)
    round.game = game
    return round
}

private func plannedDeals(_ game: Game) -> [Int] {
    (1...game.totalRounds).map { game.cards(forRound: $0) }
}

let ascendingSix = Array(1...6)
let fromSixDown = [5, 4, 3, 2, 1]
let fullSchedule = AppGame.config.schedule(4, true)
let deckCap = AppGame.config.id == "wizard" ? 15 : 13

do {
    let game = gameWithFourPlayers()
    check("untouched schedule", plannedDeals(game), fullSchedule)
    check("empty game has no protected hand", game.formatAnchorCards, nil)
    check("top hand is not capped by the deck", game.formatPeakRange, 1...WizardEngine.tallestTopHand)
    let first = game.formatPreview(peak: 1, ending: .backDown)
    check("one-card top is dealt once", first.remainingDeals, [1])
    check("no premature finish before first deal", first.endsImmediately, false)
    check("preview leaves game untouched", plannedDeals(game), fullSchedule)
    check("reject zero top", game.applyFormat(peak: 0, ending: .backDown), false)
    check("reject hands off the picker", game.applyFormat(peak: WizardEngine.tallestTopHand + 1, ending: .stopAtTop), false)

    let descending = game.formatPreview(peak: 8, ending: .backDown)
    check("choose future top before play", descending.deals, Array(1...8) + [7, 6, 5, 4, 3, 2, 1])
    check("entire schedule remains unplayed", descending.remainingDeals, descending.deals)
    check("save single hand", game.applyFormat(peak: 1, ending: .stopAtTop), true)
    check("one hand is still playable", game.status, .inProgress)
    check("single-hand length", game.totalRounds, 1)
}

do {
    let game = gameWithFourPlayers()
    for hand in ascendingSix { deal(hand, in: game) }
    let firstPlayer = game.participants[0].playerId
    let totalBefore = game.runningTotal(for: firstPlayer)
    game.firstBidderSeat = 2
    game.bidOrderSeats = [2, 3, 1, 0]
    let originalOrder = game.bidOrder(forRound: 7)
    let stop = game.formatPreview(peak: 8, ending: .stopAtTop)
    check("between hands anchors played six", game.formatAnchorCards, 6)
    check("between hands state", game.formatHandInProgress, false)
    check("stop at eight remaining deals", stop.remainingDeals, [7, 8])
    check("future top with a return", game.formatPreview(peak: 8, ending: .backDown).remainingDeals,
          [7, 8, 7, 6, 5, 4, 3, 2, 1])
    check("immediate turn preview", game.formatPreview(peak: 6, ending: .backDown).futureDeals, fromSixDown)
    check("past peak below protected hand rejected", game.applyFormat(peak: 5, ending: .stopAtTop), false)
    check("apply immediate turn", game.applyFormat(peak: 6, ending: .backDown), true)
    check("eleven-hand revised schedule", plannedDeals(game), ascendingSix + fromSixDown)
    check("reopening editor preserves existing schedule",
          game.formatPreview(peak: game.currentFormatPeak, ending: game.currentFormatEnding).deals,
          plannedDeals(game))
    check("historic scores stay intact", game.runningTotal(for: firstPlayer), totalBefore)
    check("rotation still advances by hand index", game.bidOrder(forRound: 7), originalOrder)
    check("apply revised top again", game.applyFormat(peak: 8, ending: .stopAtTop), true)
    check("revised stop matches preview", plannedDeals(game), stop.deals)
    check("preview finishing between hands", game.formatPreview(peak: 6, ending: .stopAtTop).endsImmediately, true)
    check("finish between hands", game.applyFormat(peak: 6, ending: .stopAtTop), true)
    check("completed immediately", game.status, .completed)
    check("winner comes from scored hands", game.winnerPlayerIds, [firstPlayer])
    check("completed game rejects future edits", game.applyFormat(peak: 8, ending: .backDown), false)
}

do {
    let game = gameWithFourPlayers(length: 6)
    for hand in 1...5 { deal(hand, in: game) }
    let active = deal(6, in: game, phase: .bidding)
    active.entries[0].bid = 3
    active.entries[1].bid = nil
    check("existing custom game keeps its cap", plannedDeals(game), ascendingSix)
    check("bidding hand stays protected", game.formatHandInProgress, true)
    let turn = game.formatPreview(peak: 6, ending: .backDown)
    check("include active hand in total left", turn.remainingDeals, [6] + fromSixDown)
    check("upcoming excludes active hand", turn.futureDeals, fromSixDown)
    check("extend an originally short game", game.applyFormat(peak: 6, ending: .backDown), true)
    check("active hand's partial bid survives", active.entries[0].bid, 3)
    check("untouched bid stays blank", active.entries[1].bid, nil)
    check("no score awarded while bidding", active.score(for: game.participants[0].playerId), nil)
    active.phase = .results
    let now = game.formatPreview(peak: 6, ending: .stopAtTop)
    check("stopping with results in progress", now.remainingDeals, [6])
    check("finish waits for scoring", now.endsImmediately, false)
    check("mark current hand final", game.applyFormat(peak: 6, ending: .stopAtTop), true)
    check("unscored game still in progress", game.status, .inProgress)
    check("last hand is normal final-round number", active.roundNumber, game.totalRounds)
    check("no premature winners", game.winnerPlayerIds, [])
}

do {
    let game = gameWithFourPlayers()
    _ = game.applyFormat(peak: 6, ending: .backDown)
    for hand in 1...8 { deal(hand, in: game) }
    check("descending floor is the last card count", game.formatPeakRange.lowerBound, 4)
    check("reopening an in-progress descent keeps remaining sequence",
          game.formatPreview(peak: game.currentFormatPeak, ending: game.currentFormatEnding).remainingDeals, [3, 2, 1])
    let prior = (1...8).map { game.cards(forRound: $0) }
    check("can choose a new top during descent", game.applyFormat(peak: 5, ending: .stopAtTop), true)
    check("no historical deals were rewritten", plannedDeals(game), prior + [5])
    let ninth = deal(9, in: game, phase: .bidding)
    check("legal cap uses cards, not chronological hand", ninth.isValidEntry(bid: 5, tricksTaken: 5), true)
    check("declining hand rejects bids over card count", ninth.isValidEntry(bid: 6, tricksTaken: nil), false)
}

do {
    let game = gameWithFourPlayers()
    check("default plan has no explicit schedule", game.dealSchedule, nil)
    _ = game.applyFormat(peak: game.currentFormatPeak, ending: game.currentFormatEnding)
    check("saving identical default retains original behavior", game.dealSchedule, nil)
    _ = game.applyFormat(peak: 8, ending: .backDown)
    for hand in ascendingSix { deal(hand, in: game) }
    game.totalRounds = 10 // The existing Shorten Game editor cuts off the descending tail.
    check("saved preview respects earlier truncation", game.savedFormatPreview.remainingDeals, [7, 8, 7, 6])
    check("previewing a full descent is nonmutating",
          game.formatPreview(peak: 8, ending: .backDown).remainingDeals, [7, 8, 7, 6, 5, 4, 3, 2, 1])
    check("saved preview stays at ten hands", game.totalRounds, 10)
}

if AppGame.config.id == "ohHell" {
    let game = gameWithFourPlayers()
    for hand in 1...15 { deal(hand, in: game) }
    check("legacy Oh Hell descent opens at 11 cards", game.formatAnchorCards, 11)
    check("legacy up-and-down preserved on reopen",
          game.formatPreview(peak: game.currentFormatPeak, ending: game.currentFormatEnding).deals, fullSchedule)
}

do {
    let game = gameWithFourPlayers()
    _ = game.applyFormat(peak: deckCap - 1, ending: .backDown)
    for hand in ascendingSix { deal(hand, in: game) }
    let newPlayer = Participant(playerId: UUID(), displayNameSnapshot: "Mae", colorIdSnapshot: 4)
    check("joining respects edited schedule", game.addParticipant(newPlayer), true)
    let smallerCap = AppGame.config.schedule(5, false).max()!
    let limitedDeals = Array(1...smallerCap) + Array((1..<smallerCap).reversed())
    check("new table capacity keeps a single peak", plannedDeals(game), limitedDeals)
    check("late join leaves completed hands intact", game.orderedRounds.allSatisfy { $0.entries.count == 4 }, true)
    check("rematch retains adjusted format", game.dealScheduleForRematch(playerCount: 5), limitedDeals)
}

private func gameWith(players count: Int, schedule: [Int]? = nil) -> Game {
    let players = (0..<count).map { Participant(playerId: UUID(), displayNameSnapshot: "P\($0)", colorIdSnapshot: $0) }
    let game = Game(participants: players, totalRounds: schedule?.count ?? AppGame.config.schedule(count, false).count,
                    rulesSnapshot: RulesSnapshot(hookRuleEnabled: false, trickTotalCheckEnabled: true,
                                                 dealerRotationEnabled: true, upAndDownSchedule: false))
    game.dealSchedule = schedule
    return game
}

private func newcomer() -> Participant {
    Participant(playerId: UUID(), displayNameSnapshot: "New", colorIdSnapshot: 0)
}

// MARK: Any table size, and joining is never refused
do {
    let cap = AppGame.config.schedule(10, false).max()!
    let game = gameWith(players: 10)
    check("ten players, one deck", plannedDeals(game), Array(1...cap))
    check("eleventh player joins", game.addParticipant(newcomer()), true)
    check("eleven seated", game.participants.count, 11)
}

do {
    // Every hand but the last is played; the last is too big for one more.
    let cap = AppGame.config.schedule(6, false).max()!
    let game = gameWith(players: 6)
    for hand in 1..<cap { deal(hand, in: game) }
    let smaller = AppGame.config.schedule(7, false).max()!
    check("late joiner is seated", game.addParticipant(newcomer()), true)
    check("last hand shrinks to go around", plannedDeals(game), Array(1..<cap) + [smaller])
}

do {
    // The final hand is already being scored: one more hand for the newcomer.
    let game = gameWith(players: 4, schedule: [1, 2, 3])
    deal(1, in: game); deal(2, in: game); deal(3, in: game, phase: .results)
    check("joining during the last hand", game.addParticipant(newcomer()), true)
    check("one more hand is dealt", plannedDeals(game), [1, 2, 3, 3])
}

do {
    // A second deck: ten players climbing to 9.
    let game = gameWith(players: 10)
    check("top above one deck", game.applyFormat(peak: 9, ending: .backDown), true)
    let plan = Array(1...9) + Array((1...8).reversed())
    check("climbs and returns one card at a time", plannedDeals(game), plan)
    check("reopening keeps the plan",
          game.formatPreview(peak: game.currentFormatPeak, ending: game.currentFormatEnding).deals, plan)
    check("joining keeps the big hands", game.addParticipant(newcomer()), true)
    check("plan unchanged after joining", plannedDeals(game), plan)
    check("rematch keeps the big hands", game.dealScheduleForRematch(playerCount: 11), plan)
}

private func withStore(_ url: URL, _ test: (ModelContext) throws -> Void) throws {
    let schema = Schema([Game.self, Round.self])
    let configuration = ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
    let container = try ModelContainer(for: schema, configurations: [configuration])
    let context = ModelContext(container)
    try test(context)
    try context.save()
}

do {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appendingPathComponent("format.store")
    try withStore(url) { context in
        let game = gameWithFourPlayers()
        context.insert(game)
        for hand in ascendingSix { deal(hand, in: game) }
        _ = game.applyFormat(peak: 6, ending: .backDown)
        let active = deal(7, in: game, phase: .bidding)
        active.entries[0].bid = 2
    }
    try withStore(url) { context in
        guard let game = try Game.fetchInProgress(in: context) else { throw CocoaError(.fileReadCorruptFile) }
        check("relaunch retains full schedule", plannedDeals(game), ascendingSix + fromSixDown)
        check("relaunch retains hand in progress", game.currentRoundNumber, 7)
        check("relaunch retains partially entered bids", game.orderedRounds.last?.entries.first?.bid, 2)
        check("relaunch resumes five-card hand", game.cards(forRound: 7), 5)
        let revised = game.formatPreview(peak: game.currentFormatPeak, ending: game.currentFormatEnding)
        check("relaunch previews existing descent", revised.remainingDeals, fromSixDown)
    }
} catch {
    failures += 1
    print("FAIL: persistent format checks — \(error)")
}

// MARK: GameFormatEnding.deals(peak:)
check("stopAtTop peak 5", GameFormatEnding.stopAtTop.deals(peak: 5), [1, 2, 3, 4, 5])
check("backDown peak 4", GameFormatEnding.backDown.deals(peak: 4), [1, 2, 3, 4, 3, 2, 1])
check("backDown peak 1", GameFormatEnding.backDown.deals(peak: 1), [1])
check("stopAtTop peak 0", GameFormatEnding.stopAtTop.deals(peak: 0), [])
check("backDown peak 0", GameFormatEnding.backDown.deals(peak: 0), [])
do {
    let backDown = GameFormatEnding.backDown.deals(peak: 4)
    let game = gameWithFourPlayers(length: backDown.count)
    game.dealSchedule = backDown
    check("backDown-4 totalRounds", game.totalRounds, 7)
    check("backDown-4 round 4 cards", game.cards(forRound: 4), 4)
    check("backDown-4 round 7 cards", game.cards(forRound: 7), 1)
}

print("\(AppGame.config.displayName) — \(checks) game format checks, \(failures) failures")
exit(failures == 0 ? 0 : 1)
