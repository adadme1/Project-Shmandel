import AppIntents
import SwiftUI
import WidgetKit

struct ShmandelPolaroidWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ShmandelTimelineEntry

    private var codexURL: URL {
        ShmandelWidgetURL.codex(relicId: entry.selectedRelic?.id)
    }

    var body: some View {
        Group {
            if let relic = entry.selectedRelic {
                switch family {
                case .systemSmall:
                    PolaroidSmallBody(entry: entry, relic: relic)
                case .systemMedium:
                    PolaroidMediumBody(entry: entry, relic: relic)
                case .systemLarge:
                    PolaroidLargeBody(entry: entry, relic: relic)
                default:
                    PolaroidMediumBody(entry: entry, relic: relic)
                }
            } else {
                PolaroidEmptyBody(family: family)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .widgetLegacyPadding(family: family)
        .widgetLiquidBackground()
        .widgetURL(entry.selectedRelic != nil ? codexURL : ShmandelWidgetURL.capture())
    }
}

private struct PolaroidSmallBody: View {
    let entry: ShmandelTimelineEntry
    let relic: WidgetRelicItem

    private var frameMode: Int { ShmandelShared.polaroidFrameMode }

    private var modeIcon: String {
        switch frameMode {
        case 1: return "1.square.fill"
        case 2: return "2.square.fill"
        default: return "rectangle.split.2x1.fill"
        }
    }

    private var activeCaption: String? {
        switch frameMode {
        case 1: return relic.u1Caption ?? relic.caption
        case 2: return relic.u2Caption ?? relic.caption
        default: return relic.caption
        }
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            VStack(spacing: 0) {
                Group {
                    if frameMode == 1 {
                        croppedPhoto(entry.u1Image)
                    } else if frameMode == 2 {
                        croppedPhoto(entry.u2Image)
                    } else {
                        HStack(spacing: 2.5) {
                            croppedPhoto(entry.u1Image)
                            croppedPhoto(entry.u2Image)
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .stroke(Color.black.opacity(0.14), lineWidth: 0.5)
                )
                .padding(.top, 6)
                .padding(.horizontal, 6)

                HStack(spacing: 4) {
                    Text(activeCaption ?? "Dual Relic")
                        .font(.system(size: 10, weight: .medium, design: .serif))
                        .italic()
                        .foregroundColor(Color(hex: 0x261714))
                        .lineLimit(1)
                    Spacer(minLength: 2)
                    Text(relic.dateLabel)
                        .font(.system(size: 7.5, weight: .bold, design: .monospaced))
                        .foregroundColor(Color(hex: 0xB86A28))
                }
                .padding(.horizontal, 7)
                .frame(height: 22)
            }
            .background(
                LinearGradient(
                    colors: [Color(hex: 0xFAF3EA), Color(hex: 0xEFE3D3)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(Color.white.opacity(0.55), lineWidth: 0.6)
            )
            .shadow(color: Color.black.opacity(0.45), radius: 8, x: 0, y: 4)

            if #available(iOS 17.0, *) {
                HStack(spacing: 4) {
                    Button(intent: TogglePolaroidFrameModeIntent()) {
                        Image(systemName: modeIcon)
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(ShmandelColors.accent)
                            .frame(width: 22, height: 22)
                            .background(
                                Circle()
                                    .fill(ShmandelColors.background.opacity(0.82))
                                    .overlay(Circle().stroke(ShmandelColors.accent.opacity(0.45), lineWidth: 0.75))
                            )
                    }
                    .buttonStyle(.plain)

                    if entry.relicCount > 1 {
                        Button(intent: CycleRelicIntent(step: 1, target: "polaroid")) {
                            Image(systemName: "chevron.right")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(ShmandelColors.onBackground)
                                .frame(width: 22, height: 22)
                                .background(
                                    Circle()
                                        .fill(ShmandelColors.background.opacity(0.82))
                                        .overlay(Circle().stroke(Color.white.opacity(0.25), lineWidth: 0.75))
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(9)
            }
        }
    }

    private func croppedPhoto(_ image: UIImage?) -> some View {
        Color.clear
            .overlay {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    ZStack {
                        ShmandelColors.surfaceVariant
                        Image(systemName: "photo")
                            .font(.system(size: 14))
                            .foregroundColor(ShmandelColors.onSurfaceMuted.opacity(0.7))
                    }
                }
            }
            .clipped()
    }
}

private struct PolaroidMediumBody: View {
    let entry: ShmandelTimelineEntry
    let relic: WidgetRelicItem

    var body: some View {
        let idx = entry.relicIndex + 1
        let count = max(1, entry.relicCount)
        let codexURL = ShmandelWidgetURL.codex(relicId: relic.id)

        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                FilmStatusPill(
                    text: entry.relicCount > 1 ? "Polaroid · \(idx)/\(count)" : "Polaroid",
                    icon: "photo.on.rectangle"
                )
                Spacer(minLength: 4)
                if let feedback = entry.actionFeedback {
                    ActionToastPill(text: feedback)
                } else {
                    Text(relic.dateLabel)
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundColor(ShmandelColors.accent.opacity(0.9))
                }
                if entry.relicCount > 1 {
                    GlassControlButton(systemName: "chevron.left", intent: CycleRelicIntent(step: -1, target: "polaroid"), size: 22)
                    GlassControlButton(systemName: "chevron.right", intent: CycleRelicIntent(step: 1, target: "polaroid"), size: 22)
                }
                GlassControlButton(systemName: "arrow.clockwise", intent: RefreshShmandelWidgetIntent(), size: 22)
            }

            Link(destination: codexURL) {
                HStack(spacing: 10) {
                    PolaroidPrintCard(
                        image: entry.u1Image,
                        tilt: -2.2,
                        chinHeight: 12,
                        cornerRadius: 8
                    )
                    PolaroidPrintCard(
                        image: entry.u2Image,
                        tilt: 2.2,
                        chinHeight: 12,
                        cornerRadius: 8
                    )
                }
                .padding(.horizontal, 4)
                .padding(.vertical, 2)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if let cap = relic.caption, !cap.isEmpty {
                Text(cap)
                    .font(.system(size: 12, weight: .medium, design: .serif))
                    .italic()
                    .foregroundColor(ShmandelColors.onBackground)
                    .lineLimit(1)
            } else {
                Text("Tap frames to view full keepsake")
                    .font(.system(size: 11))
                    .foregroundColor(ShmandelColors.onSurfaceMuted)
                    .lineLimit(1)
            }
        }
    }
}

private struct PolaroidLargeBody: View {
    let entry: ShmandelTimelineEntry
    let relic: WidgetRelicItem

    var body: some View {
        let idx = entry.relicIndex + 1
        let count = max(1, entry.relicCount)
        let codexURL = ShmandelWidgetURL.codex(relicId: relic.id)

        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                FilmStatusPill(
                    text: entry.relicCount > 1 ? "Polaroid · \(idx)/\(count)" : "Polaroid",
                    icon: "photo.on.rectangle.angled"
                )
                Spacer(minLength: 4)
                if let feedback = entry.actionFeedback {
                    ActionToastPill(text: feedback)
                } else {
                    Text(relic.dateLabel)
                        .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                        .foregroundColor(ShmandelColors.accent)
                }
                if entry.relicCount > 1 {
                    GlassControlButton(systemName: "chevron.left", intent: CycleRelicIntent(step: -1, target: "polaroid"), size: 24)
                    GlassControlButton(systemName: "chevron.right", intent: CycleRelicIntent(step: 1, target: "polaroid"), size: 24)
                }
                GlassControlButton(systemName: "arrow.clockwise", intent: RefreshShmandelWidgetIntent(), size: 24)
            }

            Link(destination: codexURL) {
                HStack(spacing: 12) {
                    PolaroidPrintCard(
                        image: entry.u1Image,
                        caption: relic.u1Caption,
                        dateStamp: relic.dateLabel,
                        tilt: -1.8,
                        chinHeight: 28,
                        cornerRadius: 10
                    )
                    PolaroidPrintCard(
                        image: entry.u2Image,
                        caption: relic.u2Caption,
                        tilt: 1.8,
                        chinHeight: 28,
                        cornerRadius: 10
                    )
                }
                .padding(.horizontal, 4)
                .padding(.vertical, 4)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if let cap = relic.caption, !cap.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "quote.opening")
                        .font(.system(size: 10))
                        .foregroundColor(ShmandelColors.accent)
                    Text(cap)
                        .font(.system(size: 13, weight: .medium, design: .serif))
                        .italic()
                        .foregroundColor(ShmandelColors.onBackground)
                        .lineLimit(2)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(ShmandelColors.surfaceVariant.opacity(0.65))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(Color.white.opacity(0.10), lineWidth: 0.75)
                        )
                )
            }

            HStack {
                Text("\(entry.snapshot.totalRelicCount) crystallized")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(ShmandelColors.onSurfaceMuted)
                Spacer()
                Link(destination: ShmandelWidgetURL.capture()) {
                    HStack(spacing: 5) {
                        Image(systemName: "camera.fill")
                            .font(.system(size: 10.5, weight: .bold))
                        Text("Snap New")
                            .font(.system(size: 11.5, weight: .bold))
                    }
                    .foregroundColor(ShmandelColors.onAccent)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6.5)
                    .background(Capsule().fill(ShmandelColors.accent))
                }
            }
        }
    }
}

private struct PolaroidEmptyBody: View {
    let family: WidgetFamily

    var body: some View {
        let compact = family == .systemSmall
        VStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(ShmandelColors.surfaceVariant.opacity(0.45))
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(ShmandelColors.accent.opacity(0.45), style: StrokeStyle(lineWidth: 1.1, dash: [5, 4]))
                VStack(spacing: 6) {
                    Image(systemName: "camera.aperture")
                        .font(.system(size: compact ? 22 : 28))
                        .foregroundColor(ShmandelColors.accent)
                    Text("Capture your first Relic")
                        .font(.system(size: compact ? 11.5 : 14, weight: .bold))
                        .foregroundColor(ShmandelColors.onBackground)
                        .multilineTextAlignment(.center)
                }
                .padding(10)
            }
        }
    }
}

struct ShmandelPolaroidWidget: Widget {
    let kind: String = "ShmandelPolaroidWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ShmandelTimelineProvider(target: "polaroid")) { entry in
            ShmandelPolaroidWidgetView(entry: entry)
        }
        .configurationDisplayName("Shmandel Polaroids")
        .description("Dedicated archival dual-frame Polaroid showcase with frame cycling.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}
