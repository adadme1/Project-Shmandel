import SwiftUI
import UserNotifications
import WidgetKit

private enum CodexFilter: String, CaseIterable {
    case all = "All"
    case moments = "Moments"
    case redRoom = "Red Room"

    var icon: String {
        switch self {
        case .all: return "square.grid.2x2"
        case .moments: return "sparkles"
        case .redRoom: return "flame.fill"
        }
    }
}

struct CodexView: View {
    @ObservedObject var store: ShmandelStore
    let onNewCapture: () -> Void
    var onQuickLibraryCapture: () -> Void = {}
    let onRespondCapture: (String) -> Void
    let onSelectRelic: (RelicDTO) -> Void
    let onOpenSettings: () -> Void

    @State private var selectedFilter: CodexFilter = .all
    @Namespace private var filterNamespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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

    private func filterCount(for filter: CodexFilter) -> Int {
        switch filter {
        case .all: return crystallized.count
        case .moments: return crystallized.filter { !$0.spicy }.count
        case .redRoom: return crystallized.filter { $0.spicy }.count
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                CodexHeaderBar(
                    store: store,
                    relicCount: crystallized.count,
                    onOpenSettings: onOpenSettings
                )

                if let err = store.errorMessage {
                    LiquidGlassCard(cornerRadius: ShmandelRadius.innerCard, highlighted: true) {
                        HStack(spacing: 12) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(ShmandelColors.warning)
                                .accessibilityHidden(true)
                            Text(err)
                                .font(.system(.footnote, design: .default))
                                .foregroundColor(ShmandelColors.onBackground)
                                .lineLimit(3)
                            Spacer()
                        }
                        .padding(14)
                    }
                }

                CodexStudioActionStrip(
                    onSnapCamera: onNewCapture,
                    onPickLibrary: onQuickLibraryCapture
                )

                if !developing.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            SectionEyebrow(title: "Darkroom", icon: "timer")
                            Spacer()
                            Text("\(developing.count) pending")
                                .font(ShmandelTypography.monoStamp)
                                .foregroundColor(ShmandelColors.onSurfaceMuted)
                        }

                        ForEach(developing) { relic in
                            DevelopingRelicCard(
                                relic: relic,
                                currentUserId: store.me?.id,
                                onRespond: { onRespondCapture(relic.id) }
                            )
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 12) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(CodexFilter.allCases, id: \.self) { filter in
                                filterChip(filter)
                            }
                        }
                    }

                    HStack {
                        SectionEyebrow(
                            title: "Crystallized",
                            icon: selectedFilter == .redRoom ? "flame.fill" : "film.stack",
                            tint: selectedFilter == .redRoom ? ShmandelColors.spicyAccentGlow : ShmandelColors.onSurfaceMuted
                        )
                        Spacer()
                        Text("\(filteredCrystallized.count) relics")
                            .font(ShmandelTypography.monoStamp)
                            .foregroundColor(ShmandelColors.onSurfaceMuted)
                    }

                    if filteredCrystallized.isEmpty {
                        emptyCrystallizedCard
                    } else {
                        LazyVStack(spacing: 14) {
                            ForEach(filteredCrystallized) { relic in
                                CrystallizedRelicCard(relic: relic, api: store.api) {
                                    onSelectRelic(relic)
                                }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 12)
            .padding(.bottom, 108)
        }
        .refreshable {
            await store.syncAll()
        }
    }

    private func filterChip(_ filter: CodexFilter) -> some View {
        let selected = selectedFilter == filter
        let isRedRoom = filter == .redRoom
        let activeFill = isRedRoom ? ShmandelColors.spicyAccent : ShmandelColors.accent
        let activeInk = isRedRoom ? ShmandelColors.spicyOnAccent : ShmandelColors.onAccent
        let count = filterCount(for: filter)

        return Button {
            withAnimation(reduceMotion ? nil : ShmandelMotion.snappy) {
                selectedFilter = filter
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: filter.icon)
                    .font(.system(size: 11, weight: .semibold))
                    .accessibilityHidden(true)
                Text(filter.rawValue)
                    .font(.system(.footnote, design: .default).weight(.semibold))
                Text("\(count)")
                    .font(.system(.caption2, design: .monospaced).weight(.bold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(
                        Capsule()
                            .fill(selected ? activeInk.opacity(0.16) : Color.white.opacity(0.08))
                    )
            }
            .foregroundColor(selected ? activeInk : ShmandelColors.onSurfaceMuted)
            .padding(.horizontal, 14)
            .frame(minHeight: ShmandelSpacing.minTouchTarget)
            .background(
                ZStack {
                    if selected {
                        Capsule()
                            .fill(activeFill)
                            .matchedGeometryEffect(id: "codexFilterPill", in: filterNamespace)
                    } else {
                        Capsule()
                            .fill(ShmandelColors.surfaceVariant.opacity(0.80))
                            .overlay(Capsule().stroke(ShmandelColors.borderSubtle, lineWidth: 0.85))
                    }
                }
            )
        }
        .buttonStyle(ShmandelPressStyle(scaleAmount: 0.96))
        .accessibilityLabel("\(filter.rawValue), \(count) relics")
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    private var emptyCrystallizedCard: some View {
        LiquidGlassCard {
            VStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(
                            selectedFilter == .redRoom
                                ? ShmandelColors.spicySurfaceElevated.opacity(0.9)
                                : ShmandelColors.surfaceVariant
                        )
                        .frame(width: 56, height: 56)
                        .overlay(
                            Circle().stroke(
                                selectedFilter == .redRoom ? ShmandelColors.spicyOutline : ShmandelColors.borderSubtle,
                                lineWidth: 1
                            )
                        )
                    Image(systemName: selectedFilter == .redRoom ? "flame" : "camera.aperture")
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundColor(selectedFilter == .redRoom ? ShmandelColors.spicyAccentGlow : ShmandelColors.accent)
                }
                .accessibilityHidden(true)

                Text(crystallized.isEmpty ? "No crystallized relics yet" : "No matching relics")
                    .font(ShmandelTypography.sectionTitle)
                    .foregroundColor(ShmandelColors.onBackground)

                Text(
                    crystallized.isEmpty
                        ? "Snap a dual-frame Polaroid and wait for your partner's exposure to develop both."
                        : "Switch filters above or capture a new moment."
                )
                .font(ShmandelTypography.body)
                .foregroundColor(ShmandelColors.onSurfaceMuted)
                .multilineTextAlignment(.center)
                .lineSpacing(2)
            }
            .padding(26)
            .frame(maxWidth: .infinity)
        }
    }
}

private struct CodexHeaderBar: View {
    @ObservedObject var store: ShmandelStore
    let relicCount: Int
    let onOpenSettings: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Codex")
                    .font(ShmandelTypography.screenTitle)
                    .foregroundColor(ShmandelColors.onBackground)

                HStack(spacing: 8) {
                    Circle()
                        .fill(store.me != nil ? ShmandelColors.success : ShmandelColors.warning)
                        .frame(width: 7, height: 7)
                        .accessibilityHidden(true)
                    Text(store.me.map { "\($0.name) · \(relicCount) exposed" } ?? "Configure server & token")
                        .font(.system(.caption, design: .default).weight(.medium))
                        .foregroundColor(ShmandelColors.onSurfaceMuted)
                        .lineLimit(1)
                }
            }

            Spacer()

            HStack(spacing: 8) {
                ShmandelIconButton(
                    systemName: store.syncing ? "arrow.triangle.2.circlepath" : "arrow.clockwise",
                    accessibilityLabel: "Sync Codex",
                    tint: ShmandelColors.accent,
                    disabled: store.syncing
                ) {
                    Task { await store.syncAll() }
                }

                ShmandelIconButton(
                    systemName: "gearshape.fill",
                    accessibilityLabel: "Server Settings",
                    tint: ShmandelColors.onBackground,
                    action: onOpenSettings
                )
            }
        }
    }
}

private struct CodexStudioActionStrip: View {
    let onSnapCamera: () -> Void
    let onPickLibrary: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            AccentPillButton(title: "Snap Polaroid", icon: "camera.fill", action: onSnapCamera)

            Button(action: onPickLibrary) {
                Image(systemName: "photo.on.rectangle")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(ShmandelColors.onBackground)
                    .frame(width: 52, height: ShmandelSpacing.minTouchTarget)
                    .background(ShmandelColors.surfaceVariant.opacity(0.92))
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(ShmandelColors.borderStrong, lineWidth: 0.9))
            }
            .buttonStyle(ShmandelPressStyle(scaleAmount: 0.95))
            .accessibilityLabel("Upload photo from Library")
        }
    }
}

private struct DevelopingRelicCard: View {
    let relic: RelicDTO
    let currentUserId: String?
    let onRespond: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let myDone = relic.mySubmitted(currentUserId: currentUserId)
        let partnerDone = relic.isPartnerSubmitted(currentUserId: currentUserId)
        let expiresDate = WidgetSnapshotStore.parseISO8601(relic.expiresAt)
        let hasValidFuture = (expiresDate?.timeIntervalSinceNow ?? 0) > 0

        if relic.spicy {
            RedRoomGlassCard(cornerRadius: ShmandelRadius.card, tintAlpha: 0.80, vineIntensity: 0.90, animated: true) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 8) {
                        StatusBadgePill(
                            text: partnerDone && !myDone ? "RED ROOM · READY" : "RED ROOM · SEALED",
                            icon: "flame.fill",
                            foreground: ShmandelColors.spicyOnAccent,
                            background: ShmandelColors.spicyAccent,
                            border: ShmandelColors.spicyAccentGlow.opacity(0.6)
                        )
                        Spacer()
                        if let expiresDate, hasValidFuture {
                            HStack(spacing: 4) {
                                Image(systemName: "timer")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(ShmandelColors.spicyAccentGlow)
                                    .accessibilityHidden(true)
                                Text(expiresDate, style: .timer)
                                    .font(ShmandelTypography.monoStamp)
                                    .monospacedDigit()
                                    .foregroundColor(ShmandelColors.spicyOnAccent)
                            }
                        } else {
                            Image(systemName: "lock.fill")
                                .font(.system(size: 12))
                                .foregroundColor(ShmandelColors.spicyAccentGlow)
                                .accessibilityHidden(true)
                        }
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text(partnerDone && !myDone ? "Velvet film waiting" : "Sealed in Red Room")
                            .font(ShmandelTypography.sectionTitle)
                            .foregroundColor(ShmandelColors.spicyOnAccent)

                        Text(
                            partnerDone && !myDone
                                ? "Your partner exposed their half. Add your frame within the 24h seal."
                                : "Double-blind locked until your partner adds their Red Room frame."
                        )
                        .font(ShmandelTypography.body)
                        .foregroundColor(ShmandelColors.onSurfaceMuted)
                    }

                    dualFrameSlotRow(myDone: myDone, partnerDone: partnerDone, isSpicy: true)

                    if !myDone {
                        Button(action: onRespond) {
                            HStack(spacing: 8) {
                                Image(systemName: "camera.shutter.button")
                                    .font(.system(size: 14, weight: .semibold))
                                    .accessibilityHidden(true)
                                Text("Enter Red Room")
                                    .font(ShmandelTypography.pillLabel)
                            }
                            .foregroundColor(ShmandelColors.spicyOnAccent)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 12)
                            .frame(maxWidth: .infinity, minHeight: ShmandelSpacing.minTouchTarget)
                            .background(
                                Capsule()
                                    .fill(ShmandelColors.spicyAccent)
                                    .overlay(Capsule().stroke(ShmandelColors.spicyAccentGlow.opacity(0.5), lineWidth: 0.9))
                            )
                        }
                        .buttonStyle(ShmandelPressStyle())
                    }
                }
                .padding(18)
            }
        } else {
            LiquidGlassCard(highlighted: partnerDone && !myDone) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 8) {
                        StatusBadgePill(
                            text: partnerDone && !myDone ? "PARTNER SNAPPED" : "DEVELOPING",
                            icon: partnerDone && !myDone ? "sparkles" : "hourglass",
                            foreground: partnerDone && !myDone ? ShmandelColors.onAccent : ShmandelColors.accent,
                            background: partnerDone && !myDone ? ShmandelColors.accent : ShmandelColors.accentSoft,
                            border: ShmandelColors.accent.opacity(0.45)
                        )
                        Spacer()
                        if let expiresDate, hasValidFuture {
                            HStack(spacing: 4) {
                                Image(systemName: "timer")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(ShmandelColors.accent)
                                    .accessibilityHidden(true)
                                Text(expiresDate, style: .timer)
                                    .font(ShmandelTypography.monoStamp)
                                    .monospacedDigit()
                                    .foregroundColor(ShmandelColors.onSurfaceMuted)
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text(partnerDone && !myDone ? "Their frame is waiting" : "Half-exposed film")
                            .font(ShmandelTypography.sectionTitle)
                            .foregroundColor(ShmandelColors.onBackground)

                        Text(
                            partnerDone && !myDone
                                ? "Snap your half to crystallize and unveil both photos."
                                : "Waiting for your partner to expose their frame."
                        )
                        .font(ShmandelTypography.body)
                        .foregroundColor(ShmandelColors.onSurfaceMuted)
                    }

                    dualFrameSlotRow(myDone: myDone, partnerDone: partnerDone, isSpicy: false)

                    if !myDone {
                        AccentPillButton(title: "Expose With Your Photo", icon: "camera.shutter.button", action: onRespond)
                    }
                }
                .padding(18)
            }
        }
    }

    private func dualFrameSlotRow(myDone: Bool, partnerDone: Bool, isSpicy: Bool) -> some View {
        HStack(spacing: 8) {
            frameSlotPill(
                label: "Partner",
                done: partnerDone,
                icon: partnerDone ? "checkmark.seal.fill" : "clock",
                isSpicy: isSpicy
            )
            frameSlotPill(
                label: "You",
                done: myDone,
                icon: myDone ? "checkmark.seal.fill" : "camera.aperture",
                isSpicy: isSpicy
            )
        }
    }

    private func frameSlotPill(label: String, done: Bool, icon: String, isSpicy: Bool) -> some View {
        let tint = isSpicy ? ShmandelColors.spicyAccentGlow : ShmandelColors.accent
        return HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(done ? tint : ShmandelColors.onSurfaceMuted)
                .accessibilityHidden(true)
            Text("\(label): \(done ? "Exposed" : "Waiting")")
                .font(.system(.caption, design: .default).weight(.medium))
                .foregroundColor(done ? ShmandelColors.onBackground : ShmandelColors.onSurfaceMuted)
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill((isSpicy ? ShmandelColors.spicySurfaceElevated : ShmandelColors.surfaceVariant).opacity(0.68))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(done ? tint.opacity(0.45) : ShmandelColors.borderSubtle, lineWidth: 0.8)
                )
        )
    }
}

private struct CrystallizedRelicCard: View {
    let relic: RelicDTO
    let api: ApiClient
    let onSelect: () -> Void

    @State private var frontIndex = 0

    private var dateLabel: String {
        let date = WidgetSnapshotStore.parseISO8601(relic.crystallizedAt ?? relic.createdAt)
        return WidgetSnapshotStore.formatFilmDate(date)
    }

    var body: some View {
        if relic.spicy {
            RedRoomGlassCard(cornerRadius: ShmandelRadius.card, tintAlpha: 0.78, vineIntensity: 0.78, animated: true) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        StatusBadgePill(
                            text: "RED ROOM",
                            icon: "flame.fill",
                            foreground: ShmandelColors.spicyAccentGlow,
                            background: ShmandelColors.spicySurfaceElevated.opacity(0.95),
                            border: ShmandelColors.spicyOutline
                        )
                        Spacer()
                        Text(dateLabel)
                            .font(ShmandelTypography.monoStamp)
                            .foregroundColor(ShmandelColors.spicyAccentGlow.opacity(0.9))
                    }
                    .padding(.horizontal, 4)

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

                    Button(action: onSelect) {
                        HStack(spacing: 8) {
                            Image(systemName: "eye.slash.fill")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(ShmandelColors.spicyAccentGlow)
                                .accessibilityHidden(true)
                            Text("Velvet Relic · Open & hold to reveal")
                                .font(ShmandelTypography.editorialQuote)
                                .foregroundColor(ShmandelColors.spicyOnAccent)
                                .lineLimit(1)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(ShmandelColors.spicyAccentGlow)
                                .accessibilityHidden(true)
                        }
                        .padding(.horizontal, 6)
                        .frame(minHeight: ShmandelSpacing.minTouchTarget)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(ShmandelPressStyle())
                }
                .padding(14)
            }
        } else {
            let activeCaption = (frontIndex == 0 ? relic.u1Caption : relic.u2Caption)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let hasPin = relic.lat != nil && relic.lng != nil

            LiquidGlassCard {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        Text(dateLabel)
                            .font(ShmandelTypography.monoStamp)
                            .foregroundColor(ShmandelColors.accent)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(ShmandelColors.accentSoft))

                        if hasPin {
                            HStack(spacing: 4) {
                                Image(systemName: "mappin.and.ellipse")
                                    .font(.system(size: 10, weight: .semibold))
                                    .accessibilityHidden(true)
                                Text("Pinned")
                                    .font(.system(.caption2, design: .default).weight(.medium))
                            }
                            .foregroundColor(ShmandelColors.onSurfaceMuted)
                        }

                        Spacer()

                        Button(action: onSelect) {
                            HStack(spacing: 4) {
                                Text("Inspect")
                                    .font(.system(.caption, design: .default).weight(.semibold))
                                Image(systemName: "arrow.up.left.and.arrow.down.right")
                                    .font(.system(size: 10, weight: .semibold))
                                    .accessibilityHidden(true)
                            }
                            .foregroundColor(ShmandelColors.onSurfaceMuted)
                            .padding(.horizontal, 10)
                            .frame(minHeight: 32)
                        }
                        .buttonStyle(ShmandelPressStyle())
                        .accessibilityLabel("Inspect Relic")
                    }
                    .padding(.horizontal, 4)

                    RelicCardDeck(
                        relicId: relic.id,
                        frame1Filename: relic.u1Photo ?? relic.u1Thumb,
                        frame2Filename: relic.u2Photo ?? relic.u2Thumb,
                        isSpicy: false,
                        api: api,
                        maxHeight: 370,
                        inScrollView: true,
                        allowSwipe: true,
                        frontIndex: $frontIndex,
                        onTapCard: onSelect
                    )

                    if !activeCaption.isEmpty {
                        Button(action: onSelect) {
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text("0\(frontIndex + 1)")
                                    .font(ShmandelTypography.monoStamp)
                                    .foregroundColor(ShmandelColors.accent)
                                Text(activeCaption)
                                    .font(ShmandelTypography.editorialQuote)
                                    .foregroundColor(ShmandelColors.onBackground)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 6)
                            .padding(.vertical, 4)
                            .frame(minHeight: ShmandelSpacing.minTouchTarget, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(ShmandelPressStyle())
                    }
                }
                .padding(14)
            }
        }
    }
}

struct RelicDetailSheet: View {
    let relic: RelicDTO
    let api: ApiClient
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var frontIndex = 0
    @State private var holdCard = false
    @State private var holdButton = false

    private var anyRevealing: Bool {
        holdCard || holdButton
    }

    private var dateLabel: String {
        WidgetSnapshotStore.formatFilmDate(
            WidgetSnapshotStore.parseISO8601(relic.crystallizedAt ?? relic.createdAt)
        )
    }

    private var holdButtonGesture: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { _ in
                if !holdButton {
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) {
                        holdButton = true
                    }
                    RedRoomHaptics.shared.startHoldHeartbeat()
                }
            }
            .onEnded { _ in
                if holdButton {
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.08)) {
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

                VStack(spacing: 14) {
                    HStack(spacing: 8) {
                        StatusBadgePill(
                            text: relic.spicy ? "RED ROOM · \(dateLabel)" : dateLabel,
                            icon: relic.spicy ? "flame.fill" : "film",
                            foreground: relic.spicy ? ShmandelColors.spicyAccentGlow : ShmandelColors.accent,
                            background: relic.spicy ? ShmandelColors.spicySurfaceElevated.opacity(0.9) : ShmandelColors.accentSoft,
                            border: relic.spicy ? ShmandelColors.spicyOutline : ShmandelColors.accent.opacity(0.4)
                        )

                        Spacer()

                        HStack(spacing: 4) {
                            frameSwitchButton(index: 0, label: "1")
                            frameSwitchButton(index: 1, label: "2")
                        }
                    }
                    .padding(.horizontal, 18)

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
                        Group {
                            if relic.spicy && !anyRevealing {
                                HStack(spacing: 6) {
                                    Image(systemName: "lock.fill")
                                        .font(.system(size: 11))
                                        .accessibilityHidden(true)
                                    Text("Caption sealed · Hold to read")
                                        .font(.system(.footnote, design: .serif).italic())
                                }
                                .foregroundColor(ShmandelColors.onSurfaceMuted)
                            } else {
                                Text(activeCaption)
                                    .font(.system(.body, design: .serif).italic())
                                    .foregroundColor(relic.spicy ? ShmandelColors.spicyOnAccent : ShmandelColors.onBackground)
                                    .multilineTextAlignment(.center)
                                    .lineLimit(3)
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                        .frame(maxWidth: .infinity)
                        .background(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill((relic.spicy ? ShmandelColors.spicySurfaceElevated : ShmandelColors.surface).opacity(0.75))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .stroke(relic.spicy ? ShmandelColors.spicyOutline : ShmandelColors.borderSubtle, lineWidth: 0.8)
                                )
                        )
                        .padding(.horizontal, 18)
                    }

                    if relic.spicy {
                        HStack(spacing: 8) {
                            Image(systemName: holdButton ? "eye.fill" : "hand.tap.fill")
                                .font(.system(size: 15, weight: .semibold))
                                .accessibilityHidden(true)
                            Text(holdButton ? "Revealing..." : "Hold to Reveal")
                                .font(ShmandelTypography.pillLabel)
                        }
                        .foregroundColor(ShmandelColors.spicyOnAccent)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(
                            Capsule()
                                .fill(holdButton ? ShmandelColors.spicyAccentDeep : ShmandelColors.spicyAccent)
                                .overlay(
                                    Capsule().stroke(ShmandelColors.spicyAccentGlow.opacity(0.65), lineWidth: 1)
                                )
                        )
                        .shadow(color: ShmandelColors.spicyAccent.opacity(holdButton ? 0.55 : 0.25), radius: 14, x: 0, y: 4)
                        .padding(.horizontal, 18)
                        .padding(.bottom, 12)
                        .contentShape(Capsule())
                        .gesture(holdButtonGesture)
                        .accessibilityLabel("Hold to Reveal Red Room Relic")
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
                    .font(.system(.body, design: .default).weight(.semibold))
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

    private func frameSwitchButton(index: Int, label: String) -> some View {
        let selected = frontIndex == index
        let tint = relic.spicy ? ShmandelColors.spicyAccent : ShmandelColors.accent
        let textTint = relic.spicy ? ShmandelColors.spicyOnAccent : ShmandelColors.onAccent
        return Button {
            withAnimation(reduceMotion ? nil : ShmandelMotion.snappy) {
                frontIndex = index
            }
        } label: {
            Text("Frame \(label)")
                .font(.system(.caption, design: .monospaced).weight(.bold))
                .foregroundColor(selected ? textTint : ShmandelColors.onSurfaceMuted)
                .padding(.horizontal, 12)
                .frame(minHeight: 36)
                .background(
                    Capsule()
                        .fill(selected ? tint : ShmandelColors.surfaceVariant.opacity(0.85))
                        .overlay(Capsule().stroke(selected ? tint : ShmandelColors.borderSubtle, lineWidth: 0.8))
                )
        }
        .buttonStyle(ShmandelPressStyle())
        .accessibilityLabel("Show Frame \(label)")
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    private func endReveal() {
        if anyRevealing {
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.08)) {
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

                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        connectionCard
                        notificationsCard
                        webPushCard
                        widgetSyncCard

                        Text("Shmandel Atelier · v0.4.0")
                            .font(ShmandelTypography.monoStamp)
                            .foregroundColor(ShmandelColors.onSurfaceMuted.opacity(0.75))
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.top, 4)
                    }
                    .padding(18)
                }
                .scrollDismissesKeyboard(.interactively)
                .task {
                    notifStatus = await NotificationManager.shared.authorizationStatus()
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .foregroundColor(ShmandelColors.accent)
                        .font(.system(.body, design: .default).weight(.semibold))
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private var connectionCard: some View {
        LiquidGlassCard {
            VStack(alignment: .leading, spacing: 14) {
                SectionEyebrow(title: "Backend Connection", icon: "server.rack")

                VStack(alignment: .leading, spacing: 6) {
                    Text("Server URL")
                        .font(.system(.caption, design: .default).weight(.semibold))
                        .foregroundColor(ShmandelColors.onSurfaceMuted)
                    TextField("https://app.yassuo.uk", text: $store.baseURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .foregroundColor(ShmandelColors.onBackground)
                        .padding(12)
                        .frame(minHeight: ShmandelSpacing.minTouchTarget)
                        .background(ShmandelColors.surfaceVariant)
                        .clipShape(RoundedRectangle(cornerRadius: ShmandelRadius.field, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: ShmandelRadius.field, style: .continuous)
                                .stroke(ShmandelColors.borderSubtle, lineWidth: 0.9)
                        )
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Bearer Token")
                        .font(.system(.caption, design: .default).weight(.semibold))
                        .foregroundColor(ShmandelColors.onSurfaceMuted)
                    TextField("u1 or u2 token", text: $store.authToken)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .foregroundColor(ShmandelColors.onBackground)
                        .padding(12)
                        .frame(minHeight: ShmandelSpacing.minTouchTarget)
                        .background(ShmandelColors.surfaceVariant)
                        .clipShape(RoundedRectangle(cornerRadius: ShmandelRadius.field, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: ShmandelRadius.field, style: .continuous)
                                .stroke(ShmandelColors.borderSubtle, lineWidth: 0.9)
                        )
                }

                AccentPillButton(
                    title: testing ? "Syncing..." : "Test & Sync",
                    icon: "arrow.triangle.2.circlepath",
                    disabled: testing
                ) {
                    Task {
                        testing = true
                        statusText = await store.testConnection()
                        await store.syncAll()
                        testing = false
                    }
                }

                if let statusText {
                    HStack(spacing: 8) {
                        Image(systemName: statusText.hasPrefix("Connected") ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                            .foregroundColor(statusText.hasPrefix("Connected") ? ShmandelColors.success : ShmandelColors.danger)
                            .accessibilityHidden(true)
                        Text(statusText)
                            .font(.system(.footnote, design: .default))
                            .foregroundColor(ShmandelColors.onBackground)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(ShmandelColors.surfaceVariant.opacity(0.6))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
            }
            .padding(18)
        }
    }

    private var notificationsCard: some View {
        LiquidGlassCard {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    SectionEyebrow(title: "Notifications", icon: "bell.badge.fill")
                    Spacer()
                    StatusBadgePill(
                        text: notifStatusLabel,
                        foreground: notifStatus == .authorized ? ShmandelColors.success : ShmandelColors.onSurfaceMuted,
                        background: ShmandelColors.surfaceVariant,
                        border: notifStatus == .authorized ? ShmandelColors.success.opacity(0.45) : ShmandelColors.borderSubtle
                    )
                }

                if notifStatus == .notDetermined {
                    AccentPillButton(title: "Enable Notifications", icon: "bell.fill") {
                        Task {
                            _ = await NotificationManager.shared.requestAuthorization()
                            notifStatus = await NotificationManager.shared.authorizationStatus()
                        }
                    }
                } else if notifStatus == .denied {
                    GlassPillButton(title: "Open iOS Settings", icon: "gear") {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            openURL(url)
                        }
                    }
                }

                VStack(spacing: 12) {
                    Toggle("Darkroom & Expiry Alerts", isOn: $notifDarkroom)
                        .tint(ShmandelColors.accent)
                        .foregroundColor(ShmandelColors.onBackground)
                        .onChange(of: notifDarkroom) { val in
                            ShmandelShared.notifDarkroomEnabled = val
                        }

                    EditorialDivider()

                    Toggle("Forge & Quest Alerts", isOn: $notifForge)
                        .tint(ShmandelColors.accent)
                        .foregroundColor(ShmandelColors.onBackground)
                        .onChange(of: notifForge) { val in
                            ShmandelShared.notifForgeEnabled = val
                        }

                    EditorialDivider()

                    Toggle("Crystallized Relic Alerts", isOn: $notifCodex)
                        .tint(ShmandelColors.accent)
                        .foregroundColor(ShmandelColors.onBackground)
                        .onChange(of: notifCodex) { val in
                            ShmandelShared.notifCodexEnabled = val
                        }
                }
                .font(ShmandelTypography.body)

                HStack(spacing: 10) {
                    GlassPillButton(title: "Test Alert", icon: "bell") {
                        Task {
                            let sent = await NotificationManager.shared.sendTestNotification()
                            notifStatus = await NotificationManager.shared.authorizationStatus()
                            notifFeedback = sent
                                ? "Scheduled — check banner in 1s."
                                : "Enable notification permission first."
                        }
                    }

                    Button {
                        RedRoomHaptics.shared.playIncomingSpicyBurst()
                        Task {
                            let sent = await NotificationManager.shared.sendSpicyTestNotification()
                            notifStatus = await NotificationManager.shared.authorizationStatus()
                            notifFeedback = sent
                                ? "Red Room buzz scheduled — check banner in 1s."
                                : "Enable notification permission first."
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "flame.fill")
                                .font(.system(size: 13, weight: .semibold))
                                .accessibilityHidden(true)
                            Text("Red Room Buzz")
                                .font(ShmandelTypography.pillLabel)
                                .lineLimit(1)
                        }
                        .foregroundColor(ShmandelColors.spicyOnAccent)
                        .padding(.horizontal, 14)
                        .frame(maxWidth: .infinity, minHeight: ShmandelSpacing.minTouchTarget)
                        .background(ShmandelColors.spicySurfaceElevated)
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(ShmandelColors.spicyOutline, lineWidth: 0.9))
                    }
                    .buttonStyle(ShmandelPressStyle())
                }

                if let notifFeedback {
                    Text(notifFeedback)
                        .font(.system(.caption, design: .default))
                        .foregroundColor(ShmandelColors.onSurfaceMuted)
                }
            }
            .padding(18)
        }
    }

    private var webPushCard: some View {
        LiquidGlassCard {
            VStack(alignment: .leading, spacing: 12) {
                SectionEyebrow(title: "Instant iPhone Alerts", icon: "bolt.fill", tint: ShmandelColors.spicyAccentGlow)

                Text("In Safari tap Share → Add to Home Screen, open Shmandel Web, then tap Enable Instant Alerts for real-time buzzes.")
                    .font(ShmandelTypography.body)
                    .foregroundColor(ShmandelColors.onSurfaceMuted)

                Button {
                    var cleanBase = store.baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
                    while cleanBase.hasSuffix("/") { cleanBase.removeLast() }
                    let encodedToken = store.authToken
                        .addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? store.authToken
                    if let url = URL(string: "\(cleanBase)/?setup_push=1#token=\(encodedToken)") {
                        openURL(url)
                    }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "safari.fill")
                            .font(.system(size: 14, weight: .semibold))
                            .accessibilityHidden(true)
                        Text("Open Instant Alert Setup in Safari")
                            .font(ShmandelTypography.pillLabel)
                    }
                    .foregroundColor(ShmandelColors.spicyAccentGlow)
                    .frame(maxWidth: .infinity, minHeight: ShmandelSpacing.minTouchTarget)
                    .background(ShmandelColors.spicySurfaceElevated.opacity(0.75))
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(ShmandelColors.spicyOutline, lineWidth: 0.9))
                }
                .buttonStyle(ShmandelPressStyle())
            }
            .padding(18)
        }
    }

    private var widgetSyncCard: some View {
        LiquidGlassCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    SectionEyebrow(title: "Widget Sync", icon: "rectangle.3.group.fill")
                    Spacer()
                    StatusBadgePill(
                        text: ShmandelShared.appGroupStatusLabel,
                        foreground: ShmandelShared.resolvedAppGroupId != nil ? ShmandelColors.accent : ShmandelColors.onSurfaceMuted,
                        background: ShmandelColors.surfaceVariant,
                        border: ShmandelColors.borderSubtle
                    )
                }

                if ShmandelShared.resolvedAppGroupId == nil {
                    Text("Free Sideloadly installs sandbox widgets. Long-press a widget → Edit Widget and paste your Bearer token.")
                        .font(.system(.caption, design: .default))
                        .foregroundColor(ShmandelColors.onSurfaceMuted)
                }

                HStack(spacing: 10) {
                    GlassPillButton(
                        title: tokenCopied ? "Copied" : "Copy Token",
                        icon: tokenCopied ? "checkmark" : "doc.on.doc"
                    ) {
                        UIPasteboard.general.string = store.authToken
                        tokenCopied = true
                    }

                    AccentPillButton(
                        title: widgetReloading ? "Reloading..." : "Reload Widgets",
                        icon: "arrow.clockwise",
                        disabled: widgetReloading
                    ) {
                        Task {
                            widgetReloading = true
                            await store.syncAll()
                            WidgetCenter.shared.reloadAllTimelines()
                            widgetReloading = false
                        }
                    }
                }
            }
            .padding(18)
        }
    }
}
