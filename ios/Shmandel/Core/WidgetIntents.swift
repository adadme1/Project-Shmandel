import AppIntents
import Foundation
import WidgetKit

enum WidgetSyncRunner {
    @discardableResult
    static func syncFromBackend(
        overrideBaseURL: String? = nil,
        overrideToken: String? = nil,
        feedbackOnSuccess: String? = nil
    ) async -> Bool {
        let creds = ShmandelShared.loadCredentials(
            overrideBaseURL: overrideBaseURL,
            overrideToken: overrideToken
        )
        let api = ApiClient(baseURL: creds.baseURL, token: creds.token, timeout: 6)
        do {
            async let meReq = api.me()
            async let relicsReq = api.getRelics()
            async let questReq = api.getActiveQuest()
            async let draftReq = api.getActiveDraft()

            let me = try await meReq
            let relics = try await relicsReq
            let quest = try await questReq
            let draft = try await draftReq

            ShmandelShared.lastSyncError = nil
            ShmandelShared.seedInitialSeenRelicsIfNeeded(relics)

            let snapshot = WidgetSnapshot.build(
                me: me,
                relics: relics,
                activeQuest: quest,
                activeDraft: draft
            )
            WidgetSnapshotStore.saveSnapshot(snapshot)

            let priorityRelicId = snapshot.selectedRelic(index: ShmandelShared.pulseRelicIndex)?.id
                ?? snapshot.recentRelics.first?.id
            await WidgetSnapshotStore.syncRelicThumbs(
                relics: snapshot.recentRelics,
                priorityRelicId: priorityRelicId,
                api: api
            )
            await NotificationManager.shared.processUpdate(
                me: me,
                relics: relics,
                activeQuest: quest,
                activeDraft: draft
            )
            if let feedbackOnSuccess {
                ShmandelShared.setActionFeedback(feedbackOnSuccess)
            }
            WidgetCenter.shared.reloadAllTimelines()
            return true
        } catch let ApiError.httpStatus(code, _) where code == 401 || code == 403 {
            ShmandelShared.lastSyncError = "401 · Edit Widget token"
            return false
        } catch {
            ShmandelShared.lastSyncError = "Offline"
            return false
        }
    }
}

struct RefreshShmandelWidgetIntent: AppIntent {
    static var title: LocalizedStringResource = "Refresh Shmandel Widget"
    static var description = IntentDescription("Syncs your latest Darkroom, Quest, Forge, and Codex state.")
    static var openAppWhenRun: Bool = false

    init() {}

    func perform() async throws -> some IntentResult {
        let ok = await WidgetSyncRunner.syncFromBackend(feedbackOnSuccess: "Synced")
        if !ok {
            ShmandelShared.setActionFeedback(ShmandelShared.lastSyncError ?? "Offline")
            WidgetCenter.shared.reloadAllTimelines()
        }
        return .result()
    }
}

struct SwitchWidgetModeIntent: AppIntent {
    static var title: LocalizedStringResource = "Switch Widget View Mode"
    static var description = IntentDescription("Switches between Auto adaptive priority, Photos, and Forge.")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Mode")
    var mode: String

    init() {
        self.mode = "auto"
    }

    init(mode: String) {
        self.mode = mode
    }

    func perform() async throws -> some IntentResult {
        ShmandelShared.pulseViewMode = mode
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

struct MarkWidgetItemSeenIntent: AppIntent {
    static var title: LocalizedStringResource = "Mark Item Seen"
    static var description = IntentDescription("Marks the current unseen item as seen so the next item rises.")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Kind")
    var kind: String

    @Parameter(title: "Item ID")
    var itemId: String

    @Parameter(title: "Step")
    var step: Int

    @Parameter(title: "Status")
    var status: String

    @Parameter(title: "Partner Locked")
    var partnerLocked: Bool

    init() {
        self.kind = "relic"
        self.itemId = ""
        self.step = 0
        self.status = ""
        self.partnerLocked = false
    }

    init(kind: String, itemId: String, step: Int = 0, status: String = "", partnerLocked: Bool = false) {
        self.kind = kind
        self.itemId = itemId
        self.step = step
        self.status = status
        self.partnerLocked = partnerLocked
    }

    func perform() async throws -> some IntentResult {
        switch kind {
        case "relic":
            ShmandelShared.markRelicSeen(itemId)
        case "quest":
            ShmandelShared.markQuestSeen(id: itemId, step: step)
        case "draft":
            ShmandelShared.markDraftSeen(id: itemId, status: status, partnerLocked: partnerLocked)
        default:
            break
        }
        let ok = await WidgetSyncRunner.syncFromBackend(feedbackOnSuccess: "Marked seen")
        if !ok {
            ShmandelShared.setActionFeedback("Marked seen")
            WidgetCenter.shared.reloadAllTimelines()
        }
        return .result()
    }
}

struct CycleRelicIntent: AppIntent {
    static var title: LocalizedStringResource = "Cycle Crystallized Relic"
    static var description = IntentDescription("Steps forward or backward through recent crystallized relics.")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Step")
    var step: Int

    @Parameter(title: "Target")
    var target: String

    init() {
        self.step = 1
        self.target = "pulse"
    }

    init(step: Int, target: String) {
        self.step = step
        self.target = target
    }

    func perform() async throws -> some IntentResult {
        let snapshot = WidgetSnapshotStore.loadSnapshot()
        let count = max(1, snapshot?.recentRelics.count ?? 0)
        let nextIndex: Int
        if target == "polaroid" {
            let current = ShmandelShared.polaroidRelicIndex
            nextIndex = ((current + step) % count + count) % count
            ShmandelShared.polaroidRelicIndex = nextIndex
        } else {
            let current = ShmandelShared.pulseRelicIndex
            nextIndex = ((current + step) % count + count) % count
            ShmandelShared.pulseRelicIndex = nextIndex
        }

        if let relic = snapshot?.selectedRelic(index: nextIndex),
           (!WidgetSnapshotStore.hasThumb(relicId: relic.id, slot: "u1") ||
            !WidgetSnapshotStore.hasThumb(relicId: relic.id, slot: "u2")) {
            let creds = ShmandelShared.loadCredentials()
            let api = ApiClient(baseURL: creds.baseURL, token: creds.token)
            await WidgetSnapshotStore.syncRelicThumbs(
                relics: snapshot?.recentRelics ?? [relic],
                priorityRelicId: relic.id,
                api: api
            )
        }

        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

struct TogglePolaroidFrameModeIntent: AppIntent {
    static var title: LocalizedStringResource = "Toggle Polaroid Frame"
    static var description = IntentDescription("Cycles between dual split, Frame 1, and Frame 2.")
    static var openAppWhenRun: Bool = false

    init() {}

    func perform() async throws -> some IntentResult {
        ShmandelShared.polaroidFrameMode = (ShmandelShared.polaroidFrameMode + 1) % 3
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

struct CycleQuestClueIntent: AppIntent {
    static var title: LocalizedStringResource = "Cycle Unlocked Quest Clue"
    static var description = IntentDescription("Steps through clues unlocked so far on the active quest.")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Step")
    var step: Int

    init() {
        self.step = 1
    }

    init(step: Int) {
        self.step = step
    }

    func perform() async throws -> some IntentResult {
        guard let snapshot = WidgetSnapshotStore.loadSnapshot(),
              let questId = snapshot.questId else {
            return .result()
        }
        let maxStep = max(0, snapshot.questCurrentStep)
        let current = ShmandelShared.questClueStep(for: questId, maxStep: maxStep)
        let count = maxStep + 1
        let next = ((current + step) % count + count) % count
        ShmandelShared.setQuestClueStep(next, for: questId)
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

struct VoteCandidateIntent: AppIntent {
    static var title: LocalizedStringResource = "Vote on Draft Spot"
    static var description = IntentDescription("Casts a Pass, Yes, or Super vote from the Forge widget.")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Draft ID")
    var draftId: String

    @Parameter(title: "Spot ID")
    var spotId: String

    @Parameter(title: "Vote")
    var vote: String

    init() {
        self.draftId = ""
        self.spotId = ""
        self.vote = "YES"
    }

    init(draftId: String, spotId: String, vote: String) {
        self.draftId = draftId
        self.spotId = spotId
        self.vote = vote
    }

    func perform() async throws -> some IntentResult {
        guard !draftId.isEmpty, !spotId.isEmpty else { return .result() }
        let creds = ShmandelShared.loadCredentials()
        let api = ApiClient(baseURL: creds.baseURL, token: creds.token)
        do {
            try await api.voteDraft(draftId: draftId, spotId: spotId, vote: vote)
            ShmandelShared.recordVote(draftId: draftId, spotId: spotId)
            switch vote {
            case "SUPER": ShmandelShared.setActionFeedback("Voted Super ★")
            case "YES": ShmandelShared.setActionFeedback("Voted Yes ✓")
            default: ShmandelShared.setActionFeedback("Passed")
            }
        } catch {
            ShmandelShared.setActionFeedback("Vote failed")
        }
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

struct LockDraftIntent: AppIntent {
    static var title: LocalizedStringResource = "Lock In Forge Votes"
    static var description = IntentDescription("Locks in your secret votes to reveal the matched quest.")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Draft ID")
    var draftId: String

    init() {
        self.draftId = ""
    }

    init(draftId: String) {
        self.draftId = draftId
    }

    func perform() async throws -> some IntentResult {
        guard !draftId.isEmpty else { return .result() }
        let creds = ShmandelShared.loadCredentials()
        let api = ApiClient(baseURL: creds.baseURL, token: creds.token)
        do {
            let res = try await api.lockDraft(draftId: draftId)
            let msg = res.quest != nil ? "Matched! Quest ready" : "Votes locked in"
            await WidgetSyncRunner.syncFromBackend(feedbackOnSuccess: msg)
        } catch {
            ShmandelShared.setActionFeedback("Lock failed")
            WidgetCenter.shared.reloadAllTimelines()
        }
        return .result()
    }
}
