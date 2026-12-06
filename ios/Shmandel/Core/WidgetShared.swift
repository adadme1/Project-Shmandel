import Foundation
import ImageIO
import Security
import UIKit

enum ShmandelShared {
    static let defaultAppGroupId = "group.com.shmandel.app"
    static let baseURLKey = "shmandel_base_url"
    static let authTokenKey = "shmandel_auth_token"
    static let defaultBaseURL = "https://app.yassuo.uk"
    static let defaultToken = "dev-token-u1"

    private static let widgetOverrideBaseURLKey = "widget_override_base_url"
    private static let widgetOverrideTokenKey = "widget_override_token"
    private static let pulseViewModeKey = "widget_pulse_view_mode"
    private static let pulseRelicIndexKey = "widget_pulse_relic_index"
    private static let polaroidRelicIndexKey = "widget_polaroid_relic_index"
    private static let polaroidFrameModeKey = "widget_polaroid_frame_mode"
    private static let questClueIdKey = "widget_quest_clue_id"
    private static let questClueStepKey = "widget_quest_clue_step"
    private static let votedDraftIdKey = "widget_voted_draft_id"
    private static let votedSpotIdsKey = "widget_voted_spot_ids"
    private static let actionFeedbackKey = "widget_action_feedback"
    private static let actionFeedbackTsKey = "widget_action_feedback_ts"
    private static let seenRelicsKey = "widget_seen_relic_ids"
    private static let seenQuestsKey = "widget_seen_quest_keys"
    private static let seenDraftsKey = "widget_seen_draft_keys"
    private static let seenSeededKey = "widget_seen_seeded"
    private static let lastSyncErrorKey = "widget_last_sync_error"

    static let notifDarkroomKey = "notif_darkroom_enabled"
    static let notifForgeKey = "notif_forge_enabled"
    static let notifCodexKey = "notif_codex_enabled"

    private static let keychainService = "com.shmandel.credentials"

    // MARK: - Provisioning & 3-Tier Sideloadly Storage Bridge

    private static let provisioningEntitlements: [String: Any] = {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url),
              let startToken = "<?xml".data(using: .utf8),
              let endToken = "</plist>".data(using: .utf8),
              let startRange = data.range(of: startToken),
              let endRange = data.range(of: endToken, in: startRange.lowerBound..<data.endIndex) else {
            return [:]
        }
        let plistData = data.subdata(in: startRange.lowerBound..<endRange.upperBound)
        let parsed = try? PropertyListSerialization.propertyList(from: plistData, options: [], format: nil)
        let dict = parsed as? [String: Any] ?? [:]
        return (dict["Entitlements"] as? [String: Any]) ?? [:]
    }()

    static let resolvedAppGroupId: String? = {
        var candidates: [String] = []
        if let provisioned = provisioningEntitlements["com.apple.security.application-groups"] as? [String] {
            candidates.append(contentsOf: provisioned)
        }
        if let bundleId = Bundle.main.bundleIdentifier, !bundleId.isEmpty {
            let hostBundleId = bundleId.hasSuffix(".widget")
                ? String(bundleId.dropLast(".widget".count))
                : bundleId
            candidates.append("group.\(hostBundleId)")
        }
        candidates.append(defaultAppGroupId)

        var seen = Set<String>()
        for candidate in candidates where !candidate.isEmpty && seen.insert(candidate).inserted {
            if FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: candidate) != nil {
                return candidate
            }
        }
        return nil
    }()

    private static var keychainAccessGroup: String? {
        guard let groups = provisioningEntitlements["keychain-access-groups"] as? [String] else {
            return nil
        }
        if let exact = groups.first(where: { !$0.isEmpty && !$0.hasSuffix("*") }) {
            return exact
        }
        if let wildcard = groups.first(where: { $0.hasSuffix(".*") }) {
            let prefix = String(wildcard.dropLast(2))
            return prefix.isEmpty ? nil : "\(prefix).com.shmandel.shared"
        }
        return nil
    }

    static var defaults: UserDefaults {
        if let id = resolvedAppGroupId, let suite = UserDefaults(suiteName: id) {
            return suite
        }
        return .standard
    }

    static var containerURL: URL? {
        resolvedAppGroupId.flatMap { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0) }
    }

    static var appGroupStatusLabel: String {
        if resolvedAppGroupId != nil {
            return "Shared App Group"
        }
        if keychainAccessGroup != nil {
            return "Shared Keychain"
        }
        return "Standalone (Edit Widget)"
    }

    // MARK: - Keychain Bridge

    private static func saveKeychainValue(_ value: String, account: String) {
        guard let data = value.data(using: .utf8) else { return }

        func upsert(accessGroup: String?) -> OSStatus {
            var query: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: keychainService,
                kSecAttrAccount as String: account
            ]
            if let accessGroup {
                query[kSecAttrAccessGroup as String] = accessGroup
            }
            SecItemDelete(query as CFDictionary)
            var item = query
            item[kSecValueData as String] = data
            item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
            return SecItemAdd(item as CFDictionary, nil)
        }

        if let group = keychainAccessGroup {
            let status = upsert(accessGroup: group)
            if status == errSecSuccess { return }
        }
        _ = upsert(accessGroup: nil)
    }

    private static func loadKeychainValue(account: String) -> String? {
        func fetch(accessGroup: String?) -> String? {
            var query: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: keychainService,
                kSecAttrAccount as String: account,
                kSecReturnData as String: true,
                kSecMatchLimit as String: kSecMatchLimitOne
            ]
            if let accessGroup {
                query[kSecAttrAccessGroup as String] = accessGroup
            }
            var result: AnyObject?
            let status = SecItemCopyMatching(query as CFDictionary, &result)
            guard status == errSecSuccess,
                  let data = result as? Data,
                  let text = String(data: data, encoding: .utf8),
                  !text.isEmpty else {
                return nil
            }
            return text
        }

        if let group = keychainAccessGroup, let val = fetch(accessGroup: group) {
            return val
        }
        return fetch(accessGroup: nil)
    }

    // MARK: - Credentials

    static func saveWidgetOverride(baseURL: String, token: String) {
        let trimmedURL = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedToken = token.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedURL.isEmpty {
            defaults.set(trimmedURL, forKey: widgetOverrideBaseURLKey)
        }
        if !trimmedToken.isEmpty {
            defaults.set(trimmedToken, forKey: widgetOverrideTokenKey)
        }
    }

    static func loadCredentials(overrideBaseURL: String? = nil, overrideToken: String? = nil) -> (baseURL: String, token: String) {
        func clean(_ s: String?) -> String? {
            guard let s = s?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else { return nil }
            return s
        }
        func validURL(_ s: String?) -> String? {
            guard let s = clean(s), s != "http://192.168.1.100:8088" else { return nil }
            return s
        }

        let resolvedURL = validURL(overrideBaseURL)
            ?? validURL(defaults.string(forKey: widgetOverrideBaseURLKey))
            ?? validURL(defaults.string(forKey: baseURLKey))
            ?? validURL(loadKeychainValue(account: "baseURL"))
            ?? validURL(UserDefaults.standard.string(forKey: baseURLKey))
            ?? defaultBaseURL

        let resolvedToken = clean(overrideToken)
            ?? clean(defaults.string(forKey: widgetOverrideTokenKey))
            ?? clean(defaults.string(forKey: authTokenKey))
            ?? clean(loadKeychainValue(account: "authToken"))
            ?? clean(UserDefaults.standard.string(forKey: authTokenKey))
            ?? defaultToken

        return (resolvedURL, resolvedToken)
    }

    static func saveCredentials(baseURL: String, token: String) {
        defaults.set(baseURL, forKey: baseURLKey)
        defaults.set(token, forKey: authTokenKey)
        UserDefaults.standard.set(baseURL, forKey: baseURLKey)
        UserDefaults.standard.set(token, forKey: authTokenKey)
        saveKeychainValue(baseURL, account: "baseURL")
        saveKeychainValue(token, account: "authToken")
    }

    // MARK: - Interactive Widget State

    static var pulseViewMode: String {
        get {
            let v = defaults.string(forKey: pulseViewModeKey) ?? "auto"
            return (v == "photos" || v == "forge") ? v : "auto"
        }
        set {
            let normalized = (newValue == "photos" || newValue == "forge") ? newValue : "auto"
            defaults.set(normalized, forKey: pulseViewModeKey)
        }
    }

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
        return Set(defaults.stringArray(forKey: votedSpotIdsKey) ?? [])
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

    static var lastSyncError: String? {
        get {
            let raw = defaults.string(forKey: lastSyncErrorKey)
            return (raw?.isEmpty == false) ? raw : nil
        }
        set {
            if let newValue, !newValue.isEmpty {
                defaults.set(newValue, forKey: lastSyncErrorKey)
            } else {
                defaults.removeObject(forKey: lastSyncErrorKey)
            }
        }
    }

    // MARK: - Unseen Tracking

    static var seenRelicIds: Set<String> {
        Set(defaults.stringArray(forKey: seenRelicsKey) ?? [])
    }

    static func isRelicSeen(_ id: String) -> Bool {
        seenRelicIds.contains(id)
    }

    static func markRelicSeen(_ id: String) {
        guard !id.isEmpty else { return }
        var arr = defaults.stringArray(forKey: seenRelicsKey) ?? []
        if !arr.contains(id) {
            arr.append(id)
            if arr.count > 200 {
                arr = Array(arr.suffix(200))
            }
            defaults.set(arr, forKey: seenRelicsKey)
        }
    }

    static func seedInitialSeenRelicsIfNeeded(_ relics: [RelicDTO]) {
        guard !defaults.bool(forKey: seenSeededKey) else { return }
        defaults.set(true, forKey: seenSeededKey)
        let now = Date()
        var seeded: [String] = []
        for relic in relics where relic.status == "CRYSTALLIZED" {
            if let crys = WidgetSnapshotStore.parseISO8601(relic.crystallizedAt ?? relic.createdAt),
               now.timeIntervalSince(crys) >= 86400 {
                seeded.append(relic.id)
            }
        }
        if !seeded.isEmpty {
            defaults.set(Array(seeded.prefix(200)), forKey: seenRelicsKey)
        }
    }

    static func isQuestSeen(id: String, step: Int) -> Bool {
        let key = "\(id):\(step)"
        return (defaults.stringArray(forKey: seenQuestsKey) ?? []).contains(key)
    }

    static func markQuestSeen(id: String, step: Int) {
        guard !id.isEmpty else { return }
        let key = "\(id):\(step)"
        var arr = defaults.stringArray(forKey: seenQuestsKey) ?? []
        if !arr.contains(key) {
            arr.append(key)
            if arr.count > 100 { arr = Array(arr.suffix(100)) }
            defaults.set(arr, forKey: seenQuestsKey)
        }
    }

    static func isDraftSeen(id: String, status: String, partnerLocked: Bool) -> Bool {
        let key = "\(id):\(status):\(partnerLocked)"
        return (defaults.stringArray(forKey: seenDraftsKey) ?? []).contains(key)
    }

    static func markDraftSeen(id: String, status: String, partnerLocked: Bool) {
        guard !id.isEmpty else { return }
        let key = "\(id):\(status):\(partnerLocked)"
        var arr = defaults.stringArray(forKey: seenDraftsKey) ?? []
        if !arr.contains(key) {
            arr.append(key)
            if arr.count > 100 { arr = Array(arr.suffix(100)) }
            defaults.set(arr, forKey: seenDraftsKey)
        }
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
    case unseenRelic
    case partnerLocked
    case unseenQuest
    case unseenDraft
    case questActive
    case draftActive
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
    let isSpicy: Bool
    let u1BlurThumbFilename: String?
    let u2BlurThumbFilename: String?

    init(
        id: String,
        caption: String?,
        u1Caption: String?,
        u2Caption: String?,
        u1ThumbFilename: String?,
        u2ThumbFilename: String?,
        dateLabel: String,
        crystallizedAt: Date?,
        isSpicy: Bool = false,
        u1BlurThumbFilename: String? = nil,
        u2BlurThumbFilename: String? = nil
    ) {
        self.id = id
        self.caption = caption
        self.u1Caption = u1Caption
        self.u2Caption = u2Caption
        self.u1ThumbFilename = u1ThumbFilename
        self.u2ThumbFilename = u2ThumbFilename
        self.dateLabel = dateLabel
        self.crystallizedAt = crystallizedAt
        self.isSpicy = isSpicy
        self.u1BlurThumbFilename = u1BlurThumbFilename
        self.u2BlurThumbFilename = u2BlurThumbFilename
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        caption = try c.decodeIfPresent(String.self, forKey: .caption)
        u1Caption = try c.decodeIfPresent(String.self, forKey: .u1Caption)
        u2Caption = try c.decodeIfPresent(String.self, forKey: .u2Caption)
        u1ThumbFilename = try c.decodeIfPresent(String.self, forKey: .u1ThumbFilename)
        u2ThumbFilename = try c.decodeIfPresent(String.self, forKey: .u2ThumbFilename)
        dateLabel = try c.decode(String.self, forKey: .dateLabel)
        crystallizedAt = try c.decodeIfPresent(Date.self, forKey: .crystallizedAt)
        isSpicy = try c.decodeIfPresent(Bool.self, forKey: .isSpicy) ?? false
        u1BlurThumbFilename = try c.decodeIfPresent(String.self, forKey: .u1BlurThumbFilename)
        u2BlurThumbFilename = try c.decodeIfPresent(String.self, forKey: .u2BlurThumbFilename)
    }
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
    let pendingIsSpicy: Bool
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
    let draftStatus: String?
    let draftFogOfWar: Bool
    let draftPartnerLocked: Bool
    let draftMyLocked: Bool
    let draftCandidates: [WidgetSpotItem]
    let recentRelics: [WidgetRelicItem]
    let totalRelicCount: Int
    let hasUnseenRelic: Bool
    let unseenRelicCount: Int
    let hasUnseenQuest: Bool
    let hasUnseenDraft: Bool
    let syncError: String?
    let caption: String?
    let u1ThumbFilename: String?
    let u2ThumbFilename: String?
    let updatedAt: Date

    init(
        state: WidgetPriorityState,
        relicId: String?,
        pendingIsSpicy: Bool = false,
        expiresAt: Date?,
        waitingPartnerRelicCount: Int,
        questId: String?,
        questTitle: String?,
        questClue: String?,
        questFogOfWar: Bool,
        questCurrentStep: Int,
        questTotalSteps: Int,
        questUnlockedWaypoints: [WidgetWaypointItem],
        draftId: String?,
        draftStatus: String?,
        draftFogOfWar: Bool,
        draftPartnerLocked: Bool,
        draftMyLocked: Bool,
        draftCandidates: [WidgetSpotItem],
        recentRelics: [WidgetRelicItem],
        totalRelicCount: Int,
        hasUnseenRelic: Bool,
        unseenRelicCount: Int,
        hasUnseenQuest: Bool,
        hasUnseenDraft: Bool,
        syncError: String?,
        caption: String?,
        u1ThumbFilename: String?,
        u2ThumbFilename: String?,
        updatedAt: Date
    ) {
        self.state = state
        self.relicId = relicId
        self.pendingIsSpicy = pendingIsSpicy
        self.expiresAt = expiresAt
        self.waitingPartnerRelicCount = waitingPartnerRelicCount
        self.questId = questId
        self.questTitle = questTitle
        self.questClue = questClue
        self.questFogOfWar = questFogOfWar
        self.questCurrentStep = questCurrentStep
        self.questTotalSteps = questTotalSteps
        self.questUnlockedWaypoints = questUnlockedWaypoints
        self.draftId = draftId
        self.draftStatus = draftStatus
        self.draftFogOfWar = draftFogOfWar
        self.draftPartnerLocked = draftPartnerLocked
        self.draftMyLocked = draftMyLocked
        self.draftCandidates = draftCandidates
        self.recentRelics = recentRelics
        self.totalRelicCount = totalRelicCount
        self.hasUnseenRelic = hasUnseenRelic
        self.unseenRelicCount = unseenRelicCount
        self.hasUnseenQuest = hasUnseenQuest
        self.hasUnseenDraft = hasUnseenDraft
        self.syncError = syncError
        self.caption = caption
        self.u1ThumbFilename = u1ThumbFilename
        self.u2ThumbFilename = u2ThumbFilename
        self.updatedAt = updatedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        state = try c.decode(WidgetPriorityState.self, forKey: .state)
        relicId = try c.decodeIfPresent(String.self, forKey: .relicId)
        pendingIsSpicy = try c.decodeIfPresent(Bool.self, forKey: .pendingIsSpicy) ?? false
        expiresAt = try c.decodeIfPresent(Date.self, forKey: .expiresAt)
        waitingPartnerRelicCount = try c.decodeIfPresent(Int.self, forKey: .waitingPartnerRelicCount) ?? 0
        questId = try c.decodeIfPresent(String.self, forKey: .questId)
        questTitle = try c.decodeIfPresent(String.self, forKey: .questTitle)
        questClue = try c.decodeIfPresent(String.self, forKey: .questClue)
        questFogOfWar = try c.decodeIfPresent(Bool.self, forKey: .questFogOfWar) ?? false
        questCurrentStep = try c.decodeIfPresent(Int.self, forKey: .questCurrentStep) ?? 0
        questTotalSteps = try c.decodeIfPresent(Int.self, forKey: .questTotalSteps) ?? 1
        questUnlockedWaypoints = try c.decodeIfPresent([WidgetWaypointItem].self, forKey: .questUnlockedWaypoints) ?? []
        draftId = try c.decodeIfPresent(String.self, forKey: .draftId)
        draftStatus = try c.decodeIfPresent(String.self, forKey: .draftStatus)
        draftFogOfWar = try c.decodeIfPresent(Bool.self, forKey: .draftFogOfWar) ?? false
        draftPartnerLocked = try c.decodeIfPresent(Bool.self, forKey: .draftPartnerLocked) ?? false
        draftMyLocked = try c.decodeIfPresent(Bool.self, forKey: .draftMyLocked) ?? false
        draftCandidates = try c.decodeIfPresent([WidgetSpotItem].self, forKey: .draftCandidates) ?? []
        recentRelics = try c.decodeIfPresent([WidgetRelicItem].self, forKey: .recentRelics) ?? []
        totalRelicCount = try c.decodeIfPresent(Int.self, forKey: .totalRelicCount) ?? 0
        hasUnseenRelic = try c.decodeIfPresent(Bool.self, forKey: .hasUnseenRelic) ?? false
        unseenRelicCount = try c.decodeIfPresent(Int.self, forKey: .unseenRelicCount) ?? 0
        hasUnseenQuest = try c.decodeIfPresent(Bool.self, forKey: .hasUnseenQuest) ?? false
        hasUnseenDraft = try c.decodeIfPresent(Bool.self, forKey: .hasUnseenDraft) ?? false
        syncError = try c.decodeIfPresent(String.self, forKey: .syncError)
        caption = try c.decodeIfPresent(String.self, forKey: .caption)
        u1ThumbFilename = try c.decodeIfPresent(String.self, forKey: .u1ThumbFilename)
        u2ThumbFilename = try c.decodeIfPresent(String.self, forKey: .u2ThumbFilename)
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
    }

    static var empty: WidgetSnapshot {
        WidgetSnapshot(
            state: .empty,
            relicId: nil,
            pendingIsSpicy: false,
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
            draftStatus: nil,
            draftFogOfWar: false,
            draftPartnerLocked: false,
            draftMyLocked: false,
            draftCandidates: [],
            recentRelics: [],
            totalRelicCount: 0,
            hasUnseenRelic: false,
            unseenRelicCount: 0,
            hasUnseenQuest: false,
            hasUnseenDraft: false,
            syncError: ShmandelShared.lastSyncError,
            caption: nil,
            u1ThumbFilename: nil,
            u2ThumbFilename: nil,
            updatedAt: Date()
        )
    }

    var hasAnythingUnseen: Bool {
        state == .unexposedPending || hasUnseenRelic || hasUnseenQuest || hasUnseenDraft || draftPartnerLocked
    }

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
            let spicy = relic.spicy
            return WidgetRelicItem(
                id: relic.id,
                caption: spicy ? nil : (parts.isEmpty ? nil : parts.joined(separator: " / ")),
                u1Caption: spicy ? nil : ((c1?.isEmpty == false) ? c1 : nil),
                u2Caption: spicy ? nil : ((c2?.isEmpty == false) ? c2 : nil),
                u1ThumbFilename: spicy ? nil : (relic.u1Thumb ?? relic.u1Photo),
                u2ThumbFilename: spicy ? nil : (relic.u2Thumb ?? relic.u2Photo),
                dateLabel: WidgetSnapshotStore.formatFilmDate(crysDate),
                crystallizedAt: crysDate,
                isSpicy: spicy,
                u1BlurThumbFilename: relic.u1BlurThumb,
                u2BlurThumbFilename: relic.u2BlurThumb
            )
        }

        let unseenRelicCount = crystallizedSorted.filter { !ShmandelShared.isRelicSeen($0.id) }.count
        let unseenNewestRelic = recentRelics.first { !ShmandelShared.isRelicSeen($0.id) }
        let hasUnseenRelic = unseenRelicCount > 0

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

        let hasUnseenQuest: Bool = {
            guard let q = activeQuest, questIsActive else { return false }
            return !ShmandelShared.isQuestSeen(id: q.id, step: q.currentStep)
        }()

        let hasUnseenDraft: Bool = {
            guard let d = activeDraft, draftIsOpen, !d.myLocked else { return false }
            let votedIds = ShmandelShared.votedSpotIds(for: d.id)
            let hasUnvoted = draftCandidates.contains { !votedIds.contains($0.id) }
            return !ShmandelShared.isDraftSeen(id: d.id, status: d.status, partnerLocked: d.partnerLocked) || hasUnvoted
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
        } else if let unseenRelic = unseenNewestRelic {
            priorityState = .unseenRelic
            activeRelicId = unseenRelic.id
            activeExpiresAt = nil
        } else if let draft = activeDraft, draftIsOpen, draft.partnerLocked, !draft.myLocked {
            priorityState = .partnerLocked
            activeRelicId = nil
            activeExpiresAt = nil
        } else if questIsActive && hasUnseenQuest {
            priorityState = .unseenQuest
            activeRelicId = nil
            activeExpiresAt = nil
        } else if let draft = activeDraft, draftIsOpen, !draft.myLocked, hasUnseenDraft {
            priorityState = .unseenDraft
            activeRelicId = nil
            activeExpiresAt = nil
        } else if questIsActive {
            priorityState = .questActive
            activeRelicId = nil
            activeExpiresAt = nil
        } else if let draft = activeDraft, draftIsOpen, !draft.myLocked {
            priorityState = .draftActive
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
            pendingIsSpicy: pendingUnexposed?.spicy ?? false,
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
            draftStatus: draftIsOpen ? activeDraft?.status : nil,
            draftFogOfWar: draftIsOpen ? (activeDraft?.fogOfWar ?? false) : false,
            draftPartnerLocked: draftIsOpen ? (activeDraft?.partnerLocked ?? false) : false,
            draftMyLocked: draftIsOpen ? (activeDraft?.myLocked ?? false) : false,
            draftCandidates: draftCandidates,
            recentRelics: recentRelics,
            totalRelicCount: crystallizedSorted.count,
            hasUnseenRelic: hasUnseenRelic,
            unseenRelicCount: unseenRelicCount,
            hasUnseenQuest: hasUnseenQuest,
            hasUnseenDraft: hasUnseenDraft,
            syncError: ShmandelShared.lastSyncError,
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

    static func downsampleData(_ data: Data, maxDimension: Int = 280) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            return UIImage(data: data)
        }
        let options: [CFString: Any] = [
            kCGImageSourceThumbnailMaxPixelSize: maxDimension,
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: false
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return UIImage(data: data)
        }
        return UIImage(cgImage: cgImage)
    }

    @discardableResult
    static func saveThumbData(_ data: Data, relicId: String, slot: String) -> UIImage? {
        guard let url = thumbURL(relicId: relicId, slot: slot),
              let downsampled = downsampleData(data, maxDimension: 280),
              let jpeg = downsampled.jpegData(compressionQuality: 0.72) else {
            return nil
        }
        try? jpeg.write(to: url, options: .atomic)
        return downsampled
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

    static func syncRelicThumbs(
        relics: [WidgetRelicItem],
        priorityRelicId: String? = nil,
        maxRelics: Int = 3,
        api: ApiClient
    ) async {
        let keepIds = Set(relics.prefix(5).map(\.id))

        var ordered: [WidgetRelicItem] = []
        if let priorityRelicId, let match = relics.first(where: { $0.id == priorityRelicId }) {
            ordered.append(match)
        }
        for item in relics where !ordered.contains(where: { $0.id == item.id }) {
            ordered.append(item)
        }
        let downloadTargets = Array(ordered.prefix(max(1, maxRelics)))

        // Priority relic first so widget timeline renders crisp photos immediately.
        if let first = downloadTargets.first {
            let f1 = first.isSpicy ? first.u1BlurThumbFilename : first.u1ThumbFilename
            let f2 = first.isSpicy ? first.u2BlurThumbFilename : first.u2ThumbFilename
            await withTaskGroup(of: Void.self) { group in
                if let f1, !hasThumb(relicId: first.id, slot: "u1") {
                    group.addTask {
                        if let data = await api.loadImageData(filename: f1, timeout: 5) {
                            saveThumbData(data, relicId: first.id, slot: "u1")
                        }
                    }
                }
                if let f2, !hasThumb(relicId: first.id, slot: "u2") {
                    group.addTask {
                        if let data = await api.loadImageData(filename: f2, timeout: 5) {
                            saveThumbData(data, relicId: first.id, slot: "u2")
                        }
                    }
                }
            }
        }

        // Backfill next up to (maxRelics - 1) recent relics concurrently.
        let rest = Array(downloadTargets.dropFirst())
        if !rest.isEmpty {
            await withTaskGroup(of: Void.self) { group in
                for relic in rest {
                    let f1 = relic.isSpicy ? relic.u1BlurThumbFilename : relic.u1ThumbFilename
                    let f2 = relic.isSpicy ? relic.u2BlurThumbFilename : relic.u2ThumbFilename
                    if let f1, !hasThumb(relicId: relic.id, slot: "u1") {
                        group.addTask {
                            if let data = await api.loadImageData(filename: f1, timeout: 5) {
                                saveThumbData(data, relicId: relic.id, slot: "u1")
                            }
                        }
                    }
                    if let f2, !hasThumb(relicId: relic.id, slot: "u2") {
                        group.addTask {
                            if let data = await api.loadImageData(filename: f2, timeout: 5) {
                                saveThumbData(data, relicId: relic.id, slot: "u2")
                            }
                        }
                    }
                }
            }
        }

        pruneThumbs(keeping: keepIds)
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
    static func capture(relicId: String? = nil, questId: String? = nil, source: String? = nil) -> URL {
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
        if let source, !source.isEmpty {
            items.append(URLQueryItem(name: "source", value: source))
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
