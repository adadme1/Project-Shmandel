import SwiftUI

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
    @StateObject private var store = ShmandelStore()

    var body: some Scene {
        WindowGroup {
            RootView(store: store)
                .preferredColorScheme(.dark)
        }
    }
}

struct RootView: View {
    @ObservedObject var store: ShmandelStore
    @State private var activeTab: ShmandelTab = .codex
    @State private var showCapture = false
    @State private var captureRelicId: String?
    @State private var captureQuestId: String?
    @State private var selectedRelic: RelicDTO?
    @State private var preselectedSpotId: String?
    @State private var showSettings = false

    var body: some View {
        ZStack(alignment: .bottom) {
            LiquidBackdrop()

            Group {
                switch activeTab {
                case .codex:
                    CodexView(
                        store: store,
                        onNewCapture: {
                            captureRelicId = nil
                            captureQuestId = nil
                            showCapture = true
                        },
                        onRespondCapture: { relicId in
                            captureRelicId = relicId
                            captureQuestId = nil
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
        }
        .task {
            await store.syncAll()
        }
        .fullScreenCover(isPresented: $showCapture) {
            CaptureView(
                store: store,
                relicId: captureRelicId,
                questId: captureQuestId,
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
    }

    private func handleDeepLink(_ url: URL) {
        guard url.scheme == "shmandel" else { return }
        switch url.host {
        case "capture":
            let comps = URLComponents(url: url, resolvingAgainstBaseURL: false)
            let relicId = comps?.queryItems?.first(where: { $0.name == "relic_id" })?.value
            activeTab = .codex
            captureRelicId = (relicId?.isEmpty == false) ? relicId : nil
            captureQuestId = nil
            showCapture = true
        case "forge":
            activeTab = .forge
        case "codex":
            activeTab = .codex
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
