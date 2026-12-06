import SwiftUI
import UserNotifications
import WidgetKit

private enum CodexFilter: String, CaseIterable {
    case all = "ALL"
    case moments = "PRINTS"
    case redRoom = "SAFELIGHT"

    var icon: String {
        switch self {
        case .all: return "square.grid.2x2"
        case .moments: return "camera.aperture"
        case .redRoom: return "flame.fill"
        }
    }
}

private enum CodexLayoutMode {
    case spread
    case contactSheet
}

struct CodexView: View {
    @ObservedObject var store: ShmandelStore
    let onNewCapture: () -> Void
    var onQuickLibraryCapture: () -> Void = {}
    let onRespondCapture: (String) -> Void
    let onSelectRelic: (RelicDTO) -> Void
    let onOpenSettings: () -> Void

    @State private var selectedFilter: CodexFilter = .all
    @State private var layoutMode: CodexLayoutMode = .spread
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
                CodexMastheadHeader(
                    store: store,
                    printCount: crystallized.count,
                    onOpenSettings: onOpenSettings
                )

                if let err = store.errorMessage {
                    BauhausCard(fill: ShmandelColors.paperCard, borderColor: ShmandelColors.vermilion) {
                        HStack(spacing: 10) {
                            BauhausStampBadge(text: "ERR", background: ShmandelColors.vermilion)
                            Text(err)
                                .font(.system(.footnote, design: .monospaced))
                                .foregroundColor(ShmandelColors.ink)
                                .lineLimit(3)
                            Spacer()
                        }
                        .padding(12)
                    }
                }

                HStack(spacing: 10) {
                    AccentPillButton(title: "Snap Film", icon: "camera.fill", action: onNewCapture)

                    BauhausIconKeycap(
                        systemName: "photo.on.rectangle",
                        accessibilityLabel: "Upload from Photo Library",
                        fillColor: ShmandelColors.ochre,
                        iconColor: ShmandelColors.ink,
                        action: onQuickLibraryCapture
                    )
                }

                if !developing.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            BauhausStampBadge(
                                text: "DARKROOM QUEUE",
                                icon: "timer",
                                foreground: ShmandelColors.onOchre,
                                background: ShmandelColors.ochre
                            )
                            Spacer()
                            Text("\(developing.count) ACTIVE")
                                .font(ShmandelTypography.monoLabel)
                                .foregroundColor(ShmandelColors.inkMuted)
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
                    HStack(spacing: 8) {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(CodexFilter.allCases, id: \.self) { filter in
                                    filterButton(filter)
                                }
                            }
                        }

                        layoutToggleControl
                    }

                    BauhausRule(thickness: 2)

                    if filteredCrystallized.isEmpty {
                        emptyPressCard
                    } else if layoutMode == .spread {
                        LazyVStack(spacing: 18) {
                            ForEach(Array(filteredCrystallized.enumerated()), id: \.element.id) { index, relic in
                                CrystallizedSpreadCard(
                                    index: index + 1,
                                    relic: relic,
                                    api: store.api,
                                    onSelect: { onSelectRelic(relic) }
                                )
                            }
                        }
                    } else {
                        LazyVGrid(
                            columns: [
                                GridItem(.flexible(), spacing: 12),
                                GridItem(.flexible(), spacing: 12)
                            ],
                            spacing: 14
                        ) {
                            ForEach(Array(filteredCrystallized.enumerated()), id: \.element.id) { index, relic in
                                ContactSheetCell(
                                    index: index + 1,
                                    relic: relic,
                                    api: store.api,
                                    onSelect: { onSelectRelic(relic) }
                                )
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 108)
        }
        .refreshable {
            await store.syncAll()
        }
    }

    private func filterButton(_ filter: CodexFilter) -> some View {
        let selected = selectedFilter == filter
        let count = filterCount(for: filter)
        let activeFill: Color = {
            switch filter {
            case .all: return ShmandelColors.ink
            case .moments: return ShmandelColors.cobalt
            case .redRoom: return ShmandelColors.spicyAccent
            }
        }()

        return Button {
            withAnimation(reduceMotion ? nil : ShmandelMotion.mechanicalSnap) {
                selectedFilter = filter
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: filter.icon)
                    .font(.system(size: 11, weight: .bold))
                    .accessibilityHidden(true)
                Text("\(filter.rawValue) [\(count)]")
                    .font(ShmandelTypography.monoLabel)
                    .lineLimit(1)
            }
            .foregroundColor(selected ? ShmandelColors.paperCard : ShmandelColors.ink)
            .padding(.horizontal, 11)
            .frame(minHeight: ShmandelSpacing.minTouchTarget)
            .background(selected ? activeFill : ShmandelColors.paperCard)
            .clipShape(RoundedRectangle(cornerRadius: ShmandelRadius.stamp, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: ShmandelRadius.stamp, style: .continuous)
                    .stroke(ShmandelColors.ink, lineWidth: 2)
            )
        }
        .buttonStyle(BauhausPressStyle(pressOffset: 1.5))
        .accessibilityLabel("\(filter.rawValue), \(count) relics")
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    private var layoutToggleControl: some View {
        Button {
            withAnimation(reduceMotion ? nil : ShmandelMotion.mechanicalSnap) {
                layoutMode = (layoutMode == .spread) ? .contactSheet : .spread
            }
        } label: {
            Image(systemName: layoutMode == .spread ? "square.grid.2x2.fill" : "rectangle.grid.1x2.fill")
                .font(.system(size: 15, weight: .bold))
                .foregroundColor(ShmandelColors.ink)
                .frame(width: ShmandelSpacing.minTouchTarget, height: ShmandelSpacing.minTouchTarget)
                .background(ShmandelColors.ochre)
                .clipShape(RoundedRectangle(cornerRadius: ShmandelRadius.stamp, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: ShmandelRadius.stamp, style: .continuous)
                        .stroke(ShmandelColors.ink, lineWidth: 2)
                )
        }
        .buttonStyle(BauhausPressStyle(pressOffset: 1.5))
        .accessibilityLabel(layoutMode == .spread ? "Switch to 35mm contact sheet grid" : "Switch to magazine spread view")
    }

    private var emptyPressCard: some View {
        BauhausCard {
            VStack(spacing: 12) {
                BauhausTriadMark()
                Text(crystallized.isEmpty ? "ARCHIVE EMPTY // 00 PRINTS" : "NO MATCHING PRINTS")
                    .font(ShmandelTypography.headline)
                    .foregroundColor(ShmandelColors.ink)
                    .multilineTextAlignment(.center)
                Text(
                    crystallized.isEmpty
                        ? "Expose your first dual-frame Polaroid. Both partners develop together."
                        : "Switch filter plates or shoot a new roll."
                )
                .font(ShmandelTypography.body)
                .foregroundColor(ShmandelColors.inkMuted)
                .multilineTextAlignment(.center)
            }
            .padding(24)
            .frame(maxWidth: .infinity)
        }
    }
}

private struct CodexMastheadHeader: View {
    @ObservedObject var store: ShmandelStore
    let printCount: Int
    let onOpenSettings: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            BauhausRule(thickness: 3)

            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        Text("SHMANDEL")
                            .font(ShmandelTypography.masthead)
                            .tracking(-0.5)
                            .foregroundColor(ShmandelColors.ink)
                        BauhausTriadMark()
                    }
                    Text(store.me.map { "PRESS ARCHIVE · \($0.name.uppercased()) · \(String(format: "%02d", printCount)) PLATES" } ?? "CONFIGURE SERVER & TOKEN")
                        .font(ShmandelTypography.monoLabel)
                        .foregroundColor(ShmandelColors.inkMuted)
                        .lineLimit(1)
                }

                Spacer()

                HStack(spacing: 8) {
                    BauhausIconKeycap(
                        systemName: store.syncing ? "arrow.triangle.2.circlepath" : "arrow.clockwise",
                        accessibilityLabel: "Sync Archive",
                        fillColor: ShmandelColors.paperCard,
                        iconColor: ShmandelColors.cobalt,
                        disabled: store.syncing
                    ) {
                        Task { await store.syncAll() }
                    }

                    BauhausIconKeycap(
                        systemName: "slider.horizontal.3",
                        accessibilityLabel: "Settings",
                        fillColor: ShmandelColors.paperCard,
                        iconColor: ShmandelColors.ink,
                        action: onOpenSettings
                    )
                }
            }
            .padding(.vertical, 4)

            BauhausRule(thickness: 1.5)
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
        let expiresDate = WidgetSnapshotStore.parseISO8601(relic.expiresAt)
        let hasValidFuture = (expiresDate?.timeIntervalSinceNow ?? 0) > 0

        if relic.spicy {
            RedRoomGlassCard {
                VStack(alignment: .leading, spacing: 0) {
                    BauhausHazardStripe(primary: ShmandelColors.spicyAccent, secondary: ShmandelColors.spicyBackground, height: 10)

                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            BauhausStampBadge(
                                text: partnerDone && !myDone ? "SAFELIGHT // READY" : "SAFELIGHT // SEALED",
                                icon: "flame.fill",
                                foreground: ShmandelColors.spicyOnAccent,
                                background: ShmandelColors.spicyAccent,
                                borderColor: ShmandelColors.spicyOutline
                            )
                            Spacer()
                            if let expiresDate, hasValidFuture {
                                Text(expiresDate, style: .timer)
                                    .font(ShmandelTypography.monoValue)
                                    .monospacedDigit()
                                    .foregroundColor(ShmandelColors.spicyAccentGlow)
                            }
                        }

                        Text(partnerDone && !myDone ? "PARTNER EXPOSED IN SAFELIGHT" : "SEALED IN SAFELIGHT CHAMBER")
                            .font(ShmandelTypography.cardTitle)
                            .foregroundColor(ShmandelColors.spicyOnAccent)

                        Text(
                            partnerDone && !myDone
                                ? "Add your half before the 24h chemical seal expires."
                                : "Waiting for partner's exposure to unveil."
                        )
                        .font(ShmandelTypography.body)
                        .foregroundColor(ShmandelColors.spicyTextMuted)

                        if !myDone {
                            Button(action: onRespond) {
                                HStack(spacing: 8) {
                                    Image(systemName: "camera.shutter.button")
                                        .font(.system(size: 13, weight: .bold))
                                        .accessibilityHidden(true)
                                    Text("ENTER SAFELIGHT ROOM")
                                        .font(ShmandelTypography.keycap)
                                }
                                .foregroundColor(ShmandelColors.spicyOnAccent)
                                .frame(maxWidth: .infinity, minHeight: 46)
                                .background(ShmandelColors.spicyAccent)
                                .clipShape(RoundedRectangle(cornerRadius: ShmandelRadius.stamp, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: ShmandelRadius.stamp, style: .continuous)
                                        .stroke(ShmandelColors.spicyOutline, lineWidth: 2)
                                )
                            }
                            .buttonStyle(BauhausPressStyle())
                        }
                    }
                    .padding(16)
                }
            }
        } else {
            BauhausCard(fill: ShmandelColors.ochre) {
                VStack(alignment: .leading, spacing: 0) {
                    BauhausHazardStripe(primary: ShmandelColors.ochre, secondary: ShmandelColors.ink, height: 10)

                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            BauhausStampBadge(
                                text: partnerDone && !myDone ? "LAB TICKET // PARTNER IN" : "LAB TICKET // DEVELOPING",
                                foreground: ShmandelColors.paperCard,
                                background: ShmandelColors.ink
                            )
                            Spacer()
                            if let expiresDate, hasValidFuture {
                                Text(expiresDate, style: .timer)
                                    .font(ShmandelTypography.monoValue)
                                    .monospacedDigit()
                                    .foregroundColor(ShmandelColors.ink)
                            }
                        }

                        Text(partnerDone && !myDone ? "THEIR FRAME IS READY TO PAIR" : "HOLDING FOR PARTNER FRAME")
                            .font(ShmandelTypography.cardTitle)
                            .foregroundColor(ShmandelColors.ink)

                        HStack(spacing: 8) {
                            ticketCheckBox(label: "PARTNER", done: partnerDone)
                            ticketCheckBox(label: "YOU", done: myDone)
                        }

                        if !myDone {
                            AccentPillButton(
                                title: "Expose Your Frame",
                                icon: "camera.shutter.button",
                                fillColor: ShmandelColors.ink,
                                textColor: ShmandelColors.paperCard,
                                action: onRespond
                            )
                        }
                    }
                    .padding(16)
                }
            }
        }
    }

    private func ticketCheckBox(label: String, done: Bool) -> some View {
        HStack(spacing: 6) {
            Image(systemName: done ? "checkmark.square.fill" : "square")
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(ShmandelColors.ink)
                .accessibilityHidden(true)
            Text("\(label): \(done ? "EXPOSED" : "PENDING")")
                .font(ShmandelTypography.monoLabel)
                .foregroundColor(ShmandelColors.ink)
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(ShmandelColors.paperCard.opacity(done ? 0.95 : 0.65))
        .overlay(Rectangle().stroke(ShmandelColors.ink, lineWidth: 1.5))
    }
}

private struct CrystallizedSpreadCard: View {
    let index: Int
    let relic: RelicDTO
    let api: ApiClient
    let onSelect: () -> Void

    @State private var frontIndex = 0

    private var dateLabel: String {
        WidgetSnapshotStore.formatFilmDate(
            WidgetSnapshotStore.parseISO8601(relic.crystallizedAt ?? relic.createdAt)
        )
    }

    var body: some View {
        let plateNum = String(format: "%02d", index)

        if relic.spicy {
            RedRoomGlassCard {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        BauhausStampBadge(
                            text: "PLATE #\(plateNum) // SAFELIGHT",
                            icon: "flame.fill",
                            foreground: ShmandelColors.spicyOnAccent,
                            background: ShmandelColors.spicyAccent,
                            borderColor: ShmandelColors.spicyOutline
                        )
                        Spacer()
                        Text(dateLabel)
                            .font(ShmandelTypography.monoLabel)
                            .foregroundColor(ShmandelColors.spicyAccentGlow)
                    }

                    RelicCardDeck(
                        relicId: relic.id,
                        frame1Filename: nil,
                        frame2Filename: nil,
                        frame1BlurFilename: relic.u1BlurThumb,
                        frame2BlurFilename: relic.u2BlurThumb,
                        isSpicy: true,
                        api: api,
                        maxHeight: 310,
                        inScrollView: true,
                        allowSwipe: false,
                        interactiveReveal: false,
                        frontIndex: .constant(0),
                        onTapCard: onSelect
                    )

                    Button(action: onSelect) {
                        HStack {
                            Text("RESTRICTED PRINT · OPEN & HOLD TO EXPOSE")
                                .font(ShmandelTypography.monoLabel)
                                .foregroundColor(ShmandelColors.spicyOnAccent)
                            Spacer()
                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(ShmandelColors.spicyAccentGlow)
                                .accessibilityHidden(true)
                        }
                        .padding(.horizontal, 12)
                        .frame(minHeight: ShmandelSpacing.minTouchTarget)
                        .background(ShmandelColors.spicySurfaceElevated)
                        .overlay(Rectangle().stroke(ShmandelColors.spicyOutline, lineWidth: 1.5))
                    }
                    .buttonStyle(BauhausPressStyle(pressOffset: 1.5))
                }
                .padding(14)
            }
        } else {
            let activeCaption = (frontIndex == 0 ? relic.u1Caption : relic.u2Caption)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let hasPin = relic.lat != nil && relic.lng != nil

            BauhausCard {
                VStack(alignment: .leading, spacing: 0) {
                    FilmSprocketRail(background: ShmandelColors.ink, holeColor: ShmandelColors.paper)

                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 8) {
                            BauhausStampBadge(
                                text: "PRINT #\(plateNum)",
                                foreground: ShmandelColors.paperCard,
                                background: ShmandelColors.ink
                            )
                            Text(dateLabel)
                                .font(ShmandelTypography.monoLabel)
                                .foregroundColor(ShmandelColors.inkMuted)
                            if hasPin {
                                BauhausStampBadge(
                                    text: "GPS",
                                    icon: "mappin",
                                    foreground: ShmandelColors.onCobalt,
                                    background: ShmandelColors.cobalt
                                )
                            }
                            Spacer()
                            Button(action: onSelect) {
                                HStack(spacing: 4) {
                                    Text("VIEW")
                                        .font(ShmandelTypography.monoLabel)
                                    Image(systemName: "arrow.up.right")
                                        .font(.system(size: 10, weight: .bold))
                                        .accessibilityHidden(true)
                                }
                                .foregroundColor(ShmandelColors.ink)
                                .padding(.horizontal, 8)
                                .frame(minHeight: 32)
                                .background(ShmandelColors.paperMuted)
                                .overlay(Rectangle().stroke(ShmandelColors.ink, lineWidth: 1.5))
                            }
                            .accessibilityLabel("Inspect Print #\(plateNum)")
                        }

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
                            Button(action: onSelect) {
                                HStack(alignment: .top, spacing: 0) {
                                    Rectangle()
                                        .fill(frontIndex == 0 ? ShmandelColors.vermilion : ShmandelColors.cobalt)
                                        .frame(width: 4)

                                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                                        Text("0\(frontIndex + 1)")
                                            .font(ShmandelTypography.monoLabel)
                                            .foregroundColor(ShmandelColors.inkMuted)
                                        Text("“\(activeCaption)”")
                                            .font(ShmandelTypography.quoteLarge)
                                            .foregroundColor(ShmandelColors.ink)
                                            .lineLimit(3)
                                            .multilineTextAlignment(.leading)
                                        Spacer(minLength: 0)
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 10)
                                }
                                .frame(minHeight: ShmandelSpacing.minTouchTarget, alignment: .leading)
                                .background(ShmandelColors.paper)
                                .overlay(Rectangle().stroke(ShmandelColors.ink, lineWidth: 1.5))
                            }
                            .buttonStyle(BauhausPressStyle(pressOffset: 1.5))
                        }
                    }
                    .padding(14)

                    FilmSprocketRail(background: ShmandelColors.ink, holeColor: ShmandelColors.paper)
                }
            }
        }
    }
}

private struct ContactSheetCell: View {
    let index: Int
    let relic: RelicDTO
    let api: ApiClient
    let onSelect: () -> Void

    private var dateLabel: String {
        WidgetSnapshotStore.formatFilmDate(
            WidgetSnapshotStore.parseISO8601(relic.crystallizedAt ?? relic.createdAt)
        )
    }

    var body: some View {
        let code = String(format: "%02dA", index)
        Button(action: onSelect) {
            if relic.spicy {
                RedRoomGlassCard {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("#\(code)")
                                .font(ShmandelTypography.monoLabel)
                                .foregroundColor(ShmandelColors.spicyAccentGlow)
                            Spacer()
                            Image(systemName: "flame.fill")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(ShmandelColors.spicyAccentGlow)
                                .accessibilityHidden(true)
                        }

                        ZStack {
                            HStack(spacing: 4) {
                                AuthenticatedImage(filename: relic.u1BlurThumb, api: api)
                                    .frame(height: 92)
                                    .blur(radius: 8)
                                    .clipped()
                                AuthenticatedImage(filename: relic.u2BlurThumb, api: api)
                                    .frame(height: 92)
                                    .blur(radius: 8)
                                    .clipped()
                            }
                            ShmandelColors.spicyBackground.opacity(0.60)
                            Text("SEALED")
                                .font(ShmandelTypography.monoLabel)
                                .foregroundColor(ShmandelColors.spicyOnAccent)
                        }
                        .overlay(Rectangle().stroke(ShmandelColors.spicyOutline, lineWidth: 1.5))

                        Text("SAFELIGHT · \(dateLabel)")
                            .font(.system(.caption2, design: .monospaced))
                            .foregroundColor(ShmandelColors.spicyTextMuted)
                            .lineLimit(1)
                    }
                    .padding(10)
                }
            } else {
                BauhausCard {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("#\(code)")
                                .font(ShmandelTypography.monoLabel)
                                .foregroundColor(ShmandelColors.ink)
                            Spacer()
                            Text(dateLabel)
                                .font(.system(.caption2, design: .monospaced))
                                .foregroundColor(ShmandelColors.inkMuted)
                        }

                        HStack(spacing: 4) {
                            AuthenticatedImage(filename: relic.u1Thumb ?? relic.u1Photo, api: api)
                                .frame(height: 92)
                                .clipped()
                            AuthenticatedImage(filename: relic.u2Thumb ?? relic.u2Photo, api: api)
                                .frame(height: 92)
                                .clipped()
                        }
                        .overlay(Rectangle().stroke(ShmandelColors.ink, lineWidth: 1.5))

                        let cap = relic.u1Caption?.trimmingCharacters(in: .whitespacesAndNewlines)
                        Text((cap?.isEmpty == false) ? cap! : "Dual exposure")
                            .font(ShmandelTypography.quote)
                            .foregroundColor(ShmandelColors.ink)
                            .lineLimit(1)
                    }
                    .padding(10)
                }
            }
        }
        .buttonStyle(BauhausPressStyle(pressOffset: 2))
        .accessibilityLabel("Contact sheet print \(code)")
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
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.16)) {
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
                } else {
                    BauhausPaperBackdrop()
                }

                VStack(spacing: 12) {
                    HStack(spacing: 8) {
                        BauhausStampBadge(
                            text: relic.spicy ? "SAFELIGHT // \(dateLabel)" : "PLATE // \(dateLabel)",
                            icon: relic.spicy ? "flame.fill" : "film",
                            foreground: relic.spicy ? ShmandelColors.spicyOnAccent : ShmandelColors.paperCard,
                            background: relic.spicy ? ShmandelColors.spicyAccent : ShmandelColors.ink,
                            borderColor: relic.spicy ? ShmandelColors.spicyOutline : ShmandelColors.ink
                        )

                        Spacer()

                        HStack(spacing: 6) {
                            frameSwitchKeycap(index: 0, label: "01")
                            frameSwitchKeycap(index: 1, label: "02")
                        }
                    }
                    .padding(.horizontal, 16)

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
                                        .font(.system(size: 11, weight: .bold))
                                        .accessibilityHidden(true)
                                    Text("RESTRICTED // HOLD TO READ")
                                        .font(ShmandelTypography.monoLabel)
                                }
                                .foregroundColor(ShmandelColors.spicyTextMuted)
                            } else {
                                Text("“\(activeCaption)”")
                                    .font(ShmandelTypography.quoteLarge)
                                    .foregroundColor(relic.spicy ? ShmandelColors.spicyOnAccent : ShmandelColors.ink)
                                    .multilineTextAlignment(.center)
                                    .lineLimit(3)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .frame(maxWidth: .infinity)
                        .background(relic.spicy ? ShmandelColors.spicySurface : ShmandelColors.paperCard)
                        .overlay(
                            Rectangle()
                                .stroke(relic.spicy ? ShmandelColors.spicyOutline : ShmandelColors.ink, lineWidth: 2)
                        )
                        .padding(.horizontal, 16)
                    }

                    if relic.spicy {
                        HStack(spacing: 8) {
                            Image(systemName: holdButton ? "eye.fill" : "hand.tap.fill")
                                .font(.system(size: 15, weight: .bold))
                                .accessibilityHidden(true)
                            Text(holdButton ? "EXPOSING PRINT..." : "HOLD SHUTTER TO EXPOSE")
                                .font(ShmandelTypography.keycap)
                        }
                        .foregroundColor(ShmandelColors.spicyOnAccent)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(holdButton ? ShmandelColors.spicyAccentDeep : ShmandelColors.spicyAccent)
                        .overlay(Rectangle().stroke(ShmandelColors.spicyOutline, lineWidth: 2))
                        .background(
                            Rectangle()
                                .fill(ShmandelColors.spicyAccentDeep)
                                .offset(x: 4, y: 4)
                        )
                        .padding(.horizontal, 16)
                        .padding(.bottom, 12)
                        .contentShape(Rectangle())
                        .gesture(holdButtonGesture)
                        .accessibilityLabel("Hold to reveal Safelight print")
                    } else {
                        Spacer().frame(height: 12)
                    }
                }
                .padding(.top, 8)
            }
            .navigationTitle(relic.spicy ? "SAFELIGHT" : "EXHIBITION PLATE")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("DONE") {
                        endReveal()
                        dismiss()
                    }
                    .font(ShmandelTypography.monoLabel)
                    .foregroundColor(relic.spicy ? ShmandelColors.spicyAccentGlow : ShmandelColors.vermilion)
                }
            }
        }
        .preferredColorScheme(relic.spicy ? .dark : .light)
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

    private func frameSwitchKeycap(index: Int, label: String) -> some View {
        let selected = frontIndex == index
        let activeFill = relic.spicy ? ShmandelColors.spicyAccent : (index == 0 ? ShmandelColors.vermilion : ShmandelColors.cobalt)
        let activeInk = ShmandelColors.paperCard
        let idleFill = relic.spicy ? ShmandelColors.spicySurfaceElevated : ShmandelColors.paperCard
        let idleInk = relic.spicy ? ShmandelColors.spicyOnAccent : ShmandelColors.ink
        let borderCol = relic.spicy ? ShmandelColors.spicyOutline : ShmandelColors.ink

        return Button {
            withAnimation(reduceMotion ? nil : ShmandelMotion.mechanicalSnap) {
                frontIndex = index
            }
        } label: {
            Text("F\(label)")
                .font(ShmandelTypography.monoLabel)
                .foregroundColor(selected ? activeInk : idleInk)
                .frame(minWidth: 44, minHeight: 38)
                .background(selected ? activeFill : idleFill)
                .overlay(Rectangle().stroke(borderCol, lineWidth: 2))
        }
        .buttonStyle(BauhausPressStyle(pressOffset: 1.5))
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
        case .authorized: return "ENABLED"
        case .provisional: return "PROVISIONAL"
        case .ephemeral: return "EPHEMERAL"
        case .denied: return "BLOCKED"
        case .notDetermined: return "PENDING"
        @unknown default: return "UNKNOWN"
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                BauhausPaperBackdrop()

                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        connectionCard
                        notificationsCard
                        webPushCard
                        widgetSyncCard

                        Text("SHMANDEL PRESS // EDITION 0.5.0")
                            .font(ShmandelTypography.monoLabel)
                            .foregroundColor(ShmandelColors.inkMuted)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.top, 4)
                    }
                    .padding(16)
                }
                .scrollDismissesKeyboard(.interactively)
                .task {
                    notifStatus = await NotificationManager.shared.authorizationStatus()
                }
            }
            .navigationTitle("PRESS SETTINGS")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("DONE") { dismiss() }
                        .font(ShmandelTypography.monoLabel)
                        .foregroundColor(ShmandelColors.vermilion)
                }
            }
        }
        .preferredColorScheme(.light)
    }

    private var connectionCard: some View {
        BauhausCard {
            VStack(alignment: .leading, spacing: 14) {
                BauhausStampBadge(text: "01 // SERVER LINK", icon: "server.rack", background: ShmandelColors.ink)

                VStack(alignment: .leading, spacing: 6) {
                    Text("SERVER URL")
                        .font(ShmandelTypography.monoLabel)
                        .foregroundColor(ShmandelColors.inkMuted)
                    TextField("https://app.yassuo.uk", text: $store.baseURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .foregroundColor(ShmandelColors.ink)
                        .padding(12)
                        .frame(minHeight: ShmandelSpacing.minTouchTarget)
                        .background(ShmandelColors.paper)
                        .overlay(Rectangle().stroke(ShmandelColors.ink, lineWidth: 2))
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("BEARER TOKEN")
                        .font(ShmandelTypography.monoLabel)
                        .foregroundColor(ShmandelColors.inkMuted)
                    TextField("u1 or u2 token", text: $store.authToken)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .foregroundColor(ShmandelColors.ink)
                        .padding(12)
                        .frame(minHeight: ShmandelSpacing.minTouchTarget)
                        .background(ShmandelColors.paper)
                        .overlay(Rectangle().stroke(ShmandelColors.ink, lineWidth: 2))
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
                        Image(systemName: statusText.hasPrefix("Connected") ? "checkmark.square.fill" : "xmark.square.fill")
                            .foregroundColor(statusText.hasPrefix("Connected") ? ShmandelColors.emerald : ShmandelColors.vermilion)
                            .accessibilityHidden(true)
                        Text(statusText)
                            .font(.system(.footnote, design: .monospaced))
                            .foregroundColor(ShmandelColors.ink)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(ShmandelColors.paperMuted)
                    .overlay(Rectangle().stroke(ShmandelColors.ink, lineWidth: 1.5))
                }
            }
            .padding(16)
        }
    }

    private var notificationsCard: some View {
        BauhausCard {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    BauhausStampBadge(text: "02 // ALERTS", icon: "bell.fill", background: ShmandelColors.cobalt)
                    Spacer()
                    BauhausStampBadge(
                        text: notifStatusLabel,
                        foreground: notifStatus == .authorized ? ShmandelColors.onEmerald : ShmandelColors.ink,
                        background: notifStatus == .authorized ? ShmandelColors.emerald : ShmandelColors.ochre
                    )
                }

                if notifStatus == .notDetermined {
                    AccentPillButton(title: "Enable Notifications", icon: "bell.fill", fillColor: ShmandelColors.cobalt) {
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
                        .tint(ShmandelColors.vermilion)
                        .foregroundColor(ShmandelColors.ink)
                        .onChange(of: notifDarkroom) { val in
                            ShmandelShared.notifDarkroomEnabled = val
                        }

                    BauhausRule(thickness: 1.2)

                    Toggle("Forge & Quest Alerts", isOn: $notifForge)
                        .tint(ShmandelColors.vermilion)
                        .foregroundColor(ShmandelColors.ink)
                        .onChange(of: notifForge) { val in
                            ShmandelShared.notifForgeEnabled = val
                        }

                    BauhausRule(thickness: 1.2)

                    Toggle("Crystallized Relic Alerts", isOn: $notifCodex)
                        .tint(ShmandelColors.vermilion)
                        .foregroundColor(ShmandelColors.ink)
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

                    AccentPillButton(title: "Safelight Buzz", icon: "flame.fill", fillColor: ShmandelColors.spicyAccent) {
                        RedRoomHaptics.shared.playIncomingSpicyBurst()
                        Task {
                            let sent = await NotificationManager.shared.sendSpicyTestNotification()
                            notifStatus = await NotificationManager.shared.authorizationStatus()
                            notifFeedback = sent
                                ? "Red Room buzz scheduled — check banner in 1s."
                                : "Enable notification permission first."
                        }
                    }
                }

                if let notifFeedback {
                    Text(notifFeedback)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundColor(ShmandelColors.inkMuted)
                }
            }
            .padding(16)
        }
    }

    private var webPushCard: some View {
        BauhausCard {
            VStack(alignment: .leading, spacing: 12) {
                BauhausStampBadge(text: "03 // INSTANT PUSH", icon: "bolt.fill", background: ShmandelColors.vermilion)

                Text("In Safari tap Share → Add to Home Screen, open Shmandel Web, then tap Enable Instant Alerts for real-time buzzes.")
                    .font(ShmandelTypography.body)
                    .foregroundColor(ShmandelColors.inkMuted)

                AccentPillButton(title: "Open Safari Setup", icon: "safari.fill", fillColor: ShmandelColors.ink) {
                    var cleanBase = store.baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
                    while cleanBase.hasSuffix("/") { cleanBase.removeLast() }
                    let encodedToken = store.authToken
                        .addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? store.authToken
                    if let url = URL(string: "\(cleanBase)/?setup_push=1#token=\(encodedToken)") {
                        openURL(url)
                    }
                }
            }
            .padding(16)
        }
    }

    private var widgetSyncCard: some View {
        BauhausCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    BauhausStampBadge(text: "04 // WIDGETS", icon: "rectangle.3.group.fill", background: ShmandelColors.ink)
                    Spacer()
                    BauhausStampBadge(
                        text: ShmandelShared.appGroupStatusLabel,
                        foreground: ShmandelColors.ink,
                        background: ShmandelColors.ochre
                    )
                }

                if ShmandelShared.resolvedAppGroupId == nil {
                    Text("Free Sideloadly installs sandbox widgets. Long-press a widget → Edit Widget and paste your Bearer token.")
                        .font(.system(.caption, design: .monospaced))
                        .foregroundColor(ShmandelColors.inkMuted)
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
                        disabled: widgetReloading,
                        fillColor: ShmandelColors.cobalt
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
            .padding(16)
        }
    }
}
