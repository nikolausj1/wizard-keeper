import SwiftUI
import SwiftData

func scoreboardRoundSummary(completed: Int, total: Int) -> String {
    let remaining = max(0, total - completed)
    return "After Round \(completed) of \(total) · \(remaining) hand\(remaining == 1 ? "" : "s") left"
}

struct GameFormatButton: View {
    let game: Game
    @State private var showingFormat = false

    var body: some View {
        Button {
            showingFormat = true
        } label: {
            Label("Change Game Format", systemImage: "slider.horizontal.3")
                .labelStyle(.titleAndIcon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.espressoInk)
                .frame(minHeight: 44)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("changeGameFormat")
        .sheet(isPresented: $showingFormat) {
            GameFormatSheet(game: game)
        }
    }
}

private struct GameFormatSheet: View {
    let game: Game
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject private var themeManager = ThemeManager.shared
    @State private var peak: Int
    @State private var ending: GameFormatEnding?
    @State private var saveError: String?

    private var cardAccent: Color {
        colorScheme == .dark ? .white : Color(red: 0.12, green: 0.27, blue: 0.20)
    }

    private var navigationInk: Color {
        themeManager.theme.palette.navBarScheme == .dark ? .white : .primary
    }

    init(game: Game) {
        self.game = game
        let peak = game.currentFormatPeak
        let ending = game.currentFormatEnding
        let matchesSaved = game.formatPreview(peak: peak, ending: ending).deals == game.savedFormatPreview.deals
        _peak = State(initialValue: peak)
        _ending = State(initialValue: matchesSaved ? ending : nil)
    }

    var body: some View {
        let saved = game.savedFormatPreview
        let preview = ending.map { game.formatPreview(peak: peak, ending: $0) } ?? saved
        let inPlay = preview.remainingDeals.dropLast(preview.futureDeals.count)
        let completedCount = game.orderedRounds.filter { $0.phase == .complete }.count

        NavigationStack {
            List {
                Section {
                    Picker("Top hand", selection: $peak) {
                        ForEach(Array(game.formatPeakRange), id: \.self) { cards in
                            Text(cardCount(cards)).tag(cards)
                        }
                    }
                    .pickerStyle(.menu)
                    .tint(cardAccent)
                    .accessibilityIdentifier("formatPeak")
                    .onChange(of: peak) { _, _ in
                        if ending == nil { ending = game.currentFormatEnding }
                    }
                } footer: {
                    Group {
                        if let anchor = game.formatAnchorCards {
                            if game.formatHandInProgress {
                                Text("The \(anchor)-card hand is in play. Changes start after it.")
                            } else {
                                Text("The last hand was \(cardCount(anchor)) per player.")
                            }
                        } else {
                            Text("Choose how many cards each player gets at the top.")
                        }
                    }
                    .foregroundStyle(Color.paperSecondary)
                }
                .listRowBackground(Color.cardSurface)

                Section {
                    endingChoice(.stopAtTop, title: "End at the top", icon: "flag.checkered", id: "formatStopAtTop")
                    endingChoice(.backDown, title: "Go back down to 1", icon: "arrow.down.right", id: "formatBackDown")
                    if game.formatAnchorCards != nil {
                        Button("Go back down now") {
                            peak = game.formatPeakRange.lowerBound
                            ending = .backDown
                        }
                        .foregroundStyle(cardAccent)
                        .accessibilityIdentifier("formatTurnNow")
                    }
                } header: {
                    Text("After the top hand")
                        .foregroundStyle(Color.paperSecondary)
                } footer: {
                    if ending == nil, let lastDeal = saved.deals.last {
                        Text("Your current plan ends with \(cardCount(lastDeal)). Choose an ending to change it.")
                            .foregroundStyle(Color.paperSecondary)
                    }
                }
                .listRowBackground(Color.cardSurface)

                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(handCount(preview.remainingDeals.count) + " left")
                            .font(.title2.weight(.bold))
                            .accessibilityIdentifier("formatHandsLeft")
                        if inPlay.count == 1, let cards = inPlay.first {
                            Text("Includes the \(cards)-card hand in play.")
                                .font(.subheadline.weight(.semibold))
                        } else if inPlay.count > 1 {
                            Text("Includes previously dealt hands: " + inPlay.map(String.init).joined(separator: ", ") + " cards.")
                                .font(.subheadline.weight(.semibold))
                        }
                        if !preview.futureDeals.isEmpty {
                            Text("Upcoming deals per player")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            Text(preview.futureDeals.map(String.init).joined(separator: " → "))
                                .font(.body.monospacedDigit().weight(.semibold))
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityLabel("Cards per player: " + preview.futureDeals.map(String.init).joined(separator: ", "))
                                .accessibilityIdentifier("formatUpcomingDeals")
                        } else if preview.endsImmediately {
                            Text("Finish the game with the scores already recorded.")
                                .font(.subheadline)
                        } else {
                            Text(inPlay.count == 1
                                 ? "This is the final hand. Score it to finish the game."
                                 : "Score the dealt hands to finish the game.")
                                .font(.subheadline)
                        }
                    }
                    .padding(.vertical, 5)
                } header: {
                    Text("Preview")
                        .foregroundStyle(Color.paperSecondary)
                } footer: {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("\(handCount(completedCount)) scored · \(handCount(preview.deals.count)) total")
                        if preview.deals != saved.deals {
                            Text("Your current plan has \(handCount(saved.remainingDeals.count)) left.")
                        }
                    }
                    .foregroundStyle(Color.paperSecondary)
                }
                .listRowBackground(Color.cardSurface)
            }
            .listStyle(.insetGrouped)
            .paperBackground()
            .navigationTitle("Game Format")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.paperBase, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(themeManager.theme.palette.navBarScheme, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .tint(navigationInk)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(preview.endsImmediately ? "Finish Game" : "Save", action: save)
                        .tint(navigationInk)
                        .disabled(ending == nil || preview.deals == saved.deals)
                        .accessibilityIdentifier("formatSave")
                }
            }
            .alert("Couldn’t save the game format", isPresented: Binding(
                get: { saveError != nil }, set: { if !$0 { saveError = nil } }
            )) {
                Button("OK") { saveError = nil }
            } message: { Text(saveError ?? "") }
        }
        .presentationDragIndicator(.visible)
    }

    private func endingChoice(_ choice: GameFormatEnding, title: String, icon: String, id: String) -> some View {
        Button {
            ending = choice
        } label: {
            HStack {
                Label(title, systemImage: icon)
                    .tint(cardAccent)
                Spacer()
                if ending == choice {
                    Image(systemName: "checkmark")
                        .fontWeight(.bold)
                        .foregroundStyle(cardAccent)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(ending == choice ? .isSelected : [])
        .accessibilityIdentifier(id)
    }

    private func handCount(_ count: Int) -> String {
        "\(count) hand\(count == 1 ? "" : "s")"
    }

    private func cardCount(_ count: Int) -> String {
        "\(count) card\(count == 1 ? "" : "s")"
    }

    private func save() {
        guard let ending else { return }
        do {
            var applied = false
            try modelContext.transaction {
                applied = game.applyFormat(peak: peak, ending: ending)
            }
            if applied {
                dismiss()
            } else {
                saveError = "The game changed. Reopen the format to review the current hand."
            }
        } catch {
            saveError = error.localizedDescription
        }
    }
}

/// Toolbar "Game Options" menu (ellipsis.circle), shown on both `GameView`
/// (iPhone) and `ScorepadGridView` (iPad) toolbars, placed before the
/// existing Undo toolbar item. Both host views only render this toolbar
/// while `game.status == .inProgress` (`GameView` swaps to
/// `FinalResultsView` once complete, and `ScorepadGridView` is only ever
/// reached from that same in-progress branch), so no extra status guard is
/// needed here.
///
/// Bundles the three in-flight adjustments a table asks for mid-game:
/// shortening (or lengthening) the game, ending it early with the current
/// totals, and seating a player who joins after the game has started.
struct GameOptionsMenu: View {
    @Bindable var game: Game
    @Environment(\.modelContext) private var modelContext
    @ObservedObject private var themeManager = ThemeManager.shared

    @State private var showLengthSheet = false
    @State private var showEndGameConfirm = false
    @State private var showAddPlayerSheet = false
    @State private var showSettingsSheet = false

    private var completedRoundCount: Int {
        game.orderedRounds.filter { $0.phase == .complete }.count
    }

    /// Reopening a prior round can leave two started hands. Both stay
    /// on the schedule when the table shortens the game.
    private var minRoundCount: Int {
        max(game.orderedRounds.last?.roundNumber ?? 0, game.currentRoundNumber)
    }

    /// The length control can truncate or restore hands from the game's
    /// existing schedule. Changing the top itself uses the format editor.
    private var maxRoundCount: Int {
        if let schedule = game.dealSchedule { return schedule.count }
        let schedule = AppGame.config.schedule(game.participants.count, game.rulesSnapshot.upAndDownSchedule ?? true)
        return schedule.isEmpty ? game.totalRounds : schedule.count
    }

    /// Nothing to adjust once the floor has caught up to the ceiling (e.g.
    /// every possible round has already been played).
    private var canAdjustLength: Bool {
        minRoundCount < maxRoundCount
    }

    var body: some View {
        Menu {
            Button {
                showLengthSheet = true
            } label: {
                Label("Shorten Game…", systemImage: "slider.horizontal.3")
            }
            .disabled(!canAdjustLength)

            Button {
                showAddPlayerSheet = true
            } label: {
                Label("Add Player…", systemImage: "person.badge.plus")
            }
            .disabled(!game.canAddParticipant)

            Button(role: .destructive) {
                showEndGameConfirm = true
            } label: {
                Label("End Game Now", systemImage: "flag.checkered")
            }

            Divider()

            Button {
                showSettingsSheet = true
            } label: {
                Label("Settings", systemImage: "gear")
            }
        } label: {
            Image(systemName: "ellipsis.circle")
        }
        .sheet(isPresented: $showLengthSheet) {
            GameLengthSheet(game: game, minRoundCount: minRoundCount, maxRoundCount: maxRoundCount)
        }
        .sheet(isPresented: $showAddPlayerSheet) {
            AddPlayerToGameSheet(game: game)
        }
        .sheet(isPresented: $showSettingsSheet) {
            NavigationStack {
                SettingsView()
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { showSettingsSheet = false }
                        }
                    }
            }
        }
        .confirmationDialog(
            "End the game with the current totals?",
            isPresented: $showEndGameConfirm,
            titleVisibility: .visible
        ) {
            Button("End Game", role: .destructive) {
                endGameNow()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Rounds not played are dropped.")
        }
    }

    /// Ends the game immediately: caps `totalRounds` at what's actually been
    /// played, drops any round that never reached `.complete` (the
    /// in-progress round record, if one exists yet), then completes the
    /// game via the same `Game.complete()` every other finish path uses.
    private func endGameNow() {
        let completed = completedRoundCount
        for round in game.rounds where round.phase != .complete {
            modelContext.delete(round)
        }
        game.rounds.removeAll { $0.phase != .complete }
        game.totalRounds = completed
        game.complete()
        modelContext.saveNow()
    }
}

/// Sheet for adjusting `game.totalRounds` mid-game. Despite the menu's
/// "Shorten Game…" label this editor allows both directions — down to
/// whatever round is currently in play (rounds already played can't be
/// un-played) and up to `WizardEngine.totalRounds(playerCount:)` for the
/// game's current seating.
private struct GameLengthSheet: View {
    @Bindable var game: Game
    let minRoundCount: Int
    let maxRoundCount: Int

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var themeManager = ThemeManager.shared

    @State private var roundCount: Int

    init(game: Game, minRoundCount: Int, maxRoundCount: Int) {
        self.game = game
        self.minRoundCount = minRoundCount
        self.maxRoundCount = maxRoundCount
        // Clamp the seed value into this sheet's own safeRange up front:
        // `game.totalRounds` can exceed `maxRoundCount` after a mid-game
        // player add inflates it past this seating's cap (e.g. 20 rounds
        // seeded, but 60÷newPlayerCount caps lower), which would otherwise
        // hand `Stepper` an out-of-range initial value.
        let lower = min(minRoundCount, maxRoundCount)
        let clampedInitial = min(max(game.totalRounds, lower), maxRoundCount)
        _roundCount = State(initialValue: clampedInitial)
    }

    private var completedRoundCount: Int {
        game.orderedRounds.filter { $0.phase == .complete }.count
    }

    /// Defensive clamp: the menu only opens this sheet when
    /// `minRoundCount < maxRoundCount`, but a degenerate `minRoundCount >
    /// maxRoundCount` would otherwise hand `Stepper` an invalid range.
    private var safeRange: ClosedRange<Int> {
        min(minRoundCount, maxRoundCount)...maxRoundCount
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ScreenHeader(eyebrow: nil, title: "Game Length", subtitle: nil)
                    Text("Fewer rounds — the game ends sooner. Rounds already played stay.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)

                Section {
                    Stepper(
                        "\(roundCount) round\(roundCount == 1 ? "" : "s")",
                        value: $roundCount,
                        in: safeRange
                    )
                    .listRowBackground(Color.cardSurface)
                } footer: {
                    Text("\(completedRoundCount) round\(completedRoundCount == 1 ? "" : "s") already played.")
                        .foregroundStyle(Color.paperSecondary)
                }
            }
            .listStyle(.insetGrouped)
            .paperBackground()
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                }
            }
        }
        .presentationDetents([.medium])
    }

    private func save() {
        game.totalRounds = roundCount
        // Every remaining round was already played — finish the game now
        // instead of leaving it stranded in-progress with nothing left to
        // enter.
        if roundCount == completedRoundCount {
            game.complete()
        }
        modelContext.saveNow()
        dismiss()
    }
}

/// Sheet for seating a new player mid-game: pick an existing saved `Player`
/// not already seated, or create a brand-new one via the shared
/// `AddPlayerSheet`. Either path appends a `Participant` to `game
/// .participants` (joining at 0 points — no round contains their entries
/// yet) and, for any round still in progress, backfills a blank
/// `RoundEntry` so they can be scored starting this round.
private struct AddPlayerToGameSheet: View {
    @Bindable var game: Game

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var themeManager = ThemeManager.shared
    @Query(sort: \Player.name) private var players: [Player]

    @State private var showAddPlayer = false

    private var seatedPlayerIds: Set<UUID> {
        Set(game.participants.map(\.playerId))
    }

    private var availablePlayers: [Player] {
        players.filter { !seatedPlayerIds.contains($0.id) }
    }

    private var nextColorId: Int {
        let used = Set(players.map(\.colorId))
        return (0..<PlayerPalette.count).first { !used.contains($0) } ?? (players.count % PlayerPalette.count)
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ScreenHeader(eyebrow: nil, title: "Add Player", subtitle: nil)
                    Text("Joins at 0 points. Upcoming deals will fit the new player count.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)

                if !availablePlayers.isEmpty {
                    Section {
                        ForEach(availablePlayers) { player in
                            Button {
                                seat(player)
                            } label: {
                                HStack(spacing: 10) {
                                    Circle()
                                        .fill(PlayerPalette.color(player.colorId))
                                        .frame(width: 12, height: 12)
                                    Text(player.name)
                                        .foregroundStyle(.primary)
                                    Spacer()
                                }
                            }
                            .listRowBackground(Color.cardSurface)
                        }
                    } header: {
                        Text("Saved Players")
                            .foregroundStyle(Color.paperSecondary)
                    }
                }

                Section {
                    Button {
                        showAddPlayer = true
                    } label: {
                        Label("New Player…", systemImage: "person.badge.plus")
                    }
                    .listRowBackground(Color.cardSurface)
                }
            }
            .listStyle(.insetGrouped)
            .paperBackground()
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .sheet(isPresented: $showAddPlayer) {
                AddPlayerSheet(existingNames: players.map(\.name), nextColorId: nextColorId) { name, colorId in
                    let player = Player(name: name, colorId: colorId)
                    modelContext.insert(player)
                    seat(player)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func seat(_ player: Player) {
        let participant = Participant(playerId: player.id, displayNameSnapshot: player.name, colorIdSnapshot: player.colorId)
        guard game.addParticipant(participant) else { return }
        modelContext.saveNow()
        dismiss()
    }
}
