import Foundation
import UIKit

enum ApiError: LocalizedError {
    case invalidURL
    case httpStatus(Int, String)
    case locked

    var errorDescription: String? {
        switch self {
        case .invalidURL: return "Invalid server URL. Check Settings."
        case .locked: return "Partner photo is still developing."
        case .httpStatus(let code, let msg):
            if msg.contains("<html") || msg.contains("<!DOCTYPE") {
                return "Server error (\(code)): Backend unreachable"
            }
            return "Server error (\(code)): \(msg.prefix(160))"
        }
    }
}

final class ApiClient {
    var baseURL: String
    var token: String

    private let session: URLSession
    private let decoder = JSONDecoder()
    private let encoder = JSONEncoder()

    init(baseURL: String, token: String, timeout: TimeInterval = 20) {
        self.baseURL = baseURL
        self.token = token
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = timeout
        config.timeoutIntervalForResource = timeout
        self.session = URLSession(configuration: config)
    }

    private func normalizedBase() -> String {
        var s = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        while s.hasSuffix("/") { s.removeLast() }
        return s
    }

    func mediaURL(for filename: String?) -> URL? {
        guard let filename, !filename.isEmpty else { return nil }
        if filename.hasPrefix("http://") || filename.hasPrefix("https://") {
            return URL(string: filename)
        }
        let clean = filename.hasPrefix("/") ? String(filename.dropFirst()) : filename
        if clean.hasPrefix("api/v1/media/") {
            return URL(string: "\(normalizedBase())/\(clean)")
        }
        return URL(string: "\(normalizedBase())/api/v1/media/\(clean)")
    }

    private func makeRequest(path: String, method: String = "GET", body: Data? = nil, contentType: String? = "application/json") throws -> URLRequest {
        guard let url = URL(string: "\(normalizedBase())/\(path)") else {
            throw ApiError.invalidURL
        }
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let contentType {
            req.setValue(contentType, forHTTPHeaderField: "Content-Type")
        }
        req.httpBody = body
        return req
    }

    private func send<T: Decodable>(_ req: URLRequest) async throws -> T {
        let (data, resp) = try await session.data(for: req)
        guard let http = resp as? HTTPURLResponse else {
            throw ApiError.httpStatus(0, "No HTTP response")
        }
        if http.statusCode == 423 { throw ApiError.locked }
        guard (200...299).contains(http.statusCode) else {
            let text = String(data: data, encoding: .utf8) ?? ""
            throw ApiError.httpStatus(http.statusCode, text)
        }
        return try decoder.decode(T.self, from: data)
    }

    private func sendOptional<T: Decodable>(_ req: URLRequest) async throws -> T? {
        let (data, resp) = try await session.data(for: req)
        guard let http = resp as? HTTPURLResponse else {
            throw ApiError.httpStatus(0, "No HTTP response")
        }
        if http.statusCode == 204 { return nil }
        guard (200...299).contains(http.statusCode) else {
            let text = String(data: data, encoding: .utf8) ?? ""
            throw ApiError.httpStatus(http.statusCode, text)
        }
        let trimmed = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if trimmed.isEmpty || trimmed == "null" { return nil }
        return try decoder.decode(T.self, from: data)
    }

    func me() async throws -> MeDTO {
        try await send(try makeRequest(path: "api/v1/me"))
    }

    func getSpots() async throws -> [SpotDTO] {
        let res: SpotsResponse = try await send(try makeRequest(path: "api/v1/spots"))
        return res.items
    }

    func createSpot(_ body: CreateSpotRequest) async throws -> SpotDTO {
        try await send(try makeRequest(path: "api/v1/spots", method: "POST", body: try encoder.encode(body)))
    }

    func getRelics() async throws -> [RelicDTO] {
        let res: RelicsResponse = try await send(try makeRequest(path: "api/v1/relics"))
        return res.items
    }

    func uploadRelic(
        relicId: String?,
        questId: String?,
        caption: String,
        lat: Double?,
        lng: Double?,
        jpegData: Data,
        isSpicy: Bool = false,
        audioData: Data? = nil,
        audioDurationMs: Int? = nil
    ) async throws -> RelicDTO {
        let boundary = "Boundary-\(UUID().uuidString)"
        var body = Data()

        func appendField(_ name: String, _ value: String) {
            body.append("--\(boundary)\r\n".data(using: .utf8)!)
            body.append("Content-Disposition: form-data; name=\"\(name)\"\r\n\r\n".data(using: .utf8)!)
            body.append("\(value)\r\n".data(using: .utf8)!)
        }

        if let relicId, !relicId.isEmpty { appendField("relic_id", relicId) }
        if let questId, !questId.isEmpty { appendField("quest_id", questId) }
        appendField("caption", caption)
        appendField("is_spicy", isSpicy ? "true" : "false")
        if let lat { appendField("lat", String(lat)) }
        if let lng { appendField("lng", String(lng)) }
        if let audioDurationMs { appendField("audio_duration_ms", String(audioDurationMs)) }

        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"file\"; filename=\"photo.jpg\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: image/jpeg\r\n\r\n".data(using: .utf8)!)
        body.append(jpegData)
        body.append("\r\n".data(using: .utf8)!)

        if let audioData, !audioData.isEmpty {
            body.append("--\(boundary)\r\n".data(using: .utf8)!)
            body.append("Content-Disposition: form-data; name=\"audio\"; filename=\"voice.m4a\"\r\n".data(using: .utf8)!)
            body.append("Content-Type: audio/mp4\r\n\r\n".data(using: .utf8)!)
            body.append(audioData)
            body.append("\r\n".data(using: .utf8)!)
        }

        body.append("--\(boundary)--\r\n".data(using: .utf8)!)

        let req = try makeRequest(
            path: "api/v1/relics/upload",
            method: "POST",
            body: body,
            contentType: "multipart/form-data; boundary=\(boundary)"
        )
        return try await send(req)
    }

    func startOrGetDraft(fogOfWar: Bool) async throws -> DraftDTO {
        let payload = try encoder.encode(DraftStartRequest(fogOfWar: fogOfWar))
        return try await send(try makeRequest(path: "api/v1/drafts/active", method: "POST", body: payload))
    }

    func getActiveDraft() async throws -> DraftDTO? {
        try await sendOptional(try makeRequest(path: "api/v1/drafts/active"))
    }

    func updateDraftFilters(draftId: String, filters: DraftFiltersRequest) async throws -> [SpotDTO] {
        let payload = try encoder.encode(filters)
        let res: DraftFiltersResponse = try await send(
            try makeRequest(path: "api/v1/drafts/\(draftId)/filters", method: "PUT", body: payload)
        )
        return res.candidates
    }

    func voteDraft(draftId: String, spotId: String, vote: String) async throws {
        let payload = try encoder.encode(VoteRequest(spotId: spotId, vote: vote))
        let _: VoteResponse = try await send(
            try makeRequest(path: "api/v1/drafts/\(draftId)/vote", method: "POST", body: payload)
        )
    }

    func lockDraft(draftId: String) async throws -> LockResponse {
        try await send(try makeRequest(path: "api/v1/drafts/\(draftId)/lock", method: "POST"))
    }

    func getActiveQuest() async throws -> QuestDTO? {
        try await sendOptional(try makeRequest(path: "api/v1/quests/active"))
    }

    func checkinQuest(questId: String, lat: Double, lng: Double) async throws -> QuestDTO {
        let payload = try encoder.encode(CheckinRequest(lat: lat, lng: lng))
        return try await send(try makeRequest(path: "api/v1/quests/\(questId)/checkin", method: "POST", body: payload))
    }

    func loadImageData(filename: String?, timeout: TimeInterval = 10) async -> Data? {
        guard let url = mediaURL(for: filename) else { return nil }
        var req = URLRequest(url: url)
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.timeoutInterval = timeout
        req.cachePolicy = .returnCacheDataElseLoad
        guard let (data, resp) = try? await session.data(for: req),
              let http = resp as? HTTPURLResponse,
              (200...299).contains(http.statusCode) else {
            return nil
        }
        return data
    }

    func loadImage(filename: String?) async -> UIImage? {
        guard let data = await loadImageData(filename: filename) else { return nil }
        return UIImage(data: data)
    }

    func loadAudioData(filename: String?, timeout: TimeInterval = 20) async -> Data? {
        guard let filename, !filename.isEmpty else { return nil }
        return await loadImageData(filename: filename, timeout: timeout)
    }
}
