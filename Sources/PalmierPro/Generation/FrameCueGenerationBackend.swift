import Foundation
@preconcurrency import Combine

/// HTTP adapter to FrameCue API (`apps/api`) — drop-in alternative to Convex `GenerationBackend`.
/// Enable with `FrameCueBrand.useFrameCueBackend` (default true for FrameCue fork builds).
@MainActor
enum FrameCueGenerationBackend {
    private static var baseURL: URL { FrameCueBrand.apiBaseURL }

    static func subscribe(
        jobId: String
    ) -> AnyPublisher<BackendGenerationJob?, ClientError>? {
        let subject = CurrentValueSubject<BackendGenerationJob?, ClientError>(nil)
        Task { @MainActor in
            await poll(jobId: jobId, subject: subject)
        }
        return subject.eraseToAnyPublisher()
    }

    static func uploadReference(
        fileURL: URL,
        contentType: String,
    ) async throws -> String {
        let boundary = "FrameCue-\(UUID().uuidString)"
        var body = Data()
        let filename = fileURL.lastPathComponent
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append(
            "Content-Disposition: form-data; name=\"file\"; filename=\"\(filename)\"\r\n"
                .data(using: .utf8)!
        )
        body.append("Content-Type: \(contentType)\r\n\r\n".data(using: .utf8)!)
        body.append(try Data(contentsOf: fileURL))
        body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)

        var req = URLRequest(url: baseURL.appendingPathComponent("api/editor/uploads"))
        req.httpMethod = "POST"
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        req.httpBody = body

        let (data, resp) = try await URLSession.shared.data(for: req)
        try assertHTTPOK(data: data, response: resp)
        struct UploadResponse: Decodable { let url: String }
        return try JSONDecoder().decode(UploadResponse.self, from: data).url
    }

    static func submit(
        model: String,
        params: BackendGenerationParams,
        projectId: String? = nil,
    ) async throws -> String {
        let payload = try buildSubmitPayload(model: model, params: params, projectId: projectId)
        var req = URLRequest(url: baseURL.appendingPathComponent("api/editor/generations"))
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONEncoder().encode(payload)

        let (data, resp) = try await URLSession.shared.data(for: req)
        try assertHTTPOK(data: data, response: resp)
        struct SubmitResponse: Decodable { let jobId: String }
        return try JSONDecoder().decode(SubmitResponse.self, from: data).jobId
    }

    // MARK: - Private

    private struct SubmitPayload: Encodable {
        let projectId: String?
        let kind: String
        let prompt: String
        let model: String?
        let aspectRatio: String?
        let durationSeconds: Int?
        let referenceUrls: [String]?
        let startFrameUrl: String?
        let imageProvider: String?
    }

    private static func buildSubmitPayload(
        model: String,
        params: BackendGenerationParams,
        projectId: String?
    ) throws -> SubmitPayload {
        switch params {
        case .image(let p):
            return SubmitPayload(
                projectId: projectId,
                kind: "image",
                prompt: p.prompt,
                model: model,
                aspectRatio: p.aspectRatio,
                durationSeconds: nil,
                referenceUrls: p.imageURLs.isEmpty ? nil : p.imageURLs,
                startFrameUrl: nil,
                imageProvider: "openai"
            )
        case .video(let p):
            return SubmitPayload(
                projectId: projectId,
                kind: "video",
                prompt: p.prompt,
                model: model,
                aspectRatio: p.aspectRatio,
                durationSeconds: p.duration,
                referenceUrls: p.referenceImageURLs.isEmpty ? nil : p.referenceImageURLs,
                startFrameUrl: p.startFrameURL ?? p.referenceImageURLs.first,
                imageProvider: nil
            )
        case .audio, .upscale:
            throw GenerationBackendError.transport("FrameCue backend does not support this generation type yet.")
        }
    }

    private static func poll(
        jobId: String,
        subject: CurrentValueSubject<BackendGenerationJob?, ClientError>
    ) async {
        let url = baseURL.appendingPathComponent("api/editor/generations/\(jobId)")
        var attempts = 0
        let maxAttempts = 360

        while attempts < maxAttempts {
            attempts += 1
            do {
                let (data, resp) = try await URLSession.shared.data(from: url)
                try assertHTTPOK(data: data, response: resp)
                let job = try JSONDecoder().decode(BackendGenerationJob.self, from: data)
                subject.send(job)
                switch job.status {
                case .succeeded, .failed:
                    subject.send(completion: .finished)
                    return
                case .queued, .running:
                    try await Task.sleep(nanoseconds: 1_000_000_000)
                }
            } catch {
                subject.send(
                    BackendGenerationJob(
                        _id: jobId,
                        status: .failed,
                        resultUrls: nil,
                        errorMessage: error.localizedDescription,
                        costCredits: nil,
                        completedAt: Date().timeIntervalSince1970
                    )
                )
                subject.send(completion: .finished)
                return
            }
        }
        subject.send(
            BackendGenerationJob(
                _id: jobId,
                status: .failed,
                resultUrls: nil,
                errorMessage: "Timed out waiting for FrameCue generation",
                costCredits: nil,
                completedAt: Date().timeIntervalSince1970
            )
        )
        subject.send(completion: .finished)
    }

    private static func assertHTTPOK(data: Data, response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse else {
            throw GenerationBackendError.transport("Non-HTTP response")
        }
        if (200..<300).contains(http.statusCode) { return }
        let detail = String(data: data, encoding: .utf8) ?? ""
        throw GenerationBackendError.transport("HTTP \(http.statusCode): \(detail)")
    }
}

/// Routes generation calls to FrameCue API or legacy Palmier Convex backend.
@MainActor
enum ActiveGenerationBackend {
    static func subscribe(jobId: String) -> AnyPublisher<BackendGenerationJob?, ClientError>? {
        if FrameCueBrand.useFrameCueBackend {
            return FrameCueGenerationBackend.subscribe(jobId: jobId)
        }
        return GenerationBackend.subscribe(jobId: jobId)
    }

    static func uploadReference(fileURL: URL, contentType: String) async throws -> String {
        if FrameCueBrand.useFrameCueBackend {
            return try await FrameCueGenerationBackend.uploadReference(
                fileURL: fileURL,
                contentType: contentType
            )
        }
        return try await GenerationBackend.uploadReference(
            fileURL: fileURL,
            contentType: contentType
        )
    }

    static func submit(
        model: String,
        params: BackendGenerationParams,
        projectId: String? = nil
    ) async throws -> String {
        if FrameCueBrand.useFrameCueBackend {
            return try await FrameCueGenerationBackend.submit(
                model: model,
                params: params,
                projectId: projectId
            )
        }
        return try await GenerationBackend.submit(
            model: model,
            params: params,
            projectId: projectId
        )
    }
}
