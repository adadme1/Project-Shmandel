import SwiftUI
import UserNotifications
import WidgetKit

struct CodexView: View {
    @ObservedObject var store: ShmandelStore
    let onNewCapture: () -> Void
    let onRespondCapture: (String) -> Void
    let onSelectRelic: (RelicDTO) -> Void
    let onOpenSettings: () -> Void

    private var developing: [RelicDTO] {
        store.relics.filter { $0.status == "DEVELOPING" }
    }

    private var crystallized: [RelicDTO] {
        store.relics.filter { $0.status == "CRYSTALLIZED" }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Codex")
                            .font(.system(size: 32, weight: .bold))
                            .foregroundColor(ShmandelColors.onBackground)
                        Text(store.me.map { "Signed in as \($0.name)" } ?? "Tap gear to set server & token")
                            .font(.system(size: 13))
                            .foregroundColor(ShmandelColors.onSurfaceMuted)
                    }
                    Spacer()
                    Button(action: onOpenSettings) {
                        Image(systemName: "gearshape.fill")
                            .font(.system(size: 18))
                            .foregroundColor(ShmandelColors.onBackground)
                            .padding(10)
                            .background(ShmandelColors.surfaceVariant.opacity(0.8))
                            .clipShape(Circle())
                    }
                    Button {
                        Task { await store.syncAll() }
                    } label: {
                        Image(systemName: store.syncing ? "arrow.triangle.2.circlepath.circle.fill" : "arrow.clockwise")
                            .font(.system(size: 18))
                            .foregroundColor(ShmandelColors.accent)
                            .padding(10)
                            .background(ShmandelColors.surfaceVariant.opacity(0.8))
                            .clipShape(Circle())
                    }
                    .disabled(store.syncing)
                }

                if let err = store.errorMessage {
                    LiquidGlassCard(cornerRadius: 16, highlighted: true) {
                        HStack(spacing: 10) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundColor(ShmandelColors.accent)
                            Text(err)
                                .font(.system(size: 12))
                                .foregroundColor(ShmandelColors.onBackground)
                                .lineLimit(3)
                            Spacer()
                        }
                        .padding(12)
                    }
                }

                AccentPillButton(title: "Snap Polaroid", icon: "camera.fill", action: onNewCapture)

                if !developing.isEmpty {
                    Text("DARKROOM")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(ShmandelColors.accent)
                        .tracking(1.2)

                    ForEach(developing) { relic in
                        DevelopingRelicCard(
                            relic: relic,
                            currentUserId: store.me?.id,
                            onRespond: { onRespondCapture(relic.id) }
                        )
                    }
                }

                Text("CRYSTALLIZED (\(crystallized.count))")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(ShmandelColors.onSurfaceMuted)
                    .tracking(1.2)
                    .padding(.top, 4)

                if crystallized.isEmpty {
                    LiquidGlassCard {
                        VStack(spacing: 8) {
                            Image(systemName: "sparkles")
                                .font(.system(size: 28))
                                .foregroundColor(ShmandelColors.accent)
                            Text("No crystallized relics yet")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(ShmandelColors.onBackground)
                            Text("Snap a moment and wait for your partner's frame to expose both.")
                                .font(.system(size: 13))
                                .foregroundColor(ShmandelColors.onSurfaceMuted)
                                .multilineTextAlignment(.center)
                        }
                        .padding(24)
                        .frame(maxWidth: .infinity)
                    }
                } else {
                    ForEach(crystallized) { relic in
                        Button { onSelectRelic(relic) } label: {
                            CrystallizedRelicCard(relic: relic, api: store.api)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 12)
            .padding(.bottom, 100)
        }
        .refreshable {
            await store.syncAll()
        }
    }
}

private struct DevelopingRelicCard: View {
    let relic: RelicDTO
    let currentUserId: String?
    let onRespond: () -> Void

    var body: some View {
        let myDone = relic.mySubmitted(currentUserId: currentUserId)
        let partnerDone = relic.isPartnerSubmitted(currentUserId: currentUserId)

        LiquidGlassCard(highlighted: partnerDone && !myDone) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(partnerDone && !myDone ? "PARTNER SNAPPED A MOMENT" : "DEVELOPING")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(ShmandelColors.accent)
                    Spacer()
                    Image(systemName: "lock.fill")
                        .font(.system(size: 12))
                        .foregroundColor(ShmandelColors.onSurfaceMuted)
                }

                Text(
                    partnerDone && !myDone
                        ? "Their frame is sealed. Snap yours to expose both."
                        : "Waiting for your partner to snap their half."
                )
                .font(.system(size: 14))
                .foregroundColor(ShmandelColors.onBackground)

                if !myDone {
                    AccentPillButton(title: "Expose With Your Photo", icon: "camera.shutter.button", action: onRespond)
                }
            }
            .padding(16)
        }
    }
}

private struct CrystallizedRelicCard: View {
    let relic: RelicDTO
    let api: ApiClient

    var body: some View {
        LiquidGlassCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    AuthenticatedImage(filename: relic.u1Thumb ?? relic.u1Photo, api: api)
                        .frame(height: 150)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    AuthenticatedImage(filename: relic.u2Thumb ?? relic.u2Photo, api: api)
                        .frame(height: 150)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }

                VStack(alignment: .leading, spacing: 4) {
                    if let c1 = relic.u1Caption, !c1.isEmpty {
                        Text(c1)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(ShmandelColors.onBackground)
                            .lineLimit(1)
                    }
                    if let c2 = relic.u2Caption, !c2.isEmpty {
                        Text(c2)
                            .font(.system(size: 13))
                            .foregroundColor(ShmandelColors.onSurfaceMuted)
                            .lineLimit(1)
                    }
                }
            }
            .padding(12)
        }
    }
}

struct RelicDetailSheet: View {
    let relic: RelicDTO
    let api: ApiClient
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                LiquidBackdrop()
                ScrollView {
                    VStack(spacing: 16) {
                        frameCard(title: "Frame 1", filename: relic.u1Photo ?? relic.u1Thumb, caption: relic.u1Caption)
                        frameCard(title: "Frame 2", filename: relic.u2Photo ?? relic.u2Thumb, caption: relic.u2Caption)
                    }
                    .padding(16)
                }
            }
            .navigationTitle("Relic")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .foregroundColor(ShmandelColors.accent)
                }
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            ShmandelShared.markRelicSeen(relic.id)
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    private func frameCard(title: String, filename: String?, caption: String?) -> some View {
        LiquidGlassCard {
            VStack(alignment: .leading, spacing: 10) {
                Text(title.uppercased())
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(ShmandelColors.accent)
                AuthenticatedImage(filename: filename, api: api)
                    .frame(height: 280)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                if let caption, !caption.isEmpty {
                    Text(caption)
                        .font(.system(size: 15))
                        .foregroundColor(ShmandelColors.onBackground)
                }
            }
            .padding(14)
        }
    }
}

struct SettingsSheet: View {
    @ObservedObject var store: ShmandelStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var statusText: String?
    @State private var testing = false
    @State private var notifStatus: UNAuthorizationStatus = .notDetermined
    @State private var notifDarkroom = ShmandelShared.notifDarkroomEnabled
    @State private var notifForge = ShmandelShared.notifForgeEnabled
    @State private var notifCodex = ShmandelShared.notifCodexEnabled
    @State private var notifFeedback: String?
    @State private var tokenCopied = false
    @State private var widgetReloading = false

    private var notifStatusLabel: String {
        switch notifStatus {
        case .authorized: return "Enabled"
        case .provisional: return "Provisional"
        case .ephemeral: return "Ephemeral"
        case .denied: return "Blocked in iOS Settings"
        case .notDetermined: return "Not Requested"
        @unknown default: return "Unknown"
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                LiquidBackdrop()
                Form {
                    Section("Backend Connection") {
                        TextField("Server URL (e.g. https://app.yassuo.uk)", text: $store.baseURL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .keyboardType(.URL)
                        TextField("Bearer Token (u1 or u2)", text: $store.authToken)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }
                    .listRowBackground(ShmandelColors.surface)

                    Section {
                        Button {
                            Task {
                                testing = true
                                statusText = await store.testConnection()
                                await store.syncAll()
                                testing = false
                            }
                        } label: {
                            HStack {
                                Text(testing ? "Testing..." : "Test & Sync")
                                    .foregroundColor(ShmandelColors.accent)
                                Spacer()
                                if testing { ProgressView() }
                            }
                        }
                        if let statusText {
                            Text(statusText)
                                .font(.system(size: 13))
                                .foregroundColor(ShmandelColors.onSurfaceMuted)
                        }
                    }
                    .listRowBackground(ShmandelColors.surface)

                    Section("Notifications") {
                        HStack {
                            Text("Permission")
                                .foregroundColor(ShmandelColors.onBackground)
                            Spacer()
                            Text(notifStatusLabel)
                                .font(.system(size: 13))
                                .foregroundColor(
                                    notifStatus == .authorized ? ShmandelColors.accent : ShmandelColors.onSurfaceMuted
                                )
                        }

                        if notifStatus == .notDetermined {
                            Button("Enable Notifications") {
                                Task {
                                    _ = await NotificationManager.shared.requestAuthorization()
                                    notifStatus = await NotificationManager.shared.authorizationStatus()
                                }
                            }
                            .foregroundColor(ShmandelColors.accent)
                        } else if notifStatus == .denied {
                            Button("Open iOS Settings") {
                                if let url = URL(string: UIApplication.openSettingsURLString) {
                                    openURL(url)
                                }
                            }
                            .foregroundColor(ShmandelColors.accent)
                        }

                        Toggle("Darkroom & Expiry Alerts", isOn: $notifDarkroom)
                            .tint(ShmandelColors.accent)
                            .foregroundColor(ShmandelColors.onBackground)
                            .onChange(of: notifDarkroom) { val in
                                ShmandelShared.notifDarkroomEnabled = val
                            }

                        Toggle("Forge & Quest Alerts", isOn: $notifForge)
                            .tint(ShmandelColors.accent)
                            .foregroundColor(ShmandelColors.onBackground)
                            .onChange(of: notifForge) { val in
                                ShmandelShared.notifForgeEnabled = val
                            }

                        Toggle("Crystallized Relic Alerts", isOn: $notifCodex)
                            .tint(ShmandelColors.accent)
                            .foregroundColor(ShmandelColors.onBackground)
                            .onChange(of: notifCodex) { val in
                                ShmandelShared.notifCodexEnabled = val
                            }

                        Button("Send Test Notification") {
                            Task {
                                let sent = await NotificationManager.shared.sendTestNotification()
                                notifStatus = await NotificationManager.shared.authorizationStatus()
                                notifFeedback = sent
                                    ? "Scheduled — check banner in 1s."
                                    : "Enable notification permission first."
                            }
                        }
                        .foregroundColor(ShmandelColors.accent)

                        if let notifFeedback {
                            Text(notifFeedback)
                                .font(.system(size: 12))
                                .foregroundColor(ShmandelColors.onSurfaceMuted)
                        }
                    }
                    .listRowBackground(ShmandelColors.surface)

                    Section("Widget Sync") {
                        HStack {
                            Text("Bridge")
                                .foregroundColor(ShmandelColors.onBackground)
                            Spacer()
                            Text(ShmandelShared.appGroupStatusLabel)
                                .font(.system(size: 12))
                                .foregroundColor(
                                    ShmandelShared.resolvedAppGroupId != nil
                                        ? ShmandelColors.accent
                                        : ShmandelColors.onSurfaceMuted
                                )
                                .lineLimit(1)
                        }

                        Button(tokenCopied ? "Bearer Token Copied" : "Copy Bearer Token") {
                            UIPasteboard.general.string = store.authToken
                            tokenCopied = true
                        }
                        .foregroundColor(ShmandelColors.accent)

                        if ShmandelShared.resolvedAppGroupId == nil {
                            Text("Free Sideloadly installs sandbox widgets. Long-press a widget → Edit Widget and paste your Bearer token.")
                                .font(.system(size: 11.5))
                                .foregroundColor(ShmandelColors.onSurfaceMuted)
                        }

                        Button {
                            Task {
                                widgetReloading = true
                                await store.syncAll()
                                WidgetCenter.shared.reloadAllTimelines()
                                widgetReloading = false
                            }
                        } label: {
                            HStack {
                                Text(widgetReloading ? "Reloading Widgets..." : "Reload Widgets")
                                    .foregroundColor(ShmandelColors.accent)
                                Spacer()
                                if widgetReloading { ProgressView() }
                            }
                        }
                    }
                    .listRowBackground(ShmandelColors.surface)
                }
                .scrollContentBackground(.hidden)
                .task {
                    notifStatus = await NotificationManager.shared.authorizationStatus()
                }
            }
            .navigationTitle("Server Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .foregroundColor(ShmandelColors.accent)
                }
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            ShmandelShared.markRelicSeen(relic.id)
            WidgetCenter.shared.reloadAllTimelines()
        }
    }
}
