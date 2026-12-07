import SwiftUI
import UserNotifications
import WidgetKit

private enum VaultViewMode: String, CaseIterable {
    case deck = "Deck"
    case scrapbook = "Scrapbook"
    case places = "Places"

    var icon: String {
        switch self {
        case .deck: return "rectangle.stack.fill"
        case .scrapbook: return "square.grid.2x2.fill"
        case .places: return "mappin.and.ellipse"
        }
    }
}

private enum CodexFilter: String, CaseIterable {
    case all = "All"
    case developing = "Waiting"
    case moments = "Candlelight"
    case redRoom = "After Dark"
}

struct CodexView: View {
    @ObservedObject var store: ShmandelStore
    let onNewCapture: () -> Void
    let onRespondCapture: (String) -> Void
    let onSelectRelic: (RelicDTO) -> Void
    let onOpenSettings: () -> Void
    var onAddSpotToDraft: (SpotDTO) -> Void = { _ in }

    @State private var viewMode: VaultViewMode = .deck
    @State private var selectedFilter: CodexFilter = .all
    @State private var spotlightIndex = 0
    @State private var spotlightHalfIndex = 0

    private var developing: [RelicDTO] {
        store.relics.filter { $0.status == "DEVELOPING" }
    }

    private var crystallized: [RelicDTO] {
        store.relics.filter { $0.status == "CRYSTALLIZED" }
    }

    private var partnerPendingSpicyCount: Int {
        developing.filter {
            $0.spicy && $0.isPartnerSubmitted(currentUserId: store.me?.id) && !$0.mySubmitted(currentUserId: store.me?.id)
        }.count
    }

    private var spicyCount: Int {
        crystallized.filter { $0.spicy }.count
    }

    private var filteredRelics: [RelicDTO] {
        switch selectedFilter {
        case .all:
            return crystallized
        case .developing:
            return developing
        case .moments:
            return crystallized.filter { !$0.spicy }
        case .redRoom:
            return crystallized.filter { $0.spicy }
        }
    }

    private var deckSourceRelics: [RelicDTO] {
        selectedFilter == .developing ? developing : filteredRelics
    }

    var body: some View {
        VStack(spacing: 0) {
            editorialMasthead
                .padding(.horizontal, 18)
                .padding(.top, 10)
                .padding(.bottom, 10)

            viewModeSwitcher
                .padding(.horizontal, 18)
                .padding(.bottom, 10)

            if viewMode == .places {
                CodexMapView(
                    store: store,
                    onSelectRelic: onSelectRelic,
                    onAddSpotToDraft: onAddSpotToDraft
                )
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        if let err = store.errorMessage {
                            errorBanner(err)
                        }

                        if partnerPendingSpicyCount > 0 {
                            pendingSpicyBanner
                        }

                        summaryRibbon

                        if !developing.isEmpty && selectedFilter != .developing {
                            VStack(alignment: .leading, spacing: 10) {
                                SectionEyebrow(
                                    text: "Sealed Darkroom (\(developing.count))",
                                    icon: "lock.fill",
                                    tint: ShmandelColors.champagneRose
                                )
                                ForEach(developing) { relic in
                                    DevelopingRelicCard(
                                        relic: relic,
                                        currentUserId: store.me?.id,
                                        onRespond: { onRespondCapture(relic.id) }
                                    )
                                }
                            }
                        }

                        filterStrip

                        if viewMode == .deck {
                            deckShowcaseSection
                        } else {
                            scrapbookGridSection
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 4)
                    .padding(.bottom, 108)
                }
                .refreshable {
                    await store.syncAll()
                }
            }
        }
        .onChange(of: selectedFilter) { _ in
            spotlightIndex = 0
            spotlightHalfIndex = 0
        }
    }

    private var editorialMasthead: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text("Shmandel")
                        .font(ShmandelTypography.scriptDisplay(34))
                        .foregroundColor(ShmandelColors.onBackground)

                    if partnerPendingSpicyCount > 0 {
                        WaxSealBadge(text: "RED ROOM", icon: "flame.fill", spicy: true)
                    }
                }

                Text(
                    store.me.map { "\($0.name) · Ours, after dark" }
                        ?? "Tap settings to connect your private vault"
                )
                .font(ShmandelTypography.caption)
                .foregroundColor(ShmandelColors.onSurfaceMuted)
                .lineLimit(1)
            }

            Spacer()

            ShmandelIconButton(
                systemName: "slider.horizontal.3",
                accessibilityLabel: "Vault Settings",
                accessibilityHint: "Configure server URL, Bearer token, and alerts",
                action: onOpenSettings
            )

            ShmandelIconButton(
                systemName: store.syncing ? "arrow.triangle.2.circlepath.circle.fill" : "arrow.clockwise",
                accessibilityLabel: "Sync Vault",
                accessibilityHint: "Fetch latest keepsakes and rendezvous plans",
                tint: ShmandelColors.accentGlow
            ) {
                Task { await store.syncAll() }
            }
            .disabled(store.syncing)
        }
    }

    private var viewModeSwitcher: some View {
        HStack(spacing: 4) {
            ForEach(VaultViewMode.allCases, id: \.self) { mode in
                let selected = viewMode == mode
                Button {
                    withAnimation(ShmandelMotion.tactile) {
                        viewMode = mode
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: mode.icon)
                            .font(.system(size: 12, weight: .semibold))
                        Text(mode.rawValue)
                            .font(.system(size: 13, weight: .semibold))
                    }
                    .foregroundColor(selected ? ShmandelColors.onAccent : ShmandelColors.onSurfaceMuted)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(
                        Group {
                            if selected {
                                Capsule()
                                    .fill(
                                        LinearGradient(
                                            colors: [ShmandelColors.accent, ShmandelColors.accentDeep],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        )
                                    )
                                    .overlay(
                                        Capsule().stroke(ShmandelColors.champagneRose.opacity(0.45), lineWidth: 0.9)
                                    )
                            }
                        }
                    )
                    .contentShape(Capsule())
                }
                .buttonStyle(ShmandelPressStyle())
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(4)
        .background(
            Capsule()
                .fill(ShmandelColors.surface.opacity(0.90))
                .overlay(Capsule().stroke(ShmandelColors.champagneRose.opacity(0.24), lineWidth: 0.9))
        )
    }

    private func errorBanner(_ err: String) -> some View {
        LiquidGlassCard(cornerRadius: 18, highlighted: true) {
            HStack(spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundColor(ShmandelColors.accentGlow)
                Text(err)
                    .font(ShmandelTypography.caption)
                    .foregroundColor(ShmandelColors.onBackground)
                    .lineLimit(3)
                Spacer()
            }
            .padding(14)
        }
    }

    private var pendingSpicyBanner: some View {
        RedRoomGlassCard(cornerRadius: 20, tintAlpha: 0.88, vineIntensity: 0.72, animated: true) {
            HStack(spacing: 12) {
                Image(systemName: "flame.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(ShmandelColors.spicyAccentGlow)
                VStack(alignment: .leading, spacing: 2) {
                    Text("A secret is waiting for you")
                        .font(ShmandelTypography.editorialHeader(15))
                        .foregroundColor(ShmandelColors.spicyOnAccent)
                    Text("Answer with your frame to break the wax seal.")
                        .font(ShmandelTypography.caption)
                        .foregroundColor(ShmandelColors.spicyTextMuted)
                }
                Spacer()
            }
            .padding(14)
        }
    }

    private var summaryRibbon: some View {
        HStack(spacing: 10) {
            Image(systemName: "heart.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(ShmandelColors.accentGlow)
            Text("\(crystallized.count) keepsakes · \(spicyCount) after dark · \(store.spots.count) spots")
                .font(ShmandelTypography.caption)
                .foregroundColor(ShmandelColors.champagneRose)
                .lineLimit(1)
            Spacer()
            Button(action: onNewCapture) {
                Text("Snap")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(ShmandelColors.onAccent)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(ShmandelColors.accent))
            }
            .buttonStyle(ShmandelPressStyle())
            .frame(minHeight: 36)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(
            Capsule()
                .fill(ShmandelColors.surface.opacity(0.86))
                .overlay(Capsule().stroke(ShmandelColors.champagneRose.opacity(0.24), lineWidth: 0.8))
        )
    }

    private var filterStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(CodexFilter.allCases, id: \.self) { filter in
                    let selected = selectedFilter == filter
                    let isSpicyTab = filter == .redRoom
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            selectedFilter = filter
                        }
                    } label: {
                        Text(filter.rawValue)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(
                                selected
                                    ? ShmandelColors.onAccent
                                    : (isSpicyTab ? ShmandelColors.spicyTextMuted : ShmandelColors.onSurfaceMuted)
                            )
                            .padding(.horizontal, 14)
                            .frame(minHeight: 40)
                            .background(
                                Capsule()
                                    .fill(
                                        selected
                                            ? (isSpicyTab ? ShmandelColors.spicyAccent : ShmandelColors.accent)
                                            : ShmandelColors.surface.opacity(0.85)
                                    )
                            )
                            .overlay(
                                Capsule()
                                    .stroke(
                                        selected
                                            ? ShmandelColors.champagneRose.opacity(0.55)
                                            : ShmandelColors.outline.opacity(0.65),
                                        lineWidth: 0.85
                                    )
                            )
                    }
                    .buttonStyle(ShmandelPressStyle())
                }
            }
            .padding(.vertical, 2)
        }
    }

    @ViewBuilder
    private var deckShowcaseSection: some View {
        let items = deckSourceRelics
        if items.isEmpty {
            emptyVaultCard
        } else if selectedFilter == .developing {
            ForEach(items) { relic in
                DevelopingRelicCard(
                    relic: relic,
                    currentUserId: store.me?.id,
                    onRespond: { onRespondCapture(relic.id) }
                )
            }
        } else {
            let safeIdx = min(spotlightIndex, max(0, items.count - 1))
            let featured = items[safeIdx]

            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    SectionEyebrow(
                        text: "Keepsake \(safeIdx + 1) of \(items.count)",
                        icon: featured.spicy ? "flame.fill" : "heart.fill",
                        tint: featured.spicy ? ShmandelColors.spicyAccentGlow : ShmandelColors.champagneRose
                    )
                    Spacer()
                    HStack(spacing: 8) {
                        ShmandelIconButton(
                            systemName: "chevron.left",
                            accessibilityLabel: "Previous keepsake",
                            tint: ShmandelColors.champagneRose
                        ) {
                            withAnimation(ShmandelMotion.tactile) {
                                spotlightHalfIndex = 0
                                spotlightIndex = (safeIdx - 1 + items.count) % items.count
                            }
                        }
                        ShmandelIconButton(
                            systemName: "chevron.right",
                            accessibilityLabel: "Next keepsake",
                            tint: ShmandelColors.champagneRose
                        ) {
                            withAnimation(ShmandelMotion.tactile) {
                                spotlightHalfIndex = 0
                                spotlightIndex = (safeIdx + 1) % items.count
                            }
                        }
                    }
                }

                CrystallizedRelicDeckHero(
                    relic: featured,
                    spotName: spotTitle(for: featured),
                    api: store.api,
                    frontIndex: $spotlightHalfIndex,
                    onOpenDetail: { onSelectRelic(featured) }
                )

                if items.count > 1 {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(Array(items.enumerated()), id: \.element.id) { idx, item in
                                let active = idx == safeIdx
                                Button {
                                    withAnimation(ShmandelMotion.tactile) {
                                        spotlightHalfIndex = 0
                                        spotlightIndex = idx
                                    }
                                } label: {
                                    VStack(spacing: 4) {
                                        ZStack {
                                            AuthenticatedImage(
                                                filename: item.spicy ? item.u1BlurThumb : (item.u1Thumb ?? item.u1Photo),
                                                api: store.api
                                            )
                                            .frame(width: 58, height: 68)
                                            .blur(radius: item.spicy ? 8 : 0)
                                            .clipped()

                                            if item.spicy {
                                                ShmandelColors.spicySurface.opacity(0.42)
                                                Image(systemName: "flame.fill")
                                                    .font(.system(size: 13))
                                                    .foregroundColor(ShmandelColors.spicyAccentGlow)
                                            }
                                        }
                                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                        .padding(3)
                                        .background(
                                            RoundedRectangle(cornerRadius: 13, style: .continuous)
                                                .fill(item.spicy ? ShmandelColors.spicySurfaceElevated : ShmandelColors.satinPaper)
                                        )
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 13, style: .continuous)
                                                .stroke(
                                                    active ? ShmandelColors.accentGlow : Color.clear,
                                                    lineWidth: 2
                                                )
                                        )
                                    }
                                }
                                .buttonStyle(ShmandelPressStyle())
                                .accessibilityLabel("Select keepsake \(idx + 1)")
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var scrapbookGridSection: some View {
        let items = deckSourceRelics
        if items.isEmpty {
            emptyVaultCard
        } else if selectedFilter == .developing {
            ForEach(items) { relic in
                DevelopingRelicCard(
                    relic: relic,
                    currentUserId: store.me?.id,
                    onRespond: { onRespondCapture(relic.id) }
                )
            }
        } else {
            VStack(alignment: .leading, spacing: 14) {
                SectionEyebrow(
                    text: "Velvet Scrapbook · \(items.count)",
                    icon: "photo.on.rectangle.angled",
                    tint: selectedFilter == .redRoom ? ShmandelColors.spicyAccentGlow : ShmandelColors.champagneRose
                )

                LazyVGrid(
                    columns: [
                        GridItem(.flexible(), spacing: 12, alignment: .top),
                        GridItem(.flexible(), spacing: 12, alignment: .top)
                    ],
                    spacing: 14
                ) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { idx, relic in
                        ScrapbookPolaroidTile(
                            relic: relic,
                            spotName: spotTitle(for: relic),
                            api: store.api,
                            tiltDegrees: idx.isMultiple(of: 2) ? -1.1 : 1.1
                        ) {
                            onSelectRelic(relic)
                        }
                    }
                }
            }
        }
    }

    private var emptyVaultCard: some View {
        LiquidGlassCard {
            VStack(spacing: 12) {
                Image(systemName: selectedFilter == .redRoom ? "flame.fill" : "heart.text.square.fill")
                    .font(.system(size: 32, weight: .semibold))
                    .foregroundColor(selectedFilter == .redRoom ? ShmandelColors.spicyAccentGlow : ShmandelColors.champagneRose)

                Text(crystallized.isEmpty ? "Your vault awaits its first secret" : "Nothing matches this filter")
                    .font(ShmandelTypography.editorialHeader(18))
                    .foregroundColor(ShmandelColors.onBackground)
                    .multilineTextAlignment(.center)

                Text(
                    crystallized.isEmpty
                        ? "Snap a frame and invite your partner to expose the pair together."
                        : "Switch filters above or capture a new keepsake now."
                )
                .font(ShmandelTypography.bodyMedium)
                .foregroundColor(ShmandelColors.onSurfaceMuted)
                .multilineTextAlignment(.center)

                AccentPillButton(title: "Capture Keepsake", icon: "camera.aperture", action: onNewCapture)
                    .padding(.top, 4)
            }
            .padding(24)
            .frame(maxWidth: .infinity)
        }
    }

    private func spotTitle(for relic: RelicDTO) -> String? {
        guard let sid = relic.spotId else { return nil }
        return store.spots.first(where: { $0.id == sid })?.title
    }
}

private struct CrystallizedRelicDeckHero: View {
    let relic: RelicDTO
    var spotName: String? = nil
    let api: ApiClient
    @Binding var frontIndex: Int
    let onOpenDetail: () -> Void

    private var formattedDate: String {
        WidgetSnapshotStore.formatFilmDate(WidgetSnapshotStore.parseISO8601(relic.createdAt))
    }

    var body: some View {
        let cardContent = VStack(alignment: .leading, spacing: 12) {
            if relic.spicy {
                RelicCardDeck(
                    relicId: relic.id,
                    frame1Filename: nil,
                    frame2Filename: nil,
                    frame1BlurFilename: relic.u1BlurThumb,
                    frame2BlurFilename: relic.u2BlurThumb,
                    isSpicy: true,
                    caption1: relic.u1Caption,
                    caption2: relic.u2Caption,
                    audio1Filename: relic.u1Audio,
                    audio1DurationMs: relic.u1AudioDurationMs,
                    audio2Filename: relic.u2Audio,
                    audio2DurationMs: relic.u2AudioDurationMs,
                    dateText: formattedDate,
                    spotName: nil,
                    api: api,
                    maxHeight: 370,
                    inScrollView: true,
                    allowSwipe: false,
                    interactiveReveal: false,
                    frontIndex: .constant(0),
                    onTapCard: onOpenDetail
                )

                Button(action: onOpenDetail) {
                    HStack {
                        Image(systemName: "hand.tap.fill")
                        Text("Open Salon · Hold to unveil")
                        Spacer()
                        Image(systemName: "arrow.up.right")
                    }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(ShmandelColors.champagneRose)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 44)
                    .background(Capsule().fill(ShmandelColors.spicySurfaceElevated))
                    .overlay(Capsule().stroke(ShmandelColors.spicyOutline, lineWidth: 0.9))
                }
                .buttonStyle(ShmandelPressStyle())
            } else {
                RelicCardDeck(
                    relicId: relic.id,
                    frame1Filename: relic.u1Photo ?? relic.u1Thumb,
                    frame2Filename: relic.u2Photo ?? relic.u2Thumb,
                    isSpicy: false,
                    caption1: relic.u1Caption,
                    caption2: relic.u2Caption,
                    audio1Filename: relic.u1Audio,
                    audio1DurationMs: relic.u1AudioDurationMs,
                    audio2Filename: relic.u2Audio,
                    audio2DurationMs: relic.u2AudioDurationMs,
                    dateText: formattedDate,
                    spotName: spotName,
                    api: api,
                    maxHeight: 390,
                    inScrollView: true,
                    allowSwipe: true,
                    frontIndex: $frontIndex,
                    onTapCard: onOpenDetail
                )

                Button(action: onOpenDetail) {
                    HStack {
                        Image(systemName: "sparkles")
                        Text("Inspect Diptych & Notes")
                        Spacer()
                        Image(systemName: "arrow.up.right")
                    }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(ShmandelColors.champagneRose)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 44)
                    .background(Capsule().fill(ShmandelColors.surfaceElevated.opacity(0.9)))
                    .overlay(Capsule().stroke(ShmandelColors.champagneRose.opacity(0.32), lineWidth: 0.8))
                }
                .buttonStyle(ShmandelPressStyle())
            }
        }
        .padding(14)

        if relic.spicy {
            RedRoomGlassCard(cornerRadius: 26, tintAlpha: 0.86, vineIntensity: 0.82, animated: true) {
                cardContent
            }
        } else {
            LiquidGlassCard(cornerRadius: 26, highlighted: false) {
                cardContent
            }
        }
    }
}

private struct ScrapbookPolaroidTile: View {
    let relic: RelicDTO
    var spotName: String? = nil
    let api: ApiClient
    let tiltDegrees: Double
    let onSelect: () -> Void

    private var dateLabel: String {
        WidgetSnapshotStore.formatFilmDate(WidgetSnapshotStore.parseISO8601(relic.createdAt))
    }

    var body: some View {
        Button(action: onSelect) {
            SatinPolaroidFrame(
                caption: relic.spicy ? nil : relic.u1Caption,
                dateText: dateLabel,
                spotName: relic.spicy ? nil : spotName,
                badgeText: relic.spicy ? "RED ROOM" : nil,
                isSpicy: relic.spicy
            ) {
                ZStack {
                    if relic.spicy {
                        AuthenticatedImage(filename: relic.u1BlurThumb, api: api)
                            .frame(height: 155)
                            .blur(radius: 10)
                            .clipped()
                        RedRoomSilkVeilOverlay(progress: 0, subtitle: "", compact: true)
                    } else {
                        AuthenticatedImage(filename: relic.u1Thumb ?? relic.u1Photo, api: api)
                            .frame(height: 155)
                            .clipped()
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .rotationEffect(.degrees(tiltDegrees))
        }
        .buttonStyle(ShmandelPressStyle())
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
            RedRoomGlassCard(cornerRadius: 24, tintAlpha: 0.86, vineIntensity: 0.88, animated: true) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        WaxSealBadge(
                            text: partnerDone && !myDone ? "RED ROOM · WAITING" : "RED ROOM · SEALED",
                            icon: "flame.fill",
                            spicy: true
                        )
                        Spacer()
                        Image(systemName: "lock.fill")
                            .font(.system(size: 13))
                            .foregroundColor(ShmandelColors.champagneRose)
                    }

                    Text(partnerDone && !myDone ? "Silk invitation from them" : "Sealed in the Red Room")
                        .font(ShmandelTypography.editorialHeader(18))
                        .foregroundColor(ShmandelColors.spicyOnAccent)

                    Text(
                        partnerDone && !myDone
                            ? "Their half stays veiled until you enter with yours · 24h seal."
                            : "Waiting for your partner to drop their matching frame."
                    )
                    .font(ShmandelTypography.bodyMedium)
                    .foregroundColor(ShmandelColors.spicyTextMuted)

                    if !myDone {
                        AccentPillButton(
                            title: "Answer in Red Room",
                            icon: "camera.aperture",
                            spicy: true,
                            action: onRespond
                        )
                        .padding(.top, 2)
                    }
                }
                .padding(16)
            }
        } else {
            LiquidGlassCard(cornerRadius: 24, highlighted: partnerDone && !myDone) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        WaxSealBadge(
                            text: partnerDone && !myDone ? "YOUR TURN TO EXPOSE" : "DEVELOPING",
                            icon: "heart.fill",
                            spicy: false
                        )
                        Spacer()
                        Image(systemName: "lock.fill")
                            .font(.system(size: 13))
                            .foregroundColor(ShmandelColors.champagneRose)
                    }

                    Text(
                        partnerDone && !myDone
                            ? "They sealed a keepsake for you. Add your half to unveil both."
                            : "Waiting for your partner to complete this keepsake."
                    )
                    .font(ShmandelTypography.bodyMedium)
                    .foregroundColor(ShmandelColors.onBackground)

                    if !myDone {
                        AccentPillButton(
                            title: "Expose With Your Frame",
                            icon: "camera.aperture",
                            action: onRespond
                        )
                        .padding(.top, 2)
                    }
                }
                .padding(16)
            }
        }
    }
}

private enum DetailSalonLayout: String, CaseIterable {
    case deck = "Stacked"
    case diptych = "Diptych"
}

struct RelicDetailSheet: View {
    let relic: RelicDTO
    let api: ApiClient
    var spotName: String? = nil
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var frontIndex = 0
    @State private var holdCard = false
    @State private var holdButton = false
    @State private var salonLayout: DetailSalonLayout = .deck

    private var anyRevealing: Bool {
        holdCard || holdButton
    }

    private var formattedDate: String {
        WidgetSnapshotStore.formatFilmDate(WidgetSnapshotStore.parseISO8601(relic.createdAt))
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
                salonBackdrop

                VStack(spacing: 12) {
                    if !relic.spicy {
                        salonLayoutSwitcher
                    }

                    if !relic.spicy && salonLayout == .diptych {
                        diptychContent
                    } else {
                        stackedDeckContent
                    }

                    if relic.spicy {
                        holdUnveilBar
                    } else {
                        Spacer().frame(height: 8)
                    }
                }
                .padding(.top, 8)
            }
            .navigationTitle(relic.spicy ? "Red Room" : "Keepsake")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        endReveal()
                        dismiss()
                    }
                    .foregroundColor(relic.spicy ? ShmandelColors.spicyAccentGlow : ShmandelColors.champagneRose)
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
                VoiceNotePlayer.shared.stop()
            }
        }
        .onDisappear {
            endReveal()
            VoiceNotePlayer.shared.stop()
        }
    }

    @ViewBuilder
    private var salonBackdrop: some View {
        if relic.spicy {
            RedRoomBackdrop()
            RedRoomVinesOverlay(intensity: 0.88, animated: true)
                .ignoresSafeArea()
        } else {
            LiquidBackdrop()
        }
    }

    private var salonLayoutSwitcher: some View {
        HStack(spacing: 4) {
            ForEach(DetailSalonLayout.allCases, id: \.self) { mode in
                let selected = salonLayout == mode
                Button {
                    withAnimation(ShmandelMotion.tactile) {
                        salonLayout = mode
                    }
                } label: {
                    Text(mode.rawValue)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(selected ? ShmandelColors.onAccent : ShmandelColors.onSurfaceMuted)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 38)
                        .background(
                            Capsule()
                                .fill(selected ? ShmandelColors.accent : Color.clear)
                        )
                }
                .buttonStyle(ShmandelPressStyle())
            }
        }
        .padding(4)
        .background(
            Capsule()
                .fill(ShmandelColors.surface.opacity(0.90))
                .overlay(Capsule().stroke(ShmandelColors.champagneRose.opacity(0.28), lineWidth: 0.8))
        )
    }

    private var diptychContent: some View {
        ScrollView {
            HStack(alignment: .top, spacing: 10) {
                VStack(spacing: 8) {
                    SatinPolaroidFrame(
                        caption: relic.u1Caption,
                        dateText: formattedDate,
                        spotName: spotName,
                        badgeText: "Half I",
                        isSpicy: false
                    ) {
                        AuthenticatedImage(filename: relic.u1Photo ?? relic.u1Thumb, api: api)
                            .frame(height: 250)
                            .clipped()
                    }
                    VoiceNotePlayerPill(
                        playbackKey: "\(relic.id)-diptych-0",
                        audioFilename: relic.u1Audio,
                        durationMs: relic.u1AudioDurationMs,
                        isSpicy: false,
                        revealed: true,
                        api: api
                    )
                }

                VStack(spacing: 8) {
                    SatinPolaroidFrame(
                        caption: relic.u2Caption,
                        dateText: formattedDate,
                        spotName: spotName,
                        badgeText: "Half II",
                        isSpicy: false
                    ) {
                        AuthenticatedImage(filename: relic.u2Photo ?? relic.u2Thumb, api: api)
                            .frame(height: 250)
                            .clipped()
                    }
                    VoiceNotePlayerPill(
                        playbackKey: "\(relic.id)-diptych-1",
                        audioFilename: relic.u2Audio,
                        durationMs: relic.u2AudioDurationMs,
                        isSpicy: false,
                        revealed: true,
                        api: api
                    )
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
        }
    }

    private var stackedDeckContent: some View {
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
                    caption1: relic.u1Caption,
                    caption2: relic.u2Caption,
                    audio1Filename: relic.u1Audio,
                    audio1DurationMs: relic.u1AudioDurationMs,
                    audio2Filename: relic.u2Audio,
                    audio2DurationMs: relic.u2AudioDurationMs,
                    dateText: formattedDate,
                    spotName: relic.spicy ? nil : spotName,
                    api: api,
                    maxHeight: max(240, geo.size.height - 6),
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
    }

    private var holdUnveilBar: some View {
        let gradientColors = holdButton
            ? [ShmandelColors.spicyAccentDeep, ShmandelColors.spicyAccent]
            : [ShmandelColors.spicyAccent, ShmandelColors.spicyAccentDeep]

        return HStack(spacing: 8) {
            Image(systemName: holdButton ? "eye.fill" : "hand.tap.fill")
                .font(.system(size: 14, weight: .semibold))
            Text(holdButton ? "Unveiling..." : "Hold to Part the Silk")
                .font(.system(size: 14, weight: .bold))
        }
        .foregroundColor(ShmandelColors.spicyOnAccent)
        .frame(maxWidth: .infinity, minHeight: 52)
        .background(
            Capsule()
                .fill(LinearGradient(colors: gradientColors, startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(Capsule().stroke(ShmandelColors.champagneRose.opacity(0.60), lineWidth: 1))
        )
        .padding(.horizontal, 18)
        .padding(.bottom, 12)
        .contentShape(Capsule())
        .gesture(holdButtonGesture)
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
                    Section("Private Vault Connection") {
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
                                Text(testing ? "Testing..." : "Test & Sync Vault")
                                    .foregroundColor(ShmandelColors.champagneRose)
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

                    Section("Intimate Alerts") {
                        HStack {
                            Text("Permission")
                                .foregroundColor(ShmandelColors.onBackground)
                            Spacer()
                            Text(notifStatusLabel)
                                .font(.system(size: 13))
                                .foregroundColor(
                                    notifStatus == .authorized ? ShmandelColors.champagneRose : ShmandelColors.onSurfaceMuted
                                )
                        }

                        if notifStatus == .notDetermined {
                            Button("Enable Notifications") {
                                Task {
                                    _ = await NotificationManager.shared.requestAuthorization()
                                    notifStatus = await NotificationManager.shared.authorizationStatus()
                                }
                            }
                            .foregroundColor(ShmandelColors.accentGlow)
                        } else if notifStatus == .denied {
                            Button("Open iOS Settings") {
                                if let url = URL(string: UIApplication.openSettingsURLString) {
                                    openURL(url)
                                }
                            }
                            .foregroundColor(ShmandelColors.accentGlow)
                        }

                        Toggle("Darkroom & Expiry Alerts", isOn: $notifDarkroom)
                            .tint(ShmandelColors.accent)
                            .foregroundColor(ShmandelColors.onBackground)
                            .onChange(of: notifDarkroom) { val in
                                ShmandelShared.notifDarkroomEnabled = val
                            }

                        Toggle("Tonight & Rendezvous Alerts", isOn: $notifForge)
                            .tint(ShmandelColors.accent)
                            .foregroundColor(ShmandelColors.onBackground)
                            .onChange(of: notifForge) { val in
                                ShmandelShared.notifForgeEnabled = val
                            }

                        Toggle("Unveiled Keepsake Alerts", isOn: $notifCodex)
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
                        .foregroundColor(ShmandelColors.champagneRose)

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

                        Text("In Safari tap Share -> Add to Home Screen, then open Shmandel Web and tap Enable Instant Alerts for real-time buzzes.")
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
                                        ? ShmandelColors.champagneRose
                                        : ShmandelColors.onSurfaceMuted
                                )
                                .lineLimit(1)
                        }

                        Button(tokenCopied ? "Bearer Token Copied" : "Copy Bearer Token") {
                            UIPasteboard.general.string = store.authToken
                            tokenCopied = true
                        }
                        .foregroundColor(ShmandelColors.champagneRose)

                        if ShmandelShared.resolvedAppGroupId == nil {
                            Text("Free Sideloadly installs sandbox widgets. Long-press a widget -> Edit Widget and paste your Bearer token.")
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
                                    .foregroundColor(ShmandelColors.champagneRose)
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
            .navigationTitle("Boudoir Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .foregroundColor(ShmandelColors.champagneRose)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
