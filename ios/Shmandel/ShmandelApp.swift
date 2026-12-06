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

    var activeIcon: String {
        switch self {
        case .codex: return "rectangle.split.2x1.fill"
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
                LiquidBackdrop()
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

            AtelierNavigationDock(
                activeTab: $activeTab,
                redRoomTheme: hasPendingSpicy,
                codexBadge: hasPendingExposure,
                forgeBadge: hasForgeAttention
            )
            .padding(.horizontal, 20)
            .padding(.bottom, 10)

            if shouldShowPrivacyVeil {
                RedRoomPrivacyVeil()
            }
        }
        .animation(reduceMotion ? nil : ShmandelMotion.gentle, value: hasPendingSpicy)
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

private struct AtelierNavigationDock: View {
    @Binding var activeTab: ShmandelTab
    let redRoomTheme: Bool
    let codexBadge: Bool
    let forgeBadge: Bool

    @Namespace private var dockNamespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let shape = Capsule()
        let activeFill = redRoomTheme ? ShmandelColors.spicySurfaceElevated : ShmandelColors.surfaceElevated
        let activeStroke = redRoomTheme ? ShmandelColors.spicyAccentGlow.opacity(0.45) : ShmandelColors.accent.opacity(0.48)
        let activeTint = redRoomTheme ? ShmandelColors.spicyAccentGlow : ShmandelColors.accent

        HStack(spacing: 4) {
            ForEach(ShmandelTab.allCases, id: \.self) { tab in
                let selected = activeTab == tab
                let hasBadge = (tab == .codex && codexBadge) || (tab == .forge && forgeBadge)

                Button {
                    guard activeTab != tab else { return }
                    let generator = UISelectionFeedbackGenerator()
                    generator.selectionChanged()
                    withAnimation(reduceMotion ? nil : ShmandelMotion.snappy) {
                        activeTab = tab
                    }
                } label: {
                    VStack(spacing: 3) {
                        ZStack(alignment: .topTrailing) {
                            Image(systemName: selected ? tab.activeIcon : tab.icon)
                                .font(.system(size: 17, weight: selected ? .bold : .medium))
                                .foregroundColor(selected ? activeTint : ShmandelColors.onSurfaceMuted)
                                .accessibilityHidden(true)

                            if hasBadge {
                                Circle()
                                    .fill(redRoomTheme ? ShmandelColors.spicyAccentGlow : ShmandelColors.accent)
                                    .frame(width: 6.5, height: 6.5)
                                    .overlay(Circle().stroke(ShmandelColors.background, lineWidth: 1))
                                    .offset(x: 6, y: -3)
                                    .accessibilityHidden(true)
                            }
                        }

                        Text(tab.rawValue)
                            .font(.system(.caption2, design: .default).weight(selected ? .bold : .medium))
                            .foregroundColor(selected ? ShmandelColors.onBackground : ShmandelColors.onSurfaceMuted)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 52)
                    .background(
                        ZStack {
                            if selected {
                                Capsule()
                                    .fill(activeFill.opacity(0.95))
                                    .overlay(
                                        Capsule().stroke(activeStroke, lineWidth: 0.9)
                                    )
                                    .matchedGeometryEffect(id: "dockSelection", in: dockNamespace)
                            }
                        }
                    )
                    .contentShape(Capsule())
                }
                .buttonStyle(ShmandelPressStyle(scaleAmount: 0.98))
                .accessibilityLabel(hasBadge ? "\(tab.rawValue), new activity" : tab.rawValue)
                .accessibilityAddTraits(selected ? [.isSelected] : [])
            }
        }
        .padding(5)
        .background(
            ZStack {
                shape.fill((redRoomTheme ? ShmandelColors.spicySurface : ShmandelColors.surface).opacity(0.90))
                shape.fill(
                    LinearGradient(
                        colors: [Color.white.opacity(0.08), Color.clear],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            }
        )
        .clipShape(shape)
        .overlay(
            shape.stroke(
                LinearGradient(
                    colors: [
                        redRoomTheme ? ShmandelColors.spicyAccentGlow.opacity(0.36) : Color.white.opacity(0.24),
                        Color.white.opacity(0.07)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 0.9
            )
        )
        .shadow(color: Color.black.opacity(0.45), radius: 18, x: 0, y: 8)
    }
}
