import Foundation

/// Compile-time game selection for the WizardKeeper target — the one
/// file that differs per app. See `GameVariant` (Engine) for the shape,
/// and Sources/ConfigOhHell/AppGame.swift and Sources/ConfigTrashTalk/
/// AppGame.swift for the sibling apps. WizardKeeper is rated 13+ and
/// offers a third announcer tier, Savage (mild language, harder roasts):
/// its project.yml target bundles the `AnnouncerSavage` clip pack, never
/// the 18+ `AnnouncerSpicy` one. The flag below only says "this target
/// has a third tier"; which pack that is comes from what is bundled (see
/// `AnnouncerTopTier` in Announcer.swift).
enum AppGame {
    static let config = GameVariant.wizard.allowingSpicyTier(true)
}
