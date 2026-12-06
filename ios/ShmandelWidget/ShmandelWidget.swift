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
            ShmandelColors.spicyBackground
            RedRoomVinesOverlay(intensity: 0.80, animated: false)
            ContainerRelativeShape()
                .strokeBorder(ShmandelColors.spicyOutline, lineWidth: 2)
        }
    }
}

struct DarkroomCanvasBackground: View {
    var body: some View {
        ZStack {
            ShmandelColors.paper
            Canvas { context, size in
                let step: CGFloat = 16
                var y: CGFloat = 10
                let dotColor = ShmandelColors.ink.opacity(0.085)
                while y < size.height {
                    var x: CGFloat = 10
                    while x < size.width {
                        context.fill(
                            Path(ellipseIn: CGRect(x: x - 0.7, y: y - 0.7, width: 1.4, height: 1.4)),
                            with: .color(dotColor)
                        )
                        x += step
                    }
                    y += step
                }
            }
            ContainerRelativeShape()
                .strokeBorder(ShmandelColors.ink, lineWidth: 2)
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
        let activeBg = redRoom ? ShmandelColors.spicyAccent : ShmandelColors.vermilion
        let idleBg = redRoom ? ShmandelColors.spicySurfaceElevated : ShmandelColors.paperCard
        let activeFg = redRoom ? ShmandelColors.spicyOnAccent : ShmandelColors.onVermilion
        let idleFg = redRoom ? ShmandelColors.spicyAccentGlow : ShmandelColors.ink
        let border = redRoom ? ShmandelColors.spicyOutline : ShmandelColors.ink

        HStack(spacing: 4.5) {
            if liveDot {
                Rectangle()
                    .fill(highlighted ? activeFg : idleFg)
                    .frame(width: 5, height: 5)
            } else if let icon {
                Image(systemName: icon)
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundColor(highlighted ? activeFg : idleFg)
            }
            Text(text.uppercased())
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .tracking(0.6)
                .foregroundColor(highlighted ? activeFg : idleFg)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3.5)
        .background(
            RoundedRectangle(cornerRadius: ShmandelRadius.stamp, style: .continuous)
                .fill(highlighted ? activeBg : idleBg)
                .overlay(
                    RoundedRectangle(cornerRadius: ShmandelRadius.stamp, style: .continuous)
                        .stroke(border, lineWidth: 1.4)
                )
        )
    }
}

struct ActionToastPill: View {
    let text: String

    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 8.5, weight: .bold, design: .monospaced))
            .foregroundColor(ShmandelColors.onOchre)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(
                RoundedRectangle(cornerRadius: ShmandelRadius.stamp, style: .continuous)
                    .fill(ShmandelColors.ochre)
                    .overlay(
                        RoundedRectangle(cornerRadius: ShmandelRadius.stamp, style: .continuous)
                            .stroke(ShmandelColors.ink, lineWidth: 1.2)
                    )
            )
            .lineLimit(1)
    }
}

struct WidgetCtaPill: View {
    let text: String
    var icon: String? = nil
    let compact: Bool
    var redRoom: Bool = false

    var body: some View {
        let fg = redRoom ? ShmandelColors.spicyOnAccent : ShmandelColors.onVermilion
        let bg = redRoom ? ShmandelColors.spicyAccent : ShmandelColors.vermilion
        let border = redRoom ? ShmandelColors.spicyOutline : ShmandelColors.ink
        let shadowCol = redRoom ? ShmandelColors.spicyAccentDeep : ShmandelColors.ink

        HStack(spacing: 5) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: compact ? 10 : 11, weight: .bold))
            }
            Text(text.uppercased())
                .font(.system(size: compact ? 10 : 11, weight: .bold, design: .monospaced))
                .lineLimit(1)
        }
        .foregroundColor(fg)
        .frame(maxWidth: .infinity)
        .padding(.vertical, compact ? 6.5 : 8)
        .background(
            RoundedRectangle(cornerRadius: ShmandelRadius.inner, style: .continuous)
                .fill(bg)
                .overlay(
                    RoundedRectangle(cornerRadius: ShmandelRadius.inner, style: .continuous)
                        .stroke(border, lineWidth: 1.6)
                )
                .background(
                    RoundedRectangle(cornerRadius: ShmandelRadius.inner, style: .continuous)
                        .fill(shadowCol)
                        .offset(x: 2, y: 2)
                )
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
                    .font(.system(size: compact ? 9.5 : 10.5, weight: .bold))
                    .foregroundColor(ShmandelColors.cobalt)
            }
            Text(text.uppercased())
                .font(.system(size: compact ? 9.5 : 10.5, weight: .bold, design: .monospaced))
                .foregroundColor(ShmandelColors.ink)
                .lineLimit(1)
        }
        .padding(.horizontal, compact ? 9 : 11)
        .padding(.vertical, compact ? 6.5 : 8)
        .background(
            RoundedRectangle(cornerRadius: ShmandelRadius.inner, style: .continuous)
                .fill(ShmandelColors.paperCard)
                .overlay(
                    RoundedRectangle(cornerRadius: ShmandelRadius.inner, style: .continuous)
                        .stroke(ShmandelColors.ink, lineWidth: 1.6)
                )
                .background(
                    RoundedRectangle(cornerRadius: ShmandelRadius.inner, style: .continuous)
                        .fill(ShmandelColors.ink)
                        .offset(x: 2, y: 2)
                )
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
                .foregroundColor(accent ? ShmandelColors.onVermilion : ShmandelColors.ink)
                .frame(width: size, height: size)
                .background(
                    RoundedRectangle(cornerRadius: ShmandelRadius.stamp, style: .continuous)
                        .fill(accent ? ShmandelColors.vermilion : ShmandelColors.paperCard)
                        .overlay(
                            RoundedRectangle(cornerRadius: ShmandelRadius.stamp, style: .continuous)
                                .stroke(ShmandelColors.ink, lineWidth: 1.4)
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
    var cornerRadius: CGFloat = 3
    var isSpicy: Bool = false

    var body: some View {
        let cardBg = isSpicy ? ShmandelColors.spicySurface : ShmandelColors.paperCard
        let border = isSpicy ? ShmandelColors.spicyOutline : ShmandelColors.ink
        let shadowCol = isSpicy ? ShmandelColors.spicyAccentDeep : ShmandelColors.ink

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
                            isSpicy ? ShmandelColors.spicySurfaceElevated : ShmandelColors.paperMuted
                            Image(systemName: isSpicy ? "flame.fill" : "photo.on.rectangle.angled")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundColor(
                                    isSpicy
                                        ? ShmandelColors.spicyAccentGlow
                                        : ShmandelColors.inkMuted
                                )
                        }
                    }
                }
                .overlay {
                    if isSpicy {
                        ZStack {
                            ShmandelColors.spicyBackground.opacity(0.65)
                            VStack(spacing: 2) {
                                Image(systemName: "flame.fill")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundColor(ShmandelColors.spicyAccentGlow)
                                Text("SAFELIGHT")
                                    .font(.system(size: 7.5, weight: .black, design: .monospaced))
                                    .tracking(0.6)
                                    .foregroundColor(ShmandelColors.spicyOnAccent)
                            }
                        }
                    }
                }
                .clipped()
                .overlay(Rectangle().stroke(border, lineWidth: 1))
                .padding(.top, 4.5)
                .padding(.horizontal, 4.5)

            HStack(spacing: 4) {
                if isSpicy {
                    Text("Safelight Print")
                        .font(.system(size: 8.5, weight: .medium, design: .serif))
                        .italic()
                        .foregroundColor(ShmandelColors.spicyAccentGlow)
                        .lineLimit(1)
                } else if let caption, !caption.isEmpty {
                    Text(caption)
                        .font(.system(size: 9, weight: .medium, design: .serif))
                        .italic()
                        .foregroundColor(ShmandelColors.ink)
                        .lineLimit(1)
                }
                Spacer(minLength: 2)
                if let dateStamp, !dateStamp.isEmpty {
                    Text(dateStamp)
                        .font(.system(size: 7.5, weight: .bold, design: .monospaced))
                        .foregroundColor(isSpicy ? ShmandelColors.spicyAccentGlow : ShmandelColors.vermilion)
                }
            }
            .padding(.horizontal, 6)
            .frame(height: chinHeight)
        }
        .background(cardBg)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .stroke(border, lineWidth: 1.6)
        )
        .background(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(shadowCol)
                .offset(x: 2.5, y: 2.5)
        )
        .rotationEffect(.degrees(tilt))
    }
}

struct ViewfinderCard: View {
    let icon: String
    let label: String
    var dashed: Bool = false
    var redRoom: Bool = false

    var body: some View {
        let tint = redRoom ? ShmandelColors.spicyOutline : ShmandelColors.ink
        let fill = redRoom ? ShmandelColors.spicySurfaceElevated : ShmandelColors.ochre

        ZStack {
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(fill)
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .stroke(tint, lineWidth: 1.6)

            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(redRoom ? ShmandelColors.spicyAccentGlow : ShmandelColors.ink)
                Text(label.uppercased())
                    .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                    .foregroundColor(redRoom ? ShmandelColors.spicyOnAccent : ShmandelColors.ink)
                    .lineLimit(1)
            }
            .padding(6)
        }
    }
}

struct QuestProgressTrack: View {
    let currentStep: Int
    let totalSteps: Int

    var body: some View {
        let count = max(1, min(totalSteps, 6))
        let clampedCurrent = max(0, min(currentStep, count - 1))

        HStack(spacing: 3) {
            ForEach(0..<count, id: \.self) { idx in
                let isDone = idx < clampedCurrent
                let isCurrent = idx == clampedCurrent

                Rectangle()
                    .fill(isDone ? ShmandelColors.emerald : (isCurrent ? ShmandelColors.vermilion : ShmandelColors.paperCard))
                    .frame(height: 8)
                    .overlay(Rectangle().stroke(ShmandelColors.ink, lineWidth: 1.2))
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
                Text(err.contains("401") ? "401" : "OFFLINE")
                    .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                    .foregroundColor(ShmandelColors.ink)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2.5)
                    .background(
                        RoundedRectangle(cornerRadius: 2)
                            .fill(ShmandelColors.ochre)
                            .overlay(RoundedRectangle(cornerRadius: 2).stroke(ShmandelColors.ink, lineWidth: 1))
                    )
            }

            GlassControlButton(systemName: "arrow.clockwise", intent: RefreshShmandelWidgetIntent(), size: 21)

            Link(destination: ShmandelWidgetURL.capture(source: "camera")) {
                Image(systemName: "camera.fill")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundColor(ShmandelColors.onVermilion)
                    .frame(width: 21, height: 21)
                    .background(
                        RoundedRectangle(cornerRadius: 2)
                            .fill(ShmandelColors.vermilion)
                            .overlay(RoundedRectangle(cornerRadius: 2).stroke(ShmandelColors.ink, lineWidth: 1.4))
                    )
            }
        }
    }

    private func modePill(title: String, mode: String, dot: Bool) -> some View {
        let active = entry.viewMode == mode
        return Button(intent: SwitchWidgetModeIntent(mode: mode)) {
            HStack(spacing: 3.5) {
                if dot {
                    Rectangle()
                        .fill(active ? ShmandelColors.ochre : ShmandelColors.vermilion)
                        .frame(width: 4.5, height: 4.5)
                }
                Text(title.uppercased())
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundColor(active ? ShmandelColors.paperCard : ShmandelColors.ink)
            }
            .padding(.horizontal, 7.5)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(active ? ShmandelColors.ink : ShmandelColors.paperCard)
                    .overlay(
                        RoundedRectangle(cornerRadius: 2, style: .continuous)
                            .stroke(ShmandelColors.ink, lineWidth: 1.3)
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
                            .font(.system(size: compact ? 10 : 11, weight: .bold, design: .monospaced))
                            .monospacedDigit()
                            .foregroundColor(isSpicy ? ShmandelColors.spicyTextMuted : ShmandelColors.inkMuted)
                    }
                }
            }

            if compact {
                Spacer(minLength: 2)
                Text(isSpicy ? "Safelight film waiting" : "Partner snapped a moment")
                    .font(.system(size: 13.5, weight: .heavy))
                    .foregroundColor(isSpicy ? ShmandelColors.spicyOnAccent : ShmandelColors.ink)
                    .lineLimit(2)
                Text(isSpicy ? "Expose your half · 24h seal" : "Expose your half to reveal.")
                    .font(.system(size: 10.5))
                    .foregroundColor(isSpicy ? ShmandelColors.spicyTextMuted : ShmandelColors.inkMuted)
                    .lineLimit(1)
                Spacer(minLength: 2)
                WidgetCtaPill(
                    text: isSpicy ? "Safelight" : "Expose",
                    icon: isSpicy ? "flame.fill" : "camera.fill",
                    compact: true,
                    redRoom: isSpicy
                )
            } else {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(isSpicy ? "Safelight film waiting" : "Partner snapped a moment")
                            .font(.system(size: 15, weight: .heavy))
                            .foregroundColor(isSpicy ? ShmandelColors.spicyOnAccent : ShmandelColors.ink)
                            .lineLimit(2)
                        Text(
                            isSpicy
                                ? "Expose your half · 24h seal"
                                : "Snap with Camera or upload from Library to expose both."
                        )
                        .font(.system(size: 11.5))
                        .foregroundColor(isSpicy ? ShmandelColors.spicyTextMuted : ShmandelColors.inkMuted)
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
                    Text("Safelight Print · Hold in app")
                        .font(.system(size: 10, weight: .medium, design: .serif))
                        .italic()
                        .foregroundColor(ShmandelColors.spicyAccentGlow)
                        .lineLimit(1)
                } else if let cap = relic?.caption, !cap.isEmpty {
                    Text(cap)
                        .font(.system(size: 10, weight: .medium, design: .serif))
                        .italic()
                        .foregroundColor(ShmandelColors.ink)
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
                                cornerRadius: 3,
                                isSpicy: isSpicy
                            )
                            PolaroidPrintCard(
                                image: entry.u2Image,
                                caption: (!isSpicy && family == .systemLarge) ? relic?.u2Caption : nil,
                                tilt: 1.8,
                                chinHeight: family == .systemLarge ? 20 : 12,
                                cornerRadius: 3,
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
                                    Text("SNAP")
                                        .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                                }
                                .foregroundColor(isSpicy ? ShmandelColors.spicyOnAccent : ShmandelColors.onVermilion)
                                .frame(width: 50)
                                .frame(maxHeight: .infinity)
                                .background(
                                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                                        .fill(isSpicy ? ShmandelColors.spicyAccent : ShmandelColors.vermilion)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                                .stroke(isSpicy ? ShmandelColors.spicyOutline : ShmandelColors.ink, lineWidth: 1.5)
                                        )
                                )
                            }
                            Link(destination: ShmandelWidgetURL.capture(source: "library")) {
                                VStack(spacing: 2) {
                                    Image(systemName: "photo.on.rectangle")
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundColor(isSpicy ? ShmandelColors.spicyAccentGlow : ShmandelColors.cobalt)
                                    Text("ROLL")
                                        .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                                        .foregroundColor(isSpicy ? ShmandelColors.spicyOnAccent : ShmandelColors.ink)
                                }
                                .frame(width: 50)
                                .frame(maxHeight: .infinity)
                                .background(
                                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                                        .fill(isSpicy ? ShmandelColors.spicySurfaceElevated : ShmandelColors.paperCard)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                                .stroke(isSpicy ? ShmandelColors.spicyOutline : ShmandelColors.ink, lineWidth: 1.5)
                                        )
                                )
                            }
                        }
                    }
                }
                .frame(maxHeight: .infinity)

                HStack(spacing: 6) {
                    Text(isSpicy ? "Safelight Print · Hold in app" : (relic?.caption ?? "Shared Dual-Frame Print"))
                        .font(.system(size: 11, weight: .medium, design: .serif))
                        .italic()
                        .foregroundColor(isSpicy ? ShmandelColors.spicyAccentGlow : ShmandelColors.ink)
                        .lineLimit(1)
                    Spacer(minLength: 2)
                    if entry.snapshot.waitingPartnerRelicCount > 0 {
                        Text("+\(entry.snapshot.waitingPartnerRelicCount) developing")
                            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                            .foregroundColor(isSpicy ? ShmandelColors.spicyAccentGlow : ShmandelColors.vermilion)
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
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(ShmandelColors.paperCard)
                        .overlay(
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .stroke(ShmandelColors.ink, lineWidth: 1.5)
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
                                .foregroundColor(ShmandelColors.ink)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7.5)
                                .background(
                                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                                        .fill(ShmandelColors.ochre)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                                .stroke(ShmandelColors.ink, lineWidth: 1.4)
                                        )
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
            .foregroundColor(accent ? ShmandelColors.onOchre : ShmandelColors.ink)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(accent ? ShmandelColors.ochre : ShmandelColors.paperCard)
                    .overlay(
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .stroke(ShmandelColors.ink, lineWidth: 1.4)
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
            Rectangle()
                .fill(ShmandelColors.ink)
                .frame(height: 1.5)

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
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .fill(ShmandelColors.paperCard)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                                        .stroke(ShmandelColors.ink, lineWidth: 1.4)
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
