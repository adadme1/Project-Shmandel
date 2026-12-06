import SwiftUI
import UserNotifications
import WidgetKit

private enum CodexFilter: String, CaseIterable {
    case all = "All"
    case moments = "Moments"
    case redRoom = "Red Room"
}

struct CodexView: View {
    @ObservedObject var store: ShmandelStore
    let onNewCapture: () -> Void
    let onRespondCapture: (String) -> Void
    let onSelectRelic: (RelicDTO) -> Void
    let onOpenSettings: () -> Void

    @State private var selectedFilter: CodexFilter = .all

    private var developing: [RelicDTO] {
        store.relics.filter { $0.status == "DEVELOPING" }
    }

    private var crystallized: [RelicDTO] {
        store.relics.filter { $0.status == "CRYSTALLIZED" }
    }

    private var filteredCrystallized: [RelicDTO] {
        switch selectedFilter {
        case .all: return crystallized
        case .moments: return crystallized.filter { !$0.spicy }
        case .redRoom: return crystallized.filter { $0.spicy }
        }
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

                HStack(spacing: 8) {
                    ForEach(CodexFilter.allCases, id: \.self) { filter in
                        let selected = selectedFilter == filter
                        let activeColor = filter == .redRoom ? ShmandelColors.spicyAccent : ShmandelColors.accent
                        let activeText = filter == .redRoom ? ShmandelColors.spicyOnAccent : ShmandelColors.onAccent
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                selectedFilter = filter
                            }
                        } label: {
                            Text(filter.rawValue)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(selected ? activeText : ShmandelColors.onSurfaceMuted)
                                .padding(.horizontal, 13)
                                .padding(.vertical, 7)
                                .background(
                                    Capsule()
                                        .fill(selected ? activeColor : ShmandelColors.surfaceVariant.opacity(0.72))
                                        .overlay(
                                            Capsule().stroke(
                                                selected ? activeColor.opacity(0.8) : Color.white.opacity(0.12),
                                                lineWidth: 0.8
                                            )
                                        )
                                )
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer()
                }
                .padding(.top, 4)

                Text("CRYSTALLIZED (\(filteredCrystallized.count))")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(selectedFilter == .redRoom ? ShmandelColors.spicyAccentGlow : ShmandelColors.onSurfaceMuted)
                    .tracking(1.2)

                if filteredCrystallized.isEmpty {
                    LiquidGlassCard {
                        VStack(spacing: 8) {
                            Image(systemName: selectedFilter == .redRoom ? "flame" : "sparkles")
                                .font(.system(size: 28))
                                .foregroundColor(selectedFilter == .redRoom ? ShmandelColors.spicyAccent : ShmandelColors.accent)
                            Text(crystallized.isEmpty ? "No crystallized relics yet" : "No matching relics")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(ShmandelColors.onBackground)
                            Text(
                                crystallized.isEmpty
                                    ? "Snap a moment and wait for your partner's frame to expose both."
                                    : "Switch filters or snap a new moment."
                            )
                            .font(.system(size: 13))
                            .foregroundColor(ShmandelColors.onSurfaceMuted)
                            .multilineTextAlignment(.center)
                        }
                        .padding(24)
                        .frame(maxWidth: .infinity)
                    }
                } else {
                    ForEach(filteredCrystallized) { relic in
                        CrystallizedRelicCard(relic: relic, api: store.api) {
                            onSelectRelic(relic)
                        }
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

        if relic.spicy {
            RedRoomGlassCard(cornerRadius: 24, tintAlpha: 0.78, vineIntensity: 0.90, animated: true) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 7) {
                        TimelineView(.animation(minimumInterval: 1.0 / 20.0)) { timeline in
                            let t = timeline.date.timeIntervalSinceReferenceDate
                            let alpha = 0.45 + 0.55 * (0.5 + 0.5 * sin(t * 4.2))
                            Circle()
                                .fill(ShmandelColors.spicyAccentGlow)
                                .frame(width: 7, height: 7)
                                .opacity(alpha)
                        }
                        Text(partnerDone && !myDone ? "RED ROOM · NEW" : "RED ROOM · DEVELOPING")
                            .font(.system(size: 11, weight: .bold))
                            .tracking(0.8)
                            .foregroundColor(ShmandelColors.spicyAccentGlow)
                        Spacer()
                        Image(systemName: "lock.fill")
                            .font(.system(size: 12))
                            .foregroundColor(ShmandelColors.spicyAccentGlow.opacity(0.85))
                    }

                    Text(partnerDone && !myDone ? "Velvet film waiting" : "Sealed in Red Room")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(ShmandelColors.spicyOnAccent)

                    Text(
                        partnerDone && !myDone
                            ? "Expose your half · 24h seal"
                            : "Waiting for your partner's half."
                    )
                    .font(.system(size: 13))
                    .foregroundColor(ShmandelColors.onSurfaceMuted)

                    if !myDone {
                        Button(action: onRespond) {
                            HStack(spacing: 8) {
                                Image(systemName: "camera.shutter.button")
                                    .font(.system(size: 14, weight: .semibold))
                                Text("Enter Red Room")
                                    .font(.system(size: 14, weight: .semibold))
                            }
                            .foregroundColor(ShmandelColors.spicyOnAccent)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 12)
                            .frame(maxWidth: .infinity)
                            .background(ShmandelColors.spicyAccent)
                            .clipShape(Capsule())
                        }
                    }
                }
                .padding(16)
            }
        } else {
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
}

private struct CrystallizedRelicCard: View {
    let relic: RelicDTO
    let api: ApiClient
    let onSelect: () -> Void

    @State private var frontIndex = 0

    var body: some View {
        if relic.spicy {
            RedRoomGlassCard(cornerRadius: 24, tintAlpha: 0.74, vineIntensity: 0.80, animated: true) {
                VStack(alignment: .leading, spacing: 10) {
                    RelicCardDeck(
                        relicId: relic.id,
                        frame1Filename: nil,
                        frame2Filename: nil,
                        frame1BlurFilename: relic.u1BlurThumb,
                        frame2BlurFilename: relic.u2BlurThumb,
                        isSpicy: true,
                        api: api,
                        maxHeight: 320,
                        inScrollView: true,
                        allowSwipe: false,
                        interactiveReveal: false,
                        frontIndex: .constant(0),
                        onTapCard: onSelect
                    )

                    Text("Velvet Relic · Hold inside to reveal")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(ShmandelColors.spicyAccentGlow)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                        .onTapGesture { onSelect() }
                }
                .padding(12)
            }
        } else {
            let activeCaption = (frontIndex == 0 ? relic.u1Caption : relic.u2Caption)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            LiquidGlassCard {
                VStack(alignment: .leading, spacing: 10) {
                    RelicCardDeck(
                        relicId: relic.id,
                        frame1Filename: relic.u1Photo ?? relic.u1Thumb,
                        frame2Filename: relic.u2Photo ?? relic.u2Thumb,
                        isSpicy: false,
                        api: api,
                        maxHeight: 360,
                        inScrollView: true,
                        allowSwipe: true,
                        frontIndex: $frontIndex,
                        onTapCard: onSelect
                    )

                    if !activeCaption.isEmpty {
                        Text(activeCaption)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(frontIndex == 0 ? ShmandelColors.onBackground : ShmandelColors.onSurfaceMuted)
                            .lineLimit(2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 4)
                            .contentShape(Rectangle())
                            .onTapGesture { onSelect() }
                    }
                }
                .padding(12)
            }
        }
    }
}

struct RelicDetailSheet: View {
    let relic: RelicDTO
    let api: ApiClient
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var frontIndex = 0
    @State private var holdCard = false
    @State private var holdButton = false

    private var anyRevealing: Bool {
        holdCard || holdButton
    }

    private var holdButtonGesture: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { _ in
                if !holdButton {
                    withAnimation(.easeOut(duration: 0.2)) {
                        holdButton = true
                    }
                    RedRoomHaptics.shared.startHoldHeartbeat()
                }
            }
            .onEnded { _ in
                if holdButton {
                    withAnimation(.easeOut(duration: 0.08)) {
                        holdButton = false
                    }
                }
                if !holdCard {
                    RedRoomHaptics.shared.stopHoldHeartbeat()
                }
            }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                if relic.spicy {
                    RedRoomBackdrop()
                    RedRoomVinesOverlay(intensity: 0.92, animated: true)
                        .ignoresSafeArea()
                } else {
                    LiquidBackdrop()
                }

                VStack(spacing: 12) {
                    GeometryReader { geo in
                        VStack {
                            Spacer(minLength: 0)
                            RelicCardDeck(
                                relicId: relic.id,
                                frame1Filename: relic.u1Photo ?? relic.u1Thumb,
                                frame2Filename: relic.u2Photo ?? relic.u2Thumb,
                                frame1BlurFilename: relic.u1BlurThumb,
                                frame2BlurFilename: relic.u2BlurThumb,
                                isSpicy: relic.spicy,
                                api: api,
                                maxHeight: max(220, geo.size.height - 8),
                                inScrollView: false,
                                allowSwipe: true,
                                interactiveReveal: relic.spicy,
                                externalRevealed: holdButton,
                                frontIndex: $frontIndex,
                                onHoldRevealChanged: { held in
                                    holdCard = held
                                    if held {
                                        RedRoomHaptics.shared.startHoldHeartbeat()
                                    } else if !holdButton {
                                        RedRoomHaptics.shared.stopHoldHeartbeat()
                                    }
                                }
                            )
                            Spacer(minLength: 0)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }

                    let activeCaption = (frontIndex == 0 ? relic.u1Caption : relic.u2Caption)?
                        .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                    if !activeCaption.isEmpty {
                        if relic.spicy {
                            if anyRevealing {
                                Text(activeCaption)
                                    .font(.system(size: 15))
                                    .foregroundColor(ShmandelColors.spicyOnAccent)
                                    .multilineTextAlignment(.center)
                                    .lineLimit(3)
                                    .padding(.horizontal, 20)
                            } else {
                                Text("Sealed · Hold to read")
                                    .font(.system(size: 13))
                                    .italic()
                                    .foregroundColor(ShmandelColors.onSurfaceMuted)
                                    .padding(.horizontal, 20)
                            }
                        } else {
                            Text(activeCaption)
                                .font(.system(size: 15))
                                .foregroundColor(ShmandelColors.onBackground)
                                .multilineTextAlignment(.center)
                                .lineLimit(3)
                                .padding(.horizontal, 20)
                        }
                    }

                    if relic.spicy {
                        HStack(spacing: 8) {
                            Image(systemName: holdButton ? "eye.fill" : "hand.tap.fill")
                                .font(.system(size: 14, weight: .semibold))
                            Text(holdButton ? "Revealing..." : "Hold to Reveal")
                                .font(.system(size: 14, weight: .bold))
                        }
                        .foregroundColor(ShmandelColors.spicyOnAccent)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(
                            Capsule()
                                .fill(holdButton ? ShmandelColors.spicyAccentDeep : ShmandelColors.spicyAccent)
                                .overlay(
                                    Capsule().stroke(ShmandelColors.spicyAccentGlow.opacity(0.65), lineWidth: 1)
                                )
                        )
                        .padding(.horizontal, 18)
                        .padding(.bottom, 12)
                        .contentShape(Capsule())
                        .gesture(holdButtonGesture)
                    } else {
                        Spacer().frame(height: 12)
                    }
                }
                .padding(.top, 8)
            }
            .navigationTitle(relic.spicy ? "Red Room" : "Relic")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        endReveal()
                        dismiss()
                    }
                    .foregroundColor(relic.spicy ? ShmandelColors.spicyAccentGlow : ShmandelColors.accent)
                }
            }
        }
        .preferredColorScheme(.dark)
        .overlay {
            if relic.spicy && scenePhase != .active {
                RedRoomPrivacyVeil()
            }
        }
        .onAppear {
            ShmandelShared.markRelicSeen(relic.id)
            WidgetCenter.shared.reloadAllTimelines()
        }
        .onChange(of: scenePhase) { phase in
            if phase != .active {
                endReveal()
            }
        }
        .onDisappear {
            endReveal()
        }
    }

    private func endReveal() {
        if anyRevealing {
            withAnimation(.easeOut(duration: 0.08)) {
                holdCard = false
                holdButton = false
            }
        } else {
            holdCard = false
            holdButton = false
        }
        RedRoomHaptics.shared.stopHoldHeartbeat()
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

                        Button("Test Red Room Buzz") {
                            RedRoomHaptics.shared.playIncomingSpicyBurst()
                            Task {
                                let sent = await NotificationManager.shared.sendSpicyTestNotification()
                                notifStatus = await NotificationManager.shared.authorizationStatus()
                                notifFeedback = sent
                                    ? "Red Room buzz scheduled — check banner in 1s."
                                    : "Enable notification permission first."
                            }
                        }
                        .foregroundColor(ShmandelColors.spicyAccentGlow)

                        if let notifFeedback {
                            Text(notifFeedback)
                                .font(.system(size: 12))
                                .foregroundColor(ShmandelColors.onSurfaceMuted)
                        }
                    }
                    .listRowBackground(ShmandelColors.surface)

                    Section("Instant iPhone Alerts (Web Push)") {
                        Button("Open Instant Alert Setup in Safari") {
                            var cleanBase = store.baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
                            while cleanBase.hasSuffix("/") { cleanBase.removeLast() }
                            let encodedToken = store.authToken
                                .addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? store.authToken
                            if let url = URL(string: "\(cleanBase)/?setup_push=1#token=\(encodedToken)") {
                                openURL(url)
                            }
                        }
                        .foregroundColor(ShmandelColors.spicyAccentGlow)

                        Text("In Safari tap Share → Add to Home Screen, then open Shmandel Web and tap Enable Instant Alerts for real-time buzzes.")
                            .font(.system(size: 11.5))
                            .foregroundColor(ShmandelColors.onSurfaceMuted)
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
    }
}
