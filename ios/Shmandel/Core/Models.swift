import Foundation

struct MeDTO: Codable {
    let id: String
    let name: String
}

struct SpotDTO: Codable, Identifiable, Equatable {
    let id: String
    let title: String
    let category: String
    let environment: String
    let budget: Int
    let vibe: String
    let lat: Double
    let lng: Double
    let createdBy: String?
    let createdAt: String?

    enum CodingKeys: String, CodingKey {
        case id, title, category, environment, budget, vibe, lat, lng
        case createdBy = "created_by"
        case createdAt = "created_at"
    }
}

struct SpotsResponse: Codable {
    let items: [SpotDTO]
}

struct CreateSpotRequest: Codable {
    let title: String
    let category: String
    let environment: String
    let budget: Int
    let vibe: String
    let lat: Double
    let lng: Double
}

struct RelicDTO: Codable, Identifiable, Equatable {
    let id: String
    let questId: String?
    let spotId: String?
    let status: String
    let initiatorId: String?
    let u1Photo: String?
    let u1Thumb: String?
    let u1Caption: String?
    let u2Photo: String?
    let u2Thumb: String?
    let u2Caption: String?
    let lat: Double?
    let lng: Double?
    let partnerSubmitted: Bool?
    let expiresAt: String?
    let crystallizedAt: String?
    let createdAt: String?
    let isSpicy: Bool?
    let u1BlurThumb: String?
    let u2BlurThumb: String?
    let u1Audio: String?
    let u1AudioDurationMs: Int?
    let u2Audio: String?
    let u2AudioDurationMs: Int?

    var spicy: Bool { isSpicy ?? false }

    enum CodingKeys: String, CodingKey {
        case id, status, lat, lng
        case questId = "quest_id"
        case spotId = "spot_id"
        case initiatorId = "initiator_id"
        case u1Photo = "u1_photo"
        case u1Thumb = "u1_thumb"
        case u1Caption = "u1_caption"
        case u2Photo = "u2_photo"
        case u2Thumb = "u2_thumb"
        case u2Caption = "u2_caption"
        case partnerSubmitted = "partner_submitted"
        case expiresAt = "expires_at"
        case crystallizedAt = "crystallized_at"
        case createdAt = "created_at"
        case isSpicy = "is_spicy"
        case u1BlurThumb = "u1_blur_thumb"
        case u2BlurThumb = "u2_blur_thumb"
        case u1Audio = "u1_audio"
        case u1AudioDurationMs = "u1_audio_duration_ms"
        case u2Audio = "u2_audio"
        case u2AudioDurationMs = "u2_audio_duration_ms"
    }

    func mySubmitted(currentUserId: String?) -> Bool {
        if status == "CRYSTALLIZED" { return true }
        if currentUserId == "u1" { return u1Thumb != nullString || u1Photo != nullString }
        if currentUserId == "u2" { return u2Thumb != nullString || u2Photo != nullString }
        return (u1Thumb != nil || u1Photo != nil || u2Thumb != nil || u2Photo != nil) && partnerSubmitted != true
    }

    func isPartnerSubmitted(currentUserId: String?) -> Bool {
        if let partnerSubmitted { return partnerSubmitted }
        if status == "CRYSTALLIZED" { return true }
        if currentUserId == "u1" { return u2Thumb != nil || u2Photo != nil }
        if currentUserId == "u2" { return u1Thumb != nil || u1Photo != nil }
        return false
    }

    private var nullString: String? { nil }
}

struct RelicsResponse: Codable {
    let items: [RelicDTO]
}

struct DraftStartRequest: Codable {
    let fogOfWar: Bool

    enum CodingKeys: String, CodingKey {
        case fogOfWar = "fog_of_war"
    }
}

struct DraftFiltersRequest: Codable {
    let maxBudget: Int
    let maxRadiusKm: Double
    let originLat: Double
    let originLng: Double
    let environment: String?
    let vibe: String?

    enum CodingKeys: String, CodingKey {
        case maxBudget = "max_budget"
        case maxRadiusKm = "max_radius_km"
        case originLat = "origin_lat"
        case originLng = "origin_lng"
        case environment, vibe
    }
}

struct DraftFiltersResponse: Codable {
    let candidates: [SpotDTO]
}

struct VoteRequest: Codable {
    let spotId: String
    let vote: String

    enum CodingKeys: String, CodingKey {
        case spotId = "spot_id"
        case vote
    }
}

struct VoteResponse: Codable {
    let ok: Bool
}

struct WaypointDTO: Codable, Identifiable, Equatable {
    var id: Int { seq }
    let seq: Int
    let title: String
    let clue: String
    let lat: Double?
    let lng: Double?
}

struct QuestDTO: Codable, Identifiable, Equatable {
    let id: String
    let sessionId: String?
    let spotId: String
    let title: String
    let status: String
    let fogOfWar: Bool
    let waypoints: [WaypointDTO]
    let currentStep: Int
    let createdAt: String?
    let completedAt: String?

    enum CodingKeys: String, CodingKey {
        case id, title, status, waypoints
        case sessionId = "session_id"
        case spotId = "spot_id"
        case fogOfWar = "fog_of_war"
        case currentStep = "current_step"
        case createdAt = "created_at"
        case completedAt = "completed_at"
    }
}

struct DraftDTO: Codable, Identifiable, Equatable {
    let id: String
    let status: String
    let fogOfWar: Bool
    let myLocked: Bool
    let partnerLocked: Bool
    let candidates: [SpotDTO]
    let matchedQuestId: String?

    enum CodingKeys: String, CodingKey {
        case id, status, candidates
        case fogOfWar = "fog_of_war"
        case myLocked = "my_locked"
        case partnerLocked = "partner_locked"
        case matchedQuestId = "matched_quest_id"
    }
}

struct LockResponse: Codable {
    let status: String
    let quest: QuestDTO?
}

struct CheckinRequest: Codable {
    let lat: Double
    let lng: Double
}
