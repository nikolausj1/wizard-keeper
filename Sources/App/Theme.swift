import SwiftUI
import SwiftData
import UIKit

extension ModelContext {
    /// Explicit save at meaningful commit points (round confirmed, bid
    /// tapped, game created). SwiftData's autosave coalesces lazily and a
    /// force-quit can beat it — game night proved it. Errors are
    /// deliberately swallowed: an in-memory state that briefly outruns disk
    /// is better than interrupting scoring.
    func saveNow() {
        guard hasChanges else { return }
        try? save()
    }
}

/// One themeable color palette: the six semantic colors ("Warm Table"
/// restyle's `paperBase`/`feltGreen`/`terracotta`/`brassGold`/`espressoInk`/
/// `warmDisabled`) plus the page-background grain treatment, bundled so
/// `AppTheme` can vend a complete look in one shot. Each color is built
/// with `ThemePalette.dynamic(light:dark:)`, the same UIColor
/// dynamic-provider pattern the original static `let`s used — so
/// consuming call sites (`Color.paperBase`, `ScreenHeader`,
/// `PrimaryActionButton`, ...) never change; only where the RGB values
/// come from does.
struct ThemePalette {
    let paperBase: Color
    let feltGreen: Color
    let terracotta: Color
    let brassGold: Color
    let espressoInk: Color
    let warmDisabled: Color

    /// Accent for chrome that sits directly on the page background — nav
    /// bar buttons, `ScreenHeader` eyebrows, and the global `.tint`.
    /// Parchment keeps this identical to `feltGreen` (today's look); the
    /// dark-page themes (Card Table, Walnut) swap to brass, because a deep
    /// green control on a felt or walnut page all but vanishes while brass
    /// reads on both the dark page AND white card surfaces.
    let tint: Color

    /// Card/cell surface — List rows, standings cards, entry cells, stat
    /// tiles. Parchment keeps the system grouped-card color (today's
    /// white/dark look); the dark-page themes use parchment-beige cards,
    /// completing Justin's "felt background, beige elsewhere" ask: paper
    /// cards lying on a felt or walnut table.
    let cardSurface: Color

    /// Forced color scheme for the navigation bar, or `nil` to follow the
    /// system. UIKit draws `navigationTitle` text in its own label color —
    /// black in light mode — which is illegible on the dark-page themes'
    /// felt/walnut, so those force `.dark` nav chrome (white titles) in
    /// both appearances.
    let navBarScheme: ColorScheme?

    /// `PrimaryActionButton` fill + label. Parchment: felt green / white
    /// (unchanged). Card Table: cream / deep felt — a dark-green button
    /// disappears against the felt page, and cream both pops and is the
    /// "beige elsewhere". Walnut: the lightened felt green / white, which
    /// holds contrast on the wood.
    let ctaFill: Color
    let ctaText: Color

    /// Opacity of the tiled paper-grain texture in light mode (see
    /// `PaperBackground`). Ignored when `showGrain` is `false`.
    let grainOpacity: Double

    /// Whether `PaperBackground` should draw the grain texture at all —
    /// off for a felt page background (Card Table) where a paper texture
    /// reads wrong; on (at a theme-appropriate opacity) for Parchment and
    /// Walnut.
    let showGrain: Bool
}

extension ThemePalette {
    /// Builds a `Color` that resolves to `light` in light mode and `dark`
    /// in dark mode — component tuples are `(red, green, blue)` in the
    /// 0...1 range, matching `UIColor(red:green:blue:alpha:)`.
    fileprivate static func dynamic(
        light: (Double, Double, Double),
        dark: (Double, Double, Double)
    ) -> Color {
        Color(uiColor: UIColor { trait in
            trait.userInterfaceStyle == .dark
                ? UIColor(red: dark.0, green: dark.1, blue: dark.2, alpha: 1)
                : UIColor(red: light.0, green: light.1, blue: light.2, alpha: 1)
        })
    }

    /// The original "Warm Table" palette — parchment page, felt-green
    /// accent. Default theme; values unchanged from the pre-theming
    /// static `let`s. Light mode is a rich parchment (#EFE6D3, matching
    /// `_review/restyle-E-warm-table.html`'s `--screen-bg`); dark mode is
    /// the "den at night" warmed background (#1E1915).
    static let parchment = ThemePalette(
        paperBase: dynamic(light: (0.937, 0.902, 0.827), dark: (0.118, 0.098, 0.082)),
        feltGreen: dynamic(light: (0.184, 0.365, 0.275), dark: (0.243, 0.478, 0.361)),
        terracotta: dynamic(light: (0.682, 0.290, 0.173), dark: (0.788, 0.435, 0.290)),
        brassGold: dynamic(light: (0.627, 0.447, 0.118), dark: (0.788, 0.627, 0.325)),
        espressoInk: dynamic(light: (0.169, 0.129, 0.094), dark: (0.929, 0.894, 0.831)),
        warmDisabled: dynamic(light: (0.867, 0.827, 0.753), dark: (0.227, 0.196, 0.165)),
        tint: dynamic(light: (0.184, 0.365, 0.275), dark: (0.243, 0.478, 0.361)),
        cardSurface: Color(uiColor: .secondarySystemGroupedBackground),
        navBarScheme: nil,
        ctaFill: dynamic(light: (0.184, 0.365, 0.275), dark: (0.243, 0.478, 0.361)),
        ctaText: .white,
        grainOpacity: 0.045,
        showGrain: true
    )

    /// Felt-table look: the page background swaps to felt green — Justin's
    /// "what would it look like with the felt green as the background and
    /// the beige somewhere else" ask (#2F5D46 light, deep felt #22352B at
    /// night). `espressoInk` flips to cream (#F2EAD8/#EFE6D3) so titles
    /// rendered on that felt page stay legible in both modes, the
    /// interactive green deepens to a forest tone that still contrasts on
    /// white system cards, and the paper grain is switched off since it
    /// only suits an actual paper background.
    static let cardTable = ThemePalette(
        paperBase: dynamic(light: (0.184, 0.365, 0.275), dark: (0.133, 0.208, 0.169)),
        feltGreen: dynamic(light: (0.122, 0.271, 0.204), dark: (0.306, 0.557, 0.424)),
        terracotta: dynamic(light: (0.788, 0.435, 0.290), dark: (0.851, 0.545, 0.412)),
        brassGold: dynamic(light: (0.788, 0.627, 0.325), dark: (0.831, 0.690, 0.416)),
        espressoInk: dynamic(light: (0.949, 0.918, 0.847), dark: (0.937, 0.902, 0.827)),
        warmDisabled: dynamic(light: (0.278, 0.420, 0.349), dark: (0.165, 0.247, 0.200)),
        tint: dynamic(light: (0.788, 0.627, 0.325), dark: (0.831, 0.690, 0.416)),
        cardSurface: dynamic(light: (0.957, 0.925, 0.863), dark: (0.149, 0.247, 0.196)),
        navBarScheme: .dark,
        ctaFill: dynamic(light: (0.937, 0.902, 0.827), dark: (0.890, 0.847, 0.761)),
        ctaText: dynamic(light: (0.122, 0.271, 0.204), dark: (0.122, 0.239, 0.184)),
        grainOpacity: 0,
        showGrain: false
    )

    /// Warm wood look: a deep walnut page background (#4A3A28 — light mode
    /// is intentionally deep-toned, #241C12 at night), cream ink
    /// (#F2E8D5/#EDE4D4) for legibility against the wood in both modes,
    /// and a slightly stronger wood-grain-ish texture (0.06 vs.
    /// Parchment's 0.045) using the same tile.
    static let walnut = ThemePalette(
        paperBase: dynamic(light: (0.290, 0.227, 0.157), dark: (0.141, 0.110, 0.071)),
        feltGreen: dynamic(light: (0.243, 0.478, 0.361), dark: (0.243, 0.478, 0.361)),
        terracotta: dynamic(light: (0.851, 0.545, 0.412), dark: (0.851, 0.545, 0.412)),
        brassGold: dynamic(light: (0.831, 0.690, 0.416), dark: (0.831, 0.690, 0.416)),
        espressoInk: dynamic(light: (0.949, 0.910, 0.835), dark: (0.929, 0.894, 0.831)),
        warmDisabled: dynamic(light: (0.369, 0.298, 0.212), dark: (0.208, 0.157, 0.102)),
        tint: dynamic(light: (0.831, 0.690, 0.416), dark: (0.831, 0.690, 0.416)),
        cardSurface: dynamic(light: (0.949, 0.910, 0.835), dark: (0.196, 0.157, 0.102)),
        navBarScheme: .dark,
        ctaFill: dynamic(light: (0.243, 0.478, 0.361), dark: (0.243, 0.478, 0.361)),
        ctaText: .white,
        grainOpacity: 0.06,
        showGrain: true
    )
}

/// Selectable app-wide color theme. Persisted as `AppSettings.appTheme`
/// (raw `Int`, matching this enum's `rawValue`) and applied globally by
/// `ThemeManager`; picked from `SettingsView`'s "Theme" row.
enum AppTheme: Int, CaseIterable, Identifiable {
    case parchment = 1
    case cardTable = 2
    case walnut = 3

    var id: Int { rawValue }

    var displayName: String {
        switch self {
        case .parchment: return String(localized: "Parchment")
        case .cardTable: return String(localized: "Card Table")
        case .walnut: return String(localized: "Walnut")
        }
    }

    var palette: ThemePalette {
        switch self {
        case .parchment: return .parchment
        case .cardTable: return .cardTable
        case .walnut: return .walnut
        }
    }
}

/// The two looks the app offers (Justin's screen review, 2026-12-10): Card
/// Table, the green felt, is the default, and Dark is the only other
/// choice. A look fixes BOTH the palette and the light/dark scheme, so the
/// app no longer follows the phone's own appearance setting:
///   - `.cardTable` is `AppTheme.cardTable` drawn in its light scheme.
///   - `.dark` is `AppTheme.parchment` drawn in its dark scheme (the warm
///     near-black the dark-mode screenshots showed).
/// Persisted through `AppSettings.appearance` (`.dark` means Dark, anything
/// else means Card Table), so no stored property was added or removed and
/// existing stores open unchanged. `AppSettings.appTheme` is still stored
/// but no longer read. Parchment's light scheme and Walnut are retired from
/// the interface; their palettes stay in `ThemePalette`.
enum AppLook: String, CaseIterable, Identifiable {
    case cardTable
    case dark

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .cardTable: return String(localized: "Card Table")
        case .dark: return String(localized: "Dark")
        }
    }

    var theme: AppTheme { self == .dark ? .parchment : .cardTable }

    var colorScheme: ColorScheme { self == .dark ? .dark : .light }
}

/// Live-observed holder for the app's active `AppTheme`. The `Color`
/// statics below (`.paperBase`, `.feltGreen`, `.terracotta`, `.brassGold`,
/// `.espressoInk`, `.warmDisabled`) read `ThemeManager.shared.theme
/// .palette` each time they're evaluated, so a theme switch only shows up
/// once something re-renders — `RootView` applies `.id(themeManager
/// .theme)` to its root content to force that full re-render on change.
/// `RootView` also loads the persisted theme (`AppSettings.appTheme`) into
/// this singleton at startup.
final class ThemeManager: ObservableObject {
    static let shared = ThemeManager()

    @Published var theme: AppTheme = AppLook.cardTable.theme

    private init() {}
}

/// The six semantic colors from the "Warm Table" restyle, now sourced from
/// the active `ThemeManager.shared.theme.palette` (see `ThemePalette`)
/// instead of fixed values — consuming views read `Color.paperBase` etc.
/// exactly as before; only the theme engine underneath changed.
extension Color {
    static var paperBase: Color { ThemeManager.shared.theme.palette.paperBase }
    static var feltGreen: Color { ThemeManager.shared.theme.palette.feltGreen }
    static var terracotta: Color { ThemeManager.shared.theme.palette.terracotta }
    static var brassGold: Color { ThemeManager.shared.theme.palette.brassGold }
    static var espressoInk: Color { ThemeManager.shared.theme.palette.espressoInk }
    static var warmDisabled: Color { ThemeManager.shared.theme.palette.warmDisabled }
    static var appTint: Color { ThemeManager.shared.theme.palette.tint }
    static var cardSurface: Color { ThemeManager.shared.theme.palette.cardSurface }
    static var ctaFill: Color { ThemeManager.shared.theme.palette.ctaFill }
    static var ctaText: Color { ThemeManager.shared.theme.palette.ctaText }

    /// Muted text that sits DIRECTLY on the page background (List section
    /// headers, panel labels, helper captions under the bottom CTA).
    /// System `.secondary` stays gray regardless of theme and disappears
    /// against the dark felt/walnut pages, so page-level muted text uses
    /// this espresso-derived tone instead — it tracks each theme's ink and
    /// reads on every page color. Text inside cards keeps `.secondary`.
    static var paperSecondary: Color { espressoInk.opacity(0.72) }
}

/// The selected `AppLook`, read from and written to `AppSettings
/// .appearance`: `.dark` is Dark, and `.system` or `.light` (every store
/// from before the two-look change, unless it was set to dark) is Card
/// Table. Defined here (App layer) rather than in `Models/AppSettings.swift`
/// so the Models layer never has to import an App-layer enum.
extension AppSettings {
    var look: AppLook {
        get { appearance == .dark ? .dark : .cardTable }
        set { appearance = newValue == .dark ? .dark : .light }
    }
}

/// The full page-background treatment: `paperBase` plus, in light mode
/// only, the active theme's tiled paper-grain texture (opacity from
/// `ThemePalette.grainOpacity`, multiply blend) over it — skipped entirely
/// when the active theme's `showGrain` is `false` (Card Table's felt
/// background). Dark mode renders as a flat `paperBase` fill only. Never
/// touches cards, rows, chips, or type — see `View.paperBackground()`.
struct PaperBackground: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject private var themeManager = ThemeManager.shared

    var body: some View {
        let palette = themeManager.theme.palette
        ZStack {
            Color.paperBase
            if colorScheme == .light && palette.showGrain {
                Image("PaperGrain")
                    .resizable(resizingMode: .tile)
                    .opacity(palette.grainOpacity)
                    .blendMode(.multiply)
                    .allowsHitTesting(false)
            }
        }
        .ignoresSafeArea()
    }
}

extension View {
    /// Soft warm-brown drop shadow for custom-drawn (non-List) cards in the
    /// "Warm Table" restyle — `FinalResultsView` result rows, `PlayerProfile`
    /// StatCards, and `ScorepadGridView`'s iPad standings panel. List
    /// (insetGrouped) rows can't easily take a custom shadow and are left
    /// alone; the parchment background carries the warmth for those.
    func warmCardShadow() -> some View {
        self.shadow(color: Color(red: 0.24, green: 0.16, blue: 0.08).opacity(0.12), radius: 8, x: 0, y: 3)
    }
}

extension View {
    /// Applies the shared paper-whisper page background: hides the default
    /// List/Form scroll background so `PaperBackground` shows through
    /// instead. Apply to the outermost List/ScrollView of a screen only —
    /// never to individual cards, rows, or sheets.
    func paperBackground() -> some View {
        self
            .scrollContentBackground(.hidden)
            .background(PaperBackground())
            .themedNavBar()
    }

    /// See `NavBarStyle`. Applied by `paperBackground()` and by `RootView`.
    func themedNavBar() -> some View {
        background(NavBarStyle(style: ThemeManager.shared.theme.palette.navBarScheme == .dark ? .dark : .unspecified))
    }
}

/// Sets the navigation bar's own light or dark style from the active theme.
/// On the dark-page themes (Card Table) the system drew the bar's glass
/// button containers for a light screen: pale mint capsules on the felt,
/// which pulled the eye away from the page (Justin's screen review,
/// 2026-12-11). `toolbarColorScheme(.dark)` and a visible bar background do
/// not change those containers; forcing the bar itself dark does, and they
/// become the same quiet glass the Dark look has. One bar serves every
/// screen of a navigation stack, so `RootView` covers the main stack and
/// `paperBackground()` covers each sheet's own stack.
struct NavBarStyle: UIViewControllerRepresentable {
    let style: UIUserInterfaceStyle

    func makeUIViewController(context: Context) -> Probe { Probe() }

    func updateUIViewController(_ controller: Probe, context: Context) {
        controller.style = style
        controller.apply()
    }

    final class Probe: UIViewController {
        var style: UIUserInterfaceStyle = .unspecified

        override func viewWillAppear(_ animated: Bool) {
            super.viewWillAppear(animated)
            apply()
        }

        override func didMove(toParent parent: UIViewController?) {
            super.didMove(toParent: parent)
            apply()
        }

        func apply() {
            navigationController?.navigationBar.overrideUserInterfaceStyle = style
        }
    }
}

/// Ink for icons and labels on the navigation bar's glass buttons. The bar
/// is drawn dark in both looks (see `NavBarStyle`), so the app tint (brass)
/// reads on it and is left alone; `fallback` is for a label that needs its
/// own color (the labeled back button uses the page ink).
private struct ToolbarInk: ViewModifier {
    let fallback: Color?

    func body(content: Content) -> some View {
        if let fallback {
            content.foregroundStyle(fallback)
        } else {
            content
        }
    }
}

extension View {
    /// See `ToolbarInk`. Pass `fallback` where the view already sets its own
    /// foreground color (the labeled back button, the format button).
    func toolbarInk(fallback: Color? = nil) -> some View {
        modifier(ToolbarInk(fallback: fallback))
    }
}

/// Quick Card Table / Dark toggle for the scoreboard toolbar: Dark saves
/// battery on OLED phones during long game nights. Writes through to the
/// persisted `AppSettings.look` (which `RootView` applies globally), so the
/// choice sticks and the Settings picker stays in sync.
struct AppearanceToggleButton: View {
    // Observes the theme so this leaf re-renders on a live theme
    // switch — SwiftUI's diffing would otherwise skip it when its
    // stored inputs are unchanged, leaving stale palette colors.
    @ObservedObject private var themeManager = ThemeManager.shared
    @Environment(\.modelContext) private var modelContext
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Button(action: toggle) {
            Image(systemName: colorScheme == .dark ? "sun.max.fill" : "moon.fill")
                .toolbarInk()
        }
        .accessibilityLabel(colorScheme == .dark
            ? String(localized: "Switch to Card Table theme")
            : String(localized: "Switch to Dark theme"))
    }

    private func toggle() {
        guard let settings = try? AppSettings.fetchOrCreate(in: modelContext) else { return }
        let next: AppLook = colorScheme == .dark ? .cardTable : .dark
        settings.look = next
        // Same transaction as the scheme change, so no frame is drawn with
        // one look's palette in the other look's scheme.
        ThemeManager.shared.theme = next.theme
        modelContext.saveNow()
    }
}

/// Fixed 12-color palette for player avatars/rows, indexed by `Player.colorId`
/// (and `Participant.colorIdSnapshot`). All entries are system colors so
/// dark mode adapts automatically — never hardcode hex here.
enum PlayerPalette {
    private static let colors: [Color] = [
        .indigo, .teal, .orange, .pink, .purple, .blue, .green, .brown,
        // Added for big tables; append only, saved players store the index.
        .gray, .mint, .red, .cyan,
    ]

    /// Total number of distinct colors available in the palette.
    static var count: Int { colors.count }

    /// Spoken name for a swatch (VoiceOver in the color picker).
    static func name(_ id: Int) -> String {
        let names = [
            String(localized: "Indigo"), String(localized: "Teal"), String(localized: "Orange"),
            String(localized: "Pink"), String(localized: "Purple"), String(localized: "Blue"),
            String(localized: "Green"), String(localized: "Brown"), String(localized: "Gray"),
            String(localized: "Mint"), String(localized: "Red"), String(localized: "Cyan"),
        ]
        return names[((id % names.count) + names.count) % names.count]
    }

    /// The color for a given `colorId`. Out-of-range ids wrap rather than
    /// crash, since ids are plain, unchecked `Int`s in the persistence layer.
    static func color(_ id: Int) -> Color {
        colors[((id % colors.count) + colors.count) % colors.count]
    }
}

/// Shared score-formatting helpers matching the Apple Native mockup: round
/// and total deltas render as "+40" / "−20" with a true minus sign (never a
/// hyphen), and always carry an explicit sign.
enum ScoreFormat {
    static func delta(_ value: Int) -> String {
        value >= 0 ? "+\(value.formatted(.number.grouping(.never)))" : "\u{2212}\(abs(value).formatted(.number.grouping(.never)))"
    }

    /// Plain score (no explicit plus), but negatives still use the true
    /// minus sign — "−10", never "-10".
    static func score(_ value: Int) -> String {
        value < 0 ? "\u{2212}\(abs(value).formatted(.number.grouping(.never)))" : value.formatted(.number.grouping(.never))
    }
}

/// Shared navbar-header block matching the Apple Native mockup's `.navbar`:
/// an optional indigo eyebrow line, a 32pt heavy large title, and an
/// optional 14.5pt secondary subtitle. iOS 17 has no `navigationSubtitle`,
/// so screens pair this with an empty `.navigationTitle("")` and
/// `.navigationBarTitleDisplayMode(.inline)`, and render this block as
/// ordinary scrolling content (e.g. the first row of a `List`) so it
/// scrolls away like a system large title rather than floating in a
/// safe-area inset.
struct ScreenHeader: View {
    // Observes the theme so this leaf re-renders on a live theme
    // switch — SwiftUI's diffing would otherwise skip it when its
    // stored inputs are unchanged, leaving stale palette colors.
    @ObservedObject private var themeManager = ThemeManager.shared
    var eyebrow: String?
    var title: String
    var subtitle: String?
    var titleSize: CGFloat = 32

    // `titleSize` is a caller-supplied base (32 by default, 34 on the iPad
    // scorepad panes) — scaled via the multiply trick rather than a direct
    // `@ScaledMetric` so any base value tracks Dynamic Type identically.
    @ScaledMetric(relativeTo: .largeTitle) private var titleScale: CGFloat = 100
    @ScaledMetric(relativeTo: .subheadline) private var eyebrowSize: CGFloat = 14
    @ScaledMetric(relativeTo: .subheadline) private var subtitleSize: CGFloat = 15.5

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            if let eyebrow {
                Text(eyebrow)
                    .font(.system(size: eyebrowSize, weight: .semibold))
                    .foregroundStyle(Color.appTint)
            }
            Text(title)
                .font(.system(size: titleSize * titleScale / 100, weight: .heavy))
                .foregroundStyle(Color.espressoInk)
            if let subtitle {
                Text(subtitle)
                    .font(.system(size: subtitleSize, weight: .medium))
                    .foregroundStyle(Color.paperSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 4)
        // 4pt (not 2) top/bottom: rounded letterforms (R, D, O, C…) draw
        // with a slight optical overshoot past their cap-height/baseline,
        // and this block sits inside a zero-inset List row (see call
        // sites' `.listRowInsets(EdgeInsets())`). With only 2pt of
        // clearance the row's tight clip bounds sliced off that overshoot
        // on the very first/last line — reported as the eyebrow's "R" and
        // a trailing subtitle's "D" getting clipped at a corner. 4pt gives
        // the overshoot room without visibly changing the block's rhythm.
        .padding(.top, 4)
        .padding(.bottom, 4)
    }
}

/// Full-width 50pt CTA button matching the mockup's `.btn`: indigo fill,
/// 14pt corner radius, 17pt bold white label. `isDisabled` maps to the
/// mockup's `.btn.disabled`: a warm `Color.warmDisabled` fill (see its doc
/// comment) with tertiary-label text, and disables interaction.
struct PrimaryActionButton: View {
    var title: String
    var isDisabled: Bool = false
    var action: () -> Void

    @ScaledMetric(relativeTo: .body) private var titleSize: CGFloat = 17
    @ObservedObject private var themeManager = ThemeManager.shared

    /// Disabled label color. The system tertiary label is dark on dark green
    /// (about 1.2:1) on Card Table and Walnut, so those themes use their
    /// cream ink at 75% (about 3.6:1 or better); Parchment is unchanged.
    private var disabledText: Color {
        themeManager.theme.palette.navBarScheme == .dark
            ? Color.espressoInk.opacity(0.75)
            : Color(.tertiaryLabel)
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: titleSize, weight: .bold))
                .frame(maxWidth: .infinity)
                .frame(height: 50)
        }
        .foregroundStyle(isDisabled ? disabledText : Color.ctaText)
        .background(isDisabled ? Color.warmDisabled : Color.ctaFill)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .disabled(isDisabled)
    }
}

/// Full-width 50pt hero CTA for the Trends section's single table-wide
/// broadcast, shared by `GameView` (iPhone) and `ScorepadGridView` (iPad) so
/// both platforms get an identical hero treatment: brassGold fill (distinct
/// from `PrimaryActionButton`'s feltGreen Enter Round CTA), 14pt corner
/// radius, white bold label with a speaker/stop icon. While idle, a gentle
/// repeating "breathing" glow (brassGold shadow opacity 0.25→0.6 plus a
/// hair of scale, 1.0→1.02) nudges the dealer to press it — subtle and
/// classy, not a strobe. The pulse stops the instant playback starts and
/// never runs at all when Reduce Motion is on.
struct AnnounceHeroButton: View {
    // Observes the theme so this leaf re-renders on a live theme
    // switch — SwiftUI's diffing would otherwise skip it when its
    // stored inputs are unchanged, leaving stale palette colors.
    @ObservedObject private var themeManager = ThemeManager.shared
    var isPlaying: Bool
    /// The round the commentary covers — the LAST COMPLETED round (the
    /// broadcast recaps what just happened). Pass 0 before any round has
    /// been completed; the label then drops the number (pregame call).
    var roundNumber: Int = 0
    /// Replaces the idle label outright (Final Results' "Hear the Final
    /// Word").
    var idleTitleOverride: String? = nil
    var action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulseUp = false
    @ScaledMetric(relativeTo: .body) private var titleSize: CGFloat = 17

    /// Only breathe while idle and only when the system isn't asking for
    /// reduced motion.
    private var pulsing: Bool { !isPlaying && !reduceMotion }

    private var idleTitle: String {
        if let idleTitleOverride { return idleTitleOverride }
        return roundNumber > 0
            ? String(localized: "Play Round \(roundNumber) Commentary")
            : String(localized: "Play Commentary")
    }

    var body: some View {
        Button(action: action) {
            Label(
                isPlaying ? String(localized: "Stop") : idleTitle,
                systemImage: isPlaying ? "stop.fill" : "speaker.wave.2.fill"
            )
            .font(.system(size: titleSize, weight: .bold))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity)
            .frame(height: 50)
        }
        .foregroundStyle(.white)
        .background(Color.brassGold)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .shadow(
            color: Color.brassGold.opacity(pulsing ? (pulseUp ? 0.6 : 0.25) : 0),
            radius: pulsing && pulseUp ? 16 : 6
        )
        .scaleEffect(pulsing && pulseUp ? 1.02 : 1.0)
        .onAppear { syncPulse() }
        .onChange(of: pulsing) { _, _ in syncPulse() }
    }

    /// Starts (or stops) the repeating breathing animation to match
    /// `pulsing`'s current value — called on appear and whenever `isPlaying`
    /// or Reduce Motion flips.
    private func syncPulse() {
        if pulsing {
            withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) {
                pulseUp = true
            }
        } else {
            withAnimation(.easeInOut(duration: 0.25)) {
                pulseUp = false
            }
        }
    }
}

/// Shared bid/tricks stepper: the numeric value sits left of a single pill
/// (8pt corner radius, tinted background) split into a minus button, a
/// hairline divider, and a plus button. The pill's visual footprint never
/// changes size: buttons at the range bounds simply fade rather than
/// shrinking or hiding the control, while each button's tap target is a
/// full 44pt square.
///
/// An entry that has not been answered yet is `dimmed`: the value shows as
/// a faded number in a dashed slot. When `onConfirmDimmed` is set, that
/// slot is itself a button, so recording a zero is one obvious tap on the
/// 0 (minus still works too). Once answered the slot outline goes away and
/// the number turns solid.
struct SegmentedStepper: View {
    // Observes the theme so this leaf re-renders on a live theme
    // switch: SwiftUI's diffing would otherwise skip it when its
    // stored inputs are unchanged, leaving stale palette colors.
    @ObservedObject private var themeManager = ThemeManager.shared
    var displayValue: Int
    var dimmed: Bool = false
    var minusEnabled: Bool
    var plusEnabled: Bool
    var onMinus: () -> Void
    var onPlus: () -> Void
    /// Commits the dimmed value as shown (in practice: zero).
    var onConfirmDimmed: (() -> Void)? = nil
    /// What this stepper edits, for VoiceOver ("Kelly's bid").
    var subject: String = ""

    // The value is the "big number" of the stepper: scale it with Dynamic
    // Type; the slot, the pill, and the 44pt tap targets stay fixed.
    @ScaledMetric(relativeTo: .largeTitle) private var valueSize: CGFloat = 26

    var body: some View {
        // 44pt slot + 4pt gap: the same overall width as the stepper had
        // before the slot became a tap target, so tight rows (Enter Tricks
        // at six players) keep fitting on one line.
        HStack(spacing: 4) {
            valueSlot

            HStack(spacing: 0) {
                stepButton(systemName: "minus", enabled: minusEnabled, action: onMinus)
                    .accessibilityLabel(subject.isEmpty ? String(localized: "Lower") : String(localized: "Lower \(subject)"))
                Rectangle()
                    .fill(Color.feltGreen.opacity(0.28))
                    .frame(width: 1, height: 36)
                stepButton(systemName: "plus", enabled: plusEnabled, action: onPlus)
                    .accessibilityLabel(subject.isEmpty ? String(localized: "Raise") : String(localized: "Raise \(subject)"))
            }
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.feltGreen.opacity(0.12))
                    .frame(height: 36)
            )
        }
    }

    private var valueText: some View {
        Text("\(displayValue)")
            .font(.system(size: valueSize, weight: .heavy))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .foregroundStyle(dimmed ? Color(.tertiaryLabel) : .primary)
            .frame(width: 44, height: 44)
    }

    @ViewBuilder
    private var valueSlot: some View {
        if dimmed, let onConfirmDimmed {
            Button(action: onConfirmDimmed) {
                valueText
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .strokeBorder(
                                Color.feltGreen.opacity(0.45),
                                style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])
                            )
                            .frame(width: 38, height: 38)
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(subject.isEmpty
                ? String(localized: "Set to \(displayValue)")
                : String(localized: "Set \(subject) to \(displayValue)"))
            .accessibilityIdentifier("confirmDimmedValue")
        } else {
            valueText
                .accessibilityLabel(subject.isEmpty
                    ? "\(displayValue)"
                    : String(localized: "\(subject): \(displayValue)"))
        }
    }

    private func stepButton(systemName: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            // The frame + contentShape live INSIDE the button label so the
            // full 44×44 area is genuinely tappable: applied outside the
            // Button they'd only pad layout, not the hit target.
            Image(systemName: systemName)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Color.feltGreen)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .opacity(enabled ? 1 : 0.35)
        .disabled(!enabled)
        .buttonStyle(.plain)
    }
}

/// Reads `AppSettings.hapticsEnabled` once so `.sensoryFeedback` call sites
/// can gate on it without threading a live binding through every view.
/// Pair the result with the closure-based `.sensoryFeedback(trigger:_:)`
/// overload — `{ _, _ in isEnabled ? .success : nil }` — since returning
/// `nil` from that closure is how the API suppresses playback.
enum HapticsGate {
    static func isEnabled(in context: ModelContext) -> Bool {
        (try? AppSettings.fetchOrCreate(in: context))?.hapticsEnabled ?? true
    }
}

/// Small pill tag marking the dealer's row, matching the mockup's compact
/// metadata-badge treatment: 11pt bold secondary text on a systemGray5
/// capsule. Only ever shown when `RulesSnapshot.dealerRotationEnabled`.
struct DealerTag: View {
    // Observes the theme so this leaf re-renders on a live theme
    // switch — SwiftUI's diffing would otherwise skip it when its
    // stored inputs are unchanged, leaving stale palette colors.
    @ObservedObject private var themeManager = ThemeManager.shared
    @ScaledMetric(relativeTo: .caption) private var textSize: CGFloat = 11

    var body: some View {
        Text("DEALER")
            .font(.system(size: textSize, weight: .bold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Color(.systemGray5))
            .clipShape(Capsule())
    }
}

/// One ranked row in the standings: shared between `GameView`'s iPhone
/// standings list and `ScorepadGridView`'s iPad standings panel so both
/// panes always agree on ranks, leaders, and "X behind" math.
struct GameStanding: Identifiable {
    let id: UUID
    let rank: Int
    let name: String
    let total: Int
    let delta: Int?
    let isLeader: Bool
}

extension GameStanding {
    /// One VoiceOver sentence for a standings row (iPhone list and iPad
    /// panel share it): place, name, points, the story line under the name,
    /// and the last hand's change.
    func spokenSummary(subtext: String?) -> String {
        var parts = [[String(localized: "Place \(rank)"), name, Count.points(total)].joined(separator: ", ")]
        if let subtext { parts.append(subtext) }
        if let delta {
            parts.append(String(localized: "Last hand \(ScoreFormat.delta(delta))"))
        }
        return parts.joined(separator: ". ")
    }
}

/// Derives `GameStanding` rows for a `Game`: ranks via
/// `WizardEngine.placements`, leader(s) via `WizardEngine.winners` (seeded
/// only once at least one round has completed, so an all-zero opening board
/// shows no star), and each player's delta from the last *completed* round.
/// Swift's sort isn't guaranteed stable, so ties break by seating order
/// explicitly — tied players never jump around between rounds.
enum StandingsCalculator {
    static func standings(for game: Game) -> [GameStanding] {
        let participants = game.participants
        let totals = participants.map { game.runningTotal(for: $0.playerId) }
        let ranks = WizardEngine.placements(totals: totals)
        let lastCompletedRound = game.orderedRounds.last { $0.phase == .complete }
        let leaders = lastCompletedRound == nil ? [] : Set(WizardEngine.winners(totals: totals))

        return participants.enumerated().map { index, participant in
            (seat: index, standing: GameStanding(
                id: participant.playerId,
                rank: ranks[index],
                name: participant.displayNameSnapshot,
                total: totals[index],
                delta: lastCompletedRound?.score(for: participant.playerId),
                isLeader: leaders.contains(index)
            ))
        }
        .sorted { ($0.standing.rank, $0.seat) < ($1.standing.rank, $1.seat) }
        .map(\.standing)
    }
}

/// Holds the device screen awake while any game-night screen is on top —
/// the device sits on the table as the shared scoreboard, and the Enter
/// Tricks screen stays open for whole hands without a touch. Reference
/// counted so nav pushes (RoundEntryView appearing over GameView, in
/// either appear/disappear order) can overlap without dropping the wake
/// lock; the idle timer is restored the moment no counted screen remains.
enum ScreenWake {
    private static var activeScreens = 0

    static func acquire() {
        activeScreens += 1
        UIApplication.shared.isIdleTimerDisabled = true
    }

    static func release() {
        activeScreens = max(0, activeScreens - 1)
        if activeScreens == 0 {
            UIApplication.shared.isIdleTimerDisabled = false
        }
    }
}

extension View {
    /// Keeps the screen awake while this view is on screen (see `ScreenWake`).
    func keepsScreenAwake() -> some View {
        onAppear { ScreenWake.acquire() }
            .onDisappear { ScreenWake.release() }
    }
}
