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
    case codex = "Codex"
    case forge = "Forge"
    case map = "Map"

    var icon: String {
        switch self {
        case .codex: return "rectangle.split.2x1"
        case .forge: return "wand.and.stars"
        case .map: return "mappin.and.ellipse"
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
                .preferredColorScheme(.dark)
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

    private var hasPendingSpicy: Bool {
        store.relics.contains {
            $0.status == "DEVELOPING"
            && $0.isPartnerSubmitted(currentUserId: store.me?.id)
            && !$0.mySubmitted(currentUserId: store.me?.id)
            && $0.spicy
        }
    }

    private var shouldShowPrivacyVeil: Bool {
        scenePhase != .active && (selectedRelic?.spicy == true || (showCapture && captureIsSpicy))
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            if hasPendingSpicy {
                RedRoomBackdrop()
            } else {
                LiquidBackdrop()
            }

            Group {
                switch activeTab {
                case .codex:
                    CodexView(
                        store: store,
                        onNewCapture: {
                            captureRelicId = nil
                            captureQuestId = nil
                            captureSource = nil
                            captureLockedSpicy = false
                            captureIsSpicy = false
                            showCapture = true
                        },
                        onRespondCapture: { relicId in
                            let isSpicy = store.relics.first(where: { $0.id == relicId })?.spicy ?? false
                            captureRelicId = relicId
                            captureQuestId = nil
                            captureSource = nil
                            captureLockedSpicy = isSpicy
                            captureIsSpicy = isSpicy
                            showCapture = true
                        },
                        onSelectRelic: { selectedRelic = $0 },
                        onOpenSettings: { showSettings = true }
                    )
                case .forge:
                    ForgeView(
                        store: store,
                        preselectedSpotId: $preselectedSpotId,
                        onSnapForQuest: { qId in
                            captureRelicId = nil
                            captureQuestId = qId
                            captureSource = nil
                            captureLockedSpicy = false
                            captureIsSpicy = false
                            showCapture = true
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

            LiquidGlassDock(activeTab: $activeTab)
                .padding(.horizontal, 20)
                .padding(.bottom, 10)

            if shouldShowPrivacyVeil {
                RedRoomPrivacyVeil()
            }
        }
        .animation(.easeInOut(duration: 0.4), value: hasPendingSpicy)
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

    private func handleDeepLink(_ url: URL) {
        guard url.scheme == "shmandel" else { return }
        let comps = URLComponents(url: url, resolvingAgainstBaseURL: false)
        switch url.host {
        case "capture":
            let relicId = comps?.queryItems?.first(where: { $0.name == "relic_id" })?.value
            let questId = comps?.queryItems?.first(where: { $0.name == "quest_id" })?.value
            let source = comps?.queryItems?.first(where: { $0.name == "source" })?.value
            let resolvedRelicId = (relicId?.isEmpty == false) ? relicId : nil
            let isSpicy = resolvedRelicId.flatMap { id in
                store.relics.first(where: { $0.id == id })?.spicy
            } ?? false
            activeTab = .codex
            captureRelicId = resolvedRelicId
            captureQuestId = (questId?.isEmpty == false) ? questId : nil
            captureSource = (source?.isEmpty == false) ? source : nil
            captureLockedSpicy = isSpicy
            captureIsSpicy = isSpicy
            showCapture = true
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

private struct LiquidGlassDock: View {
    @Binding var activeTab: ShmandelTab

    var body: some View {
        LiquidGlassCard(cornerRadius: 33, tintAlpha: 0.72) {
            HStack(spacing: 4) {
                ForEach(ShmandelTab.allCases, id: \.self) { tab in
                    let selected = activeTab == tab
                    Button {
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.75)) {
                            activeTab = tab
                        }
                    } label: {
                        VStack(spacing: 3) {
                            Image(systemName: tab.icon)
                                .font(.system(size: 18, weight: .semibold))
                            Text(tab.rawValue)
                                .font(.system(size: 11, weight: .medium))
                        }
                        .foregroundColor(selected ? ShmandelColors.onBackground : ShmandelColors.onSurfaceMuted)
                        .frame(maxWidth: .infinity)
                        .frame(height: 54)
                        .background(
                            Group {
                                if selected {
                                    Capsule()
                                        .fill(
                                            LinearGradient(
                                                colors: [Color.white.opacity(0.20), Color.white.opacity(0.08)],
                                                startPoint: .top,
                                                endPoint: .bottom
                                            )
                                        )
                                        .overlay(
                                            Capsule().stroke(Color.white.opacity(0.32), lineWidth: 0.8)
                                        )
                                }
                            }
                        )
                    }
                }
            }
            .padding(5)
        }
        .frame(height: 64)
    }
}
