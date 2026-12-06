import BackgroundTasks
import SwiftUI
import UIKit
import UserNotifications

@MainActor
final class ShmandelDeepLinkBus: ObservableObject {
    static let shared = ShmandelDeepLinkBus()
    @Published var pendingURL: URL?
    private init() {}
}

final class ShmandelAppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    static let refreshTaskId = "com.shmandel.app.refresh"

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        NotificationManager.shared.registerCategories()
        UNUserNotificationCenter.current().delegate = self

        BGTaskScheduler.shared.register(forTaskWithIdentifier: Self.refreshTaskId, using: nil) { task in
            guard let refreshTask = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            Self.handleAppRefresh(task: refreshTask)
        }
        return true
    }

    static func scheduleAppRefresh() {
        let request = BGAppRefreshTaskRequest(identifier: refreshTaskId)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }

    private static func handleAppRefresh(task: BGAppRefreshTask) {
        scheduleAppRefresh()
        let work = Task {
            let success = await ShmandelStore.performBackgroundRefresh()
            task.setTaskCompleted(success: success)
        }
        task.expirationHandler = {
            work.cancel()
        }
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        if #available(iOS 14.0, *) {
            completionHandler([.banner, .sound, .list])
        } else {
            completionHandler([.alert, .sound])
        }
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        if let raw = response.notification.request.content.userInfo["deeplink"] as? String,
           let url = URL(string: raw) {
            Task { @MainActor in
                ShmandelDeepLinkBus.shared.pendingURL = url
            }
        }
        completionHandler()
    }
}

enum ShmandelTab: String, CaseIterable {
    case codex = "ARCHIVE"
    case forge = "FORGE"
    case map = "ATLAS"

    var icon: String {
        switch self {
        case .codex: return "square.grid.2x2"
        case .forge: return "diamond"
        case .map: return "map"
        }
    }

    var activeIcon: String {
        switch self {
        case .codex: return "square.grid.2x2.fill"
        case .forge: return "diamond.fill"
        case .map: return "map.fill"
        }
    }
}

@main
struct ShmandelApp: App {
    @UIApplicationDelegateAdaptor(ShmandelAppDelegate.self) private var appDelegate
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var store = ShmandelStore()

    var body: some Scene {
        WindowGroup {
            RootView(store: store)
        }
        .onChange(of: scenePhase) { phase in
            if phase == .background {
                RedRoomHaptics.shared.stopHoldHeartbeat()
                ShmandelAppDelegate.scheduleAppRefresh()
            } else if phase == .active {
                NotificationManager.shared.cancelSpicyBursts()
                Task {
                    await store.syncSilently()
                }
            } else {
                RedRoomHaptics.shared.stopHoldHeartbeat()
            }
        }
    }
}

struct RootView: View {
    @ObservedObject var store: ShmandelStore
    @ObservedObject private var deepLinkBus = ShmandelDeepLinkBus.shared
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var activeTab: ShmandelTab = .codex
    @State private var showCapture = false
    @State private var captureRelicId: String?
    @State private var captureQuestId: String?
    @State private var captureSource: String?
    @State private var captureLockedSpicy = false
    @State private var captureIsSpicy = false
    @State private var selectedRelic: RelicDTO?
    @State private var preselectedSpotId: String?
    @State private var showSettings = false

    private var hasPendingExposure: Bool {
        store.relics.contains {
            $0.status == "DEVELOPING"
            && $0.isPartnerSubmitted(currentUserId: store.me?.id)
            && !$0.mySubmitted(currentUserId: store.me?.id)
        }
    }

    private var hasPendingSpicy: Bool {
        store.relics.contains {
            $0.status == "DEVELOPING"
            && $0.isPartnerSubmitted(currentUserId: store.me?.id)
            && !$0.mySubmitted(currentUserId: store.me?.id)
            && $0.spicy
        }
    }

    private var hasForgeAttention: Bool {
        if store.activeQuest?.status == "ACTIVE" { return true }
        if let d = store.activeDraft, d.status != "MATCHED", d.status != "CANCELLED", d.partnerLocked && !d.myLocked {
            return true
        }
        return false
    }

    private var shouldShowPrivacyVeil: Bool {
        scenePhase != .active && (selectedRelic?.spicy == true || (showCapture && captureIsSpicy))
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            if hasPendingSpicy {
                RedRoomBackdrop()
            } else {
                BauhausPaperBackdrop()
            }

            Group {
                switch activeTab {
                case .codex:
                    CodexView(
                        store: store,
                        onNewCapture: {
                            openCapture(relicId: nil, questId: nil, source: nil)
                        },
                        onQuickLibraryCapture: {
                            openCapture(relicId: nil, questId: nil, source: "library")
                        },
                        onRespondCapture: { relicId in
                            openCapture(relicId: relicId, questId: nil, source: nil)
                        },
                        onSelectRelic: { selectedRelic = $0 },
                        onOpenSettings: { showSettings = true }
                    )
                case .forge:
                    ForgeView(
                        store: store,
                        preselectedSpotId: $preselectedSpotId,
                        onSnapForQuest: { qId in
                            openCapture(relicId: nil, questId: qId, source: nil)
                        }
                    )
                case .map:
                    CodexMapView(
                        store: store,
                        onSelectRelic: { selectedRelic = $0 },
                        onAddSpotToDraft: { spot in
                            preselectedSpotId = spot.id
                            activeTab = .forge
                        }
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            BauhausHardwareDock(
                activeTab: $activeTab,
                safelightMode: hasPendingSpicy,
                codexBadge: hasPendingExposure,
                forgeBadge: hasForgeAttention,
                onShutterTap: {
                    openCapture(relicId: nil, questId: nil, source: nil)
                }
            )

            if shouldShowPrivacyVeil {
                RedRoomPrivacyVeil()
            }
        }
        .preferredColorScheme(hasPendingSpicy ? .dark : .light)
        .animation(reduceMotion ? nil : ShmandelMotion.crisp, value: hasPendingSpicy)
        .task {
            await NotificationManager.shared.requestAuthorizationIfNeeded()
            await store.syncAll()
            if let initial = deepLinkBus.pendingURL {
                deepLinkBus.pendingURL = nil
                handleDeepLink(initial)
            }
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 45_000_000_000)
                guard !Task.isCancelled else { break }
                if scenePhase == .active {
                    await store.syncSilently()
                }
            }
        }
        .fullScreenCover(isPresented: $showCapture) {
            CaptureView(
                store: store,
                relicId: captureRelicId,
                questId: captureQuestId,
                initialSource: captureSource,
                lockedSpicy: captureLockedSpicy,
                onSpicyChanged: { captureIsSpicy = $0 },
                onDone: { showCapture = false },
                onCancel: { showCapture = false }
            )
        }
        .sheet(item: $selectedRelic) { relic in
            RelicDetailSheet(relic: relic, api: store.api)
        }
        .sheet(isPresented: $showSettings) {
            SettingsSheet(store: store)
        }
        .onOpenURL { url in
            handleDeepLink(url)
        }
        .onChange(of: deepLinkBus.pendingURL) { url in
            guard let url else { return }
            deepLinkBus.pendingURL = nil
            handleDeepLink(url)
        }
    }

    private func openCapture(relicId: String?, questId: String?, source: String?) {
        let isSpicy = relicId.flatMap { id in
            store.relics.first(where: { $0.id == id })?.spicy
        } ?? false
        captureRelicId = relicId
        captureQuestId = questId
        captureSource = source
        captureLockedSpicy = isSpicy
        captureIsSpicy = isSpicy
        showCapture = true
    }

    private func handleDeepLink(_ url: URL) {
        guard url.scheme == "shmandel" else { return }
        let comps = URLComponents(url: url, resolvingAgainstBaseURL: false)
        switch url.host {
        case "capture":
            let relicId = comps?.queryItems?.first(where: { $0.name == "relic_id" })?.value
            let questId = comps?.queryItems?.first(where: { $0.name == "quest_id" })?.value
            let source = comps?.queryItems?.first(where: { $0.name == "source" })?.value
            let resolvedRelicId = (relicId?.isEmpty == false) ? relicId : nil
            let resolvedQuestId = (questId?.isEmpty == false) ? questId : nil
            let resolvedSource = (source?.isEmpty == false) ? source : nil
            activeTab = .codex
            openCapture(relicId: resolvedRelicId, questId: resolvedQuestId, source: resolvedSource)
        case "forge":
            activeTab = .forge
        case "codex":
            activeTab = .codex
            if let relicId = comps?.queryItems?.first(where: { $0.name == "relic_id" })?.value,
               !relicId.isEmpty {
                if let match = store.relics.first(where: { $0.id == relicId }) {
                    selectedRelic = match
                } else {
                    Task {
                        await store.syncSilently()
                        if let match = store.relics.first(where: { $0.id == relicId }) {
                            selectedRelic = match
                        }
                    }
                }
            }
        default:
            break
        }
    }
}

private struct BauhausHardwareDock: View {
    @Binding var activeTab: ShmandelTab
    let safelightMode: Bool
    let codexBadge: Bool
    let forgeBadge: Bool
    let onShutterTap: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let barBg = safelightMode ? ShmandelColors.spicySurface : ShmandelColors.paperCard
        let ruleColor = safelightMode ? ShmandelColors.spicyOutline : ShmandelColors.ink
        let activeBlockBg = safelightMode ? ShmandelColors.spicyAccent : ShmandelColors.ink
        let activeFg = safelightMode ? ShmandelColors.spicyOnAccent : ShmandelColors.paperCard
        let idleFg = safelightMode ? ShmandelColors.spicyTextMuted : ShmandelColors.inkMuted

        VStack(spacing: 0) {
            BauhausRule(color: ruleColor, thickness: 2.5)

            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    ForEach(ShmandelTab.allCases, id: \.self) { tab in
                        let selected = activeTab == tab
                        let hasBadge = (tab == .codex && codexBadge) || (tab == .forge && forgeBadge)

                        Button {
                            guard activeTab != tab else { return }
                            let generator = UISelectionFeedbackGenerator()
                            generator.selectionChanged()
                            withAnimation(reduceMotion ? nil : ShmandelMotion.mechanicalSnap) {
                                activeTab = tab
                            }
                        } label: {
                            VStack(spacing: 3) {
                                ZStack(alignment: .topTrailing) {
                                    Image(systemName: selected ? tab.activeIcon : tab.icon)
                                        .font(.system(size: 16, weight: .bold))
                                        .foregroundColor(selected ? activeFg : idleFg)
                                        .accessibilityHidden(true)

                                    if hasBadge {
                                        Rectangle()
                                            .fill(safelightMode ? ShmandelColors.spicyAccentGlow : ShmandelColors.ochre)
                                            .frame(width: 7, height: 7)
                                            .overlay(Rectangle().stroke(ruleColor, lineWidth: 1))
                                            .offset(x: 7, y: -3)
                                            .accessibilityHidden(true)
                                    }
                                }

                                Text(tab.rawValue)
                                    .font(.system(.caption2, design: .monospaced).weight(.bold))
                                    .tracking(0.5)
                                    .foregroundColor(selected ? activeFg : idleFg)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(
                                RoundedRectangle(cornerRadius: ShmandelRadius.stamp, style: .continuous)
                                    .fill(selected ? activeBlockBg : Color.clear)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: ShmandelRadius.stamp, style: .continuous)
                                            .stroke(selected ? ruleColor : Color.clear, lineWidth: 1.5)
                                    )
                            )
                        }
                        .buttonStyle(BauhausPressStyle(pressOffset: 1.5))
                        .accessibilityLabel(hasBadge ? "\(tab.rawValue), new activity" : tab.rawValue)
                        .accessibilityAddTraits(selected ? [.isSelected] : [])
                    }
                }

                // Right-anchored oversized circular Vermilion shutter keycap
                Button {
                    let generator = UIImpactFeedbackGenerator(style: .medium)
                    generator.impactOccurred()
                    onShutterTap()
                } label: {
                    ZStack {
                        Circle()
                            .fill(safelightMode ? ShmandelColors.spicyAccent : ShmandelColors.vermilion)
                            .frame(width: 50, height: 50)
                            .overlay(Circle().stroke(ruleColor, lineWidth: 2))
                            .background(
                                Circle()
                                    .fill(ruleColor)
                                    .offset(x: 3, y: 3)
                            )
                        Image(systemName: "camera.shutter.button.fill")
                            .font(.system(size: 19, weight: .bold))
                            .foregroundColor(ShmandelColors.onVermilion)
                    }
                }
                .buttonStyle(BauhausPressStyle(pressOffset: 2))
                .frame(minWidth: 52, minHeight: 52)
                .accessibilityLabel("Snap new Polaroid")
            }
            .padding(.horizontal, 12)
            .padding(.top, 8)
            .padding(.bottom, 8)
        }
        .background(
            barBg
                .ignoresSafeArea(edges: .bottom)
        )
    }
}
