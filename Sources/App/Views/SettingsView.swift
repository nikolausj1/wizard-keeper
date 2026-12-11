import SwiftUI
import SwiftData

/// Screen H: house rules, game length, and app-wide preferences. Reads and
/// writes the single `AppSettings` record directly (`AppSettings` is a
/// SwiftData model, so once fetched a `@Bindable` wrapper keeps every
/// toggle/stepper live-saved with no separate "save" step).
///
/// Invariant carried over from `RulesSnapshot`: changing these toggles only
/// affects games created after the change — a game already in progress
/// keeps the rules frozen into it at creation time. This view surfaces that
/// invariant to the user via a footer note rather than leaving it implicit.
struct SettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @ObservedObject private var themeManager = ThemeManager.shared
    @State private var settings: AppSettings?

    var body: some View {
        Group {
            if let settings {
                SettingsForm(settings: settings)
            } else {
                ProgressView()
            }
        }
        .task { loadSettings() }
    }

    private func loadSettings() {
        guard settings == nil else { return }
        settings = try? AppSettings.fetchOrCreate(in: modelContext)
    }
}

/// The actual form, split out so it can hold a `@Bindable` wrapper around
/// an already-fetched (non-optional) `AppSettings`.
private struct SettingsForm: View {
    /// "1.0 (1)": short version, then build number in parentheses.
    private static var versionString: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(version) (\(build))"
    }

    /// True when the app resolved to a non-English localization (the
    /// announcer audio is English-only, so the Settings footer says so).
    private static var appIsNotEnglish: Bool {
        (Bundle.main.preferredLocalizations.first ?? "en") != "en"
    }

    @Bindable var settings: AppSettings
    @Environment(\.modelContext) private var modelContext
    @ObservedObject private var themeManager = ThemeManager.shared

    /// Drives the Announcer section's Preview Voice/Stop toggle — observed
    /// so the label/icon flip live as the sample plays and finishes, same
    /// pattern as `GameView`'s Trends broadcast button.
    @ObservedObject private var announcer = AnnouncerPlayer.shared

    /// Toggle for the "Preview Voice" row: stops if a sample (or any other
    /// broadcast) is already playing, otherwise plays a short sample in the
    /// currently-selected voice and style.
    private func togglePreview() {
        if announcer.isPlaying {
            announcer.stop()
        } else {
            announcer.preview(voice: settings.announcerVoiceSelection, style: settings.announcerStyleSelection)
        }
    }

    /// `customRoundCount` is `nil` whenever `useFullLength == true` (see
    /// the model's doc comment); this binding fills in the spec's default
    /// of 10 for display/editing and writes real values straight back.
    private var customRoundCountBinding: Binding<Int> {
        Binding(
            get: { settings.customRoundCount ?? 10 },
            set: { settings.customRoundCount = $0 }
        )
    }

    var body: some View {
        List {
            Section {
                ScreenHeader(title: String(localized: "Settings"))
            }
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)

            Section {
                Toggle("Dealer's hook", isOn: $settings.hookRuleEnabled)
                    .listRowBackground(Color.cardSurface)
                Toggle("Trick total check", isOn: $settings.trickTotalCheckEnabled)
                    .listRowBackground(Color.cardSurface)
                // Oh Hell-only house rules — Wizard Keeper never shows
                // these two rows, since `AppGame.config.id` is compiled in
                // per target and never "ohHell" there.
                if AppGame.config.id == "ohHell" {
                    Toggle("Up-and-down deal", isOn: $settings.upAndDownSchedule)
                        .onChange(of: settings.upAndDownSchedule) { _, _ in modelContext.saveNow() }
                        .listRowBackground(Color.cardSurface)
                    Toggle("Points on a miss", isOn: $settings.missScoresTricks)
                        .onChange(of: settings.missScoresTricks) { _, _ in modelContext.saveNow() }
                        .listRowBackground(Color.cardSurface)
                }
            } header: {
                Text("House Rules")
                    .foregroundStyle(Color.paperSecondary)
            } footer: {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Bids can't total the tricks in a round.")
                        .foregroundStyle(Color.paperSecondary)
                    Text("Warn when tricks entered don't match the cards dealt.")
                        .foregroundStyle(Color.paperSecondary)
                    if AppGame.config.id == "ohHell" {
                        Text("1 up to the max, then back down to 1.")
                            .foregroundStyle(Color.paperSecondary)
                        Text("A missed bid still scores 1 point per trick taken.")
                            .foregroundStyle(Color.paperSecondary)
                    }
                    Text("Rule changes apply to new games. Games in progress keep the rules they started with.")
                        .foregroundStyle(Color.paperSecondary)
                }
            }

            Section {
                Toggle("Full length", isOn: fullLengthBinding)
                    .listRowBackground(Color.cardSurface)
                if !settings.useFullLength {
                    Stepper(
                        "Default rounds: \(settings.customRoundCount ?? 10)",
                        value: customRoundCountBinding,
                        in: 1...20
                    )
                    .listRowBackground(Color.cardSurface)
                }
            } header: {
                Text("Game Length")
                    .foregroundStyle(Color.paperSecondary)
            } footer: {
                Text(AppGame.config.id == "ohHell"
                     ? String(localized: "Full length deals 1 card up to 52 \u{00F7} players, then back down to 1.")
                     : String(localized: "Full length deals 60 \u{00F7} players cards per game."))
                    .foregroundStyle(Color.paperSecondary)
            }

            Section {
                Toggle("Haptics", isOn: $settings.hapticsEnabled)
                    .listRowBackground(Color.cardSurface)
                Picker("Appearance", selection: $settings.appearance) {
                    Text("System").tag(Appearance.system)
                    Text("Light").tag(Appearance.light)
                    Text("Dark").tag(Appearance.dark)
                }
                .listRowBackground(Color.cardSurface)
                Picker("Theme", selection: $settings.appThemeSelection) {
                    ForEach(AppTheme.allCases) { theme in
                        Text(theme.displayName).tag(theme)
                    }
                }
                .onChange(of: settings.appThemeSelection) { _, newValue in
                    ThemeManager.shared.theme = newValue
                    modelContext.saveNow()
                }
                .listRowBackground(Color.cardSurface)
            } header: {
                Text("Feel")
                    .foregroundStyle(Color.paperSecondary)
            } footer: {
                Text("Theme and Appearance combine: pick a color theme, then light or dark within it.")
                    .foregroundStyle(Color.paperSecondary)
            }

            Section {
                // Voice picker removed 2026-07-12: Jessica retired (single
                // voice = no choice to offer). Charlie is the announcer.
                Picker("Style", selection: $settings.announcerStyleSelection) {
                    // The third tier is offered only where the target
                    // ships a pack for it (see `AnnouncerTopTier`).
                    ForEach(AnnouncerStyle.allCases.filter { $0 != .spicy || AppGame.config.allowsSpicyTier }) { style in
                        Text(style.displayName).tag(style)
                    }
                }
                .onChange(of: settings.announcerStyleSelection) { _, _ in modelContext.saveNow() }
                .listRowBackground(Color.cardSurface)
                Button(action: togglePreview) {
                    Label(
                        announcer.isPlaying ? String(localized: "Stop") : String(localized: "Preview Voice"),
                        systemImage: announcer.isPlaying ? "stop.fill" : "speaker.wave.2.fill"
                    )
                }
                .listRowBackground(Color.cardSurface)
            } header: {
                Text("Announcer")
                    .foregroundStyle(Color.paperSecondary)
            } footer: {
                // Says what the third tier is, where there is one, and
                // (outside English) that the clips stay English.
                VStack(alignment: .leading, spacing: 10) {
                    if Self.appIsNotEnglish {
                        Text("The announcer speaks English.")
                            .foregroundStyle(Color.paperSecondary)
                            .accessibilityIdentifier("announcerEnglishNote")
                    }
                    if let topTier = AnnouncerTopTier.bundled {
                        Text(topTier.settingsFootnote)
                            .foregroundStyle(Color.paperSecondary)
                    }
                }
            }

            Section {
                LabeledContent("Version", value: Self.versionString)
                    .listRowBackground(Color.cardSurface)
                Text("Made for family game night")
                    .foregroundStyle(.secondary)
                    .listRowBackground(Color.cardSurface)
            } header: {
                Text("About")
                    .foregroundStyle(Color.paperSecondary)
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(.compact)
        .paperBackground()
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// Toggling "Full length" on clears the custom round count back to nil
    /// (its documented rest state); toggling it off seeds a sensible
    /// default of 10 if nothing was set yet.
    private var fullLengthBinding: Binding<Bool> {
        Binding(
            get: { settings.useFullLength },
            set: { newValue in
                settings.useFullLength = newValue
                if newValue {
                    settings.customRoundCount = nil
                } else if settings.customRoundCount == nil {
                    settings.customRoundCount = 10
                }
            }
        )
    }
}

#Preview {
    NavigationStack {
        SettingsView()
    }
    .tint(.feltGreen)
    .modelContainer(for: [Player.self, Game.self, Round.self, AppSettings.self], inMemory: true)
}
