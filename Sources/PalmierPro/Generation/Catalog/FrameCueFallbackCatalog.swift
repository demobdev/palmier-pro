import Foundation

/// Minimal model catalog when FrameCue Archive is active (no Palmier Convex subscription).
enum FrameCueFallbackCatalog {
    private static let imageJSON = """
    {"id":"framecue-image","kind":"image","displayName":"FrameCue Still","allowedEndpoints":["image"],"responseShape":"images","uiCapabilities":{"aspectRatios":["16:9","9:16","1:1"],"resolutions":["1920x1080","1080x1920","1024x1024"],"qualities":["high","medium","low"],"supportsImageReference":true,"maxImages":4},"creditsPerImage":{"high":1}}
    """

    private static let videoJSON = """
    {"id":"framecue-video","kind":"video","displayName":"FrameCue Motion","allowedEndpoints":["video"],"responseShape":"video","uiCapabilities":{"durations":[5,10],"resolutions":["1080p"],"aspectRatios":["16:9","9:16"],"supportsFirstFrame":true,"supportsLastFrame":false,"maxReferenceImages":4,"maxReferenceVideos":0,"maxReferenceAudios":0,"framesAndReferencesExclusive":false,"referenceTagNoun":"reference","requiresSourceVideo":false,"requiresReferenceImage":false},"creditsPerSecond":{"1080p":1}}
    """

    @MainActor
    static func load(into catalog: ModelCatalog) {
        let decoder = JSONDecoder()
        var entries: [CatalogEntry] = []
        for json in [imageJSON, videoJSON] {
            guard let data = json.data(using: .utf8),
                  let entry = try? decoder.decode(CatalogEntry.self, from: data) else { continue }
            entries.append(entry)
        }
        guard !entries.isEmpty else { return }
        catalog.applyFrameCueEntries(entries)
    }
}
