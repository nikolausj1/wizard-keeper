import SwiftUI
import SwiftData

struct HomeView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ObservedObject private var themeManager = ThemeManager.shared

    @State private var inProgressGame: Game?
    @State private var navigateToNewGame = false
    @State private var showAbandonConfirm = false

    @ScaledMetric(relativeTo: .largeTitle) private var titleSize: CGFloat = 33
    @ScaledMetric(relativeTo: .largeTitle) private var roundSize: CGFloat = 68
    @ScaledMetric(relativeTo: .largeTitle) private var readySize: CGFloat = 35

    private var isFeltTable: Bool { themeManager.theme == .cardTable }
    private var pageInk: Color { isFeltTable ? HomeFelt.ink : .espressoInk }
    private var pageAccent: Color { isFeltTable ? HomeFelt.brass : .brassGold }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text(AppGame.config.displayName)
                        .font(.system(size: titleSize, weight: .bold))
                        .tracking(-1.5)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    if !dynamicTypeSize.isAccessibilitySize {
                        HomeCardFan(isMark: true, fill: isFeltTable ? HomeFelt.page : .paperBase, accent: pageAccent)
                    }
                }
                .foregroundStyle(pageInk)
                .frame(minHeight: 60)
                .padding(.bottom, 19)

                if let game = inProgressGame {
                    NavigationLink {
                        GameView(game: game)
                    } label: {
                        sessionPanel(game: game)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Resume Game")
                    .accessibilityValue("Round \(game.currentRoundNumber) of \(game.totalRounds). \(roster(for: game))")
                    .padding(.bottom, 13)

                    Button(action: startNewGameTapped) {
                        HStack(spacing: 9) {
                            Image(systemName: "plus.circle")
                                .font(.title3)
                                .foregroundStyle(pageAccent)
                                .accessibilityHidden(true)
                            Text("New Game")
                                .font(.headline)
                        }
                        .foregroundStyle(pageInk)
                        .padding(.vertical, 10)
                        .frame(maxWidth: .infinity, minHeight: 53)
                        .contentShape(Rectangle())
                        .overlay {
                            RoundedRectangle(cornerRadius: 11)
                                .strokeBorder(pageInk.opacity(0.35), lineWidth: 1)
                        }
                    }
                    .padding(.bottom, 19)
                } else {
                    sessionPanel(game: nil)
                        .padding(.bottom, 23)
                }

                homeDivider
                utilityLink("History", systemImage: "clock.arrow.circlepath") { HistoryView() }
                utilityLink("Players", systemImage: "person.2") { PlayersView() }
                utilityLink("Settings", systemImage: "gearshape") { SettingsView() }
            }
            .frame(maxWidth: 520)
            .padding(.horizontal, 23)
            .padding(.top, 12)
            .padding(.bottom, 30)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
        .background {
            if isFeltTable {
                HomeFelt.page.ignoresSafeArea()
            } else {
                PaperBackground()
            }
        }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(isPresented: $navigateToNewGame) {
            NewGameView()
        }
        .confirmationDialog(
            "End current game?",
            isPresented: $showAbandonConfirm,
            titleVisibility: .visible
        ) {
            Button("Abandon Game", role: .destructive) {
                abandonInProgressGame()
                navigateToNewGame = true
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Starting a new game ends the game currently in progress. This can't be undone.")
        }
        .onAppear(perform: refreshInProgress)
    }

    private func sessionPanel(game: Game?) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                if let game {
                    roundCount(for: game)
                } else {
                    Text("Let’s get started")
                        .font(.system(size: readySize, weight: .semibold))
                        .tracking(-1.6)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                }
                Spacer(minLength: 8)
                if !dynamicTypeSize.isAccessibilitySize {
                    HomeCardFan(isMark: false, fill: HomeFelt.card, accent: HomeFelt.brass)
                        .padding(.trailing, 8)
                }
            }
            if let game {
                let currentRound = game.currentRoundNumber
                HStack(spacing: 2) {
                    ForEach(0..<max(0, game.totalRounds), id: \.self) { index in
                        Rectangle().fill(index < currentRound ? HomeFelt.brass : HomeFelt.meter)
                    }
                }
                .frame(height: 4)
                .clipShape(Capsule())
                .accessibilityHidden(true)
                Text(roster(for: game))
                    .font(.body.weight(.medium))
                    .fixedSize(horizontal: false, vertical: true)
                actionLabel("Resume Game")
            } else {
                Button(action: startNewGameTapped) {
                    actionLabel("New Game")
                }
            }
        }
        .foregroundStyle(HomeFelt.ink)
        .padding(.horizontal, 21)
        .padding(.top, 21)
        .padding(.bottom, 17)
        .background {
            RoundedRectangle(cornerRadius: 16)
                .fill(LinearGradient(colors: [HomeFelt.card, HomeFelt.cardEnd],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(HomeFelt.softInk.opacity(0.2), lineWidth: 1)
                .allowsHitTesting(false)
        }
        .contentShape(RoundedRectangle(cornerRadius: 16))
    }

    private func roundCount(for game: Game) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 9))
        return VStack(alignment: .leading, spacing: 0) {
            Text("ROUND")
                .font(.caption2.weight(.bold))
                .tracking(2)
                .foregroundStyle(HomeFelt.softInk)
            layout {
                Text("\(game.currentRoundNumber)")
                    .font(.system(size: roundSize, weight: .medium))
                    .tracking(-3)
                    .monospacedDigit()
                Text("of \(game.totalRounds)")
                    .font(.body.weight(.medium))
                    .foregroundStyle(HomeFelt.softInk)
            }
        }
    }

    private func roster(for game: Game) -> String {
        game.participants.map(\.displayNameSnapshot).joined(separator: ", ")
    }

    private func actionLabel(_ title: LocalizedStringKey) -> some View {
        HStack {
            Text(title)
                .font(.headline)
            Spacer()
            Image(systemName: "arrow.right")
                .accessibilityHidden(true)
        }
        .foregroundStyle(HomeFelt.page)
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, minHeight: 46)
        .background(HomeFelt.cream, in: RoundedRectangle(cornerRadius: 8))
    }

    private var homeDivider: some View {
        Rectangle().fill(pageInk.opacity(0.20)).frame(height: 1)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private func utilityLink<Destination: View>(_ title: LocalizedStringKey, systemImage: String,
                                                @ViewBuilder destination: () -> Destination) -> some View {
        NavigationLink(destination: destination()) {
            HStack(spacing: 14) {
                Image(systemName: systemImage)
                    .frame(width: 21)
                    .foregroundStyle(pageInk.opacity(0.78))
                    .accessibilityHidden(true)
                Text(title).font(.body.weight(.medium))
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(pageInk.opacity(0.68))
                    .accessibilityHidden(true)
            }
            .foregroundStyle(pageInk)
            .padding(.vertical, 8)
            .frame(minHeight: 52)
            .contentShape(Rectangle())
        }
        homeDivider
    }

    private func startNewGameTapped() {
        if inProgressGame != nil {
            showAbandonConfirm = true
        } else {
            navigateToNewGame = true
        }
    }

    private func refreshInProgress() {
        inProgressGame = try? Game.fetchInProgress(in: modelContext)
    }

    private func abandonInProgressGame() {
        guard let game = inProgressGame else { return }
        modelContext.delete(game)
        modelContext.saveNow()
        inProgressGame = nil
    }
}

private enum HomeFelt {
    static let page = Color(red: 23/255, green: 46/255, blue: 37/255)
    static let card = Color(red: 44/255, green: 76/255, blue: 56/255)
    static let cardEnd = Color(red: 36/255, green: 66/255, blue: 51/255)
    static let meter = Color(red: 102/255, green: 124/255, blue: 100/255)
    static let ink = Color(red: 243/255, green: 239/255, blue: 221/255)
    static let softInk = Color(red: 210/255, green: 217/255, blue: 198/255)
    static let cream = Color(red: 239/255, green: 230/255, blue: 200/255)
    static let brass = Color(red: 228/255, green: 200/255, blue: 134/255)
}

/// The masthead and the game panel use the same outlined deck at two sizes.
private struct HomeCardFan: View {
    let isMark: Bool
    let fill: Color
    let accent: Color

    var body: some View {
        ZStack {
            card(face: false)
                .rotationEffect(.degrees(isMark ? -14 : -23))
                .offset(x: isMark ? -5 : -13, y: 2)
            if !isMark {
                card(face: false).rotationEffect(.degrees(-5))
            }
            card(face: true)
                .rotationEffect(.degrees(isMark ? 8 : 15))
                .offset(x: isMark ? 3 : 13)
        }
        .frame(width: isMark ? 34 : 82, height: isMark ? 34 : 74)
        .accessibilityHidden(true)
    }

    private func card(face: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: isMark ? 3 : 4)
        return shape.fill(fill)
            .overlay {
                shape.strokeBorder(accent.opacity(face ? 0.95 : 0.65), lineWidth: 1)
            }
            .overlay {
                if face {
                    if !isMark {
                        shape.inset(by: 3).stroke(accent.opacity(0.48), lineWidth: 0.7)
                    }
                    Text(verbatim: isMark ? "✦" : "♦︎")
                        .font(.system(size: isMark ? 13 : 23, design: .serif))
                        .foregroundStyle(accent)
                }
            }
            .frame(width: isMark ? 19 : 38, height: isMark ? 25 : 56)
    }
}

#Preview {
    NavigationStack {
        HomeView()
    }
    .tint(.feltGreen)
    .modelContainer(for: [Player.self, Game.self, Round.self, AppSettings.self], inMemory: true)
}
