import SwiftUI
import SwiftData

@main
struct WizardKeeperApp: App {
    private let modelContainer: ModelContainer

    init() {
        let arguments = Self.launchArguments
        let isDemoMidGame = arguments.contains("-demoMidGame")
        let isDemoFinal = arguments.contains("-demoFinal")
        let isDemoHistory = arguments.contains("-demoHistory")
        let isDemoFreshGame = arguments.contains("-demoFreshGame")
        let uiScreen = Self.launchArgumentValue("-uiScreen", in: arguments)
        let isDemo = isDemoMidGame || isDemoFinal || isDemoHistory || isDemoFreshGame || uiScreen != nil

        // Any demo/screenshot launch arg forces an in-memory store so seeded
        // data never pollutes real on-device storage.
        let schema = Schema([Player.self, Game.self, Round.self, AppSettings.self])
        let configuration = ModelConfiguration(isStoredInMemoryOnly: isDemo)

        modelContainer = Self.makeContainer(schema: schema, configuration: configuration, isDemo: isDemo)

        // Seed the color theme BEFORE the first frame renders: a theme
        // applied later (RootView.onAppear) repaints via observation, but
        // the very first frame would flash the default palette and List
        // row backgrounds have been seen to miss that repaint. Launch-arg
        // override first (sim screenshots), then the persisted setting.
        if let arg = Self.launchArgumentValue("-uiTheme", in: arguments) {
            switch arg {
            case "parchment": ThemeManager.shared.theme = .parchment
            case "cardTable": ThemeManager.shared.theme = .cardTable
            case "walnut": ThemeManager.shared.theme = .walnut
            default: break
            }
        } else if !isDemo,
                  let settings = try? modelContainer.mainContext.fetch(FetchDescriptor<AppSettings>()).first,
                  let theme = AppTheme(rawValue: settings.appTheme) {
            ThemeManager.shared.theme = theme
        }

        if isDemo {
            let context = ModelContext(modelContainer)
            if isDemoFinal {
                DemoData.seedFinal(in: context)
            } else if isDemoMidGame {
                DemoData.seedMidGame(in: context)
            } else if isDemoHistory {
                DemoData.seedHistory(in: context)
            } else if isDemoFreshGame {
                DemoData.seedFreshGame(in: context)
            } else if uiScreen == "newGame" || uiScreen == "newGameSeated" {
                DemoData.seedPlayersOnly(in: context)
            }
            if uiScreen == "results" {
                DemoData.seedRound8AwaitingTricks(in: context)
            }
            try? context.save()
        }
    }

    /// Set when the saved store could not be opened and the app started
    /// fresh (old files kept in a backup folder). `RootView` shows a
    /// one-time alert for it.
    static var didRecoverFromStoreFailure = false

    /// Opens the store. If the real (non-demo) store cannot be opened, moves
    /// its files into a timestamped backup folder beside them (nothing is
    /// deleted) and retries fresh; if that also fails, falls back to an
    /// in-memory store so the app still launches.
    private static func makeContainer(schema: Schema, configuration: ModelConfiguration, isDemo: Bool) -> ModelContainer {
        do {
            return try ModelContainer(for: schema, configurations: [configuration])
        } catch {
            if isDemo {
                fatalError("Failed to create demo ModelContainer: \(error)")
            }
            print("Store open failed, recovering: \(error)")
        }

        didRecoverFromStoreFailure = true
        backUpStoreFiles(at: configuration.url)
        if let fresh = try? ModelContainer(for: schema, configurations: [ModelConfiguration(url: configuration.url)]) {
            return fresh
        }
        do {
            return try ModelContainer(for: schema, configurations: [ModelConfiguration(isStoredInMemoryOnly: true)])
        } catch {
            fatalError("Failed to create in-memory ModelContainer: \(error)")
        }
    }

    /// Moves the store plus its `-wal` and `-shm` siblings into a new
    /// `Backup-<timestamp>` folder next to them.
    private static func backUpStoreFiles(at storeURL: URL) {
        let fileManager = FileManager.default
        let directory = storeURL.deletingLastPathComponent()
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let backup = directory.appendingPathComponent("Backup-\(formatter.string(from: Date()))", isDirectory: true)
        try? fileManager.createDirectory(at: backup, withIntermediateDirectories: true)
        for suffix in ["", "-wal", "-shm"] {
            let source = URL(fileURLWithPath: storeURL.path + suffix)
            guard fileManager.fileExists(atPath: source.path) else { continue }
            try? fileManager.moveItem(at: source, to: backup.appendingPathComponent(source.lastPathComponent))
        }
    }

    /// The launch arguments every demo / verification hook (`-demo*`,
    /// `-uiScreen`, `-uiTheme`, `-announcerTest`, `-announcerStyle`,
    /// `-announcerNames`, `-recapDump`) reads. Debug builds return the real
    /// process arguments; Release builds return an empty list, so none of
    /// those hooks (and therefore the in-memory demo store) can ever fire in
    /// a shipping build. Always read arguments through this, never through
    /// `ProcessInfo` directly.
    static var launchArguments: [String] {
        #if DEBUG
        return ProcessInfo.processInfo.arguments
        #else
        return []
        #endif
    }

    /// Reads the value following a launch-argument flag, e.g.
    /// `-uiScreen game` → "game".
    static func launchArgumentValue(_ flag: String, in arguments: [String]) -> String? {
        guard let index = arguments.firstIndex(of: flag), index + 1 < arguments.count else { return nil }
        return arguments[index + 1]
    }

    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
        }
        .modelContainer(modelContainer)
        .onChange(of: scenePhase) { _, newPhase in
            // Flush to disk the moment we leave the foreground — a
            // force-quit must never cost the table its rounds.
            if newPhase == .background || newPhase == .inactive {
                modelContainer.mainContext.saveNow()
            }
        }
    }
}
