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
    case codex = "Vault"
    case forge = "Tonight"

    var icon: String {
        switch self {
        case .codex: return "heart.text.square"
        case .forge: return "sparkles"
        }
    }

    var activeIcon: String {
        switch self {
        case .codex: return "heart.text.square.fill"
        case .forge: return "flame.fill"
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
                            openNewCapture()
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
                        onOpenSettings: { showSettings = true },
                        onAddSpotToDraft: { spot in
                            preselectedSpotId = spot.id
                            activeTab = .forge
                        }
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
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            VelvetMedallionDock(
                activeTab: $activeTab,
                hasPendingSpicy: hasPendingSpicy,
                onCapture: {
                    openNewCapture()
                }
            )
            .padding(.horizontal, 18)
            .padding(.bottom, 8)

            if shouldShowPrivacyVeil {
                RedRoomPrivacyVeil()
            }
        }
        .animation(.easeInOut(duration: 0.35), value: hasPendingSpicy)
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
            RelicDetailSheet(
                relic: relic,
                api: store.api,
                spotName: relic.spotId.flatMap { id in store.spots.first(where: { $0.id == id })?.title }
            )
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

    private func openNewCapture() {
        captureRelicId = nil
        captureQuestId = nil
        captureSource = nil
        captureLockedSpicy = false
        captureIsSpicy = false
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

private struct VelvetMedallionDock: View {
    @Binding var activeTab: ShmandelTab
    let hasPendingSpicy: Bool
    let onCapture: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .center) {
            HStack(spacing: 0) {
                dockTabButton(.codex)
                Spacer().frame(width: 82)
                dockTabButton(.forge)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .frame(height: 60)
            .background(
                RoundedRectangle(cornerRadius: ShmandelRadius.dock, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: hasPendingSpicy
                                ? [Color(hex: 0x330715), Color(hex: 0x1E040C)]
                                : [Color(hex: 0x2B0F1E), Color(hex: 0x1D0813)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: ShmandelRadius.dock, style: .continuous)
                    .stroke(
                        LinearGradient(
                            colors: [
                                (hasPendingSpicy ? ShmandelColors.spicyAccentGlow : ShmandelColors.champagneRose).opacity(0.45),
                                ShmandelColors.outline.opacity(0.55)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 1
                    )
            )
            .shadow(color: Color.black.opacity(0.46), radius: 18, x: 0, y: 10)

            Button(action: onCapture) {
                ZStack {
                    if hasPendingSpicy {
                        Circle()
                            .fill(ShmandelColors.spicyAccent.opacity(0.32))
                            .frame(width: 70, height: 70)
                    }

                    Circle()
                        .fill(
                            LinearGradient(
                                colors: hasPendingSpicy
                                    ? [ShmandelColors.spicyAccentGlow, ShmandelColors.spicyAccent, ShmandelColors.spicyAccentDeep]
                                    : [ShmandelColors.accentGlow, ShmandelColors.accent, ShmandelColors.accentDeep],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 58, height: 58)
                        .overlay(
                            Circle()
                                .stroke(ShmandelColors.champagneRose.opacity(0.75), lineWidth: 1.2)
                        )
                        .overlay(
                            Circle()
                                .stroke(Color.white.opacity(0.22), lineWidth: 0.7)
                                .padding(4)
                        )
                        .shadow(
                            color: (hasPendingSpicy ? ShmandelColors.spicyAccent : ShmandelColors.accent).opacity(0.55),
                            radius: 14,
                            x: 0,
                            y: 6
                        )

                    Image(systemName: hasPendingSpicy ? "flame.fill" : "camera.aperture")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundColor(ShmandelColors.onAccent)

                    if hasPendingSpicy {
                        Circle()
                            .fill(ShmandelColors.champagneRose)
                            .frame(width: 10, height: 10)
                            .overlay(Circle().stroke(ShmandelColors.spicyAccentDeep, lineWidth: 1.5))
                            .offset(x: 20, y: -20)
                    }
                }
                .offset(y: -12)
            }
            .buttonStyle(ShmandelPressStyle(scale: 0.94))
            .accessibilityLabel(hasPendingSpicy ? "Open Red Room capture" : "Capture a new keepsake")
            .accessibilityHint("Opens camera and photo darkroom")
        }
        .animation(reduceMotion ? nil : ShmandelMotion.tactile, value: activeTab)
    }

    private func dockTabButton(_ tab: ShmandelTab) -> some View {
        let selected = activeTab == tab
        return Button {
            withAnimation(reduceMotion ? nil : ShmandelMotion.tactile) {
                activeTab = tab
            }
        } label: {
            HStack(spacing: 7) {
                Image(systemName: selected ? tab.activeIcon : tab.icon)
                    .font(.system(size: 16, weight: .semibold))
                Text(tab.rawValue)
                    .font(.system(size: 13, weight: .semibold))
                    .tracking(0.2)
            }
            .foregroundColor(
                selected
                    ? ShmandelColors.onBackground
                    : (hasPendingSpicy ? ShmandelColors.spicyTextMuted : ShmandelColors.onSurfaceMuted)
            )
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(
                Group {
                    if selected {
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [
                                        ShmandelColors.surfaceElevated.opacity(0.95),
                                        ShmandelColors.accentDeep.opacity(0.45)
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .overlay(
                                Capsule().stroke(ShmandelColors.champagneRose.opacity(0.48), lineWidth: 0.9)
                            )
                    }
                }
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(ShmandelPressStyle())
        .accessibilityLabel(tab.rawValue)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
