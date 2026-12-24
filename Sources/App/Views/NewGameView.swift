import SwiftUI
import SwiftData

/// Screen B: seat any number of players in a numbered order, pick the game
/// format (top hand, and whether to end there or count back down), then
/// create the `Game` and hand off to `GameView`. The dock under the list
/// repeats the player and hand counts beside Start Game.
struct NewGameView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Player.name) private var players: [Player]
    @ObservedObject private var themeManager = ThemeManager.shared

    @State private var selectedPlayerIDs: [UUID] = []
    @State private var showAddPlayer = false
    @State private var showFormat = false
    @State private var editMode: EditMode = .inactive

    /// The preferred top hand, or `nil` for "as high as the deck allows".
    /// Either way it follows the deck as seats are added or removed.
    @State private var preferredPeak: Int?
    /// A top hand picked above what one deck can deal (the table is using
    /// extra cards). Kept as chosen, with a hint.
    @State private var beyondDeckPeak: Int?
    @State private var ending: GameFormatEnding = .stopAtTop

    @State private var createdGame: Game?
    @State private var navigateToGame = false

    /// House option for Oh Hell's deal schedule (up-AND-down vs. up-only),
    /// seeded from `AppSettings` in `applyDefaultsFromSettings()`. Only
    /// used to tell whether the chosen format is the variant's default.
    @State private var upAndDownSchedule = true

    @ScaledMetric(relativeTo: .subheadline) private var seatNumberSize: CGFloat = 14
    @ScaledMetric(relativeTo: .subheadline) private var metaSize: CGFloat = 14.5

    /// Sim-verify hook (`-uiScreen newGameSeated`): seat every saved player
    /// on appear. Always false in the real app.
    private let seatAllOnAppear: Bool

    init(seatAllOnAppear: Bool = false) {
        self.seatAllOnAppear = seatAllOnAppear
    }

    private var selectedPlayers: [Player] {
        selectedPlayerIDs.compactMap { id in players.first { $0.id == id } }
    }

    private var hasLegalTable: Bool {
        selectedPlayerIDs.count >= WizardEngine.minPlayers
    }

    /// The most cards one deck can deal each player at this table size (60 ÷
    /// players for Wizard, never below 1). `nil` until enough are seated.
    private var maxPeak: Int? {
        AppGame.config.schedule(selectedPlayerIDs.count, false).max()
    }

    private var peak: Int? {
        guard let maxPeak else { return nil }
        if let beyondDeckPeak, beyondDeckPeak > maxPeak { return beyondDeckPeak }
        return min(max(preferredPeak ?? maxPeak, 1), maxPeak)
    }

    /// Cards per hand for the game as currently set up.
    private var deals: [Int]? {
        peak.map { ending.deals(peak: $0) }
    }

    private var canStart: Bool { hasLegalTable && deals?.isEmpty == false }

    private var nextColorId: Int {
        let used = Set(players.map(\.colorId))
        return (0..<PlayerPalette.count).first { !used.contains($0) } ?? (players.count % PlayerPalette.count)
    }

    /// "1 card up to 15 cards" / "1 card up to 13, then back down to 1".
    private var formatSummary: String {
        guard let peak else { return String(localized: "Seat at least 2 players to set the hands.") }
        switch ending {
        case .stopAtTop:
            return String(localized: "1 card up to \(Count.cards(peak))")
        case .backDown:
            return String(localized: "1 card up to \(peak), then back down to 1")
        }
    }

    var body: some View {
        List {
            // Inline ScreenHeader instead of `.navigationTitle`: nav
            // large titles draw in UIKit's label color and go illegible on
            // the dark-page themes; ScreenHeader ink tracks the theme.
            Section {
                ScreenHeader(eyebrow: nil, title: String(localized: "New Game"))
            }
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)

            Section {
                if selectedPlayerIDs.isEmpty {
                    Text("Add players to seat them for this game.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .listRowBackground(Color.cardSurface)
                } else {
                    ForEach(Array(selectedPlayers.enumerated()), id: \.element.id) { index, player in
                        HStack(spacing: 12) {
                            Text("\(index + 1)")
                                .font(.system(size: seatNumberSize, weight: .semibold, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .frame(minWidth: 18, alignment: .leading)
                            Circle()
                                .fill(PlayerPalette.color(player.colorId))
                                .frame(width: 10, height: 10)
                            Text(player.name)
                                .fontWeight(.semibold)
                        }
                        .listRowBackground(Color.cardSurface)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(String(localized: "Seat \(index + 1), \(player.name)"))
                    }
                    .onMove(perform: moveSelected)
                    .onDelete(perform: unseatSelected)
                }
            } header: {
                HStack(alignment: .firstTextBaseline) {
                    Text("Seating Order")
                        .foregroundStyle(Color.paperSecondary)
                    Spacer()
                    if selectedPlayerIDs.count >= 2 {
                        Button {
                            withAnimation { editMode = editMode.isEditing ? .inactive : .active }
                        } label: {
                            Label(editMode.isEditing ? String(localized: "Done") : String(localized: "Reorder Seats"), systemImage: "line.3.horizontal")
                                .labelStyle(.titleAndIcon)
                                .font(.footnote.weight(.bold))
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(Color.appTint)
                        .textCase(nil)
                        .accessibilityIdentifier("reorderSeats")
                    }
                }
            } footer: {
                if !selectedPlayerIDs.isEmpty {
                    Text("Enter the first hand’s bids in turn order to set the dealer rotation. Swipe a name to remove it.")
                        .foregroundStyle(Color.paperSecondary)
                }
            }

            // Seated players move OUT of this list (no name appears twice);
            // removing them from Seating Order puts them back here.
            if !unseatedPlayers.isEmpty {
                Section {
                    ForEach(unseatedPlayers) { player in
                        Button {
                            seat(player)
                        } label: {
                            HStack(spacing: 12) {
                                Circle()
                                    .fill(PlayerPalette.color(player.colorId))
                                    .frame(width: 10, height: 10)
                                Text(player.name)
                                    .foregroundStyle(.primary)
                                Spacer()
                                Image(systemName: "plus.circle")
                                    .foregroundStyle(Color.feltGreen)
                                    .accessibilityHidden(true)
                            }
                        }
                        .listRowBackground(Color.cardSurface)
                        .accessibilityLabel(String(localized: "Seat \(player.name)"))
                    }
                } header: {
                    Text("Saved Players")
                        .foregroundStyle(Color.paperSecondary)
                }
            }

            // Add Player in a container of its own: a card-surface row
            // that reads as a button, not a loose link.
            Section {
                Button {
                    showAddPlayer = true
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "plus.circle.fill")
                            .font(.title3)
                            .accessibilityHidden(true)
                        Text("Add Player")
                            .fontWeight(.semibold)
                        Spacer()
                    }
                    .foregroundStyle(Color.feltGreen)
                    .frame(minHeight: 30)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .listRowBackground(Color.cardSurface)
                .accessibilityIdentifier("addPlayer")
            } footer: {
                if !players.isEmpty && unseatedPlayers.isEmpty {
                    Text("Everyone saved is seated.")
                        .foregroundStyle(Color.paperSecondary)
                }
            }

            Section {
                Button {
                    showFormat = true
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(ending.title)
                                .fontWeight(.semibold)
                                .foregroundStyle(.primary)
                            Text(formatSummary)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(.tertiary)
                            .accessibilityHidden(true)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(maxPeak == nil)
                .listRowBackground(Color.cardSurface)
                .accessibilityIdentifier("newGameFormat")
            } header: {
                Text("Game Format")
                    .foregroundStyle(Color.paperSecondary)
            } footer: {
                if let peak, let hint = DeckHint.text(players: selectedPlayerIDs.count, peak: peak) {
                    Text(hint)
                        .foregroundStyle(Color.paperSecondary)
                }
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(.compact)
        .environment(\.editMode, $editMode)
        .paperBackground()
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 8) {
                Group {
                    if let deals, hasLegalTable {
                        Text(Count.players(selectedPlayerIDs.count) + " · " + Count.hands(deals.count))
                    } else {
                        Text("Seat at least 2 players to start.")
                    }
                }
                .font(.system(size: metaSize, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(Color.paperSecondary)

                PrimaryActionButton(title: String(localized: "Start Game"), isDisabled: !canStart, action: startGame)
                    .accessibilityIdentifier("startGame")
            }
            .padding(.horizontal)
            .padding(.top, 8)
            .padding(.bottom, 10)
            .background(Color.paperBase)
        }
        .sheet(isPresented: $showAddPlayer) {
            AddPlayerSheet(existingNames: players.map(\.name), nextColorId: nextColorId) { name, colorId in
                let player = Player(name: name, colorId: colorId)
                modelContext.insert(player)
                seat(player)
            }
        }
        .sheet(isPresented: $showFormat) {
            if let maxPeak {
                NewGameFormatSheet(
                    peak: Binding(
                        get: { peak ?? maxPeak },
                        // Picking the deck's own top means "full length":
                        // keep following the deck if the table size changes.
                        set: { choice in
                            beyondDeckPeak = choice > maxPeak ? choice : nil
                            preferredPeak = choice >= maxPeak ? nil : choice
                        }
                    ),
                    ending: $ending,
                    maxPeak: maxPeak,
                    playerCount: selectedPlayerIDs.count
                )
            }
        }
        .navigationDestination(isPresented: $navigateToGame) {
            if let createdGame {
                GameView(game: createdGame)
            }
        }
        .onChange(of: selectedPlayerIDs.count) { _, count in
            if count < 2 { editMode = .inactive }
        }
        .task {
            applyDefaultsFromSettings()
            if seatAllOnAppear { players.forEach(seat) }
        }
    }

    /// Seeds the format from `AppSettings` as one-time initial state: the
    /// default game length becomes the top hand, and the variant's own
    /// schedule decides the default ending. Never overwrites a value the
    /// player has since changed, since `.task` runs once when this freshly
    /// pushed view first appears.
    private func applyDefaultsFromSettings() {
        guard let settings = try? AppSettings.fetchOrCreate(in: modelContext) else { return }
        upAndDownSchedule = settings.upAndDownSchedule
        if !settings.useFullLength {
            preferredPeak = settings.customRoundCount ?? 10
        }
        // Wizard's schedule only climbs; Oh Hell's default climbs and
        // comes back down unless the house plays up-only.
        let sample = AppGame.config.schedule(4, settings.upAndDownSchedule)
        ending = zip(sample, sample.dropFirst()).contains { $0 > $1 } ? .backDown : .stopAtTop
    }

    /// Saved players not yet seated: the only ones shown in the Saved
    /// Players section, so no name ever appears in both lists.
    private var unseatedPlayers: [Player] {
        players.filter { !selectedPlayerIDs.contains($0.id) }
    }

    private func seat(_ player: Player) {
        guard !selectedPlayerIDs.contains(player.id) else { return }
        withAnimation {
            selectedPlayerIDs.append(player.id)
        }
    }

    private func unseatSelected(at offsets: IndexSet) {
        withAnimation {
            selectedPlayerIDs.remove(atOffsets: offsets)
        }
    }

    private func moveSelected(from source: IndexSet, to destination: Int) {
        selectedPlayerIDs.move(fromOffsets: source, toOffset: destination)
    }

    private func startGame() {
        guard canStart, let deals else { return }
        let participants = selectedPlayers.map {
            Participant(playerId: $0.id, displayNameSnapshot: $0.name, colorIdSnapshot: $0.colorId)
        }
        let rulesSnapshot = (try? AppSettings.fetchOrCreate(in: modelContext).makeRulesSnapshot())
            ?? RulesSnapshot(hookRuleEnabled: false, trickTotalCheckEnabled: true, dealerRotationEnabled: false)
        let game = Game(participants: participants, totalRounds: deals.count, rulesSnapshot: rulesSnapshot)
        // A plan that is just the front of the variant's own schedule
        // (the standard game, or a shorter one) needs no stored schedule:
        // `Game.cards(forRound:)` already reads it from the variant, and
        // leaving it unset keeps "Shorten Game" able to lengthen it again.
        let standard = AppGame.config.schedule(participants.count, rulesSnapshot.upAndDownSchedule ?? true)
        if !standard.starts(with: deals) {
            game.dealSchedule = deals
        }
        modelContext.insert(game)
        createdGame = game
        modelContext.saveNow()
        navigateToGame = true
    }
}

#Preview {
    NavigationStack {
        NewGameView()
    }
    .tint(.feltGreen)
    .modelContainer(for: [Player.self, Game.self, Round.self, AppSettings.self], inMemory: true)
}
