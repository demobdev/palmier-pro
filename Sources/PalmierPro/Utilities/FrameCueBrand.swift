import Foundation

/// FrameCue Lighttable branding — Archivist of Light native editor.
/// Replaces Palmier Pro user-facing names incrementally; bundle IDs migrate in Phase 1.
enum FrameCueBrand {
    static let productName = "FrameCue Lighttable"
    static let shortName = "Lighttable"
    static let archiveSuiteName = "FrameCue Archive"
    static let tagline = "Curate light on the timeline."
    static let mcpServerName = "framecue-lighttable"
    static let documentsFolder = "FrameCue Lighttable"
    static let cacheFolder = "FrameCueLighttable"
    static let defaultApiBaseURL = "http://127.0.0.1:8787"
    static let apiBaseURLDefaultsKey = "io.framecue.lighttable.apiBaseURL"
    static let useFrameCueBackendDefaultsKey = "io.framecue.lighttable.useFrameCueBackend"

    static var apiBaseURL: URL {
        let raw = UserDefaults.standard.string(forKey: apiBaseURLDefaultsKey)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if let raw, !raw.isEmpty, let url = URL(string: raw) {
            return url
        }
        return URL(string: defaultApiBaseURL)!
    }

    static var useFrameCueBackend: Bool {
        if UserDefaults.standard.object(forKey: useFrameCueBackendDefaultsKey) == nil {
            return true
        }
        return UserDefaults.standard.bool(forKey: useFrameCueBackendDefaultsKey)
    }
}
