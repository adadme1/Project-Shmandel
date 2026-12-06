import Foundation
import UIKit

enum ShmandelShared {
    static let appGroupId = "group.com.shmandel.app"
    static let baseURLKey = "shmandel_base_url"
    static let authTokenKey = "shmandel_auth_token"
    static let defaultBaseURL = "https://app.yassuo.uk"
    static let defaultToken = "dev-token-u1"

    static var defaults: UserDefaults {
        UserDefaults(suiteName: appGroupId) ?? .standard
    }

    static var containerURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupId)
    }

    static func loadCredentials() -> (baseURL: String, token: String) {
        let rawSaved = defaults.string(forKey: baseURLKey)
            ?? UserDefaults.standard.string(forKey: baseURLKey)
        let savedURL = (rawSaved == nil || rawSaved == "http://192.168.1.100:8088")
            ? defaultBaseURL
            : rawSaved!
        let savedToken = defaults.string(forKey: authTokenKey)
            ?? UserDefaults.standard.string(forKey: authTokenKey)
            ?? defaultToken
        return (savedURL, savedToken)
    }

    static func saveCredentials(baseURL: String, token: String) {
        defaults.set(baseURL, forKey: baseURLKey)
        defaults.set(token, forKey: authTokenKey)
        UserDefaults.standard.set(baseURL, forKey: baseURLKey)
        UserDefaults.standard.set(token, forKey: authTokenKey)
    }
}

enum WidgetPriorityState: String, Codable {
    case unexposedPending
    case questActive
    case partnerLocked
    case latestRelic
    case empty
}

struct WidgetSnapshot: Codable, Equatable {
    let state: WidgetPriorityState
    let relicId: String?
    let expiresAt: Date?
    let questTitle: String?
    let questClue: String?
    let questFogOfWar: Bool
    let questCurrentStep: Int
    let questTotalSteps: Int
    let caption: String?
    let u1ThumbFilename: String?
    let u2ThumbFilename: String?
    let updatedAt: Date

    static let empty = WidgetSnapshot(
        state: .empty,
        relicId: nil,
        expiresAt: nil,
        questTitle: nil,
        questClue: nil,
        questFogOfWar: false,
        questCurrentStep: 0,
        questTotalSteps: 1,
        caption: nil,
        u1ThumbFilename: nil,
        u2ThumbFilename: nil,
        updatedAt: Date()
    )

    static func build(
        me: MeDTO?,
        relics: [RelicDTO],
        activeQuest: QuestDTO?,
        activeDraft: DraftDTO?
    ) -> WidgetSnapshot {
        let now = Date()
        let userId = me?.id

        // Priority 1: Active DEVELOPING relic where partner uploaded and caller has NOT
        if let pending = relics.first(where: { relic in
            guard relic.status == "DEVELOPING" else { return false }
            guard relic.isPartnerSubmitted(currentUserId: userId) && !relic.mySubmitted(currentUserId: userId) else {
                return false
            }
            if let exp = WidgetSnapshotStore.parseISO8601(relic.expiresAt), exp <= now {
                return false
            }
            return true
        }) {
            return WidgetSnapshot(
                state: .unexposedPending,
                relicId: pending.id,
                expiresAt: WidgetSnapshotStore.parseISO8601(pending.expiresAt),
                questTitle: nil,
                questClue: nil,
                questFogOfWar: false,
                questCurrentStep: 0,
                questTotalSteps: 1,
                caption: nil,
                u1ThumbFilename: nil,
                u2ThumbFilename: nil,
                updatedAt: now
            )
        }

        // Priority 2a: Active Quest
        if let quest = activeQuest, quest.status == "ACTIVE" {
            let total = max(quest.waypoints.count, 1)
            let clue = quest.waypoints.indices.contains(quest.currentStep)
                ? quest.waypoints[quest.currentStep].clue.trimmingCharacters(in: .whitespacesAndNewlines)
                : ""
            return WidgetSnapshot(
                state: .questActive,
                relicId: nil,
                expiresAt: nil,
                questTitle: quest.title,
                questClue: clue.isEmpty ? "Tap to open active quest & check in" : clue,
                questFogOfWar: quest.fogOfWar,
                questCurrentStep: quest.currentStep,
                questTotalSteps: total,
                caption: nil,
                u1ThumbFilename: nil,
                u2ThumbFilename: nil,
                updatedAt: now
            )
        }

        // Priority 2b: Partner locked in on active draft
        if let draft = activeDraft,
           draft.partnerLocked,
           !draft.myLocked,
           draft.status != "MATCHED",
           draft.status != "CANCELLED" {
            return WidgetSnapshot(
                state: .partnerLocked,
                relicId: nil,
                expiresAt: nil,
                questTitle: nil,
                questClue: nil,
                questFogOfWar: draft.fogOfWar,
                questCurrentStep: 0,
                questTotalSteps: 1,
                caption: nil,
                u1ThumbFilename: nil,
                u2ThumbFilename: nil,
                updatedAt: now
            )
        }

        // Priority 3: Latest CRYSTALLIZED relic
        let crystallized = relics.filter { $0.status == "CRYSTALLIZED" }
        let latest = crystallized.max { a, b in
            let da = WidgetSnapshotStore.parseISO8601(a.crystallizedAt ?? a.createdAt) ?? .distantPast
            let db = WidgetSnapshotStore.parseISO8601(b.crystallizedAt ?? b.createdAt) ?? .distantPast
            return da < db
        } ?? crystallized.first

        if let latest {
            let parts = [latest.u1Caption, latest.u2Caption]
                .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            return WidgetSnapshot(
                state: .latestRelic,
                relicId: latest.id,
                expiresAt: nil,
                questTitle: nil,
                questClue: nil,
                questFogOfWar: false,
                questCurrentStep: 0,
                questTotalSteps: 1,
                caption: parts.isEmpty ? nil : parts.joined(separator: " / "),
                u1ThumbFilename: latest.u1Thumb ?? latest.u1Photo,
                u2ThumbFilename: latest.u2Thumb ?? latest.u2Photo,
                updatedAt: now
            )
        }

        return .empty
    }
}

enum WidgetSnapshotStore {
    private static let snapshotFilename = "widget_snapshot.json"

    private static var directoryURL: URL? {
        ShmandelShared.containerURL
    }

    static func saveSnapshot(_ snapshot: WidgetSnapshot) {
        guard let dir = directoryURL else { return }
        let url = dir.appendingPathComponent(snapshotFilename)
        if let data = try? JSONEncoder().encode(snapshot) {
            try? data.write(to: url, options: .atomic)
        }
    }

    static func loadSnapshot() -> WidgetSnapshot? {
        guard let dir = directoryURL else { return nil }
        let url = dir.appendingPathComponent(snapshotFilename)
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }

    static func saveThumb(_ image: UIImage, slot: String) {
        guard let dir = directoryURL else { return }
        let resized = downsample(image, maxDimension: 400)
        guard let data = resized.jpegData(compressionQuality: 0.8) else { return }
        let url = dir.appendingPathComponent("widget_thumb_\(slot).jpg")
        try? data.write(to: url, options: .atomic)
    }

    static func loadThumb(slot: String) -> UIImage? {
        guard let dir = directoryURL else { return nil }
        let url = dir.appendingPathComponent("widget_thumb_\(slot).jpg")
        guard let data = try? Data(contentsOf: url) else { return nil }
        return UIImage(data: data)
    }

    static func clearThumbs() {
        guard let dir = directoryURL else { return }
        for slot in ["u1", "u2"] {
            let url = dir.appendingPathComponent("widget_thumb_\(slot).jpg")
            try? FileManager.default.removeItem(at: url)
        }
    }

    static func downsample(_ image: UIImage, maxDimension: CGFloat) -> UIImage {
        let size = image.size
        let longest = max(size.width, size.height)
        guard longest > maxDimension, longest > 0 else { return image }
        let scale = maxDimension / longest
        let newSize = CGSize(width: floor(size.width * scale), height: floor(size.height * scale))
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: newSize, format: format)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: newSize))
        }
    }

    static func parseISO8601(_ raw: String?) -> Date? {
        guard let raw, !raw.isEmpty else { return nil }
        let withFrac = ISO8601DateFormatter()
        withFrac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = withFrac.date(from: raw) { return d }

        let standard = ISO8601DateFormatter()
        standard.formatOptions = [.withInternetDateTime]
        if let d = standard.date(from: raw) { return d }

        // Handle naive UTC timestamps from Python (e.g. "2026-01-01T12:00:00.123456")
        if !raw.hasSuffix("Z") && !raw.contains("+") {
            let withZ = raw + "Z"
            if let d = withFrac.date(from: withZ) { return d }
            if let d = standard.date(from: withZ) { return d }
        }
        return nil
    }
}

enum ShmandelWidgetURL {
    static func capture(relicId: String) -> URL {
        var comps = URLComponents()
        comps.scheme = "shmandel"
        comps.host = "capture"
        comps.queryItems = [URLQueryItem(name: "relic_id", value: relicId)]
        return comps.url ?? URL(string: "shmandel://capture")!
    }

    static let forge = URL(string: "shmandel://forge")!
    static let codex = URL(string: "shmandel://codex")!
}
