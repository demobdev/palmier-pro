import Foundation

/// When FrameCue Archive replaces Palmier Convex, generation does not require Palmier sign-in or credits.
enum FrameCueGenerationGate {
    static var bypassesPalmierAccount: Bool {
        FrameCueBrand.useFrameCueBackend
    }

    static func requirePalmierAccountForGeneration() throws {
        guard !bypassesPalmierAccount else { return }
        guard AccountService.shared.isSignedIn else {
            throw ToolError(
                "Generation requires signing in to Palmier. Tell the user to sign in, or enable \(FrameCueBrand.archiveSuiteName) in Settings."
            )
        }
        guard AccountService.shared.hasCredits else {
            throw ToolError(
                "Out of credits. Tell the user to add credits or subscribe, or use \(FrameCueBrand.archiveSuiteName) in Settings."
            )
        }
    }
}
