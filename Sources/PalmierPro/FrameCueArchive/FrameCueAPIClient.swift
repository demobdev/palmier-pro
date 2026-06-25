import Foundation

/// HTTP client for FrameCue Archive (`apps/api`) — plans, bootstrap, generation jobs.
@MainActor
enum FrameCueAPIClient {
    private static var baseURL: URL { FrameCueBrand.apiBaseURL }

    struct BootstrapResponse: Decodable {
        struct StylePack: Decodable, Identifiable {
            let id: String
            let name: String
        }
        let stylePacks: [StylePack]
    }

    struct TranscriptSegmentPayload: Encodable {
        let id: String
        let projectId: String
        let startTime: String
        let endTime: String
        let text: String
        let speaker: String
        let confidence: Double
    }

    struct PlanRequest: Encodable {
        let projectId: String
        let stylePackId: String
        let editorialMode: String
        let includeTranscript: Bool
        let transcriptSegments: [TranscriptSegmentPayload]?
    }

    struct CutawaySuggestion: Decodable, Identifiable {
        let id: String
        let suggestedConcept: String
        let timeIn: String
        let timeOut: String
        let confidence: String
        let rationale: String
        let status: String?
    }

    struct SuggestionPlan: Decodable {
        let id: String
        let projectId: String
        let suggestions: [CutawaySuggestion]
    }

    struct PlanResponse: Decodable {
        let plan: SuggestionPlan
        struct Metadata: Decodable {
            let planningSource: String?
        }
        let metadata: Metadata?
    }

    static func fetchBootstrap() async throws -> BootstrapResponse {
        try await get("api/bootstrap")
    }

    static func createPlan(
        projectId: String,
        stylePackId: String,
        editorialMode: String,
        transcriptSegments: [TranscriptSegmentPayload]
    ) async throws -> PlanResponse {
        let body = PlanRequest(
            projectId: projectId,
            stylePackId: stylePackId,
            editorialMode: editorialMode,
            includeTranscript: !transcriptSegments.isEmpty,
            transcriptSegments: transcriptSegments.isEmpty ? nil : transcriptSegments
        )
        return try await post("api/plans", body: body)
    }

    private static func get<T: Decodable>(_ path: String) async throws -> T {
        let url = baseURL.appendingPathComponent(path)
        let (data, resp) = try await URLSession.shared.data(from: url)
        try assertOK(data: data, response: resp)
        return try JSONDecoder().decode(T.self, from: data)
    }

    private static func post<T: Decodable, B: Encodable>(_ path: String, body: B) async throws -> T {
        var req = URLRequest(url: baseURL.appendingPathComponent(path))
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONEncoder().encode(body)
        let (data, resp) = try await URLSession.shared.data(for: req)
        try assertOK(data: data, response: resp)
        return try JSONDecoder().decode(T.self, from: data)
    }

    private static func assertOK(data: Data, response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }
        guard (200..<300).contains(http.statusCode) else {
            let detail = String(data: data, encoding: .utf8) ?? ""
            throw NSError(
                domain: "FrameCueAPI",
                code: http.statusCode,
                userInfo: [NSLocalizedDescriptionKey: detail.isEmpty ? "HTTP \(http.statusCode)" : detail]
            )
        }
    }
}
