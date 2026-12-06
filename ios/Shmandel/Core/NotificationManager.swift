import Foundation
import UserNotifications

enum ShmandelNotificationCategory {
    static let darkroom = "SHMANDEL_DARKROOM"
    static let redroom = "SHMANDEL_REDROOM"
    static let forge = "SHMANDEL_FORGE"
    static let codex = "SHMANDEL_CODEX"

    static let openCaptureAction = "OPEN_CAPTURE"
    static let openRedRoomAction = "OPEN_REDROOM"
    static let openForgeAction = "OPEN_FORGE"
    static let openCodexAction = "OPEN_CODEX"
}

final class NotificationManager {
    static let shared = NotificationManager()

    private let center = UNUserNotificationCenter.current()

    private let baselineSeededKey = "notif_baseline_seeded"
    private let seenUnexposedKey = "notif_seen_unexposed_ids"
    private let seenCrystallizedKey = "notif_seen_crystallized_ids"
    private let lastPartnerLockedDraftKey = "notif_last_partner_locked_draft_id"
    private let lastQuestIdKey = "notif_last_quest_id"

    private let expiryIdentifierPrefix = "shmandel-expiry-"
    private let spicyBurstPrefix = "shmandel-spicy-burst-"

    private var redRoomSound: UNNotificationSound {
        UNNotificationSound(named: UNNotificationSoundName("redroom_pulse.wav"))
    }

    private init() {}

    func registerCategories() {
        let captureAction = UNNotificationAction(
            identifier: ShmandelNotificationCategory.openCaptureAction,
            title: "Expose Now",
            options: [.foreground]
        )
        let darkroomCategory = UNNotificationCategory(
            identifier: ShmandelNotificationCategory.darkroom,
            actions: [captureAction],
            intentIdentifiers: [],
            options: []
        )

        let redRoomAction = UNNotificationAction(
            identifier: ShmandelNotificationCategory.openRedRoomAction,
            title: "Enter Red Room",
            options: [.foreground]
        )
        let redRoomCategory = UNNotificationCategory(
            identifier: ShmandelNotificationCategory.redroom,
            actions: [redRoomAction],
            intentIdentifiers: [],
            options: []
        )

        let forgeAction = UNNotificationAction(
            identifier: ShmandelNotificationCategory.openForgeAction,
            title: "Open Forge",
            options: [.foreground]
        )
        let forgeCategory = UNNotificationCategory(
            identifier: ShmandelNotificationCategory.forge,
            actions: [forgeAction],
            intentIdentifiers: [],
            options: []
        )

        let codexAction = UNNotificationAction(
            identifier: ShmandelNotificationCategory.openCodexAction,
            title: "View Relic",
            options: [.foreground]
        )
        let codexCategory = UNNotificationCategory(
            identifier: ShmandelNotificationCategory.codex,
            actions: [codexAction],
            intentIdentifiers: [],
            options: []
        )

        center.setNotificationCategories([darkroomCategory, redRoomCategory, forgeCategory, codexCategory])
    }

    func authorizationStatus() async -> UNAuthorizationStatus {
        let settings = await center.notificationSettings()
        return settings.authorizationStatus
    }

    func requestAuthorization() async -> Bool {
        registerCategories()
        do {
            return try await center.requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            return false
        }
    }

    func requestAuthorizationIfNeeded() async {
        registerCategories()
        let status = await authorizationStatus()
        if status == .notDetermined {
            _ = await requestAuthorization()
        }
    }

    func sendTestNotification() async -> Bool {
        registerCategories()
        var status = await authorizationStatus()
        if status == .notDetermined {
            let granted = await requestAuthorization()
            if !granted { return false }
            status = await authorizationStatus()
        }
        guard isAuthorized(status) else { return false }

        let content = UNMutableNotificationContent()
        content.title = "Shmandel"
        content.body = "Candlelight alerts are active on this iPhone."
        content.sound = .default
        content.categoryIdentifier = ShmandelNotificationCategory.codex
        content.userInfo = ["deeplink": ShmandelWidgetURL.codex().absoluteString]

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1.0, repeats: false)
        let request = UNNotificationRequest(
            identifier: "shmandel-test-\(UUID().uuidString)",
            content: content,
            trigger: trigger
        )
        do {
            try await center.add(request)
            return true
        } catch {
            return false
        }
    }

    func sendSpicyTestNotification() async -> Bool {
        registerCategories()
        var status = await authorizationStatus()
        if status == .notDetermined {
            let granted = await requestAuthorization()
            if !granted { return false }
            status = await authorizationStatus()
        }
        guard isAuthorized(status) else { return false }

        let content = UNMutableNotificationContent()
        content.title = "Red Room"
        content.body = "Velvet film waiting · Expose your half"
        content.sound = redRoomSound
        content.categoryIdentifier = ShmandelNotificationCategory.redroom
        content.userInfo = ["deeplink": ShmandelWidgetURL.codex().absoluteString]

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1.0, repeats: false)
        let request = UNNotificationRequest(
            identifier: "shmandel-spicy-test-\(UUID().uuidString)",
            content: content,
            trigger: trigger
        )
        do {
            try await center.add(request)
            return true
        } catch {
            return false
        }
    }

    func cancelSpicyBursts() {
        let prefix = spicyBurstPrefix
        center.getPendingNotificationRequests { [center] requests in
            let ids = requests
                .map(\.identifier)
                .filter { $0.hasPrefix(prefix) }
            if !ids.isEmpty {
                center.removePendingNotificationRequests(withIdentifiers: ids)
            }
        }
    }

    func processUpdate(
        me: MeDTO?,
        relics: [RelicDTO],
        activeQuest: QuestDTO?,
        activeDraft: DraftDTO?
    ) async {
        let defaults = ShmandelShared.defaults
        let now = Date()
        let userId = me?.id

        let pendingUnexposed = relics.filter { relic in
            guard relic.status == "DEVELOPING" else { return false }
            guard relic.isPartnerSubmitted(currentUserId: userId) && !relic.mySubmitted(currentUserId: userId) else {
                return false
            }
            if let exp = WidgetSnapshotStore.parseISO8601(relic.expiresAt), exp <= now {
                return false
            }
            return true
        }

        let crystallized = relics.filter { $0.status == "CRYSTALLIZED" }
        let partnerLockedWaiting: Bool = {
            guard let draft = activeDraft else { return false }
            return draft.partnerLocked
                && !draft.myLocked
                && draft.status != "MATCHED"
                && draft.status != "CANCELLED"
        }()

        // Baseline seed on very first run so historical relics/active quest don't fire retroactively.
        if !defaults.bool(forKey: baselineSeededKey) {
            defaults.set(true, forKey: baselineSeededKey)
            defaults.set(Array(crystallized.map(\.id).prefix(100)), forKey: seenCrystallizedKey)
            if let q = activeQuest, q.status == "ACTIVE" {
                defaults.set(q.id, forKey: lastQuestIdKey)
            }
        }

        let status = await authorizationStatus()
        let canDeliver = isAuthorized(status)

        // Update app badge count on iOS 17+
        if #available(iOS 17.0, *), canDeliver {
            let badgeCount = pendingUnexposed.count + (partnerLockedWaiting ? 1 : 0)
            try? await center.setBadgeCount(badgeCount)
        }

        // 1. RELIC_UNEXPOSED + Darkroom 2h expiry reminders
        var seenUnexposed = Set(defaults.stringArray(forKey: seenUnexposedKey) ?? [])
        for relic in pendingUnexposed {
            if !seenUnexposed.contains(relic.id) {
                seenUnexposed.insert(relic.id)
                if canDeliver && ShmandelShared.notifDarkroomEnabled {
                    let remaining = remainingText(until: WidgetSnapshotStore.parseISO8601(relic.expiresAt), now: now)
                    if relic.spicy {
                        let body = remaining.map { "Velvet film waiting · \($0) left" }
                            ?? "Velvet film waiting · Expose your half"
                        let delays: [TimeInterval] = [0.5, 2.8, 5.2, 7.6]
                        for (idx, delay) in delays.enumerated() {
                            await scheduleNotification(
                                id: "\(spicyBurstPrefix)\(relic.id)-\(idx)",
                                title: "Red Room",
                                body: body,
                                sound: redRoomSound,
                                category: ShmandelNotificationCategory.redroom,
                                deeplink: ShmandelWidgetURL.capture(relicId: relic.id).absoluteString,
                                delay: delay
                            )
                        }
                    } else {
                        let body = remaining.map { "\($0) left to expose your half together." }
                            ?? "Take your photo to reveal both frames together."
                        await scheduleImmediate(
                            id: "shmandel-unexposed-\(relic.id)",
                            title: "Darkroom · Partner snapped a moment",
                            body: body,
                            category: ShmandelNotificationCategory.darkroom,
                            deeplink: ShmandelWidgetURL.capture(relicId: relic.id).absoluteString
                        )
                    }
                }
            }
        }
        // Keep only still-pending IDs + cap size cleanly
        let activePendingIds = Set(pendingUnexposed.map(\.id))
        defaults.set(Array(seenUnexposed.intersection(activePendingIds)), forKey: seenUnexposedKey)

        await syncExpiryReminders(pendingUnexposed: pendingUnexposed, now: now, canDeliver: canDeliver)

        // 2. RELIC_CRYSTALLIZED
        var seenCrystallized = defaults.stringArray(forKey: seenCrystallizedKey) ?? []
        var seenCrystallizedSet = Set(seenCrystallized)
        for relic in crystallized where !seenCrystallizedSet.contains(relic.id) {
            seenCrystallizedSet.insert(relic.id)
            seenCrystallized.append(relic.id)
            if canDeliver && ShmandelShared.notifCodexEnabled {
                if relic.spicy {
                    let delays: [TimeInterval] = [0.5, 2.8]
                    for (idx, delay) in delays.enumerated() {
                        await scheduleNotification(
                            id: "\(spicyBurstPrefix)crys-\(relic.id)-\(idx)",
                            title: "Red Room",
                            body: "Velvet film developed · Hold inside app to reveal",
                            sound: redRoomSound,
                            category: ShmandelNotificationCategory.redroom,
                            deeplink: ShmandelWidgetURL.codex(relicId: relic.id).absoluteString,
                            delay: delay
                        )
                    }
                } else {
                    let parts = [relic.u1Caption, relic.u2Caption]
                        .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
                        .filter { !$0.isEmpty }
                    let body = parts.isEmpty
                        ? "Both frames are developed — open the Codex to reveal."
                        : parts.joined(separator: " / ")
                    await scheduleImmediate(
                        id: "shmandel-crystallized-\(relic.id)",
                        title: "Relic Crystallized",
                        body: body,
                        category: ShmandelNotificationCategory.codex,
                        deeplink: ShmandelWidgetURL.codex(relicId: relic.id).absoluteString
                    )
                }
            }
        }
        if seenCrystallized.count > 120 {
            seenCrystallized = Array(seenCrystallized.suffix(120))
        }
        defaults.set(seenCrystallized, forKey: seenCrystallizedKey)

        // 3. DRAFT_PARTNER_LOCKED
        if partnerLockedWaiting, let draft = activeDraft {
            let lastDraftId = defaults.string(forKey: lastPartnerLockedDraftKey)
            if lastDraftId != draft.id {
                defaults.set(draft.id, forKey: lastPartnerLockedDraftKey)
                if canDeliver && ShmandelShared.notifForgeEnabled {
                    await scheduleImmediate(
                        id: "shmandel-partner-locked-\(draft.id)",
                        title: "Forge · Partner locked in",
                        body: "Finish voting and lock in to reveal your match.",
                        category: ShmandelNotificationCategory.forge,
                        deeplink: ShmandelWidgetURL.forge.absoluteString
                    )
                }
            }
        } else {
            defaults.removeObject(forKey: lastPartnerLockedDraftKey)
        }

        // 4. QUEST_MATCHED
        if let quest = activeQuest, quest.status == "ACTIVE" {
            let lastQuestId = defaults.string(forKey: lastQuestIdKey)
            if lastQuestId != quest.id {
                defaults.set(quest.id, forKey: lastQuestIdKey)
                if canDeliver && ShmandelShared.notifForgeEnabled {
                    let clue = quest.waypoints
                        .first(where: { $0.seq == quest.currentStep })?
                        .clue
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    let body: String
                    if let clue, !clue.isEmpty {
                        body = clue
                    } else if quest.fogOfWar {
                        body = "Fog of War is active — follow the first clue in Forge."
                    } else {
                        body = "Your matched spot is ready for GPS check-in."
                    }
                    await scheduleImmediate(
                        id: "shmandel-quest-\(quest.id)",
                        title: "Quest Matched · \(quest.title)",
                        body: body,
                        category: ShmandelNotificationCategory.forge,
                        deeplink: ShmandelWidgetURL.forge.absoluteString
                    )
                }
            }
        } else {
            defaults.removeObject(forKey: lastQuestIdKey)
        }
    }

    private func syncExpiryReminders(
        pendingUnexposed: [RelicDTO],
        now: Date,
        canDeliver: Bool
    ) async {
        let pendingRequests = await center.pendingNotificationRequests()
        let existingExpiryIds = Set(
            pendingRequests
                .map(\.identifier)
                .filter { $0.hasPrefix(expiryIdentifierPrefix) }
        )

        guard canDeliver && ShmandelShared.notifDarkroomEnabled else {
            if !existingExpiryIds.isEmpty {
                center.removePendingNotificationRequests(withIdentifiers: Array(existingExpiryIds))
            }
            return
        }

        var desiredExpiryIds = Set<String>()
        for relic in pendingUnexposed {
            guard let expiresAt = WidgetSnapshotStore.parseISO8601(relic.expiresAt) else { continue }
            let secondsUntilWarning = expiresAt.timeIntervalSince(now) - 7200
            guard secondsUntilWarning > 60 else { continue }

            let reqId = "\(expiryIdentifierPrefix)\(relic.id)"
            desiredExpiryIds.insert(reqId)

            if !existingExpiryIds.contains(reqId) {
                let content = UNMutableNotificationContent()
                if relic.spicy {
                    content.title = "Red Room · Film fading soon"
                    content.body = "Expose your half before this velvet roll expires."
                    content.sound = redRoomSound
                    content.categoryIdentifier = ShmandelNotificationCategory.redroom
                } else {
                    content.title = "Darkroom · 2 hours left"
                    content.body = "Snap your half before this film roll expires."
                    content.sound = .default
                    content.categoryIdentifier = ShmandelNotificationCategory.darkroom
                }
                content.userInfo = ["deeplink": ShmandelWidgetURL.capture(relicId: relic.id).absoluteString]

                let trigger = UNTimeIntervalNotificationTrigger(
                    timeInterval: secondsUntilWarning,
                    repeats: false
                )
                let request = UNNotificationRequest(identifier: reqId, content: content, trigger: trigger)
                try? await center.add(request)
            }
        }

        let staleIds = Array(existingExpiryIds.subtracting(desiredExpiryIds))
        if !staleIds.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: staleIds)
        }
    }

    private func scheduleImmediate(
        id: String,
        title: String,
        body: String,
        category: String,
        deeplink: String
    ) async {
        await scheduleNotification(
            id: id,
            title: title,
            body: body,
            sound: .default,
            category: category,
            deeplink: deeplink,
            delay: 0.4
        )
    }

    private func scheduleNotification(
        id: String,
        title: String,
        body: String,
        sound: UNNotificationSound,
        category: String,
        deeplink: String,
        delay: TimeInterval
    ) async {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = sound
        content.categoryIdentifier = category
        content.userInfo = ["deeplink": deeplink]

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(0.2, delay), repeats: false)
        let request = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
        try? await center.add(request)
    }

    private func isAuthorized(_ status: UNAuthorizationStatus) -> Bool {
        if #available(iOS 14.0, *) {
            return status == .authorized || status == .provisional || status == .ephemeral
        }
        return status == .authorized
    }

    private func remainingText(until expiresAt: Date?, now: Date) -> String? {
        guard let expiresAt else { return nil }
        let secs = max(0, Int(expiresAt.timeIntervalSince(now)))
        let h = secs / 3600
        let m = (secs % 3600) / 60
        return "\(h)h \(m)m"
    }
}
