import AppIntents
import SwiftUI
import WidgetKit

// MARK: - Shared Timeline Entry & Loader

struct ShmandelTimelineEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
    let selectedRelic: WidgetRelicItem?
    let relicIndex: Int
    let u1Image: UIImage?
    let u2Image: UIImage?
    let actionFeedback: String?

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
        let previewState: WidgetPriorityState = (target == "polaroid") ? .latestRelic : .unexposedPending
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
            draftFogOfWar: false,
            draftPartnerLocked: false,
            draftMyLocked: false,
            draftCandidates: [],
            recentRelics: [sampleRelic],
            totalRelicCount: 1,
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
            actionFeedback: nil
        )
    }

    static func cachedEntry(target: String) -> ShmandelTimelineEntry? {
        guard let snapshot = WidgetSnapshotStore.loadSnapshot() else { return nil }
        return buildEntry(snapshot: snapshot, target: target)
    }

    static func buildEntry(snapshot: WidgetSnapshot, target: String) -> ShmandelTimelineEntry {
        let rawIndex = (target == "polaroid") ? ShmandelShared.polaroidRelicIndex : ShmandelShared.pulseRelicIndex
        let clamped = snapshot.clampedIndex(rawIndex)
        let selected = snapshot.selectedRelic(index: clamped)
        let u1 = selected.flatMap { WidgetSnapshotStore.loadThumb(relicId: $0.id, slot: "u1") }
        let u2 = selected.flatMap { WidgetSnapshotStore.loadThumb(relicId: $0.id, slot: "u2") }
        return ShmandelTimelineEntry(
            date: Date(),
            snapshot: snapshot,
            selectedRelic: selected,
            relicIndex: clamped,
            u1Image: u1,
            u2Image: u2,
            actionFeedback: ShmandelShared.currentActionFeedback()
        )
    }

    static func fetchEntry(target: String) async -> ShmandelTimelineEntry {
        let creds = ShmandelShared.loadCredentials()
        let api = ApiClient(baseURL: creds.baseURL, token: creds.token)

        do {
            async let meReq = api.me()
            async let relicsReq = api.getRelics()
            async let questReq = api.getActiveQuest()
            async let draftReq = api.getActiveDraft()

            let me = try await meReq
            let relics = try await relicsReq
            let quest = try await questReq
            let draft = try await draftReq

            let snapshot = WidgetSnapshot.build(
                me: me,
                relics: relics,
                activeQuest: quest,
                activeDraft: draft
            )
            WidgetSnapshotStore.saveSnapshot(snapshot)
            await WidgetSnapshotStore.syncAllRelicThumbs(relics: snapshot.recentRelics, api: api)
            await NotificationManager.shared.processUpdate(
                me: me,
                relics: relics,
                activeQuest: quest,
                activeDraft: draft
            )
            return buildEntry(snapshot: snapshot, target: target)
        } catch {
            let cached = WidgetSnapshotStore.loadSnapshot() ?? .empty
            return buildEntry(snapshot: cached, target: target)
        }
    }
}

struct ShmandelTimelineProvider: TimelineProvider {
    let target: String

    init(target: String = "pulse") {
        self.target = target
    }

    func placeholder(in context: Context) -> ShmandelTimelineEntry {
        ShmandelWidgetLoader.placeholderEntry(target: target)
    }

    func getSnapshot(in context: Context, completion: @escaping (ShmandelTimelineEntry) -> Void) {
        if let cached = ShmandelWidgetLoader.cachedEntry(target: target) {
            completion(cached)
            return
        }
        completion(placeholder(in: context))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ShmandelTimelineEntry>) -> Void) {
        Task {
            let entry = await ShmandelWidgetLoader.fetchEntry(target: target)
            let nextRefresh = Date().addingTimeInterval(15 * 60)
            completion(Timeline(entries: [entry], policy: .after(nextRefresh)))
        }
    }
}

// MARK: - Shared Design Primitives

struct DarkroomCanvasBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    ShmandelColors.background,
                    ShmandelColors.surface,
                    ShmandelColors.surfaceElevated.opacity(0.88)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            RadialGradient(
                colors: [ShmandelColors.accent.opacity(0.22), .clear],
                center: .topTrailing,
                startRadius: 6,
                endRadius: 210
            )
            RadialGradient(
                colors: [Color(hex: 0x5A233A, alpha: 0.28), .clear],
                center: .bottomLeading,
                startRadius: 8,
                endRadius: 190
            )
            ContainerRelativeShape()
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.18),
                            ShmandelColors.accent.opacity(0.18),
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

    var body: some View {
        HStack(spacing: 5) {
            if liveDot {
                Circle()
                    .fill(ShmandelColors.accent)
                    .frame(width: 5, height: 5)
            } else if let icon {
                Image(systemName: icon)
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(ShmandelColors.accent)
            }
            Text(text.uppercased())
                .font(.system(size: 9.5, weight: .bold))
                .tracking(0.85)
                .foregroundColor(ShmandelColors.accent)
        }
        .padding(.horizontal, 8.5)
        .padding(.vertical, 4)
        .background(
            Capsule()
                .fill(ShmandelColors.surfaceVariant.opacity(0.85))
                .overlay(
                    Capsule()
                        .stroke(
                            LinearGradient(
                                colors: [ShmandelColors.accent.opacity(0.50), Color.white.opacity(0.14)],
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
            .font(.system(size: 9.5, weight: .bold))
            .foregroundColor(ShmandelColors.onAccent)
            .padding(.horizontal, 8)
            .padding(.vertical, 3.5)
            .background(Capsule().fill(ShmandelColors.accent))
    }
}

struct WidgetCtaPill: View {
    let text: String
    var icon: String? = nil
    let compact: Bool

    var body: some View {
        HStack(spacing: 6) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: compact ? 10 : 11, weight: .bold))
            }
            Text(text)
                .font(.system(size: compact ? 11 : 12.5, weight: .bold))
        }
        .foregroundColor(ShmandelColors.onAccent)
        .frame(maxWidth: .infinity)
        .padding(.vertical, compact ? 7 : 9)
        .background(
            Capsule()
                .fill(
                    LinearGradient(
                        colors: [ShmandelColors.accent, Color(hex: 0xCFA055)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .shadow(color: ShmandelColors.accent.opacity(0.28), radius: 6, x: 0, y: 2)
        )
    }
}

struct GlassControlButton<I: AppIntent>: View {
    let systemName: String
    let intent: I
    var size: CGFloat = 24
    var accent: Bool = false

    var body: some View {
        if #available(iOS 17.0, *) {
            Button(intent: intent) {
                Image(systemName: systemName)
                    .font(.system(size: size * 0.44, weight: .bold))
                    .foregroundColor(accent ? ShmandelColors.accent : ShmandelColors.onBackground)
                    .frame(width: size, height: size)
                    .background(
                        Circle()
                            .fill(ShmandelColors.surfaceVariant.opacity(0.88))
                            .overlay(
                                Circle().stroke(
                                    accent ? ShmandelColors.accent.opacity(0.45) : Color.white.opacity(0.22),
                                    lineWidth: 0.75
                                )
                            )
                    )
            }
            .buttonStyle(.plain)
        }
    }
}

struct PolaroidPrintCard: View {
    let image: UIImage?
    var caption: String? = nil
    var dateStamp: String? = nil
    var tilt: Double = 0
    var chinHeight: CGFloat = 16
    var cornerRadius: CGFloat = 8

    private let paperGradient = LinearGradient(
        colors: [Color(hex: 0xFAF3EA), Color(hex: 0xEFE3D3)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    var body: some View {
        VStack(spacing: 0) {
            Color.clear
                .overlay {
                    if let image {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                    } else {
                        ZStack {
                            ShmandelColors.surfaceVariant
                            Image(systemName: "photo.on.rectangle.angled")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundColor(ShmandelColors.onSurfaceMuted.opacity(0.7))
                        }
                    }
                }
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: max(3, cornerRadius - 4), style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: max(3, cornerRadius - 4), style: .continuous)
                        .stroke(Color.black.opacity(0.12), lineWidth: 0.5)
                )
                .padding(.top, 5)
                .padding(.horizontal, 5)

            HStack(spacing: 4) {
                if let caption, !caption.isEmpty {
                    Text(caption)
                        .font(.system(size: 9.5, weight: .medium, design: .serif))
                        .italic()
                        .foregroundColor(Color(hex: 0x261714))
                        .lineLimit(1)
                }
                Spacer(minLength: 2)
                if let dateStamp, !dateStamp.isEmpty {
                    Text(dateStamp)
                        .font(.system(size: 7.5, weight: .bold, design: .monospaced))
                        .foregroundColor(Color(hex: 0xB86A28))
                }
            }
            .padding(.horizontal, 6)
            .frame(height: chinHeight)
        }
        .background(paperGradient)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .stroke(Color.white.opacity(0.55), lineWidth: 0.6)
        )
        .shadow(color: Color.black.opacity(0.45), radius: 8, x: 0, y: 4)
        .rotationEffect(.degrees(tilt))
    }
}

struct ViewfinderCard: View {
    let icon: String
    let label: String
    var dashed: Bool = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(ShmandelColors.surfaceVariant.opacity(dashed ? 0.35 : 0.72))

            if dashed {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(ShmandelColors.accent.opacity(0.45), style: StrokeStyle(lineWidth: 1.1, dash: [5, 4]))
            } else {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(Color.white.opacity(0.14), lineWidth: 0.75)
            }

            // Corner viewfinder reticle ticks
            GeometryReader { geo in
                let w = geo.size.width
                let h = geo.size.height
                let pad: CGFloat = 7
                let len: CGFloat = 8
                Path { path in
                    // Top-left
                    path.move(to: CGPoint(x: pad, y: pad + len))
                    path.addLine(to: CGPoint(x: pad, y: pad))
                    path.addLine(to: CGPoint(x: pad + len, y: pad))
                    // Top-right
                    path.move(to: CGPoint(x: w - pad - len, y: pad))
                    path.addLine(to: CGPoint(x: w - pad, y: pad))
                    path.addLine(to: CGPoint(x: w - pad, y: pad + len))
                    // Bottom-left
                    path.move(to: CGPoint(x: pad, y: h - pad - len))
                    path.addLine(to: CGPoint(x: pad, y: h - pad))
                    path.addLine(to: CGPoint(x: pad + len, y: h - pad))
                    // Bottom-right
                    path.move(to: CGPoint(x: w - pad - len, y: h - pad))
                    path.addLine(to: CGPoint(x: w - pad, y: h - pad))
                    path.addLine(to: CGPoint(x: w - pad, y: h - pad - len))
                }
                .stroke(ShmandelColors.accent.opacity(0.65), lineWidth: 1.2)
            }

            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(dashed ? ShmandelColors.onBackground : ShmandelColors.accent)
                Text(label)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundColor(ShmandelColors.onSurfaceMuted)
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

        HStack(spacing: 0) {
            ForEach(0..<count, id: \.self) { idx in
                let isDone = idx < clampedCurrent
                let isCurrent = idx == clampedCurrent

                ZStack {
                    if isCurrent {
                        Circle()
                            .stroke(ShmandelColors.accent.opacity(0.38), lineWidth: 2)
                            .frame(width: 17, height: 17)
                        Circle()
                            .fill(ShmandelColors.accent)
                            .frame(width: 9, height: 9)
                    } else if isDone {
                        Circle()
                            .fill(ShmandelColors.accent)
                            .frame(width: 13, height: 13)
                        Image(systemName: "checkmark")
                            .font(.system(size: 7, weight: .black))
                            .foregroundColor(ShmandelColors.onAccent)
                    } else {
                        Circle()
                            .fill(ShmandelColors.surfaceVariant)
                            .frame(width: 11, height: 11)
                            .overlay(Circle().stroke(Color.white.opacity(0.20), lineWidth: 0.75))
                    }
                }

                if idx < count - 1 {
                    Rectangle()
                        .fill(idx < clampedCurrent ? ShmandelColors.accent.opacity(0.85) : Color.white.opacity(0.16))
                        .frame(height: 1.8)
                        .frame(maxWidth: .infinity)
                }
            }
        }
    }
}

extension View {
    @ViewBuilder
    func widgetLiquidBackground() -> some View {
        if #available(iOS 17.0, *) {
            self.containerBackground(for: .widget) {
                DarkroomCanvasBackground()
            }
        } else {
            self.background(DarkroomCanvasBackground())
        }
    }

    @ViewBuilder
    func widgetLegacyPadding(family: WidgetFamily) -> some View {
        if #available(iOS 17.0, *) {
            self
        } else {
            self.padding(family == .systemSmall ? 12 : 14)
        }
    }
}

// MARK: - Widget 1: Shmandel Pulse (Adaptive Hub)

struct ShmandelWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ShmandelTimelineEntry

    private var destinationURL: URL {
        switch entry.snapshot.state {
        case .unexposedPending:
            return ShmandelWidgetURL.capture(relicId: entry.snapshot.relicId)
        case .questActive, .partnerLocked:
            return ShmandelWidgetURL.forge
        case .latestRelic:
            return ShmandelWidgetURL.codex(relicId: entry.selectedRelic?.id ?? entry.snapshot.relicId)
        case .empty:
            return ShmandelWidgetURL.codex()
        }
    }

    var body: some View {
        Group {
            switch entry.snapshot.state {
            case .unexposedPending:
                PulseUnexposedBody(entry: entry, family: family)
            case .questActive:
                PulseQuestBody(entry: entry, family: family)
            case .partnerLocked:
                PulsePartnerLockedBody(entry: entry, family: family)
            case .latestRelic:
                PulseLatestRelicBody(entry: entry, family: family)
            case .empty:
                PulseEmptyBody(entry: entry, family: family)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .widgetLegacyPadding(family: family)
        .widgetLiquidBackground()
        .widgetURL(destinationURL)
    }
}

private struct PulseUnexposedBody: View {
    let entry: ShmandelTimelineEntry
    let family: WidgetFamily

    var body: some View {
        let compact = family == .systemSmall
        let expiresAt = entry.snapshot.expiresAt
        let hasValidFuture = (expiresAt?.timeIntervalSinceNow ?? 0) > 0

        VStack(alignment: .leading, spacing: compact ? 6 : 8) {
            HStack(spacing: 6) {
                FilmStatusPill(text: "Darkroom", liveDot: true)
                Spacer(minLength: 4)
                if let feedback = entry.actionFeedback {
                    ActionToastPill(text: feedback)
                } else if !compact, let expiresAt, hasValidFuture {
                    HStack(spacing: 3) {
                        Image(systemName: "timer")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(ShmandelColors.accent)
                        Text(expiresAt, style: .timer)
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .monospacedDigit()
                            .foregroundColor(ShmandelColors.onSurfaceMuted)
                    }
                }
                if !compact {
                    GlassControlButton(systemName: "arrow.clockwise", intent: RefreshShmandelWidgetIntent(), size: 22)
                }
            }

            if family == .systemLarge {
                HStack(spacing: 10) {
                    ViewfinderCard(icon: "eye.slash.fill", label: "Partner sealed", dashed: false)
                    ViewfinderCard(icon: "camera.aperture", label: "Your frame", dashed: true)
                }
                .frame(maxHeight: .infinity)
            } else if family == .systemMedium {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Partner snapped a moment")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(ShmandelColors.onBackground)
                            .lineLimit(2)
                        Text("Capture your half to expose both frames.")
                            .font(.system(size: 11.5))
                            .foregroundColor(ShmandelColors.onSurfaceMuted)
                            .lineLimit(2)
                    }
                    Spacer(minLength: 4)
                    ViewfinderCard(icon: "camera.shutter.button.fill", label: "Expose", dashed: true)
                        .frame(width: 78, height: 68)
                }
            }

            if family != .systemMedium {
                Text("Partner snapped a moment")
                    .font(.system(size: compact ? 14 : 17, weight: .bold))
                    .foregroundColor(ShmandelColors.onBackground)
                    .lineLimit(2)

                if !compact {
                    Text("Take your photo to reveal both frames together.")
                        .font(.system(size: 12))
                        .foregroundColor(ShmandelColors.onSurfaceMuted)
                        .lineLimit(2)
                } else if let expiresAt, hasValidFuture {
                    HStack(spacing: 3) {
                        Image(systemName: "timer")
                            .font(.system(size: 9.5))
                            .foregroundColor(ShmandelColors.accent)
                        Text(expiresAt, style: .timer)
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                            .monospacedDigit()
                            .foregroundColor(ShmandelColors.onSurfaceMuted)
                    }
                }
            }

            Spacer(minLength: 2)
            WidgetCtaPill(
                text: compact ? "Expose Now" : "Take Photo to Reveal",
                icon: "camera.fill",
                compact: compact
            )
        }
    }
}

private struct PulseQuestBody: View {
    let entry: ShmandelTimelineEntry
    let family: WidgetFamily

    var body: some View {
        let compact = family == .systemSmall
        let snap = entry.snapshot
        let questId = snap.questId ?? "active"
        let maxUnlocked = max(0, snap.questCurrentStep)
        let activeViewStep = ShmandelShared.questClueStep(for: questId, maxStep: maxUnlocked)
        let shownWaypoint = snap.questUnlockedWaypoints.first(where: { $0.seq == activeViewStep })
        let shownClue = shownWaypoint?.clue.trimmingCharacters(in: .whitespacesAndNewlines)
        let displayClue = (shownClue?.isEmpty == false) ? shownClue! : (snap.questClue ?? "Tap to open quest & check in")
        let stepNum = min(activeViewStep + 1, max(snap.questTotalSteps, 1))
        let total = max(snap.questTotalSteps, 1)

        VStack(alignment: .leading, spacing: compact ? 5 : 7) {
            HStack(spacing: 6) {
                FilmStatusPill(
                    text: snap.questFogOfWar ? "Fog of War" : "Quest",
                    icon: snap.questFogOfWar ? "cloud.fog.fill" : "location.north.fill"
                )
                Spacer(minLength: 4)
                if let feedback = entry.actionFeedback {
                    ActionToastPill(text: feedback)
                } else if !compact {
                    Text("Step \(stepNum)/\(total)")
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundColor(ShmandelColors.onSurfaceMuted)
                }
                if !compact && maxUnlocked > 0 {
                    GlassControlButton(systemName: "chevron.left", intent: CycleQuestClueIntent(step: -1), size: 22)
                    GlassControlButton(systemName: "chevron.right", intent: CycleQuestClueIntent(step: 1), size: 22)
                }
                if !compact {
                    GlassControlButton(systemName: "arrow.clockwise", intent: RefreshShmandelWidgetIntent(), size: 22)
                }
            }

            QuestProgressTrack(currentStep: snap.questCurrentStep, totalSteps: snap.questTotalSteps)
                .padding(.vertical, compact ? 1 : 2)

            Text(snap.questTitle ?? "Active Quest")
                .font(.system(size: compact ? 14 : 17, weight: .bold))
                .foregroundColor(ShmandelColors.onBackground)
                .lineLimit(compact ? 1 : 1)

            if let wpTitle = shownWaypoint?.title, !wpTitle.isEmpty, !compact {
                Text("Clue \(stepNum) · \(wpTitle)")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundColor(ShmandelColors.accent)
                    .lineLimit(1)
            }

            Text(displayClue)
                .font(.system(size: compact ? 11 : 12, design: .serif))
                .italic()
                .foregroundColor(ShmandelColors.onSurfaceMuted)
                .lineLimit(family == .systemLarge ? 5 : (compact ? 2 : 2))

            Spacer(minLength: 2)

            if family == .systemLarge {
                HStack(spacing: 8) {
                    Link(destination: ShmandelWidgetURL.forge) {
                        WidgetCtaPill(text: "GPS Check-In", icon: "location.fill", compact: false)
                    }
                    Link(destination: ShmandelWidgetURL.capture(questId: snap.questId)) {
                        Text("Snap")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(ShmandelColors.onBackground)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .background(
                                Capsule()
                                    .fill(ShmandelColors.surfaceVariant)
                                    .overlay(Capsule().stroke(Color.white.opacity(0.18), lineWidth: 0.8))
                            )
                    }
                }
            } else {
                WidgetCtaPill(text: compact ? "Open Quest" : "Check In & View Clue", icon: "location.fill", compact: compact)
            }
        }
    }
}

private struct PulsePartnerLockedBody: View {
    let entry: ShmandelTimelineEntry
    let family: WidgetFamily

    var body: some View {
        let compact = family == .systemSmall
        let snap = entry.snapshot
        let draftId = snap.draftId ?? ""
        let votedIds = draftId.isEmpty ? Set<String>() : ShmandelShared.votedSpotIds(for: draftId)
        let unvoted = snap.draftCandidates.filter { !votedIds.contains($0.id) }
        let currentSpot = unvoted.first

        VStack(alignment: .leading, spacing: compact ? 5 : 7) {
            HStack(spacing: 6) {
                FilmStatusPill(text: "Forge", icon: "flame.fill", liveDot: false)
                if !compact {
                    Text("Partner locked")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundColor(ShmandelColors.accent)
                }
                Spacer(minLength: 4)
                if let feedback = entry.actionFeedback {
                    ActionToastPill(text: feedback)
                } else if !compact && !unvoted.isEmpty {
                    Text("\(unvoted.count) left")
                        .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                        .foregroundColor(ShmandelColors.onSurfaceMuted)
                }
                if !compact {
                    GlassControlButton(systemName: "arrow.clockwise", intent: RefreshShmandelWidgetIntent(), size: 22)
                }
            }

            if #available(iOS 17.0, *), let spot = currentSpot, !draftId.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Text(spot.title)
                            .font(.system(size: compact ? 14 : 16, weight: .bold))
                            .foregroundColor(ShmandelColors.onBackground)
                            .lineLimit(1)
                        Spacer(minLength: 2)
                        Text(String(repeating: "$", count: max(1, min(4, spot.budget))))
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundColor(ShmandelColors.accent)
                    }
                    Text("\(spot.category) · \(spot.environment) · \(spot.vibe)")
                        .font(.system(size: compact ? 10 : 11.5))
                        .foregroundColor(ShmandelColors.onSurfaceMuted)
                        .lineLimit(1)
                }
                .padding(compact ? 8 : 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(ShmandelColors.surfaceVariant.opacity(0.62))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(Color.white.opacity(0.12), lineWidth: 0.75)
                        )
                )

                if family == .systemLarge, unvoted.count > 1 {
                    HStack(spacing: 6) {
                        Image(systemName: "rectangle.stack.fill")
                            .font(.system(size: 11))
                            .foregroundColor(ShmandelColors.accent)
                        Text("\(unvoted.count - 1) more candidate\(unvoted.count - 1 == 1 ? "" : "s") queued")
                            .font(.system(size: 11))
                            .foregroundColor(ShmandelColors.onSurfaceMuted)
                    }
                }

                Spacer(minLength: 2)

                HStack(spacing: 6) {
                    ForgeVoteIntentButton(
                        draftId: draftId,
                        spotId: spot.id,
                        vote: "NO",
                        icon: "xmark",
                        label: compact ? nil : "Pass",
                        accent: false
                    )
                    ForgeVoteIntentButton(
                        draftId: draftId,
                        spotId: spot.id,
                        vote: "YES",
                        icon: "checkmark",
                        label: compact ? nil : "Yes",
                        accent: false
                    )
                    ForgeVoteIntentButton(
                        draftId: draftId,
                        spotId: spot.id,
                        vote: "SUPER",
                        icon: "star.fill",
                        label: compact ? nil : "Super",
                        accent: true
                    )
                    if !compact {
                        Button(intent: LockDraftIntent(draftId: draftId)) {
                            Image(systemName: "lock.fill")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(ShmandelColors.accent)
                                .padding(.horizontal, 11)
                                .padding(.vertical, 8)
                                .background(
                                    Capsule()
                                        .fill(ShmandelColors.surfaceVariant.opacity(0.9))
                                        .overlay(Capsule().stroke(ShmandelColors.accent.opacity(0.45), lineWidth: 0.8))
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            } else {
                Text("Partner locked in")
                    .font(.system(size: compact ? 15 : 18, weight: .bold))
                    .foregroundColor(ShmandelColors.onBackground)
                    .lineLimit(2)

                if !compact {
                    Text("Finish voting and lock in to reveal your matched quest.")
                        .font(.system(size: 12))
                        .foregroundColor(ShmandelColors.onSurfaceMuted)
                        .lineLimit(2)
                }

                Spacer(minLength: 2)

                if #available(iOS 17.0, *), !draftId.isEmpty {
                    Button(intent: LockDraftIntent(draftId: draftId)) {
                        WidgetCtaPill(text: compact ? "Lock In" : "Lock In Votes", icon: "lock.fill", compact: compact)
                    }
                    .buttonStyle(.plain)
                } else {
                    WidgetCtaPill(text: compact ? "Vote & Lock" : "Finish Voting", icon: "lock.fill", compact: compact)
                }
            }
        }
    }
}

@available(iOS 17.0, *)
private struct ForgeVoteIntentButton: View {
    let draftId: String
    let spotId: String
    let vote: String
    let icon: String
    let label: String?
    let accent: Bool

    var body: some View {
        Button(intent: VoteCandidateIntent(draftId: draftId, spotId: spotId, vote: vote)) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 10.5, weight: .bold))
                if let label {
                    Text(label)
                        .font(.system(size: 11, weight: .bold))
                }
            }
            .foregroundColor(accent ? ShmandelColors.onAccent : ShmandelColors.onBackground)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 7.5)
            .background(
                Capsule()
                    .fill(accent ? ShmandelColors.accent : ShmandelColors.surfaceVariant.opacity(0.9))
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

private struct PulseLatestRelicBody: View {
    let entry: ShmandelTimelineEntry
    let family: WidgetFamily

    var body: some View {
        let compact = family == .systemSmall
        let relic = entry.selectedRelic
        let count = max(1, entry.relicCount)
        let idx = entry.relicIndex + 1
        let codexURL = ShmandelWidgetURL.codex(relicId: relic?.id ?? entry.snapshot.relicId)

        VStack(alignment: .leading, spacing: compact ? 5 : 7) {
            HStack(spacing: 5) {
                FilmStatusPill(
                    text: entry.relicCount > 1 ? "Codex · \(idx)/\(count)" : "Codex",
                    icon: "sparkles"
                )
                Spacer(minLength: 4)
                if let feedback = entry.actionFeedback {
                    ActionToastPill(text: feedback)
                } else if !compact, let stamp = relic?.dateLabel {
                    Text(stamp)
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundColor(ShmandelColors.accent.opacity(0.9))
                }
                if !compact && entry.relicCount > 1 {
                    GlassControlButton(systemName: "chevron.left", intent: CycleRelicIntent(step: -1, target: "pulse"), size: 22)
                    GlassControlButton(systemName: "chevron.right", intent: CycleRelicIntent(step: 1, target: "pulse"), size: 22)
                }
                if !compact {
                    GlassControlButton(systemName: "arrow.clockwise", intent: RefreshShmandelWidgetIntent(), size: 22)
                }
            }

            if compact {
                ZStack {
                    PolaroidPrintCard(
                        image: entry.u2Image,
                        tilt: 4.5,
                        chinHeight: 11,
                        cornerRadius: 7
                    )
                    .padding(.leading, 22)
                    .padding(.top, 4)

                    PolaroidPrintCard(
                        image: entry.u1Image,
                        dateStamp: relic?.dateLabel,
                        tilt: -3.5,
                        chinHeight: 14,
                        cornerRadius: 7
                    )
                    .padding(.trailing, 20)
                    .padding(.bottom, 2)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Link(destination: codexURL) {
                    HStack(spacing: family == .systemLarge ? 12 : 10) {
                        PolaroidPrintCard(
                            image: entry.u1Image,
                            caption: family == .systemLarge ? relic?.u1Caption : nil,
                            dateStamp: family == .systemLarge ? relic?.dateLabel : nil,
                            tilt: -2.0,
                            chinHeight: family == .systemLarge ? 24 : 13,
                            cornerRadius: 8
                        )
                        PolaroidPrintCard(
                            image: entry.u2Image,
                            caption: family == .systemLarge ? relic?.u2Caption : nil,
                            tilt: 2.0,
                            chinHeight: family == .systemLarge ? 24 : 13,
                            cornerRadius: 8
                        )
                    }
                    .padding(.horizontal, 4)
                    .padding(.vertical, 2)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            HStack(spacing: 6) {
                if let cap = relic?.caption ?? entry.snapshot.caption, !cap.isEmpty {
                    Text(cap)
                        .font(.system(size: compact ? 10.5 : 12, weight: .medium, design: .serif))
                        .italic()
                        .foregroundColor(ShmandelColors.onBackground)
                        .lineLimit(1)
                } else {
                    Text("Shared Dual-Frame Relic")
                        .font(.system(size: compact ? 10.5 : 12, weight: .medium))
                        .foregroundColor(ShmandelColors.onSurfaceMuted)
                }
                Spacer(minLength: 2)
                if !compact && entry.snapshot.waitingPartnerRelicCount > 0 {
                    Text("+\(entry.snapshot.waitingPartnerRelicCount) developing")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(ShmandelColors.accent)
                }
            }
        }
    }
}

private struct PulseEmptyBody: View {
    let entry: ShmandelTimelineEntry
    let family: WidgetFamily

    var body: some View {
        let compact = family == .systemSmall
        VStack(alignment: .leading, spacing: compact ? 6 : 8) {
            HStack {
                FilmStatusPill(text: "Shmandel", icon: "camera.aperture")
                Spacer()
                if let feedback = entry.actionFeedback {
                    ActionToastPill(text: feedback)
                } else if !compact {
                    GlassControlButton(systemName: "arrow.clockwise", intent: RefreshShmandelWidgetIntent(), size: 22)
                }
            }

            Spacer(minLength: 2)
            Text("Ready for your next moment")
                .font(.system(size: compact ? 14 : 17, weight: .bold))
                .foregroundColor(ShmandelColors.onBackground)
                .lineLimit(2)

            if !compact {
                Text("Snap a dual Polaroid or start a double-blind Forge draft.")
                    .font(.system(size: 12))
                    .foregroundColor(ShmandelColors.onSurfaceMuted)
                    .lineLimit(2)
            }

            Spacer(minLength: 2)

            if !compact {
                HStack(spacing: 8) {
                    Link(destination: ShmandelWidgetURL.capture()) {
                        WidgetCtaPill(text: "Snap Polaroid", icon: "camera.fill", compact: false)
                    }
                    Link(destination: ShmandelWidgetURL.forge) {
                        Text("Forge")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(ShmandelColors.onBackground)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .background(
                                Capsule()
                                    .fill(ShmandelColors.surfaceVariant)
                                    .overlay(Capsule().stroke(Color.white.opacity(0.18), lineWidth: 0.8))
                            )
                    }
                }
            } else {
                WidgetCtaPill(text: "Open Codex", icon: "sparkles", compact: true)
            }
        }
    }
}

struct ShmandelWidget: Widget {
    let kind: String = "ShmandelWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ShmandelTimelineProvider(target: "pulse")) { entry in
            ShmandelWidgetView(entry: entry)
        }
        .configurationDisplayName("Shmandel Pulse")
        .description("Adaptive hub: Darkroom film countdowns, interactive Forge voting, Quest clues, and Codex memories.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}
