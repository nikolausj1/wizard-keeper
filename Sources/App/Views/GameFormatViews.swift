import SwiftUI
import SwiftData

/// Shared phrases for hand and card counts. Each key carries plural
/// variations in `Localizable.xcstrings`, so "1 hand" / "2 hands" (and the
/// German forms) come out right without hand-rolled "s" logic.
enum Count {
    static func hands(_ count: Int) -> String { String(localized: "\(count) hands") }
    static func handsLeft(_ count: Int) -> String { String(localized: "\(count) hands left") }
    static func handsScored(_ count: Int) -> String { String(localized: "\(count) hands scored") }
    static func cards(_ count: Int) -> String { String(localized: "\(count) cards") }
    static func cardsEach(_ count: Int) -> String { String(localized: "\(count) cards each") }
    static func players(_ count: Int) -> String { String(localized: "\(count) players") }
    static func tricksBid(_ count: Int) -> String { String(localized: "\(count) tricks bid") }
    static func tricksAvailable(_ count: Int) -> String { String(localized: "\(count) tricks available") }
    static func pts(_ value: Int) -> String {
        (value < 0 ? "\u{2212}" : "") + String(localized: "\(abs(value)) pts")
    }
    static func points(_ value: Int) -> String {
        (value < 0 ? "\u{2212}" : "") + String(localized: "\(abs(value)) points")
    }
    static func roundOf(_ number: Int, _ total: Int) -> String { String(localized: "Round \(number) of \(total)") }
}

/// A friendly note for when one deck can't deal the planned hands. `nil`
/// (say nothing) whenever one deck is enough. Never blocks anything.
enum DeckHint {
    static func text(players: Int, peak: Int) -> String? {
        let limit = AppGame.config.oneDeckLimit(playerCount: players)
        guard players > 0, peak > limit else { return nil }
        if limit == 0 {
            return String(localized: "One deck doesn't go around \(Count.players(players)). Shuffle in another one.")
        }
        return String(localized: "One deck gives \(Count.players(players)) up to \(Count.cards(limit)) each. For more, shuffle in another deck.")
    }
}

extension GameFormatEnding {
    var title: String {
        switch self {
        case .stopAtTop: return String(localized: "End at the top")
        case .backDown: return String(localized: "Go back down to 1")
        }
    }
}

/// Toolbar entry point into the format editor (Place Bids / Enter Tricks).
/// The Scoreboard reaches the same sheet through `NextHandCard`. Icon only:
/// the words crowded the header; VoiceOver still reads "Change Game Format".
struct GameFormatButton: View {
    let game: Game
    @State private var showingFormat = false

    var body: some View {
        Button {
            showingFormat = true
        } label: {
            Image(systemName: "slider.horizontal.3")
                .toolbarInk()
        }
        .accessibilityLabel("Change Game Format")
        .accessibilityIdentifier("changeGameFormat")
        .sheet(isPresented: $showingFormat) {
            GameFormatSheet(game: game)
        }
    }
}

// MARK: - Shared pieces

/// The "Top hand" control: a paper card with the label on the left and a
/// menu picker for the card count on the right.
struct TopHandControl: View {
    @Binding var peak: Int
    let range: ClosedRange<Int>

    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject private var themeManager = ThemeManager.shared

    private var cardAccent: Color {
        colorScheme == .dark ? .white : Color(red: 0.12, green: 0.27, blue: 0.20)
    }

    var body: some View {
        HStack {
            Text("Top hand")
                .font(.body.weight(.bold))
                .foregroundStyle(.primary)
            Spacer()
            Picker("Top hand", selection: $peak) {
                ForEach(Array(range), id: \.self) { cards in
                    Text(Count.cards(cards)).tag(cards)
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .tint(cardAccent)
            .accessibilityIdentifier("formatPeak")
        }
        .padding(.leading, 14)
        .padding(.trailing, 4)
        .frame(minHeight: 54)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(Color.cardSurface)
        )
    }
}

/// The two endings as one grouped control. Each row shows what choosing it
/// commits the table to (hands left, or total hands for a new game), so
/// both can be compared without switching back and forth. The selected row
/// lifts onto a paper card; the other stays a quiet panel row.
struct FormatEndingPicker: View {
    @Binding var ending: GameFormatEnding?
    /// Right-hand count for each ending, already worded ("6 hands left").
    let countText: (GameFormatEnding) -> String

    @ObservedObject private var themeManager = ThemeManager.shared

    var body: some View {
        VStack(spacing: 0) {
            row(.stopAtTop, id: "formatStopAtTop")
            Rectangle()
                .fill(Color.espressoInk.opacity(0.18))
                .frame(height: 1)
            row(.backDown, id: "formatBackDown")
        }
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .pagePanel()
    }

    private func row(_ choice: GameFormatEnding, id: String) -> some View {
        let selected = ending == choice
        return Button {
            ending = choice
        } label: {
            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .strokeBorder(selected ? Color.clear : Color.espressoInk.opacity(0.45), lineWidth: 1.5)
                        .background(Circle().fill(selected ? Color.feltGreen : Color.clear))
                    if selected {
                        Image(systemName: "checkmark")
                            .font(.system(size: 11, weight: .heavy))
                            .foregroundStyle(.white)
                            .accessibilityHidden(true)
                    }
                }
                .frame(width: 22, height: 22)

                Text(choice.title)
                    .font(.body.weight(.semibold))
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                Text(countText(choice))
                    .font(.subheadline.weight(selected ? .bold : .medium))
                    .monospacedDigit()
                    .opacity(selected ? 1 : 0.8)
            }
            .foregroundStyle(selected ? Color.primary : Color.espressoInk)
            .padding(.horizontal, 12)
            .frame(minHeight: 54)
            .background(selected ? Color.cardSurface : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(id)
    }
}

/// Cards-per-player for a run of deals, as a wrapping row of chips. The
/// last chip (the final hand) is picked out in brass.
struct DealChips: View {
    let deals: [Int]

    @ObservedObject private var themeManager = ThemeManager.shared
    @ScaledMetric(relativeTo: .body) private var chipSize: CGFloat = 15

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 40), spacing: 5)], alignment: .leading, spacing: 5) {
            ForEach(Array(deals.enumerated()), id: \.offset) { index, cards in
                let isLast = index == deals.count - 1
                Text("\(cards)")
                    .font(.system(size: chipSize, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(isLast ? Color.brassGold : Color.espressoInk)
                    .frame(maxWidth: .infinity, minHeight: 32)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color.espressoInk.opacity(0.07))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(isLast ? Color.brassGold.opacity(0.7) : Color.espressoInk.opacity(0.18), lineWidth: 1)
                    )
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "Cards per player: \(deals.map(String.init).joined(separator: ", "))"))
    }
}

/// Section label that sits on the page background.
private struct FormatSectionLabel: View {
    let text: String
    @ObservedObject private var themeManager = ThemeManager.shared

    var body: some View {
        Text(text)
            .font(.headline)
            .foregroundStyle(Color.espressoInk)
    }
}

// MARK: - Mid-game format editor

/// Mid-game "Game Format" editor: pick the top hand and what happens after
/// it. Both endings show their remaining-hand count side by side, the
/// "turn now" shortcut sits beside the top hand, and the preview lists the
/// deals still to come before anything is saved.
struct GameFormatSheet: View {
    let game: Game
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var themeManager = ThemeManager.shared
    @State private var peak: Int
    @State private var ending: GameFormatEnding?
    @State private var saveError: String?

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
        let changed = ending != nil && preview.deals != saved.deals

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    ScreenHeader(eyebrow: nil, title: String(localized: "Game Format"))

                    VStack(alignment: .leading, spacing: 8) {
                        TopHandControl(peak: $peak, range: game.formatPeakRange)
                            .onChange(of: peak) { _, _ in
                                if ending == nil { ending = game.currentFormatEnding }
                            }
                        HStack(alignment: .firstTextBaseline) {
                            Text(anchorText)
                            Spacer(minLength: 8)
                            if game.formatAnchorCards != nil {
                                Button(game.formatHandInProgress ? String(localized: "Turn after this hand") : String(localized: "Turn after last hand")) {
                                    peak = game.formatPeakRange.lowerBound
                                    ending = .backDown
                                }
                                .font(.footnote.weight(.bold))
                                .underline()
                                .foregroundStyle(Color.appTint)
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("formatTurnNow")
                            }
                        }
                        .font(.footnote)
                        .foregroundStyle(Color.paperSecondary)
                        .padding(.horizontal, 4)
                        if let hint = DeckHint.text(players: game.participants.count, peak: preview.futureDeals.max() ?? 0) {
                            Text(hint)
                                .font(.footnote)
                                .foregroundStyle(Color.paperSecondary)
                                .padding(.horizontal, 4)
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        FormatSectionLabel(text: String(localized: "After the top hand"))
                        FormatEndingPicker(ending: $ending) { choice in
                            Count.handsLeft(game.formatPreview(peak: peak, ending: choice).remainingDeals.count)
                        }
                        if ending == nil, let lastDeal = saved.deals.last {
                            Text("Your current plan ends with \(Count.cards(lastDeal)). Choose an ending to change it.")
                                .font(.footnote)
                                .foregroundStyle(Color.paperSecondary)
                                .padding(.horizontal, 4)
                        }
                    }

                    previewPanel(preview: preview, saved: saved, inPlay: Array(inPlay), completedCount: completedCount)
                }
                .padding(.horizontal, 18)
                .padding(.top, 6)
                .padding(.bottom, 16)
            }
            .paperBackground()
            .safeAreaInset(edge: .bottom) {
                PrimaryActionButton(
                    title: preview.endsImmediately ? String(localized: "Finish Game") : String(localized: "Save Format"),
                    isDisabled: !changed,
                    action: save
                )
                .accessibilityIdentifier("formatSave")
                .padding(.horizontal)
                .padding(.top, 8)
                .padding(.bottom, 10)
                .background(Color.paperBase)
            }
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.paperBase, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(themeManager.theme.palette.navBarScheme, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .tint(navigationInk)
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

    private var anchorText: String {
        guard let anchor = game.formatAnchorCards else {
            return String(localized: "Choose how many cards each player gets at the top.")
        }
        if game.formatHandInProgress {
            return String(localized: "Hand in play · \(Count.cards(anchor))")
        }
        return String(localized: "Last hand dealt · \(Count.cards(anchor))")
    }

    @ViewBuilder
    private func previewPanel(preview: GameFormatPreview, saved: GameFormatPreview, inPlay: [Int], completedCount: Int) -> some View {
        let difference = preview.remainingDeals.count - saved.remainingDeals.count
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(Count.handsLeft(preview.remainingDeals.count))
                    .font(.title2.weight(.bold))
                    .foregroundStyle(Color.espressoInk)
                    .accessibilityIdentifier("formatHandsLeft")
                Spacer(minLength: 8)
                if difference < 0 {
                    Text("\(-difference) fewer than the saved plan")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color.appTint)
                } else if difference > 0 {
                    Text("\(difference) more than the saved plan")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color.appTint)
                }
            }

            if inPlay.count == 1, let cards = inPlay.first {
                Text("Includes the \(cards)-card hand in play.")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.espressoInk)
            } else if inPlay.count > 1 {
                Text("Includes hands already dealt: \(inPlay.map(String.init).joined(separator: ", ")) cards.")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.espressoInk)
            }

            if !preview.futureDeals.isEmpty {
                Text("Next deals · cards per player")
                    .font(.footnote)
                    .foregroundStyle(Color.paperSecondary)
                DealChips(deals: preview.futureDeals)
                    .accessibilityIdentifier("formatUpcomingDeals")
            } else if preview.endsImmediately {
                Text("Finish the game with the scores already recorded.")
                    .font(.subheadline)
                    .foregroundStyle(Color.espressoInk)
            } else {
                Text(inPlay.count == 1
                     ? String(localized: "This is the final hand. Score it to finish the game.")
                     : String(localized: "Score the dealt hands to finish the game."))
                    .font(.subheadline)
                    .foregroundStyle(Color.espressoInk)
            }

            Text("\(Count.handsScored(completedCount)) · \(Count.hands(preview.deals.count)) in all")
                .font(.footnote)
                .foregroundStyle(Color.paperSecondary)
                .padding(.top, 2)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .pagePanel()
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
                saveError = String(localized: "The game changed. Reopen the format to review the current hand.")
            }
        } catch {
            saveError = error.localizedDescription
        }
    }
}

// MARK: - New-game format picker

/// The same two choices as the mid-game editor, for a game that has not
/// started: top hand and ending, with the full list of deals underneath.
struct NewGameFormatSheet: View {
    @Binding var peak: Int
    @Binding var ending: GameFormatEnding
    let maxPeak: Int
    let playerCount: Int

    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var themeManager = ThemeManager.shared

    private var navigationInk: Color {
        themeManager.theme.palette.navBarScheme == .dark ? .white : .primary
    }

    var body: some View {
        let deals = ending.deals(peak: peak)
        let optionalEnding = Binding<GameFormatEnding?>(
            get: { ending },
            set: { if let value = $0 { ending = value } }
        )

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    ScreenHeader(eyebrow: nil, title: String(localized: "Game Format"))

                    VStack(alignment: .leading, spacing: 8) {
                        TopHandControl(peak: $peak, range: 1...max(maxPeak, WizardEngine.tallestTopHand))
                        Text(DeckHint.text(players: playerCount, peak: peak) ?? String(localized: "With \(Count.players(playerCount)) the deck allows up to \(Count.cards(maxPeak)) each."))
                            .font(.footnote)
                            .foregroundStyle(Color.paperSecondary)
                            .padding(.horizontal, 4)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        FormatSectionLabel(text: String(localized: "After the top hand"))
                        FormatEndingPicker(ending: optionalEnding) { choice in
                            Count.hands(choice.deals(peak: peak).count)
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text(Count.hands(deals.count))
                            .font(.title2.weight(.bold))
                            .foregroundStyle(Color.espressoInk)
                        Text("Deals · cards per player")
                            .font(.footnote)
                            .foregroundStyle(Color.paperSecondary)
                        DealChips(deals: deals)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .pagePanel()
                }
                .padding(.horizontal, 18)
                .padding(.top, 6)
                .padding(.bottom, 16)
            }
            .paperBackground()
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.paperBase, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(themeManager.theme.palette.navBarScheme, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .tint(navigationInk)
                        .fontWeight(.bold)
                }
            }
        }
        .presentationDragIndicator(.visible)
    }
}
