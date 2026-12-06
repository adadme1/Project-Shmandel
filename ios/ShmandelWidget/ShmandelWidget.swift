import SwiftUI
import WidgetKit

struct ShmandelTimelineEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
    let u1Image: UIImage?
    let u2Image: UIImage?
}

struct ShmandelTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> ShmandelTimelineEntry {
        ShmandelTimelineEntry(
            date: Date(),
            snapshot: WidgetSnapshot(
                state: .unexposedPending,
                relicId: "preview",
                expiresAt: Date().addingTimeInterval(14 * 3600),
                questTitle: nil,
                questClue: nil,
                questFogOfWar: false,
                questCurrentStep: 0,
                questTotalSteps: 1,
                caption: nil,
                u1ThumbFilename: nil,
                u2ThumbFilename: nil,
                updatedAt: Date()
            ),
            u1Image: nil,
            u2Image: nil
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (ShmandelTimelineEntry) -> Void) {
        if let cached = WidgetSnapshotStore.loadSnapshot() {
            completion(
                ShmandelTimelineEntry(
                    date: Date(),
                    snapshot: cached,
                    u1Image: WidgetSnapshotStore.loadThumb(slot: "u1"),
                    u2Image: WidgetSnapshotStore.loadThumb(slot: "u2")
                )
            )
            return
        }
        completion(placeholder(in: context))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ShmandelTimelineEntry>) -> Void) {
        Task {
            let entry = await fetchEntry()
            let nextRefresh = Date().addingTimeInterval(15 * 60)
            completion(Timeline(entries: [entry], policy: .after(nextRefresh)))
        }
    }

    private func fetchEntry() async -> ShmandelTimelineEntry {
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

            var u1Img: UIImage?
            var u2Img: UIImage?
            if snapshot.state == .latestRelic {
                async let img1 = api.loadImage(filename: snapshot.u1ThumbFilename)
                async let img2 = api.loadImage(filename: snapshot.u2ThumbFilename)
                if let raw1 = await img1 {
                    let small1 = WidgetSnapshotStore.downsample(raw1, maxDimension: 400)
                    WidgetSnapshotStore.saveThumb(small1, slot: "u1")
                    u1Img = small1
                } else {
                    u1Img = WidgetSnapshotStore.loadThumb(slot: "u1")
                }
                if let raw2 = await img2 {
                    let small2 = WidgetSnapshotStore.downsample(raw2, maxDimension: 400)
                    WidgetSnapshotStore.saveThumb(small2, slot: "u2")
                    u2Img = small2
                } else {
                    u2Img = WidgetSnapshotStore.loadThumb(slot: "u2")
                }
            }

            return ShmandelTimelineEntry(
                date: Date(),
                snapshot: snapshot,
                u1Image: u1Img,
                u2Image: u2Img
            )
        } catch {
            let cached = WidgetSnapshotStore.loadSnapshot() ?? .empty
            return ShmandelTimelineEntry(
                date: Date(),
                snapshot: cached,
                u1Image: WidgetSnapshotStore.loadThumb(slot: "u1"),
                u2Image: WidgetSnapshotStore.loadThumb(slot: "u2")
            )
        }
    }
}

struct ShmandelWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ShmandelTimelineEntry

    private var destinationURL: URL {
        switch entry.snapshot.state {
        case .unexposedPending:
            return ShmandelWidgetURL.capture(relicId: entry.snapshot.relicId ?? "")
        case .questActive, .partnerLocked:
            return ShmandelWidgetURL.forge
        case .latestRelic, .empty:
            return ShmandelWidgetURL.codex
        }
    }

    var body: some View {
        Group {
            switch entry.snapshot.state {
            case .unexposedPending:
                UnexposedWidgetBody(snapshot: entry.snapshot, family: family)
            case .questActive:
                ActiveQuestWidgetBody(snapshot: entry.snapshot, family: family)
            case .partnerLocked:
                PartnerLockedWidgetBody(family: family)
            case .latestRelic:
                LatestRelicWidgetBody(
                    snapshot: entry.snapshot,
                    u1Image: entry.u1Image,
                    u2Image: entry.u2Image,
                    family: family
                )
            case .empty:
                EmptyWidgetBody(family: family)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .widgetLegacyPadding(family: family)
        .widgetLiquidBackground()
        .widgetURL(destinationURL)
    }
}

private struct WidgetGlassBadge: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundColor(ShmandelColors.accent)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(
                Capsule()
                    .fill(ShmandelColors.surfaceVariant.opacity(0.85))
                    .overlay(Capsule().stroke(ShmandelColors.accent.opacity(0.35), lineWidth: 0.8))
            )
    }
}

private struct WidgetCtaPill: View {
    let text: String
    let compact: Bool

    var body: some View {
        Text(text)
            .font(.system(size: compact ? 11 : 12, weight: .bold))
            .foregroundColor(ShmandelColors.onAccent)
            .frame(maxWidth: .infinity)
            .padding(.vertical, compact ? 7 : 9)
            .background(Capsule().fill(ShmandelColors.accent))
    }
}

private struct UnexposedWidgetBody: View {
    let snapshot: WidgetSnapshot
    let family: WidgetFamily

    private var remainingText: String? {
        guard let exp = snapshot.expiresAt else { return nil }
        let secs = max(0, Int(exp.timeIntervalSinceNow))
        let h = secs / 3600
        let m = (secs % 3600) / 60
        return "\(h)h \(m)m left"
    }

    var body: some View {
        let compact = family == .systemSmall
        VStack(alignment: .leading, spacing: compact ? 6 : 8) {
            HStack {
                WidgetGlassBadge(text: "Darkroom")
                Spacer(minLength: 4)
                if !compact, let remainingText {
                    Text(remainingText)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(ShmandelColors.onSurfaceMuted)
                }
            }

            if family == .systemLarge {
                Spacer(minLength: 4)
                HStack(spacing: 10) {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(ShmandelColors.surfaceVariant.opacity(0.75))
                        .overlay(
                            VStack(spacing: 6) {
                                Image(systemName: "eye.slash.fill")
                                    .font(.system(size: 22))
                                    .foregroundColor(ShmandelColors.accent)
                                Text("Partner ready")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundColor(ShmandelColors.onSurfaceMuted)
                            }
                        )
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(ShmandelColors.accent.opacity(0.45), style: StrokeStyle(lineWidth: 1.2, dash: [5]))
                        .overlay(
                            VStack(spacing: 6) {
                                Image(systemName: "camera.fill")
                                    .font(.system(size: 22))
                                    .foregroundColor(ShmandelColors.onBackground)
                                Text("Your frame")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundColor(ShmandelColors.onSurfaceMuted)
                            }
                        )
                }
                .frame(maxHeight: .infinity)
            }

            Text("Partner snapped a moment")
                .font(.system(size: compact ? 14 : 17, weight: .bold))
                .foregroundColor(ShmandelColors.onBackground)
                .lineLimit(compact ? 2 : 1)

            if !compact {
                Text("Take your photo to reveal both frames together.")
                    .font(.system(size: 12))
                    .foregroundColor(ShmandelColors.onSurfaceMuted)
                    .lineLimit(2)
            } else if let remainingText {
                Text(remainingText)
                    .font(.system(size: 11))
                    .foregroundColor(ShmandelColors.onSurfaceMuted)
            }

            Spacer(minLength: 4)
            WidgetCtaPill(text: compact ? "Take photo" : "Take photo to reveal", compact: compact)
        }
    }
}

private struct ActiveQuestWidgetBody: View {
    let snapshot: WidgetSnapshot
    let family: WidgetFamily

    var body: some View {
        let compact = family == .systemSmall
        let stepNum = min(snapshot.questCurrentStep + 1, max(snapshot.questTotalSteps, 1))
        let total = max(snapshot.questTotalSteps, 1)

        VStack(alignment: .leading, spacing: compact ? 6 : 8) {
            HStack {
                WidgetGlassBadge(text: snapshot.questFogOfWar ? "Fog of War" : "Active Quest")
                Spacer(minLength: 4)
                if !compact {
                    Text("Step \(stepNum) of \(total)")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(ShmandelColors.onSurfaceMuted)
                }
            }

            Text(snapshot.questTitle ?? "Active Quest")
                .font(.system(size: compact ? 15 : 18, weight: .bold))
                .foregroundColor(ShmandelColors.onBackground)
                .lineLimit(compact ? 2 : 1)

            if let clue = snapshot.questClue, !clue.isEmpty {
                Text(clue)
                    .font(.system(size: compact ? 11 : 12))
                    .foregroundColor(ShmandelColors.onSurfaceMuted)
                    .lineLimit(family == .systemLarge ? 5 : 2)
            }

            Spacer(minLength: 4)

            if compact {
                Text("Step \(stepNum)/\(total)")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(ShmandelColors.accent)
            }
            WidgetCtaPill(text: "Open quest", compact: compact)
        }
    }
}

private struct PartnerLockedWidgetBody: View {
    let family: WidgetFamily

    var body: some View {
        let compact = family == .systemSmall
        VStack(alignment: .leading, spacing: compact ? 6 : 8) {
            WidgetGlassBadge(text: "Forge")

            Text("Partner locked in")
                .font(.system(size: compact ? 15 : 18, weight: .bold))
                .foregroundColor(ShmandelColors.onBackground)
                .lineLimit(2)

            if !compact {
                Text("Finish swiping and lock in to reveal your match.")
                    .font(.system(size: 12))
                    .foregroundColor(ShmandelColors.onSurfaceMuted)
                    .lineLimit(2)
            }

            Spacer(minLength: 4)
            WidgetCtaPill(text: "Finish voting", compact: compact)
        }
    }
}

private struct LatestRelicWidgetBody: View {
    let snapshot: WidgetSnapshot
    let u1Image: UIImage?
    let u2Image: UIImage?
    let family: WidgetFamily

    var body: some View {
        VStack(alignment: .leading, spacing: family == .systemSmall ? 6 : 8) {
            if family == .systemLarge {
                HStack {
                    WidgetGlassBadge(text: "Latest Relic")
                    Spacer()
                }
            }

            HStack(spacing: 6) {
                WidgetThumbView(image: u1Image)
                WidgetThumbView(image: u2Image)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if let caption = snapshot.caption, !caption.isEmpty {
                Text(caption)
                    .font(.system(size: family == .systemSmall ? 11 : 12, weight: .medium))
                    .foregroundColor(ShmandelColors.onBackground)
                    .lineLimit(family == .systemLarge ? 2 : 1)
            }
        }
    }
}

private struct WidgetThumbView: View {
    let image: UIImage?

    var body: some View {
        GeometryReader { geo in
            ZStack {
                ShmandelColors.surfaceVariant
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                } else {
                    Image(systemName: "photo")
                        .font(.system(size: 16))
                        .foregroundColor(ShmandelColors.onSurfaceMuted)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(Color.white.opacity(0.14), lineWidth: 0.8)
            )
        }
    }
}

private struct EmptyWidgetBody: View {
    let family: WidgetFamily

    var body: some View {
        let compact = family == .systemSmall
        VStack(alignment: .leading, spacing: compact ? 6 : 8) {
            WidgetGlassBadge(text: "Shmandel")

            Text("Ready for your next moment")
                .font(.system(size: compact ? 14 : 17, weight: .bold))
                .foregroundColor(ShmandelColors.onBackground)
                .lineLimit(2)

            Spacer(minLength: 4)
            WidgetCtaPill(text: "Open Codex", compact: compact)
        }
    }
}

private extension View {
    @ViewBuilder
    func widgetLiquidBackground() -> some View {
        let bg = ZStack {
            LinearGradient(
                colors: [
                    ShmandelColors.background,
                    ShmandelColors.surface,
                    ShmandelColors.surfaceElevated.opacity(0.75)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            RadialGradient(
                colors: [ShmandelColors.accent.opacity(0.18), .clear],
                center: .topTrailing,
                startRadius: 4,
                endRadius: 180
            )
        }
        if #available(iOS 17.0, *) {
            self.containerBackground(for: .widget) { bg }
        } else {
            self.background(bg)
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

struct ShmandelWidget: Widget {
    let kind: String = "ShmandelWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ShmandelTimelineProvider()) { entry in
            ShmandelWidgetView(entry: entry)
        }
        .configurationDisplayName("Shmandel")
        .description("Darkroom prompts, active quests, and your latest crystallized relic.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}
