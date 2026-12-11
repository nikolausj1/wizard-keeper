import Foundation

/// Compile-time game selection for the WizardKeeper target — the one
/// file that differs per app. See `GameVariant` (Engine) for the shape,
/// and Sources/ConfigOhHell/AppGame.swift and Sources/ConfigTrashTalk/
/// AppGame.swift for the sibling apps. WizardKeeper is rated 13+ and
/// bundles the `AnnouncerSavage` clip pack (mild language, harder
/// roasts), never the 18+ `AnnouncerSpicy` one. Most of that pack plays
/// as part of the one commentary pool; its stronger lines play only when
/// the Cheeky switch in Settings is on. The flag below only says "this
/// target may bundle a pack"; which pack that is comes from what is
/// bundled (see `AnnouncerTopTier` in Announcer.swift).
enum AppGame {
    static let config = GameVariant.wizard.allowingSpicyTier(true)
}
