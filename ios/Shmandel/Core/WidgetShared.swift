import Foundation
import UIKit

enum ShmandelShared {
    static let appGroupId = "group.com.shmandel.app"
    static let baseURLKey = "shmandel_base_url"
    static let authTokenKey = "shmandel_auth_token"
    static let defaultBaseURL = "https://app.yassuo.uk"
    static let defaultToken = "dev-token-u1"

    private static let pulseRelicIndexKey = "widget_pulse_relic_index"
    private static let polaroidRelicIndexKey = "widget_polaroid_relic_index"
    private static let polaroidFrameModeKey = "widget_polaroid_frame_mode"
    private static let questClueIdKey = "widget_quest_clue_id"
    private static let questClueStepKey = "widget_quest_clue_step"
    private static let votedDraftIdKey = "widget_voted_draft_id"
    private static let votedSpotIdsKey = "widget_voted_spot_ids"
    private static let actionFeedbackKey = "widget_action_feedback"
    private static let actionFeedbackTsKey = "widget_action_feedback_ts"

    static let notifDarkroomKey = "notif_darkroom_enabled"
    static let notifForgeKey = "notif_forge_enabled"
    static let notifCodexKey = "notif_codex_enabled"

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

    // MARK: - Interactive Widget State

    static var pulseRelicIndex: Int {
        get { max(0, defaults.integer(forKey: pulseRelicIndexKey)) }
        set { defaults.set(max(0, newValue), forKey: pulseRelicIndexKey) }
    }

    static var polaroidRelicIndex: Int {
        get { max(0, defaults.integer(forKey: polaroidRelicIndexKey)) }
        set { defaults.set(max(0, newValue), forKey: polaroidRelicIndexKey) }
    }

    /// 0 = dual split, 1 = frame 1, 2 = frame 2
    static var polaroidFrameMode: Int {
        get {
            let v = defaults.integer(forKey: polaroidFrameModeKey)
            return (0...2).contains(v) ? v : 0
        }
        set {
            let clamped = ((newValue % 3) + 3) % 3
            defaults.set(clamped, forKey: polaroidFrameModeKey)
        }
    }

    static func questClueStep(for questId: String, maxStep: Int) -> Int {
        let upper = max(0, maxStep)
        guard defaults.string(forKey: questClueIdKey) == questId else {
            defaults.set(questId, forKey: questClueIdKey)
            defaults.set(upper, forKey: questClueStepKey)
            return upper
        }
        if defaults.object(forKey: questClueStepKey) == nil {
            return upper
        }
        let stored = defaults.integer(forKey: questClueStepKey)
        return min(max(0, stored), upper)
    }

    static func setQuestClueStep(_ step: Int, for questId: String) {
        defaults.set(questId, forKey: questClueIdKey)
        defaults.set(max(0, step), forKey: questClueStepKey)
    }

    static func votedSpotIds(for draftId: String) -> Set<String> {
        guard defaults.string(forKey: votedDraftIdKey) == draftId else {
            return []
        }
        let arr = defaults.stringArray(forKey: votedSpotIdsKey) ?? []
        return Set(arr)
    }

    static func recordVote(draftId: String, spotId: String) {
        var current = votedSpotIds(for: draftId)
        current.insert(spotId)
        defaults.set(draftId, forKey: votedDraftIdKey)
        defaults.set(Array(current), forKey: votedSpotIdsKey)
    }

    static func setActionFeedback(_ message: String) {
        defaults.set(message, forKey: actionFeedbackKey)
        defaults.set(Date().timeIntervalSince1970, forKey: actionFeedbackTsKey)
    }

    static func currentActionFeedback() -> String? {
        guard let msg = defaults.string(forKey: actionFeedbackKey), !msg.isEmpty else { return nil }
        let ts = defaults.double(forKey: actionFeedbackTsKey)
        guard Date().timeIntervalSince1970 - ts <= 6.0 else { return nil }
        return msg
    }

    // MARK: - Notification Preferences (default true)

    static var notifDarkroomEnabled: Bool {
        get { defaults.object(forKey: notifDarkroomKey) as? Bool ?? true }
        set { defaults.set(newValue, forKey: notifDarkroomKey) }
    }

    static var notifForgeEnabled: Bool {
        get { defaults.object(forKey: notifForgeKey) as? Bool ?? true }
        set { defaults.set(newValue, forKey: notifForgeKey) }
    }

    static var notifCodexEnabled: Bool {
        get { defaults.object(forKey: notifCodexKey) as? Bool ?? true }
        set { defaults.set(newValue, forKey: notifCodexKey) }
    }
}

enum WidgetPriorityState: String, Codable {
    case unexposedPending
    case questActive
    case partnerLocked
    case latestRelic
    case empty
}

struct WidgetRelicItem: Codable, Equatable, Identifiable {
    let id: String
    let caption: String?
    let u1Caption: String?
    let u2Caption: String?
    let u1ThumbFilename: String?
    let u2ThumbFilename: String?
    let dateLabel: String
    let crystallizedAt: Date?
}

struct WidgetSpotItem: Codable, Equatable, Identifiable {
    let id: String
    let title: String
    let category: String
    let environment: String
    let budget: Int
    let vibe: String
}

struct WidgetWaypointItem: Codable, Equatable, Identifiable {
    var id: Int { seq }
    let seq: Int
    let title: String
    let clue: String
}

struct WidgetSnapshot: Codable, Equatable {
    let state: WidgetPriorityState
    let relicId: String?
    let expiresAt: Date?
    let waitingPartnerRelicCount: Int
    let questId: String?
    let questTitle: String?
    let questClue: String?
    let questFogOfWar: Bool
    let questCurrentStep: Int
    let questTotalSteps: Int
    let questUnlockedWaypoints: [WidgetWaypointItem]
    let draftId: String?
    let draftFogOfWar: Bool
    let draftPartnerLocked: Bool
    let draftMyLocked: Bool
    let draftCandidates: [WidgetSpotItem]
    let recentRelics: [WidgetRelicItem]
    let totalRelicCount: Int
    let caption: String?
    let u1ThumbFilename: String?
    let u2ThumbFilename: String?
    let updatedAt: Date

    static let empty = WidgetSnapshot(
        state: .empty,
        relicId: nil,
        expiresAt: nil,
        waitingPartnerRelicCount: 0,
        questId: nil,
        questTitle: nil,
        questClue: nil,
        questFogOfWar: false,
        questCurrentStep: 0,
        questTotalSteps: 1,
        questUnlockedWaypoints: [],
        draftId: nil,
        draftFogOfWar: false,
        draftPartnerLocked: false,
        draftMyLocked: false,
        draftCandidates: [],
        recentRelics: [],
        totalRelicCount: 0,
        caption: nil,
        u1ThumbFilename: nil,
        u2ThumbFilename: nil,
        updatedAt: Date()
    )

    func clampedIndex(_ index: Int) -> Int {
        guard !recentRelics.isEmpty else { return 0 }
        return ((index % recentRelics.count) + recentRelics.count) % recentRelics.count
    }

    func selectedRelic(index: Int) -> WidgetRelicItem? {
        guard !recentRelics.isEmpty else { return nil }
        return recentRelics[clampedIndex(index)]
    }

    static func build(
        me: MeDTO?,
        relics: [RelicDTO],
        activeQuest: QuestDTO?,
        activeDraft: DraftDTO?
    ) -> WidgetSnapshot {
        let now = Date()
        let userId = me?.id

        let crystallizedSorted = relics
            .filter { $0.status == "CRYSTALLIZED" }
            .sorted { a, b in
                let da = WidgetSnapshotStore.parseISO8601(a.crystallizedAt ?? a.createdAt) ?? .distantPast
                let db = WidgetSnapshotStore.parseISO8601(b.crystallizedAt ?? b.createdAt) ?? .distantPast
                return da > db
            }

        let recentRelics: [WidgetRelicItem] = crystallizedSorted.prefix(5).map { relic in
            let c1 = relic.u1Caption?.trimmingCharacters(in: .whitespacesAndNewlines)
            let c2 = relic.u2Caption?.trimmingCharacters(in: .whitespacesAndNewlines)
            let parts = [c1, c2].compactMap { $0 }.filter { !$0.isEmpty }
            let crysDate = WidgetSnapshotStore.parseISO8601(relic.crystallizedAt ?? relic.createdAt)
            return WidgetRelicItem(
                id: relic.id,
                caption: parts.isEmpty ? nil : parts.joined(separator: " / "),
                u1Caption: (c1?.isEmpty == false) ? c1 : nil,
                u2Caption: (c2?.isEmpty == false) ? c2 : nil,
                u1ThumbFilename: relic.u1Thumb ?? relic.u1Photo,
                u2ThumbFilename: relic.u2Thumb ?? relic.u2Photo,
                dateLabel: WidgetSnapshotStore.formatFilmDate(crysDate),
                crystallizedAt: crysDate
            )
        }

        let waitingPartnerCount = relics.filter { relic in
            guard relic.status == "DEVELOPING" else { return false }
            guard relic.mySubmitted(currentUserId: userId) && !relic.isPartnerSubmitted(currentUserId: userId) else {
                return false
            }
            if let exp = WidgetSnapshotStore.parseISO8601(relic.expiresAt), exp <= now {
                return false
            }
            return true
        }.count

        let draftIsOpen: Bool = {
            guard let draft = activeDraft else { return false }
            return draft.status != "MATCHED" && draft.status != "CANCELLED"
        }()

        let draftCandidates: [WidgetSpotItem] = {
            guard let draft = activeDraft, draftIsOpen, !draft.myLocked else { return [] }
            return draft.candidates.map { spot in
                WidgetSpotItem(
                    id: spot.id,
                    title: spot.title,
                    category: spot.category,
                    environment: spot.environment,
                    budget: spot.budget,
                    vibe: spot.vibe
                )
            }
        }()

        let questIsActive = (activeQuest?.status == "ACTIVE")
        let unlockedWaypoints: [WidgetWaypointItem] = {
            guard let quest = activeQuest, questIsActive else { return [] }
            return quest.waypoints
                .filter { $0.seq <= quest.currentStep }
                .sorted { $0.seq < $1.seq }
                .map { WidgetWaypointItem(seq: $0.seq, title: $0.title, clue: $0.clue) }
        }()

        let questTotal = questIsActive ? max(activeQuest?.waypoints.count ?? 1, 1) : 1
        let questCurrent = questIsActive ? max(0, min(activeQuest?.currentStep ?? 0, questTotal - 1)) : 0
        let questCurrentClue: String? = {
            guard let quest = activeQuest, questIsActive else { return nil }
            let raw = quest.waypoints.first(where: { $0.seq == quest.currentStep })?.clue
                ?? (quest.waypoints.indices.contains(quest.currentStep) ? quest.waypoints[quest.currentStep].clue : nil)
            let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return trimmed.isEmpty ? "Tap to open active quest & check in" : trimmed
        }()

        // Priority 1: Active DEVELOPING relic where partner uploaded and caller has NOT
        let pendingUnexposed = relics.first { relic in
            guard relic.status == "DEVELOPING" else { return false }
            guard relic.isPartnerSubmitted(currentUserId: userId) && !relic.mySubmitted(currentUserId: userId) else {
                return false
            }
            if let exp = WidgetSnapshotStore.parseISO8601(relic.expiresAt), exp <= now {
                return false
            }
            return true
        }

        let priorityState: WidgetPriorityState
        let activeRelicId: String?
        let activeExpiresAt: Date?
        if let pending = pendingUnexposed {
            priorityState = .unexposedPending
            activeRelicId = pending.id
            activeExpiresAt = WidgetSnapshotStore.parseISO8601(pending.expiresAt)
        } else if questIsActive {
            priorityState = .questActive
            activeRelicId = nil
            activeExpiresAt = nil
        } else if let draft = activeDraft, draftIsOpen, draft.partnerLocked, !draft.myLocked {
            priorityState = .partnerLocked
            activeRelicId = nil
            activeExpiresAt = nil
        } else if let latest = recentRelics.first {
            priorityState = .latestRelic
            activeRelicId = latest.id
            activeExpiresAt = nil
        } else {
            priorityState = .empty
            activeRelicId = nil
            activeExpiresAt = nil
        }

        let latest = recentRelics.first
        return WidgetSnapshot(
            state: priorityState,
            relicId: activeRelicId,
            expiresAt: activeExpiresAt,
            waitingPartnerRelicCount: waitingPartnerCount,
            questId: questIsActive ? activeQuest?.id : nil,
            questTitle: questIsActive ? activeQuest?.title : nil,
            questClue: questCurrentClue,
            questFogOfWar: questIsActive ? (activeQuest?.fogOfWar ?? false) : false,
            questCurrentStep: questCurrent,
            questTotalSteps: questTotal,
            questUnlockedWaypoints: unlockedWaypoints,
            draftId: draftIsOpen ? activeDraft?.id : nil,
            draftFogOfWar: draftIsOpen ? (activeDraft?.fogOfWar ?? false) : false,
            draftPartnerLocked: draftIsOpen ? (activeDraft?.partnerLocked ?? false) : false,
            draftMyLocked: draftIsOpen ? (activeDraft?.myLocked ?? false) : false,
            draftCandidates: draftCandidates,
            recentRelics: recentRelics,
            totalRelicCount: crystallizedSorted.count,
            caption: latest?.caption,
            u1ThumbFilename: latest?.u1ThumbFilename,
            u2ThumbFilename: latest?.u2ThumbFilename,
            updatedAt: now
        )
    }
}

enum WidgetSnapshotStore {
    private static let snapshotFilename = "widget_snapshot.json"

    private static var directoryURL: URL? {
        ShmandelShared.containerURL
            ?? FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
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

    private static func thumbURL(relicId: String, slot: String) -> URL? {
        directoryURL?.appendingPathComponent("widget_thumb_\(relicId)_\(slot).jpg")
    }

    static func hasThumb(relicId: String, slot: String) -> Bool {
        guard let url = thumbURL(relicId: relicId, slot: slot) else { return false }
        return FileManager.default.fileExists(atPath: url.path)
    }

    static func saveThumb(_ image: UIImage, relicId: String, slot: String) {
        guard let url = thumbURL(relicId: relicId, slot: slot) else { return }
        let resized = downsample(image, maxDimension: 360)
        guard let data = resized.jpegData(compressionQuality: 0.78) else { return }
        try? data.write(to: url, options: .atomic)
    }

    static func loadThumb(relicId: String, slot: String) -> UIImage? {
        guard let url = thumbURL(relicId: relicId, slot: slot),
              let data = try? Data(contentsOf: url) else { return nil }
        return UIImage(data: data)
    }

    static func pruneThumbs(keeping relicIds: Set<String>) {
        guard let dir = directoryURL,
              let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else {
            return
        }
        let validNames: Set<String> = Set(relicIds.flatMap { id in
            ["widget_thumb_\(id)_u1.jpg", "widget_thumb_\(id)_u2.jpg"]
        })
        for file in files {
            let name = file.lastPathComponent
            if name.hasPrefix("widget_thumb_") && name.hasSuffix(".jpg") && !validNames.contains(name) {
                try? FileManager.default.removeItem(at: file)
            }
        }
    }

    static func syncAllRelicThumbs(relics: [WidgetRelicItem], api: ApiClient) async {
        let targets = Array(relics.prefix(5))
        let keepIds = Set(targets.map(\.id))

        await withTaskGroup(of: Void.self) { group in
            for relic in targets {
                if let f1 = relic.u1ThumbFilename, !hasThumb(relicId: relic.id, slot: "u1") {
                    group.addTask {
                        if let img = await api.loadImage(filename: f1) {
                            saveThumb(img, relicId: relic.id, slot: "u1")
                        }
                    }
                }
                if let f2 = relic.u2ThumbFilename, !hasThumb(relicId: relic.id, slot: "u2") {
                    group.addTask {
                        if let img = await api.loadImage(filename: f2) {
                            saveThumb(img, relicId: relic.id, slot: "u2")
                        }
                    }
                }
            }
        }

        pruneThumbs(keeping: keepIds)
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

    private static let filmDateFormatter: DateFormatter = {
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.dateFormat = "MMM dd"
        return df
    }()

    static func formatFilmDate(_ date: Date?) -> String {
        guard let date else { return "RELIC" }
        return filmDateFormatter.string(from: date).uppercased()
    }
}

enum ShmandelWidgetURL {
    static func capture(relicId: String? = nil, questId: String? = nil) -> URL {
        var comps = URLComponents()
        comps.scheme = "shmandel"
        comps.host = "capture"
        var items: [URLQueryItem] = []
        if let relicId, !relicId.isEmpty {
            items.append(URLQueryItem(name: "relic_id", value: relicId))
        }
        if let questId, !questId.isEmpty {
            items.append(URLQueryItem(name: "quest_id", value: questId))
        }
        if !items.isEmpty {
            comps.queryItems = items
        }
        return comps.url ?? URL(string: "shmandel://capture")!
    }

    static let forge = URL(string: "shmandel://forge")!

    static func codex(relicId: String? = nil) -> URL {
        guard let relicId, !relicId.isEmpty else {
            return URL(string: "shmandel://codex")!
        }
        var comps = URLComponents()
        comps.scheme = "shmandel"
        comps.host = "codex"
        comps.queryItems = [URLQueryItem(name: "relic_id", value: relicId)]
        return comps.url ?? URL(string: "shmandel://codex")!
    }
}
