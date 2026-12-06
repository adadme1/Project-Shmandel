import SwiftUI
import WidgetKit

struct ShmandelLockWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ShmandelTimelineEntry

    private var destinationURL: URL {
        switch entry.snapshot.state {
        case .unexposedPending:
            return ShmandelWidgetURL.capture(relicId: entry.snapshot.relicId, source: "camera")
        case .unseenRelic, .latestRelic:
            return ShmandelWidgetURL.codex(relicId: entry.selectedRelic?.id ?? entry.snapshot.relicId)
        case .questActive, .unseenQuest, .partnerLocked, .unseenDraft, .draftActive:
            return ShmandelWidgetURL.forge
        case .empty:
            return ShmandelWidgetURL.capture(source: "camera")
        }
    }

    var body: some View {
        Group {
            switch family {
            case .accessoryCircular:
                LockCircularView(entry: entry)
            case .accessoryRectangular:
                LockRectangularView(entry: entry)
            case .accessoryInline:
                LockInlineView(entry: entry)
            default:
                LockRectangularView(entry: entry)
            }
        }
        .containerBackground(.clear, for: .widget)
        .widgetURL(destinationURL)
    }
}

private struct LockCircularView: View {
    let entry: ShmandelTimelineEntry

    var body: some View {
        let snap = entry.snapshot
        switch snap.state {
        case .unexposedPending:
            let remaining = max(0, min(86400, snap.expiresAt?.timeIntervalSinceNow ?? 43200))
            Gauge(value: remaining, in: 0...86400) {
                Image(systemName: "camera.aperture")
            } currentValueLabel: {
                Text("\(Int(remaining / 3600))h")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
            }
            .gaugeStyle(.accessoryCircular)

        case .unseenQuest, .questActive:
            let total = Double(max(1, snap.questTotalSteps))
            let step = Double(min(snap.questCurrentStep + 1, Int(total)))
            Gauge(value: step, in: 0...total) {
                Image(systemName: "location.north.fill")
            } currentValueLabel: {
                Text("\(Int(step))/\(Int(total))")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
            }
            .gaugeStyle(.accessoryCircular)

        case .partnerLocked, .unseenDraft, .draftActive:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 1) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 16, weight: .semibold))
                    Text("TONIGHT")
                        .font(.system(size: 7.5, weight: .bold))
                }
            }

        case .unseenRelic:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 1) {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 15, weight: .semibold))
                    Text("NEW")
                        .font(.system(size: 8.5, weight: .bold))
                }
            }

        case .latestRelic, .empty:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 1) {
                    Image(systemName: "camera.aperture")
                        .font(.system(size: 15, weight: .semibold))
                    Text("\(snap.totalRelicCount)")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                }
            }
        }
    }
}

private struct LockRectangularView: View {
    let entry: ShmandelTimelineEntry

    var body: some View {
        let snap = entry.snapshot
        VStack(alignment: .leading, spacing: 2) {
            switch snap.state {
            case .unexposedPending:
                HStack(spacing: 4) {
                    Image(systemName: snap.pendingIsSpicy ? "flame.fill" : "camera.aperture")
                        .font(.system(size: 10, weight: .bold))
                    Text(snap.pendingIsSpicy ? "RED ROOM" : "DARKROOM")
                        .font(.system(size: 10, weight: .bold))
                    Spacer()
                    if let exp = snap.expiresAt, exp.timeIntervalSinceNow > 0 {
                        Text(exp, style: .timer)
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .monospacedDigit()
                    }
                }
                Text(snap.pendingIsSpicy ? "Velvet film waiting" : "Partner snapped a moment")
                    .font(.system(size: 12.5, weight: .bold))
                    .lineLimit(1)
                Text(snap.pendingIsSpicy ? "Expose your half · 24h seal" : "Tap to expose your half")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                    .lineLimit(1)

            case .unseenRelic:
                let stamp = entry.selectedRelic?.dateLabel ?? "NEW"
                let isSpicy = entry.selectedRelic?.isSpicy == true
                HStack(spacing: 4) {
                    Image(systemName: isSpicy ? "flame.fill" : "sparkles")
                        .font(.system(size: 10, weight: .bold))
                    Text(isSpicy ? "RED ROOM · \(stamp)" : "NEW RELIC · \(stamp)")
                        .font(.system(size: 10, weight: .bold))
                }
                Text(isSpicy ? "Velvet Relic · Hold inside app to reveal" : (entry.selectedRelic?.caption ?? snap.caption ?? "Dual-Frame Relic developed"))
                    .font(.system(size: 12.5, weight: .bold))
                    .lineLimit(2)

            case .unseenQuest, .questActive:
                let step = min(snap.questCurrentStep + 1, max(1, snap.questTotalSteps))
                let total = max(1, snap.questTotalSteps)
                HStack(spacing: 4) {
                    Image(systemName: snap.questFogOfWar ? "cloud.fog.fill" : "location.fill")
                        .font(.system(size: 10, weight: .bold))
                    Text(snap.hasUnseenQuest ? "NEW QUEST \(step)/\(total)" : "QUEST \(step)/\(total)")
                        .font(.system(size: 10, weight: .bold))
                }
                Text(snap.questTitle ?? "Active Quest")
                    .font(.system(size: 12.5, weight: .bold))
                    .lineLimit(1)
                Text(snap.questClue ?? "Tap to check in")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                    .lineLimit(1)

            case .partnerLocked, .unseenDraft, .draftActive:
                HStack(spacing: 4) {
                    Image(systemName: snap.draftPartnerLocked ? "lock.open.fill" : "sparkles")
                        .font(.system(size: 10, weight: .bold))
                    Text(snap.draftPartnerLocked ? "TONIGHT · PARTNER LOCKED" : "TONIGHT · OPEN")
                        .font(.system(size: 10, weight: .bold))
                }
                Text(snap.draftPartnerLocked ? "Partner sealed choices" : "Rate secret spots")
                    .font(.system(size: 12.5, weight: .bold))
                    .lineLimit(1)
                Text("\(snap.draftCandidates.count) spots ready")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                    .lineLimit(1)

            case .latestRelic:
                let stamp = entry.selectedRelic?.dateLabel ?? "RELIC"
                let isSpicy = entry.selectedRelic?.isSpicy == true
                HStack(spacing: 4) {
                    Image(systemName: isSpicy ? "flame.fill" : "sparkles")
                        .font(.system(size: 10, weight: .bold))
                    Text(isSpicy ? "RED ROOM · \(stamp)" : "CODEX · \(stamp)")
                        .font(.system(size: 10, weight: .bold))
                }
                Text(isSpicy ? "Velvet Relic · Hold inside app to reveal" : (entry.selectedRelic?.caption ?? snap.caption ?? "Dual-Frame Relic"))
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(2)

            case .empty:
                HStack(spacing: 4) {
                    Image(systemName: "camera.aperture")
                        .font(.system(size: 10, weight: .bold))
                    Text("SHMANDEL")
                        .font(.system(size: 10, weight: .bold))
                }
                Text("Ready for your next moment")
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct LockInlineView: View {
    let entry: ShmandelTimelineEntry

    var body: some View {
        let snap = entry.snapshot
        switch snap.state {
        case .unexposedPending:
            Label(
                snap.pendingIsSpicy ? "Red Room Waiting" : "Expose Darkroom",
                systemImage: snap.pendingIsSpicy ? "flame.fill" : "camera.aperture"
            )
        case .unseenRelic:
            if entry.selectedRelic?.isSpicy == true {
                Label("Red Room Ready", systemImage: "flame.fill")
            } else {
                Label("New Relic Ready", systemImage: "sparkles")
            }
        case .unseenQuest, .questActive:
            let step = min(snap.questCurrentStep + 1, max(1, snap.questTotalSteps))
            Label("Quest \(step)/\(max(1, snap.questTotalSteps))", systemImage: "location.north.fill")
        case .partnerLocked:
            Label("Partner locked in", systemImage: "flame.fill")
        case .unseenDraft, .draftActive:
            Label("Forge Draft Open", systemImage: "flame.fill")
        case .latestRelic:
            if entry.selectedRelic?.isSpicy == true {
                Label("Red Room · \(snap.totalRelicCount)", systemImage: "flame.fill")
            } else {
                Label("Relics: \(snap.totalRelicCount)", systemImage: "sparkles")
            }
        case .empty:
            Label("Shmandel", systemImage: "camera.aperture")
        }
    }
}

struct ShmandelLockWidget: Widget {
    let kind: String = "ShmandelLockWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: ShmandelWidgetConfigIntent.self,
            provider: ShmandelAppIntentProvider(target: "pulse")
        ) { entry in
            ShmandelLockWidgetView(entry: entry)
        }
        .configurationDisplayName("Shmandel Lock")
        .description("Lock Screen status for Darkroom timers, new Relics, Quest steps, and Forge.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}
