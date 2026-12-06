import AppIntents
import SwiftUI
import WidgetKit

// MARK: - Widget Configuration Intent (Sideloadly Override Support)

struct ShmandelWidgetConfigIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Shmandel Widget"
    static var description = IntentDescription("Optional server & token override if App Groups are unavailable on free sideloads.")

    @Parameter(title: "Server URL (blank = auto)", default: "")
    var serverURL: String

    @Parameter(title: "Bearer Token (blank = auto)", default: "")
    var authToken: String
}

// MARK: - Shared Timeline Entry & Loader

struct ShmandelTimelineEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
    let selectedRelic: WidgetRelicItem?
    let relicIndex: Int
    let u1Image: UIImage?
    let u2Image: UIImage?
    let actionFeedback: String?
    let syncError: String?
    let viewMode: String

    var relicCount: Int { snapshot.recentRelics.count }
}

enum ShmandelWidgetLoader {
    static func placeholderEntry(target: String) -> ShmandelTimelineEntry {
        let now = Date()
        let sampleRelic = WidgetRelicItem(
            id: "preview-relic",
            caption: "Candlelight espresso / Rain on the tram",
            u1Caption: "Candlelight espresso",
            u2Caption: "Rain on the tram",
            u1ThumbFilename: nil,
            u2ThumbFilename: nil,
            dateLabel: WidgetSnapshotStore.formatFilmDate(now),
            crystallizedAt: now
        )
        let previewState: WidgetPriorityState = (target == "polaroid") ? .unseenRelic : .unexposedPending
        let snapshot = WidgetSnapshot(
            state: previewState,
            relicId: "preview-relic",
            expiresAt: now.addingTimeInterval(14 * 3600 + 23 * 60),
            waitingPartnerRelicCount: 0,
            questId: nil,
            questTitle: "Midnight Vinyl Hunt",
            questClue: "Look for the warm neon sign behind the archway.",
            questFogOfWar: true,
            questCurrentStep: 0,
            questTotalSteps: 3,
            questUnlockedWaypoints: [],
            draftId: nil,
            draftStatus: nil,
            draftFogOfWar: false,
            draftPartnerLocked: false,
            draftMyLocked: false,
            draftCandidates: [],
            recentRelics: [sampleRelic],
            totalRelicCount: 1,
            hasUnseenRelic: true,
            unseenRelicCount: 1,
            hasUnseenQuest: false,
            hasUnseenDraft: false,
            syncError: nil,
            caption: sampleRelic.caption,
            u1ThumbFilename: nil,
            u2ThumbFilename: nil,
            updatedAt: now
        )
        return ShmandelTimelineEntry(
            date: now,
            snapshot: snapshot,
            selectedRelic: sampleRelic,
            relicIndex: 0,
            u1Image: nil,
            u2Image: nil,
            actionFeedback: nil,
            syncError: nil,
            viewMode: "auto"
        )
    }

    static func cachedEntry(target: String) -> ShmandelTimelineEntry? {
        guard let snapshot = WidgetSnapshotStore.loadSnapshot() else { return nil }
        return buildEntry(snapshot: snapshot, target: target)
    }

    static func buildEntry(snapshot: WidgetSnapshot, target: String) -> ShmandelTimelineEntry {
        let rawIndex = (target == "polaroid") ? ShmandelShared.polaroidRelicIndex : ShmandelShared.pulseRelicIndex
        let clamped = snapshot.clampedIndex(rawIndex)
        let selected: WidgetRelicItem?
        if target == "pulse", snapshot.state == .unseenRelic, rawIndex == 0 {
            selected = snapshot.recentRelics.first(where: { !ShmandelShared.isRelicSeen($0.id) })
                ?? snapshot.selectedRelic(index: clamped)
        } else {
            selected = snapshot.selectedRelic(index: clamped)
        }
        let u1 = selected.flatMap { WidgetSnapshotStore.loadThumb(relicId: $0.id, slot: "u1") }
        let u2 = selected.flatMap { WidgetSnapshotStore.loadThumb(relicId: $0.id, slot: "u2") }
        return ShmandelTimelineEntry(
            date: Date(),
            snapshot: snapshot,
            selectedRelic: selected,
            relicIndex: clamped,
            u1Image: u1,
            u2Image: u2,
            actionFeedback: ShmandelShared.currentActionFeedback(),
            syncError: snapshot.syncError ?? ShmandelShared.lastSyncError,
            viewMode: ShmandelShared.pulseViewMode
        )
    }

    static func fetchEntry(
        target: String,
        overrideBaseURL: String? = nil,
        overrideToken: String? = nil
    ) async -> ShmandelTimelineEntry {
        ShmandelShared.saveWidgetOverride(
            baseURL: overrideBaseURL ?? "",
            token: overrideToken ?? ""
        )
        let creds = ShmandelShared.loadCredentials(
            overrideBaseURL: overrideBaseURL,
            overrideToken: overrideToken
        )
        let api = ApiClient(baseURL: creds.baseURL, token: creds.token, timeout: 6)

        do {
            async let meReq = api.me()
            async let relicsReq = api.getRelics()
            async let questReq = api.getActiveQuest()
            async let draftReq = api.getActiveDraft()

            let me = try await meReq
            let relics = try await relicsReq
            let quest = try await questReq
            let draft = try await draftReq

            ShmandelShared.lastSyncError = nil
            ShmandelShared.seedInitialSeenRelicsIfNeeded(relics)

            let snapshot = WidgetSnapshot.build(
                me: me,
                relics: relics,
                activeQuest: quest,
                activeDraft: draft
            )
            WidgetSnapshotStore.saveSnapshot(snapshot)

            let idx = (target == "polaroid") ? ShmandelShared.polaroidRelicIndex : ShmandelShared.pulseRelicIndex
            let priorityRelicId = snapshot.selectedRelic(index: idx)?.id ?? snapshot.recentRelics.first?.id
            await WidgetSnapshotStore.syncRelicThumbs(
                relics: snapshot.recentRelics,
                priorityRelicId: priorityRelicId,
                maxRelics: 1,
                api: api
            )
            await NotificationManager.shared.processUpdate(
                me: me,
                relics: relics,
                activeQuest: quest,
                activeDraft: draft
            )
            return buildEntry(snapshot: snapshot, target: target)
        } catch let ApiError.httpStatus(code, _) where code == 401 || code == 403 {
            ShmandelShared.lastSyncError = "401 · Edit Widget token"
            let cached = WidgetSnapshotStore.loadSnapshot() ?? .empty
            return buildEntry(snapshot: cached, target: target)
        } catch {
            ShmandelShared.lastSyncError = "Offline"
            let cached = WidgetSnapshotStore.loadSnapshot() ?? .empty
            return buildEntry(snapshot: cached, target: target)
        }
    }
}

struct ShmandelAppIntentProvider: AppIntentTimelineProvider {
    typealias Entry = ShmandelTimelineEntry
    typealias Intent = ShmandelWidgetConfigIntent

    let target: String

    init(target: String = "pulse") {
        self.target = target
    }

    func placeholder(in context: Context) -> ShmandelTimelineEntry {
        ShmandelWidgetLoader.placeholderEntry(target: target)
    }

    func snapshot(for configuration: ShmandelWidgetConfigIntent, in context: Context) async -> ShmandelTimelineEntry {
        if let cached = ShmandelWidgetLoader.cachedEntry(target: target) {
            return cached
        }
        return placeholder(in: context)
    }

    func timeline(for configuration: ShmandelWidgetConfigIntent, in context: Context) async -> Timeline<ShmandelTimelineEntry> {
        let entry = await ShmandelWidgetLoader.fetchEntry(
            target: target,
            overrideBaseURL: configuration.serverURL,
            overrideToken: configuration.authToken
        )
        let nextRefresh = Date().addingTimeInterval(15 * 60)
        return Timeline(entries: [entry], policy: .after(nextRefresh))
    }
}

// MARK: - Shared Design Primitives

struct RedRoomCanvasBackground: View {
    var body: some View {
        ZStack {
            GeometryReader { geo in
                Image("widget_redroom_bg")
                    .resizable()
                    .scaledToFill()
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()
                    .opacity(0.48)
            }
            LinearGradient(
                colors: [
                    Color(hex: 0x080204).opacity(0.80),
                    ShmandelColors.spicySurface.opacity(0.82),
                    ShmandelColors.spicySurfaceElevated.opacity(0.72)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            RadialGradient(
                colors: [ShmandelColors.spicyAccent.opacity(0.32), .clear],
                center: .topTrailing,
                startRadius: 6,
                endRadius: 215
            )
            RadialGradient(
                colors: [ShmandelColors.spicyAccentDeep.opacity(0.38), .clear],
                center: .bottomLeading,
                startRadius: 8,
                endRadius: 195
            )
            RedRoomVinesOverlay(intensity: 0.75, animated: false)
            ContainerRelativeShape()
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            ShmandelColors.spicyAccent.opacity(0.58),
                            ShmandelColors.spicyAccentGlow.opacity(0.24),
                            Color.white.opacity(0.06)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.9
                )
        }
    }
}

struct DarkroomCanvasBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    ShmandelColors.background,
                    ShmandelColors.surface,
                    ShmandelColors.surfaceElevated.opacity(0.90)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            RadialGradient(
                colors: [ShmandelColors.accent.opacity(0.24), .clear],
                center: .topTrailing,
                startRadius: 6,
                endRadius: 215
            )
            RadialGradient(
                colors: [Color(hex: 0x5A233A, alpha: 0.30), .clear],
                center: .bottomLeading,
                startRadius: 8,
                endRadius: 195
            )
            ContainerRelativeShape()
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.20),
                            ShmandelColors.accent.opacity(0.20),
                            Color.white.opacity(0.05)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.85
                )
        }
    }
}

struct FilmStatusPill: View {
    let text: String
    var icon: String? = nil
    var liveDot: Bool = false
    var highlighted: Bool = false
    var redRoom: Bool = false

    var body: some View {
        let activeBg = redRoom ? ShmandelColors.spicyAccent : ShmandelColors.accent
        let idleBg = redRoom ? ShmandelColors.spicySurfaceElevated.opacity(0.92) : ShmandelColors.surfaceVariant.opacity(0.88)
        let activeFg = redRoom ? ShmandelColors.spicyOnAccent : ShmandelColors.onAccent
        let idleFg = redRoom ? ShmandelColors.spicyAccentGlow : ShmandelColors.accent

        HStack(spacing: 4.5) {
            if liveDot {
                Circle()
                    .fill(highlighted ? activeFg : idleFg)
                    .frame(width: 5, height: 5)
            } else if let icon {
                Image(systemName: icon)
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundColor(highlighted ? activeFg : idleFg)
            }
            Text(text.uppercased())
                .font(.system(size: 9, weight: .bold))
                .tracking(0.8)
                .foregroundColor(highlighted ? activeFg : idleFg)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3.5)
        .background(
            Capsule()
                .fill(highlighted ? activeBg : idleBg)
                .overlay(
                    Capsule()
                        .stroke(
                            LinearGradient(
                                colors: [idleFg.opacity(0.55), Color.white.opacity(0.14)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 0.75
                        )
                )
        )
    }
}

struct ActionToastPill: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 9, weight: .bold))
            .foregroundColor(ShmandelColors.onAccent)
            .padding(.horizontal, 7.5)
            .padding(.vertical, 3)
            .background(Capsule().fill(ShmandelColors.accent))
            .lineLimit(1)
    }
}

struct WidgetCtaPill: View {
    let text: String
    var icon: String? = nil
    let compact: Bool
    var redRoom: Bool = false

    var body: some View {
        let fg = redRoom ? ShmandelColors.spicyOnAccent : ShmandelColors.onAccent
        let topColor = redRoom ? ShmandelColors.spicyAccent : ShmandelColors.accent
        let bottomColor = redRoom ? ShmandelColors.spicyAccentDeep : ShmandelColors.accentDeep

        HStack(spacing: 5) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: compact ? 10 : 11, weight: .bold))
            }
            Text(text)
                .font(.system(size: compact ? 10.5 : 12, weight: .bold))
                .lineLimit(1)
        }
        .foregroundColor(fg)
        .frame(maxWidth: .infinity)
        .padding(.vertical, compact ? 6.5 : 8)
        .background(
            Capsule()
                .fill(
                    LinearGradient(
                        colors: [topColor, bottomColor],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .shadow(color: topColor.opacity(0.32), radius: 5, x: 0, y: 2)
        )
    }
}

struct SecondaryGlassPill: View {
    let text: String
    var icon: String? = nil
    let compact: Bool

    var body: some View {
        HStack(spacing: 4.5) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: compact ? 9.5 : 10.5, weight: .semibold))
                    .foregroundColor(ShmandelColors.accent)
            }
            Text(text)
                .font(.system(size: compact ? 10.5 : 11.5, weight: .semibold))
                .foregroundColor(ShmandelColors.onBackground)
                .lineLimit(1)
        }
        .padding(.horizontal, compact ? 10 : 12)
        .padding(.vertical, compact ? 6.5 : 8)
        .background(
            Capsule()
                .fill(ShmandelColors.surfaceVariant.opacity(0.92))
                .overlay(Capsule().stroke(Color.white.opacity(0.18), lineWidth: 0.75))
        )
    }
}

struct GlassControlButton<I: AppIntent>: View {
    let systemName: String
    let intent: I
    var size: CGFloat = 22
    var accent: Bool = false

    var body: some View {
        Button(intent: intent) {
            Image(systemName: systemName)
                .font(.system(size: size * 0.44, weight: .bold))
                .foregroundColor(accent ? ShmandelColors.onAccent : ShmandelColors.onBackground)
                .frame(width: size, height: size)
                .background(
                    Circle()
                        .fill(accent ? ShmandelColors.accent : ShmandelColors.surfaceVariant.opacity(0.90))
                        .overlay(
                            Circle().stroke(
                                accent ? ShmandelColors.accent.opacity(0.6) : Color.white.opacity(0.22),
                                lineWidth: 0.75
                            )
                        )
                )
        }
        .buttonStyle(.plain)
    }
}

struct PolaroidPrintCard: View {
    let image: UIImage?
    var caption: String? = nil
    var dateStamp: String? = nil
    var tilt: Double = 0
    var chinHeight: CGFloat = 15
    var cornerRadius: CGFloat = 8
    var isSpicy: Bool = false

    private var paperGradient: LinearGradient {
        LinearGradient(
            colors: isSpicy
                ? [ShmandelColors.spicySurfaceElevated, ShmandelColors.spicySurface]
                : [Color(hex: 0xFAF3EA), Color(hex: 0xEFE3D3)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            Color.clear
                .overlay {
                    if let image {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                            .blur(radius: isSpicy ? 5 : 0)
                    } else {
                        ZStack {
                            isSpicy ? ShmandelColors.spicySurface : ShmandelColors.surfaceVariant
                            Image(systemName: isSpicy ? "flame.fill" : "photo.on.rectangle.angled")
                                .font(.system(size: 15, weight: .medium))
                                .foregroundColor(
                                    isSpicy
                                        ? ShmandelColors.spicyAccentGlow.opacity(0.7)
                                        : ShmandelColors.onSurfaceMuted.opacity(0.7)
                                )
                        }
                    }
                }
                .overlay {
                    if isSpicy {
                        ZStack {
                            Color(hex: 0x120308).opacity(0.55)
                            VStack(spacing: 2) {
                                Image(systemName: "flame.fill")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(ShmandelColors.spicyAccentGlow)
                                Text("RED ROOM")
                                    .font(.system(size: 7.5, weight: .black))
                                    .tracking(0.8)
                                    .foregroundColor(ShmandelColors.spicyOnAccent)
                            }
                        }
                    }
                }
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: max(3, cornerRadius - 4), style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: max(3, cornerRadius - 4), style: .continuous)
                        .stroke(
                            isSpicy ? ShmandelColors.spicyOutline.opacity(0.7) : Color.black.opacity(0.12),
                            lineWidth: 0.5
                        )
                )
                .padding(.top, 4.5)
                .padding(.horizontal, 4.5)

            HStack(spacing: 4) {
                if isSpicy {
                    Text("Velvet Relic")
                        .font(.system(size: 8.5, weight: .medium, design: .serif))
                        .italic()
                        .foregroundColor(ShmandelColors.spicyAccentGlow)
                        .lineLimit(1)
                } else if let caption, !caption.isEmpty {
                    Text(caption)
                        .font(.system(size: 9, weight: .medium, design: .serif))
                        .italic()
                        .foregroundColor(Color(hex: 0x261714))
                        .lineLimit(1)
                }
                Spacer(minLength: 2)
                if let dateStamp, !dateStamp.isEmpty {
                    Text(dateStamp)
                        .font(.system(size: 7.5, weight: .bold, design: .monospaced))
                        .foregroundColor(isSpicy ? ShmandelColors.spicyAccentGlow.opacity(0.92) : Color(hex: 0x8E4B16))
                }
            }
            .padding(.horizontal, 6)
            .frame(height: chinHeight)
        }
        .background(paperGradient)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .stroke(
                    isSpicy ? ShmandelColors.spicyAccent.opacity(0.55) : Color.white.opacity(0.55),
                    lineWidth: 0.6
                )
        )
        .shadow(color: Color.black.opacity(0.45), radius: 7, x: 0, y: 3)
        .rotationEffect(.degrees(tilt))
    }
}

struct ViewfinderCard: View {
    let icon: String
    let label: String
    var dashed: Bool = false
    var redRoom: Bool = false

    var body: some View {
        let tint = redRoom ? ShmandelColors.spicyAccent : ShmandelColors.accent
        let fill = redRoom
            ? ShmandelColors.spicySurfaceElevated.opacity(dashed ? 0.55 : 0.80)
            : ShmandelColors.surfaceVariant.opacity(dashed ? 0.35 : 0.72)

        ZStack {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(fill)

            if dashed {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(tint.opacity(0.58), style: StrokeStyle(lineWidth: 1.1, dash: [5, 4]))
            } else {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(Color.white.opacity(0.14), lineWidth: 0.75)
            }

            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(redRoom ? ShmandelColors.spicyAccentGlow : (dashed ? ShmandelColors.onBackground : ShmandelColors.accent))
                Text(label)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundColor(redRoom ? ShmandelColors.spicyOnAccent : ShmandelColors.onSurfaceMuted)
                    .lineLimit(1)
            }
            .padding(6)
        }
        .overlay(alignment: .topLeading) { cornerMark(.topLeading, tint: tint).padding(7) }
        .overlay(alignment: .topTrailing) { cornerMark(.topTrailing, tint: tint).padding(7) }
        .overlay(alignment: .bottomLeading) { cornerMark(.bottomLeading, tint: tint).padding(7) }
        .overlay(alignment: .bottomTrailing) { cornerMark(.bottomTrailing, tint: tint).padding(7) }
    }

    private func cornerMark(_ alignment: Alignment, tint: Color) -> some View {
        ZStack(alignment: alignment) {
            Rectangle()
                .fill(tint.opacity(0.75))
                .frame(width: 8, height: 1.3)
            Rectangle()
                .fill(tint.opacity(0.75))
                .frame(width: 1.3, height: 8)
        }
        .frame(width: 8, height: 8, alignment: alignment)
    }
}

struct QuestProgressTrack: View {
    let currentStep: Int
    let totalSteps: Int

    var body: some View {
        let count = max(1, min(totalSteps, 6))
        let clampedCurrent = max(0, min(currentStep, count - 1))

        HStack(spacing: 0) {
            ForEach(0..<count, id: \.self) { idx in
                let isDone = idx < clampedCurrent
                let isCurrent = idx == clampedCurrent

                ZStack {
                    if isCurrent {
                        Circle()
                            .stroke(ShmandelColors.accent.opacity(0.38), lineWidth: 2)
                            .frame(width: 16, height: 16)
                        Circle()
                            .fill(ShmandelColors.accent)
                            .frame(width: 8.5, height: 8.5)
                    } else if isDone {
                        Circle()
                            .fill(ShmandelColors.accent)
                            .frame(width: 12.5, height: 12.5)
                        Image(systemName: "checkmark")
                            .font(.system(size: 6.5, weight: .black))
                            .foregroundColor(ShmandelColors.onAccent)
                    } else {
                        Circle()
                            .fill(ShmandelColors.surfaceVariant)
                            .frame(width: 10, height: 10)
                            .overlay(Circle().stroke(Color.white.opacity(0.20), lineWidth: 0.75))
                    }
                }

                if idx < count - 1 {
                    Rectangle()
                        .fill(idx < clampedCurrent ? ShmandelColors.accent.opacity(0.85) : Color.white.opacity(0.16))
                        .frame(height: 1.6)
                        .frame(maxWidth: .infinity)
                }
            }
        }
    }
}

extension View {
    func widgetLiquidBackground(redRoom: Bool = false) -> some View {
        self.containerBackground(for: .widget) {
            if redRoom {
                RedRoomCanvasBackground()
            } else {
                DarkroomCanvasBackground()
            }
        }
    }
}

// MARK: - Widget 1: Shmandel Pulse (Adaptive Hub)

private enum PulseEffectiveCard {
    case authNeeded
    case unexposedPending
    case photos(unseen: Bool)
    case forgeDraft(partnerLocked: Bool, unseen: Bool)
    case quest(unseen: Bool)
    case empty
}

struct ShmandelWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ShmandelTimelineEntry

    private var effectiveCard: PulseEffectiveCard {
        let snap = entry.snapshot
        if snap.state == .empty,
           let err = entry.syncError,
           err.contains("401") || err.contains("403") {
            return .authNeeded
        }

        switch entry.viewMode {
        case "photos":
            if snap.state == .unexposedPending { return .unexposedPending }
            if !snap.recentRelics.isEmpty {
                let isUnseen = entry.selectedRelic.map { !ShmandelShared.isRelicSeen($0.id) } ?? snap.hasUnseenRelic
                return .photos(unseen: isUnseen)
            }
            return .empty

        case "forge":
            if snap.draftId != nil && !snap.draftMyLocked && (snap.draftPartnerLocked || snap.questId == nil) {
                return .forgeDraft(partnerLocked: snap.draftPartnerLocked, unseen: snap.hasUnseenDraft)
            }
            if snap.questId != nil {
                return .quest(unseen: snap.hasUnseenQuest)
            }
            if snap.draftId != nil && !snap.draftMyLocked {
                return .forgeDraft(partnerLocked: snap.draftPartnerLocked, unseen: snap.hasUnseenDraft)
            }
            return .empty

        default:
            switch snap.state {
            case .unexposedPending:
                return .unexposedPending
            case .unseenRelic:
                return .photos(unseen: true)
            case .partnerLocked:
                return .forgeDraft(partnerLocked: true, unseen: snap.hasUnseenDraft)
            case .unseenQuest:
                return .quest(unseen: true)
            case .unseenDraft:
                return .forgeDraft(partnerLocked: snap.draftPartnerLocked, unseen: true)
            case .questActive:
                return .quest(unseen: false)
            case .draftActive:
                return .forgeDraft(partnerLocked: snap.draftPartnerLocked, unseen: false)
            case .latestRelic:
                return .photos(unseen: false)
            case .empty:
                return .empty
            }
        }
    }

    private var destinationURL: URL {
        switch effectiveCard {
        case .authNeeded:
            return ShmandelWidgetURL.codex()
        case .unexposedPending:
            return ShmandelWidgetURL.capture(relicId: entry.snapshot.relicId, source: "camera")
        case .photos:
            return ShmandelWidgetURL.codex(relicId: entry.selectedRelic?.id ?? entry.snapshot.relicId)
        case .forgeDraft, .quest:
            return ShmandelWidgetURL.forge
        case .empty:
            return ShmandelWidgetURL.capture(source: "camera")
        }
    }

    private var isRedRoom: Bool {
        switch effectiveCard {
        case .unexposedPending:
            return entry.snapshot.pendingIsSpicy
        case .photos:
            return entry.selectedRelic?.isSpicy == true
        default:
            return false
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: family == .systemSmall ? 5 : 7) {
            if family != .systemSmall {
                PulseTopModeBar(entry: entry)
            }

            Group {
                switch effectiveCard {
                case .authNeeded:
                    PulseAuthErrorCard(entry: entry, compact: family == .systemSmall)
                case .unexposedPending:
                    PulseUnexposedCard(entry: entry, family: family)
                case .photos(let unseen):
                    PulsePhotosCard(entry: entry, family: family, unseen: unseen)
                case .forgeDraft(let partnerLocked, let unseen):
                    PulseForgeDraftCard(entry: entry, family: family, partnerLocked: partnerLocked, unseen: unseen)
                case .quest(let unseen):
                    PulseQuestCard(entry: entry, family: family, unseen: unseen)
                case .empty:
                    PulseEmptyCard(entry: entry, family: family)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)

            if family == .systemLarge {
                switch effectiveCard {
                case .authNeeded, .empty:
                    EmptyView()
                default:
                    PulseLargeBottomStrip(entry: entry, effectiveCard: effectiveCard)
                }
            }
        }
        .padding(family == .systemSmall ? 11 : 13)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .widgetLiquidBackground(redRoom: isRedRoom)
        .widgetURL(destinationURL)
    }
}

private struct PulseTopModeBar: View {
    let entry: ShmandelTimelineEntry

    var body: some View {
        let snap = entry.snapshot
        let hasForgeUnseen = snap.hasUnseenQuest || snap.hasUnseenDraft || snap.draftPartnerLocked
        let hasPhotosUnseen = snap.hasUnseenRelic || snap.state == .unexposedPending

        HStack(spacing: 4) {
            modePill(title: "Auto", mode: "auto", dot: snap.hasAnythingUnseen)
            modePill(title: "Photos", mode: "photos", dot: hasPhotosUnseen)
            modePill(title: "Forge", mode: "forge", dot: hasForgeUnseen)

            Spacer(minLength: 2)

            if let feedback = entry.actionFeedback {
                ActionToastPill(text: feedback)
            } else if let err = entry.syncError {
                Text(err.contains("401") ? "401" : "Offline")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundColor(ShmandelColors.accent)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2.5)
                    .background(Capsule().fill(ShmandelColors.surfaceVariant))
            }

            GlassControlButton(systemName: "arrow.clockwise", intent: RefreshShmandelWidgetIntent(), size: 21)

            Link(destination: ShmandelWidgetURL.capture(source: "camera")) {
                Image(systemName: "camera.fill")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundColor(ShmandelColors.onAccent)
                    .frame(width: 21, height: 21)
                    .background(Circle().fill(ShmandelColors.accent))
            }
        }
    }

    private func modePill(title: String, mode: String, dot: Bool) -> some View {
        let active = entry.viewMode == mode
        return Button(intent: SwitchWidgetModeIntent(mode: mode)) {
            HStack(spacing: 3.5) {
                if dot {
                    Circle()
                        .fill(active ? ShmandelColors.onAccent : ShmandelColors.accent)
                        .frame(width: 4.5, height: 4.5)
                }
                Text(title)
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundColor(active ? ShmandelColors.onAccent : ShmandelColors.onSurfaceMuted)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                Capsule()
                    .fill(active ? ShmandelColors.accent : ShmandelColors.surfaceVariant.opacity(0.75))
                    .overlay(
                        Capsule().stroke(
                            active ? ShmandelColors.accent : Color.white.opacity(0.14),
                            lineWidth: 0.6
                        )
                    )
            )
        }
        .buttonStyle(.plain)
    }
}

private struct PulseAuthErrorCard: View {
    let entry: ShmandelTimelineEntry
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                FilmStatusPill(text: "Setup", icon: "key.fill", highlighted: true)
                Spacer()
                if compact {
                    GlassControlButton(systemName: "arrow.clockwise", intent: RefreshShmandelWidgetIntent(), size: 20)
                }
            }
            Spacer(minLength: 2)
            Text("Auth required")
                .font(.system(size: compact ? 14 : 16, weight: .bold))
                .foregroundColor(ShmandelColors.onBackground)
            Text("Long-press → Edit Widget and paste your Bearer token from Settings.")
                .font(.system(size: compact ? 10.5 : 11.5))
                .foregroundColor(ShmandelColors.onSurfaceMuted)
                .lineLimit(3)
            Spacer(minLength: 2)
            Button(intent: RefreshShmandelWidgetIntent()) {
                WidgetCtaPill(text: "Retry Sync", icon: "arrow.clockwise", compact: compact)
            }
            .buttonStyle(.plain)
        }
    }
}

private struct PulseUnexposedCard: View {
    let entry: ShmandelTimelineEntry
    let family: WidgetFamily

    var body: some View {
        let compact = family == .systemSmall
        let expiresAt = entry.snapshot.expiresAt
        let hasValidFuture = (expiresAt?.timeIntervalSinceNow ?? 0) > 0
        let relicId = entry.snapshot.relicId
        let isSpicy = entry.snapshot.pendingIsSpicy

        VStack(alignment: .leading, spacing: compact ? 5 : 7) {
            HStack(spacing: 5) {
                FilmStatusPill(
                    text: isSpicy ? "RED ROOM · NEW" : "NEW · Darkroom",
                    liveDot: true,
                    highlighted: true,
                    redRoom: isSpicy
                )
                Spacer(minLength: 4)
                if let expiresAt, hasValidFuture {
                    HStack(spacing: 3) {
                        Image(systemName: "timer")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundColor(isSpicy ? ShmandelColors.spicyAccentGlow : ShmandelColors.accent)
                        Text(expiresAt, style: .timer)
                            .font(.system(size: compact ? 10 : 11, weight: .semibold, design: .monospaced))
                            .monospacedDigit()
                            .foregroundColor(ShmandelColors.onSurfaceMuted)
                    }
                }
            }

            if compact {
                Spacer(minLength: 2)
                Text(isSpicy ? "Velvet film waiting" : "Partner snapped a moment")
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundColor(isSpicy ? ShmandelColors.spicyOnAccent : ShmandelColors.onBackground)
                    .lineLimit(2)
                Text(isSpicy ? "Expose your half · 24h seal" : "Expose your half to reveal.")
                    .font(.system(size: 10.5))
                    .foregroundColor(ShmandelColors.onSurfaceMuted)
                    .lineLimit(1)
                Spacer(minLength: 2)
                WidgetCtaPill(
                    text: isSpicy ? "Enter Red Room" : "Expose Now",
                    icon: isSpicy ? "flame.fill" : "camera.fill",
                    compact: true,
                    redRoom: isSpicy
                )
            } else {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(isSpicy ? "Velvet film waiting" : "Partner snapped a moment")
                            .font(.system(size: 15.5, weight: .bold))
                            .foregroundColor(isSpicy ? ShmandelColors.spicyOnAccent : ShmandelColors.onBackground)
                            .lineLimit(2)
                        Text(
                            isSpicy
                                ? "Expose your half · 24h seal"
                                : "Snap with Camera or upload from Library to reveal both frames."
                        )
                        .font(.system(size: 11.5))
                        .foregroundColor(ShmandelColors.onSurfaceMuted)
                        .lineLimit(2)
                    }
                    Spacer(minLength: 4)
                    ViewfinderCard(
                        icon: isSpicy ? "flame.fill" : "eye.slash.fill",
                        label: isSpicy ? "Red Room" : "Sealed",
                        dashed: true,
                        redRoom: isSpicy
                    )
                    .frame(width: 72, height: 60)
                }

                Spacer(minLength: 2)

                HStack(spacing: 8) {
                    Link(destination: ShmandelWidgetURL.capture(relicId: relicId, source: "camera")) {
                        WidgetCtaPill(
                            text: isSpicy ? "Enter Red Room" : "Camera",
                            icon: isSpicy ? "flame.fill" : "camera.fill",
                            compact: false,
                            redRoom: isSpicy
                        )
                    }
                    Link(destination: ShmandelWidgetURL.capture(relicId: relicId, source: "library")) {
                        SecondaryGlassPill(text: "Library", icon: "photo.on.rectangle", compact: false)
                    }
                }
            }
        }
    }
}

private struct PulsePhotosCard: View {
    let entry: ShmandelTimelineEntry
    let family: WidgetFamily
    let unseen: Bool

    var body: some View {
        let compact = family == .systemSmall
        let relic = entry.selectedRelic
        let isSpicy = relic?.isSpicy == true
        let count = max(1, entry.relicCount)
        let idx = entry.relicIndex + 1
        let codexURL = ShmandelWidgetURL.codex(relicId: relic?.id ?? entry.snapshot.relicId)

        VStack(alignment: .leading, spacing: compact ? 4 : 6) {
            HStack(spacing: 4) {
                FilmStatusPill(
                    text: isSpicy
                        ? (unseen ? "RED ROOM · NEW" : "RED ROOM")
                        : (unseen ? "NEW · Relic" : (entry.relicCount > 1 ? "Codex \(idx)/\(count)" : "Codex")),
                    icon: isSpicy ? "flame.fill" : (unseen ? "sparkles" : "photo.on.rectangle"),
                    highlighted: unseen || isSpicy,
                    redRoom: isSpicy
                )
                Spacer(minLength: 2)
                if !compact, let stamp = relic?.dateLabel {
                    Text(stamp)
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .foregroundColor((isSpicy ? ShmandelColors.spicyAccentGlow : ShmandelColors.accent).opacity(0.9))
                }
                if unseen, let id = relic?.id {
                    GlassControlButton(
                        systemName: "checkmark",
                        intent: MarkWidgetItemSeenIntent(kind: "relic", itemId: id),
                        size: compact ? 20 : 21,
                        accent: true
                    )
                }
                if entry.relicCount > 1 {
                    if !compact {
                        GlassControlButton(systemName: "chevron.left", intent: CycleRelicIntent(step: -1, target: "pulse"), size: 21)
                    }
                    GlassControlButton(systemName: "chevron.right", intent: CycleRelicIntent(step: 1, target: "pulse"), size: compact ? 20 : 21)
                }
            }

            if compact {
                ZStack {
                    PolaroidPrintCard(
                        image: entry.u2Image,
                        tilt: 4.5,
                        chinHeight: 10,
                        cornerRadius: 7,
                        isSpicy: isSpicy
                    )
                    .padding(.leading, 20)
                    .padding(.top, 4)

                    PolaroidPrintCard(
                        image: entry.u1Image,
                        dateStamp: relic?.dateLabel,
                        tilt: -3.5,
                        chinHeight: 13,
                        cornerRadius: 7,
                        isSpicy: isSpicy
                    )
                    .padding(.trailing, 18)
                    .padding(.bottom, 2)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                if isSpicy {
                    Text("Velvet Relic · Hold in app")
                        .font(.system(size: 10, weight: .medium, design: .serif))
                        .italic()
                        .foregroundColor(ShmandelColors.spicyAccentGlow)
                        .lineLimit(1)
                } else if let cap = relic?.caption, !cap.isEmpty {
                    Text(cap)
                        .font(.system(size: 10, weight: .medium, design: .serif))
                        .italic()
                        .foregroundColor(ShmandelColors.onBackground)
                        .lineLimit(1)
                }
            } else {
                HStack(spacing: 8) {
                    Link(destination: codexURL) {
                        HStack(spacing: 8) {
                            PolaroidPrintCard(
                                image: entry.u1Image,
                                caption: (!isSpicy && family == .systemLarge) ? relic?.u1Caption : nil,
                                dateStamp: family == .systemLarge ? relic?.dateLabel : nil,
                                tilt: -1.8,
                                chinHeight: family == .systemLarge ? 20 : 12,
                                cornerRadius: 8,
                                isSpicy: isSpicy
                            )
                            PolaroidPrintCard(
                                image: entry.u2Image,
                                caption: (!isSpicy && family == .systemLarge) ? relic?.u2Caption : nil,
                                tilt: 1.8,
                                chinHeight: family == .systemLarge ? 20 : 12,
                                cornerRadius: 8,
                                isSpicy: isSpicy
                            )
                        }
                        .padding(.horizontal, 2)
                        .padding(.vertical, 2)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    if family == .systemMedium {
                        VStack(spacing: 5) {
                            Link(destination: ShmandelWidgetURL.capture(source: "camera")) {
                                VStack(spacing: 2) {
                                    Image(systemName: "camera.fill")
                                        .font(.system(size: 12, weight: .bold))
                                    Text("Snap")
                                        .font(.system(size: 9, weight: .bold))
                                }
                                .foregroundColor(isSpicy ? ShmandelColors.spicyOnAccent : ShmandelColors.onAccent)
                                .frame(width: 50)
                                .frame(maxHeight: .infinity)
                                .background(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(isSpicy ? ShmandelColors.spicyAccent : ShmandelColors.accent)
                                )
                            }
                            Link(destination: ShmandelWidgetURL.capture(source: "library")) {
                                VStack(spacing: 2) {
                                    Image(systemName: "photo.on.rectangle")
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundColor(isSpicy ? ShmandelColors.spicyAccentGlow : ShmandelColors.accent)
                                    Text("Upload")
                                        .font(.system(size: 9, weight: .semibold))
                                        .foregroundColor(ShmandelColors.onBackground)
                                }
                                .frame(width: 50)
                                .frame(maxHeight: .infinity)
                                .background(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(ShmandelColors.surfaceVariant.opacity(0.9))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                .stroke(Color.white.opacity(0.16), lineWidth: 0.75)
                                        )
                                )
                            }
                        }
                    }
                }
                .frame(maxHeight: .infinity)

                HStack(spacing: 6) {
                    Text(isSpicy ? "Velvet Relic · Hold in app" : (relic?.caption ?? "Shared Dual-Frame Relic"))
                        .font(.system(size: 11, weight: .medium, design: .serif))
                        .italic()
                        .foregroundColor(isSpicy ? ShmandelColors.spicyAccentGlow : ShmandelColors.onBackground)
                        .lineLimit(1)
                    Spacer(minLength: 2)
                    if entry.snapshot.waitingPartnerRelicCount > 0 {
                        Text("+\(entry.snapshot.waitingPartnerRelicCount) developing")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundColor(isSpicy ? ShmandelColors.spicyAccentGlow : ShmandelColors.accent)
                    }
                }
            }
        }
    }
}

private struct PulseForgeDraftCard: View {
    let entry: ShmandelTimelineEntry
    let family: WidgetFamily
    let partnerLocked: Bool
    let unseen: Bool

    var body: some View {
        let compact = family == .systemSmall
        let snap = entry.snapshot
        let draftId = snap.draftId ?? ""
        let votedIds = draftId.isEmpty ? Set<String>() : ShmandelShared.votedSpotIds(for: draftId)
        let unvoted = snap.draftCandidates.filter { !votedIds.contains($0.id) }
        let currentSpot = unvoted.first

        VStack(alignment: .leading, spacing: compact ? 5 : 7) {
            HStack(spacing: 5) {
                FilmStatusPill(
                    text: partnerLocked ? "Partner Locked" : (unseen ? "NEW · Forge" : "Forge"),
                    icon: "flame.fill",
                    highlighted: partnerLocked || unseen
                )
                Spacer(minLength: 2)
                if !compact && !unvoted.isEmpty {
                    Text("\(unvoted.count) left")
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundColor(ShmandelColors.onSurfaceMuted)
                }
                if unseen && !partnerLocked && !draftId.isEmpty {
                    GlassControlButton(
                        systemName: "checkmark",
                        intent: MarkWidgetItemSeenIntent(
                            kind: "draft",
                            itemId: draftId,
                            status: snap.draftStatus ?? "",
                            partnerLocked: snap.draftPartnerLocked
                        ),
                        size: compact ? 20 : 21,
                        accent: true
                    )
                }
            }

            if let spot = currentSpot, !draftId.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Text(spot.title)
                            .font(.system(size: compact ? 13.5 : 15, weight: .bold))
                            .foregroundColor(ShmandelColors.onBackground)
                            .lineLimit(1)
                        Spacer(minLength: 2)
                        Text(String(repeating: "$", count: max(1, min(4, spot.budget))))
                            .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                            .foregroundColor(ShmandelColors.accent)
                    }
                    Text("\(spot.category) · \(spot.environment) · \(spot.vibe)")
                        .font(.system(size: compact ? 10 : 11))
                        .foregroundColor(ShmandelColors.onSurfaceMuted)
                        .lineLimit(1)
                }
                .padding(compact ? 7 : 9)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(ShmandelColors.surfaceVariant.opacity(0.65))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(Color.white.opacity(0.12), lineWidth: 0.75)
                        )
                )

                Spacer(minLength: 2)

                HStack(spacing: 5) {
                    ForgeVoteIntentButton(draftId: draftId, spotId: spot.id, vote: "NO", icon: "xmark", label: compact ? nil : "Pass", accent: false)
                    ForgeVoteIntentButton(draftId: draftId, spotId: spot.id, vote: "YES", icon: "checkmark", label: compact ? nil : "Yes", accent: false)
                    ForgeVoteIntentButton(draftId: draftId, spotId: spot.id, vote: "SUPER", icon: "star.fill", label: compact ? nil : "Super", accent: true)
                    if !compact {
                        Button(intent: LockDraftIntent(draftId: draftId)) {
                            Image(systemName: "lock.fill")
                                .font(.system(size: 10.5, weight: .bold))
                                .foregroundColor(ShmandelColors.accent)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7.5)
                                .background(
                                    Capsule()
                                        .fill(ShmandelColors.surfaceVariant.opacity(0.92))
                                        .overlay(Capsule().stroke(ShmandelColors.accent.opacity(0.45), lineWidth: 0.8))
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            } else {
                Spacer(minLength: 2)
                Text(partnerLocked ? "Partner locked in" : "All spots voted")
                    .font(.system(size: compact ? 14 : 16, weight: .bold))
                    .foregroundColor(ShmandelColors.onBackground)
                    .lineLimit(1)
                if !compact {
                    Text(snap.draftCandidates.isEmpty
                         ? "Open Forge to apply distance & vibe filters."
                         : "Lock in your votes to compute the match.")
                        .font(.system(size: 11.5))
                        .foregroundColor(ShmandelColors.onSurfaceMuted)
                        .lineLimit(2)
                }
                Spacer(minLength: 2)
                if !draftId.isEmpty && !snap.draftCandidates.isEmpty {
                    Button(intent: LockDraftIntent(draftId: draftId)) {
                        WidgetCtaPill(text: compact ? "Lock In" : "Lock In Votes", icon: "lock.fill", compact: compact)
                    }
                    .buttonStyle(.plain)
                } else {
                    WidgetCtaPill(text: "Open Forge", icon: "flame.fill", compact: compact)
                }
            }
        }
    }
}

private struct ForgeVoteIntentButton: View {
    let draftId: String
    let spotId: String
    let vote: String
    let icon: String
    let label: String?
    let accent: Bool

    var body: some View {
        Button(intent: VoteCandidateIntent(draftId: draftId, spotId: spotId, vote: vote)) {
            HStack(spacing: 3.5) {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .bold))
                if let label {
                    Text(label)
                        .font(.system(size: 10.5, weight: .bold))
                }
            }
            .foregroundColor(accent ? ShmandelColors.onAccent : ShmandelColors.onBackground)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 7)
            .background(
                Capsule()
                    .fill(accent ? ShmandelColors.accent : ShmandelColors.surfaceVariant.opacity(0.92))
                    .overlay(
                        Capsule().stroke(
                            accent ? ShmandelColors.accent.opacity(0.6) : Color.white.opacity(0.16),
                            lineWidth: 0.75
                        )
                    )
            )
        }
        .buttonStyle(.plain)
    }
}

private struct PulseQuestCard: View {
    let entry: ShmandelTimelineEntry
    let family: WidgetFamily
    let unseen: Bool

    var body: some View {
        let compact = family == .systemSmall
        let snap = entry.snapshot
        let questId = snap.questId ?? "active"
        let maxUnlocked = max(0, snap.questCurrentStep)
        let activeViewStep = ShmandelShared.questClueStep(for: questId, maxStep: maxUnlocked)
        let shownWaypoint = snap.questUnlockedWaypoints.first(where: { $0.seq == activeViewStep })
        let shownClue = shownWaypoint?.clue.trimmingCharacters(in: .whitespacesAndNewlines)
        let displayClue = (shownClue?.isEmpty == false) ? shownClue! : (snap.questClue ?? "Tap to check in")
        let stepNum = min(activeViewStep + 1, max(snap.questTotalSteps, 1))
        let total = max(snap.questTotalSteps, 1)

        VStack(alignment: .leading, spacing: compact ? 4.5 : 6) {
            HStack(spacing: 4) {
                FilmStatusPill(
                    text: unseen ? "NEW · Quest" : (snap.questFogOfWar ? "Fog of War" : "Quest"),
                    icon: snap.questFogOfWar ? "cloud.fog.fill" : "location.north.fill",
                    highlighted: unseen
                )
                Spacer(minLength: 2)
                Text("Step \(stepNum)/\(total)")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundColor(ShmandelColors.onSurfaceMuted)
                if unseen, let qid = snap.questId {
                    GlassControlButton(
                        systemName: "checkmark",
                        intent: MarkWidgetItemSeenIntent(kind: "quest", itemId: qid, step: snap.questCurrentStep),
                        size: compact ? 19 : 21,
                        accent: true
                    )
                }
                if !compact && maxUnlocked > 0 {
                    GlassControlButton(systemName: "chevron.left", intent: CycleQuestClueIntent(step: -1), size: 21)
                    GlassControlButton(systemName: "chevron.right", intent: CycleQuestClueIntent(step: 1), size: 21)
                }
            }

            QuestProgressTrack(currentStep: snap.questCurrentStep, totalSteps: snap.questTotalSteps)

            Text(snap.questTitle ?? "Active Quest")
                .font(.system(size: compact ? 13.5 : 16, weight: .bold))
                .foregroundColor(ShmandelColors.onBackground)
                .lineLimit(1)

            Text(displayClue)
                .font(.system(size: compact ? 10.5 : 11.5, design: .serif))
                .italic()
                .foregroundColor(ShmandelColors.onSurfaceMuted)
                .lineLimit(2)

            Spacer(minLength: 2)

            if compact {
                WidgetCtaPill(text: "Open Quest", icon: "location.fill", compact: true)
            } else {
                HStack(spacing: 8) {
                    Link(destination: ShmandelWidgetURL.forge) {
                        WidgetCtaPill(text: "GPS Check-In", icon: "location.fill", compact: false)
                    }
                    Link(destination: ShmandelWidgetURL.capture(questId: snap.questId, source: "camera")) {
                        SecondaryGlassPill(text: "Snap", icon: "camera.fill", compact: false)
                    }
                }
            }
        }
    }
}

private struct PulseEmptyCard: View {
    let entry: ShmandelTimelineEntry
    let family: WidgetFamily

    var body: some View {
        let compact = family == .systemSmall
        let isForgeMode = entry.viewMode == "forge"

        VStack(alignment: .leading, spacing: compact ? 6 : 8) {
            if compact {
                HStack {
                    FilmStatusPill(text: isForgeMode ? "Forge" : "Shmandel", icon: isForgeMode ? "flame.fill" : "camera.aperture")
                    Spacer()
                    GlassControlButton(systemName: "arrow.clockwise", intent: RefreshShmandelWidgetIntent(), size: 20)
                }
            }

            Spacer(minLength: 2)
            Text(isForgeMode ? "No active Quest or Draft" : "Ready for your next moment")
                .font(.system(size: compact ? 14 : 16, weight: .bold))
                .foregroundColor(ShmandelColors.onBackground)
                .lineLimit(2)

            if !compact {
                Text(isForgeMode
                     ? "Start a double-blind draft in Forge to match your next spot."
                     : "Snap a Polaroid, pick from Library, or start a Forge draft.")
                    .font(.system(size: 11.5))
                    .foregroundColor(ShmandelColors.onSurfaceMuted)
                    .lineLimit(2)
            }

            Spacer(minLength: 2)

            if compact {
                WidgetCtaPill(text: isForgeMode ? "Open Forge" : "Snap Polaroid", icon: isForgeMode ? "flame.fill" : "camera.fill", compact: true)
            } else if isForgeMode {
                Link(destination: ShmandelWidgetURL.forge) {
                    WidgetCtaPill(text: "Start Draft in Forge", icon: "flame.fill", compact: false)
                }
            } else {
                HStack(spacing: 8) {
                    Link(destination: ShmandelWidgetURL.capture(source: "camera")) {
                        WidgetCtaPill(text: "Camera", icon: "camera.fill", compact: false)
                    }
                    Link(destination: ShmandelWidgetURL.capture(source: "library")) {
                        SecondaryGlassPill(text: "Library", icon: "photo.on.rectangle", compact: false)
                    }
                    Link(destination: ShmandelWidgetURL.forge) {
                        SecondaryGlassPill(text: "Forge", icon: "flame.fill", compact: false)
                    }
                }
            }
        }
    }
}

private struct PulseLargeBottomStrip: View {
    let entry: ShmandelTimelineEntry
    let effectiveCard: PulseEffectiveCard

    var body: some View {
        let snap = entry.snapshot
        let showingPhotosAtTop: Bool = {
            if case .photos = effectiveCard { return true }
            return false
        }()

        VStack(alignment: .leading, spacing: 6) {
            Divider().background(Color.white.opacity(0.14))

            if !showingPhotosAtTop {
                // Bottom Strip: Live Dual Polaroid Photos + Direct Upload Buttons
                if let relic = entry.selectedRelic {
                    let isSpicy = relic.isSpicy
                    HStack(spacing: 8) {
                        Link(destination: ShmandelWidgetURL.codex(relicId: relic.id)) {
                            HStack(spacing: 6) {
                                PolaroidPrintCard(image: entry.u1Image, tilt: -1.5, chinHeight: 9, cornerRadius: 6, isSpicy: isSpicy)
                                PolaroidPrintCard(image: entry.u2Image, tilt: 1.5, chinHeight: 9, cornerRadius: 6, isSpicy: isSpicy)
                            }
                            .frame(width: 126, height: 80)
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 4) {
                                Text(isSpicy ? "RED ROOM" : (snap.hasUnseenRelic ? "NEW RELIC" : "LATEST RELIC"))
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundColor(isSpicy ? ShmandelColors.spicyAccentGlow : ShmandelColors.accent)
                                Spacer()
                                if entry.relicCount > 1 {
                                    GlassControlButton(systemName: "chevron.left", intent: CycleRelicIntent(step: -1, target: "pulse"), size: 19)
                                    GlassControlButton(systemName: "chevron.right", intent: CycleRelicIntent(step: 1, target: "pulse"), size: 19)
                                }
                            }

                            Text(isSpicy ? "Velvet Relic · Hold in app" : (relic.caption ?? "Dual-Frame Memory"))
                                .font(.system(size: 11.5, weight: .medium, design: .serif))
                                .italic()
                                .foregroundColor(isSpicy ? ShmandelColors.spicyAccentGlow : ShmandelColors.onBackground)
                                .lineLimit(2)

                            HStack(spacing: 6) {
                                Link(destination: ShmandelWidgetURL.capture(source: "camera")) {
                                    SecondaryGlassPill(text: "Camera", icon: "camera.fill", compact: true)
                                }
                                Link(destination: ShmandelWidgetURL.capture(source: "library")) {
                                    SecondaryGlassPill(text: "Upload", icon: "photo.on.rectangle", compact: true)
                                }
                            }
                        }
                    }
                    .frame(height: 84)
                } else {
                    HStack(spacing: 8) {
                        Link(destination: ShmandelWidgetURL.capture(source: "camera")) {
                            WidgetCtaPill(text: "Snap Polaroid", icon: "camera.fill", compact: true)
                        }
                        Link(destination: ShmandelWidgetURL.capture(source: "library")) {
                            SecondaryGlassPill(text: "Upload Photo", icon: "photo.on.rectangle", compact: true)
                        }
                    }
                }
            } else {
                // Bottom Strip when Photos are at Top: Live Quest / Forge Mini-Bar + Direct Upload
                HStack(spacing: 8) {
                    Link(destination: ShmandelWidgetURL.forge) {
                        VStack(alignment: .leading, spacing: 2) {
                            if let title = snap.questTitle {
                                Text("QUEST · STEP \(min(snap.questCurrentStep + 1, snap.questTotalSteps))/\(snap.questTotalSteps)")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundColor(ShmandelColors.accent)
                                Text(title)
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundColor(ShmandelColors.onBackground)
                                    .lineLimit(1)
                            } else if snap.draftId != nil && !snap.draftMyLocked {
                                Text(snap.draftPartnerLocked ? "FORGE · PARTNER LOCKED" : "FORGE · DRAFT OPEN")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundColor(ShmandelColors.accent)
                                Text("\(snap.draftCandidates.count) spots ready to vote")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(ShmandelColors.onBackground)
                                    .lineLimit(1)
                            } else {
                                Text("FORGE")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundColor(ShmandelColors.accent)
                                Text("Start a secret spot draft")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(ShmandelColors.onSurfaceMuted)
                                    .lineLimit(1)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(9)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(ShmandelColors.surfaceVariant.opacity(0.62))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .stroke(Color.white.opacity(0.12), lineWidth: 0.75)
                                )
                        )
                    }

                    VStack(spacing: 5) {
                        Link(destination: ShmandelWidgetURL.capture(source: "camera")) {
                            SecondaryGlassPill(text: "Camera", icon: "camera.fill", compact: true)
                        }
                        Link(destination: ShmandelWidgetURL.capture(source: "library")) {
                            SecondaryGlassPill(text: "Upload", icon: "photo.on.rectangle", compact: true)
                        }
                    }
                }
            }
        }
    }
}

struct ShmandelWidget: Widget {
    let kind: String = "ShmandelWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: ShmandelWidgetConfigIntent.self,
            provider: ShmandelAppIntentProvider(target: "pulse")
        ) { entry in
            ShmandelWidgetView(entry: entry)
        }
        .configurationDisplayName("Shmandel Pulse")
        .description("Unseen-first adaptive hub: live photos, Camera/Library upload, interactive Forge & Quest.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
        .contentMarginsDisabled()
    }
}
