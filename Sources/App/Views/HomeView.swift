import SwiftUI
import SwiftData

/// Screen A: app entry point. A hero banner gives the screen visual
/// identity, one primary CTA drives the main action (Resume when a game's
/// in progress, else New Game), and History/Players/Settings sit below as
/// a quieter grouped nav list.
///
/// Redesigned from the original title + prompt-cell + "New Game" row
/// layout: the prompt cell ("Ready to keep score...") looked like inert
/// filler, "New Game" as a plain List row read as weak for the app's one
/// primary action, and Players had no explanation of what it actually
/// held. See `HomeHeroHeader`/`HomeHeroButton`/`SecondaryButton` below.
struct HomeView: View {
    @Environment(\.modelContext) private var modelContext
    @ObservedObject private var themeManager = ThemeManager.shared

    @State private var inProgressGame: Game?
    @State private var navigateToNewGame = false
    @State private var navigateToResume = false
    @State private var showAbandonConfirm = false

    var body: some View {
        List {
            Section {
                HomeHeroHeader()
            }
            .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)

            // The one primary CTA. A resumable game takes the hero slot
            // (Resume Game) and New Game drops to a quieter secondary
            // button underneath it; with nothing to resume, New Game is
            // the hero on its own — same "one obvious next action" either
            // way.
            Section {
                if let game = inProgressGame {
                    VStack(alignment: .leading, spacing: 10) {
                        HomeHeroButton(title: "Resume Game", systemImage: "play.fill") {
                            navigateToResume = true
                        }
                        Text("Round \(game.currentRoundNumber) of \(game.totalRounds) \u{00B7} \(game.participants.map(\.displayNameSnapshot).joined(separator: ", "))")
                            .font(.caption)
                            .foregroundStyle(Color.paperSecondary)
                            .lineLimit(1)
                        SecondaryButton(title: "New Game", systemImage: "plus.circle", action: startNewGameTapped)
                    }
                } else {
                    HomeHeroButton(title: "New Game", systemImage: "plus") {
                        startNewGameTapped()
                    }
                }
            }
            .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)

            // Secondary navigation — a plain grouped card list, visually
            // quiet next to the hero CTA above.
            Section {
                NavigationLink("History") {
                    HistoryView()
                }
                .listRowBackground(Color.cardSurface)

                NavigationLink {
                    PlayersView()
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Players")
                        Text("Names and lifetime stats")
                            .font(.caption)
                            .foregroundStyle(Color.paperSecondary)
                    }
                }
                .listRowBackground(Color.cardSurface)

                NavigationLink("Settings") {
                    SettingsView()
                }
                .listRowBackground(Color.cardSurface)
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(.compact)
        .paperBackground()
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(isPresented: $navigateToNewGame) {
            NewGameView()
        }
        .navigationDestination(isPresented: $navigateToResume) {
            if let inProgressGame {
                GameView(game: inProgressGame)
            }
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

/// Full-bleed-width ~21:9 banner card using the compiled-in variant's
/// `homeHeaderAssetName` (see `GameVariant`), with the app's display name
/// overlaid bottom-leading in large bold rounded-design cream text over a
/// bottom-edge dark scrim — so the wordmark always reads against the art,
/// whatever the artwork underneath. Fixed white/cream title color rather
/// than a theme-tracking one: this text sits on photographic art, not the
/// page background, so it needs to read the same regardless of the active
/// palette. Uses `Bundle.appDisplayName`, NOT `AppGame.config.displayName`
/// — TrashTalk reuses Wizard's game config verbatim, so that variant's
/// name is still "Wizard Keeper"; only the bundle name is "Trash Talk".
private struct HomeHeroHeader: View {
    @ObservedObject private var themeManager = ThemeManager.shared
    @ScaledMetric(relativeTo: .largeTitle) private var titleSize: CGFloat = 30

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .bottomLeading) {
                Image(AppGame.config.homeHeaderAssetName)
                    .resizable()
                    .scaledToFill()
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .clipped()

                // Subtle bottom-edge scrim only — clear through the top
                // ~55% of the art, darkening toward the bottom edge where
                // the title sits.
                LinearGradient(
                    gradient: Gradient(stops: [
                        .init(color: .black.opacity(0), location: 0),
                        .init(color: .black.opacity(0), location: 0.55),
                        .init(color: .black.opacity(0.62), location: 1),
                    ]),
                    startPoint: .top,
                    endPoint: .bottom
                )

                Text(Bundle.appDisplayName)
                    .font(.system(size: titleSize, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(16)
            }
        }
        .aspectRatio(21.0 / 9.0, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

/// Home screen's one primary CTA — a taller, icon-led cousin of `Theme
/// .swift`'s `PrimaryActionButton` (56pt vs. its 50pt): the busiest button
/// on the busiest screen in the app earns a touch more presence. Always
/// either "Resume Game" or "New Game" — see `HomeView.body`.
private struct HomeHeroButton: View {
    var title: String
    var systemImage: String
    var action: () -> Void

    @ScaledMetric(relativeTo: .body) private var titleSize: CGFloat = 17
    @ObservedObject private var themeManager = ThemeManager.shared

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.system(size: titleSize, weight: .bold))
                .frame(maxWidth: .infinity)
                .frame(height: 56)
        }
        .foregroundStyle(Color.ctaText)
        .background(Color.ctaFill)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

/// Quieter secondary action beneath `HomeHeroButton` — used for New Game
/// once a resumable game has already claimed the hero slot. Bordered
/// rather than filled so it visibly defers to the hero CTA above it.
private struct SecondaryButton: View {
    var title: String
    var systemImage: String
    var action: () -> Void

    @ObservedObject private var themeManager = ThemeManager.shared

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .tint(.appTint)
        .controlSize(.regular)
    }
}

#Preview {
    NavigationStack {
        HomeView()
    }
    .tint(.feltGreen)
    .modelContainer(for: [Player.self, Game.self, Round.self, AppSettings.self], inMemory: true)
}
