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
                PolaroidEmptyBody(entry: entry, family: family)
            }
        }
        .padding(family == .systemSmall ? 10 : 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .widgetLiquidBackground(redRoom: entry.selectedRelic?.isSpicy == true)
        .widgetURL(entry.selectedRelic != nil ? codexURL : ShmandelWidgetURL.capture(source: "camera"))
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
        let isUnseen = !ShmandelShared.isRelicSeen(relic.id)
        let isSpicy = relic.isSpicy

        ZStack(alignment: .topLeading) {
            VStack(spacing: 0) {
                ZStack {
                    Group {
                        if frameMode == 1 {
                            croppedPhoto(entry.u1Image, isSpicy: isSpicy)
                        } else if frameMode == 2 {
                            croppedPhoto(entry.u2Image, isSpicy: isSpicy)
                        } else {
                            HStack(spacing: 2.5) {
                                croppedPhoto(entry.u1Image, isSpicy: isSpicy)
                                croppedPhoto(entry.u2Image, isSpicy: isSpicy)
                            }
                        }
                    }

                    if isSpicy {
                        Color(hex: 0x120308).opacity(0.55)
                        VStack(spacing: 3) {
                            Image(systemName: "flame.fill")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(ShmandelColors.spicyAccentGlow)
                            Text("RED ROOM")
                                .font(.system(size: 9, weight: .black))
                                .tracking(1.1)
                                .foregroundColor(ShmandelColors.spicyOnAccent)
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .stroke(
                            isSpicy ? ShmandelColors.spicyOutline.opacity(0.75) : Color.black.opacity(0.14),
                            lineWidth: 0.5
                        )
                )
                .padding(.top, 5)
                .padding(.horizontal, 5)

                HStack(spacing: 4) {
                    Text(isSpicy ? "After Dark · Tap to unveil" : (activeCaption ?? "Dual Keepsake"))
                        .font(.system(size: 9.5, weight: .medium, design: .serif))
                        .italic()
                        .foregroundColor(isSpicy ? ShmandelColors.spicyAccentGlow : ShmandelColors.satinPaperInk)
                        .lineLimit(1)
                    Spacer(minLength: 2)
                    Text(relic.dateLabel)
                        .font(.system(size: 7.5, weight: .bold, design: .monospaced))
                        .foregroundColor(isSpicy ? ShmandelColors.spicyTextMuted : ShmandelColors.satinPaperMuted)
                }
                .padding(.horizontal, 6.5)
                .frame(height: 21)
            }
            .background(
                LinearGradient(
                    colors: isSpicy
                        ? [ShmandelColors.spicySurfaceElevated, ShmandelColors.spicySurface]
                        : [ShmandelColors.satinPaper, Color(hex: 0xF7DCE4)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(
                        isSpicy ? ShmandelColors.spicyAccent.opacity(0.60) : ShmandelColors.champagneRose.opacity(0.75),
                        lineWidth: 0.7
                    )
            )
            .shadow(color: Color.black.opacity(0.45), radius: 8, x: 0, y: 4)

            HStack(spacing: 4) {
                if isUnseen {
                    Text("NEW")
                        .font(.system(size: 8, weight: .black))
                        .foregroundColor(isSpicy ? ShmandelColors.spicyOnAccent : ShmandelColors.onAccent)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(isSpicy ? ShmandelColors.spicyAccent : ShmandelColors.accent))
                }
                Spacer()
                if isUnseen {
                    Button(intent: MarkWidgetItemSeenIntent(kind: "relic", itemId: relic.id)) {
                        Image(systemName: "checkmark")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundColor(ShmandelColors.onAccent)
                            .frame(width: 21, height: 21)
                            .background(Circle().fill(ShmandelColors.accent))
                    }
                    .buttonStyle(.plain)
                }
                Button(intent: TogglePolaroidFrameModeIntent()) {
                    Image(systemName: modeIcon)
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundColor(ShmandelColors.accent)
                        .frame(width: 21, height: 21)
                        .background(
                            Circle()
                                .fill(ShmandelColors.background.opacity(0.84))
                                .overlay(Circle().stroke(ShmandelColors.accent.opacity(0.45), lineWidth: 0.75))
                        )
                }
                .buttonStyle(.plain)

                if entry.relicCount > 1 {
                    Button(intent: CycleRelicIntent(step: 1, target: "polaroid")) {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundColor(ShmandelColors.onBackground)
                            .frame(width: 21, height: 21)
                            .background(
                                Circle()
                                    .fill(ShmandelColors.background.opacity(0.84))
                                    .overlay(Circle().stroke(Color.white.opacity(0.25), lineWidth: 0.75))
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(8)
        }
    }

    private func croppedPhoto(_ image: UIImage?, isSpicy: Bool) -> some View {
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
                        Image(systemName: isSpicy ? "flame.fill" : "photo")
                            .font(.system(size: 14))
                            .foregroundColor(
                                isSpicy
                                    ? ShmandelColors.spicyAccentGlow.opacity(0.7)
                                    : ShmandelColors.onSurfaceMuted.opacity(0.7)
                            )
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
        let isUnseen = !ShmandelShared.isRelicSeen(relic.id)
        let isSpicy = relic.isSpicy

        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                FilmStatusPill(
                    text: isSpicy
                        ? (isUnseen ? "RED ROOM · NEW" : "RED ROOM")
                        : (isUnseen ? "NEW · Polaroid" : (entry.relicCount > 1 ? "Polaroid \(idx)/\(count)" : "Polaroid")),
                    icon: isSpicy ? "flame.fill" : (isUnseen ? "sparkles" : "photo.on.rectangle"),
                    highlighted: isUnseen || isSpicy,
                    redRoom: isSpicy
                )
                Spacer(minLength: 4)
                if let feedback = entry.actionFeedback {
                    ActionToastPill(text: feedback)
                } else {
                    Text(relic.dateLabel)
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .foregroundColor((isSpicy ? ShmandelColors.spicyAccentGlow : ShmandelColors.accent).opacity(0.9))
                }
                if isUnseen {
                    GlassControlButton(
                        systemName: "checkmark",
                        intent: MarkWidgetItemSeenIntent(kind: "relic", itemId: relic.id),
                        size: 21,
                        accent: true
                    )
                }
                if entry.relicCount > 1 {
                    GlassControlButton(systemName: "chevron.left", intent: CycleRelicIntent(step: -1, target: "polaroid"), size: 21)
                    GlassControlButton(systemName: "chevron.right", intent: CycleRelicIntent(step: 1, target: "polaroid"), size: 21)
                }
                GlassControlButton(systemName: "arrow.clockwise", intent: RefreshShmandelWidgetIntent(), size: 21)
            }

            HStack(spacing: 8) {
                Link(destination: codexURL) {
                    HStack(spacing: 8) {
                        PolaroidPrintCard(image: entry.u1Image, tilt: -2.0, chinHeight: 11, cornerRadius: 8, isSpicy: isSpicy)
                        PolaroidPrintCard(image: entry.u2Image, tilt: 2.0, chinHeight: 11, cornerRadius: 8, isSpicy: isSpicy)
                    }
                    .padding(.horizontal, 2)
                    .padding(.vertical, 2)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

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
            .frame(maxHeight: .infinity)

            if isSpicy {
                Text("Velvet Relic · Hold in app")
                    .font(.system(size: 11.5, weight: .medium, design: .serif))
                    .italic()
                    .foregroundColor(ShmandelColors.spicyAccentGlow)
                    .lineLimit(1)
            } else if let cap = relic.caption, !cap.isEmpty {
                Text(cap)
                    .font(.system(size: 11.5, weight: .medium, design: .serif))
                    .italic()
                    .foregroundColor(ShmandelColors.onBackground)
                    .lineLimit(1)
            } else {
                Text("Tap frames to open in Codex")
                    .font(.system(size: 10.5))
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
        let isUnseen = !ShmandelShared.isRelicSeen(relic.id)
        let isSpicy = relic.isSpicy

        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 5) {
                FilmStatusPill(
                    text: isSpicy
                        ? (isUnseen ? "RED ROOM · NEW" : "RED ROOM")
                        : (isUnseen ? "NEW · Polaroid" : (entry.relicCount > 1 ? "Polaroid \(idx)/\(count)" : "Polaroid")),
                    icon: isSpicy ? "flame.fill" : (isUnseen ? "sparkles" : "photo.on.rectangle.angled"),
                    highlighted: isUnseen || isSpicy,
                    redRoom: isSpicy
                )
                Spacer(minLength: 4)
                if let feedback = entry.actionFeedback {
                    ActionToastPill(text: feedback)
                } else {
                    Text(relic.dateLabel)
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundColor(isSpicy ? ShmandelColors.spicyAccentGlow : ShmandelColors.accent)
                }
                if isUnseen {
                    GlassControlButton(
                        systemName: "checkmark",
                        intent: MarkWidgetItemSeenIntent(kind: "relic", itemId: relic.id),
                        size: 23,
                        accent: true
                    )
                }
                if entry.relicCount > 1 {
                    GlassControlButton(systemName: "chevron.left", intent: CycleRelicIntent(step: -1, target: "polaroid"), size: 23)
                    GlassControlButton(systemName: "chevron.right", intent: CycleRelicIntent(step: 1, target: "polaroid"), size: 23)
                }
                GlassControlButton(systemName: "arrow.clockwise", intent: RefreshShmandelWidgetIntent(), size: 23)
            }

            Link(destination: codexURL) {
                HStack(spacing: 12) {
                    PolaroidPrintCard(
                        image: entry.u1Image,
                        caption: isSpicy ? nil : relic.u1Caption,
                        dateStamp: relic.dateLabel,
                        tilt: -1.8,
                        chinHeight: 26,
                        cornerRadius: 10,
                        isSpicy: isSpicy
                    )
                    PolaroidPrintCard(
                        image: entry.u2Image,
                        caption: isSpicy ? nil : relic.u2Caption,
                        tilt: 1.8,
                        chinHeight: 26,
                        cornerRadius: 10,
                        isSpicy: isSpicy
                    )
                }
                .padding(.horizontal, 4)
                .padding(.vertical, 4)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if isSpicy {
                HStack(spacing: 8) {
                    Image(systemName: "flame.fill")
                        .font(.system(size: 11))
                        .foregroundColor(ShmandelColors.spicyAccentGlow)
                    Text("Velvet Relic · Hold in app")
                        .font(.system(size: 12.5, weight: .medium, design: .serif))
                        .italic()
                        .foregroundColor(ShmandelColors.spicyOnAccent)
                        .lineLimit(1)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6.5)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(ShmandelColors.spicySurfaceElevated.opacity(0.75))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(ShmandelColors.spicyOutline.opacity(0.7), lineWidth: 0.75)
                        )
                )
            } else if let cap = relic.caption, !cap.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "quote.opening")
                        .font(.system(size: 10))
                        .foregroundColor(ShmandelColors.accent)
                    Text(cap)
                        .font(.system(size: 12.5, weight: .medium, design: .serif))
                        .italic()
                        .foregroundColor(ShmandelColors.onBackground)
                        .lineLimit(2)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6.5)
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

            HStack(spacing: 8) {
                Text("\(entry.snapshot.totalRelicCount) crystallized")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(ShmandelColors.onSurfaceMuted)
                Spacer()
                Link(destination: ShmandelWidgetURL.capture(source: "library")) {
                    SecondaryGlassPill(text: "Upload", icon: "photo.on.rectangle", compact: true)
                }
                Link(destination: ShmandelWidgetURL.capture(source: "camera")) {
                    HStack(spacing: 5) {
                        Image(systemName: "camera.fill")
                            .font(.system(size: 10.5, weight: .bold))
                        Text("Camera")
                            .font(.system(size: 11.5, weight: .bold))
                    }
                    .foregroundColor(isSpicy ? ShmandelColors.spicyOnAccent : ShmandelColors.onAccent)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6.5)
                    .background(Capsule().fill(isSpicy ? ShmandelColors.spicyAccent : ShmandelColors.accent))
                }
            }
        }
    }
}

private struct PolaroidEmptyBody: View {
    let entry: ShmandelTimelineEntry
    let family: WidgetFamily

    var body: some View {
        let compact = family == .systemSmall
        let isAuthError = (entry.syncError?.contains("401") == true || entry.syncError?.contains("403") == true)

        ZStack {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(ShmandelColors.surfaceVariant.opacity(0.45))
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(ShmandelColors.accent.opacity(0.45), style: StrokeStyle(lineWidth: 1.1, dash: [5, 4]))

            VStack(spacing: 8) {
                Image(systemName: isAuthError ? "key.fill" : "camera.aperture")
                    .font(.system(size: compact ? 22 : 26))
                    .foregroundColor(ShmandelColors.accent)
                Text(isAuthError ? "Long-press → Edit Widget & paste token" : "Capture your first Relic")
                    .font(.system(size: compact ? 11.5 : 13.5, weight: .bold))
                    .foregroundColor(ShmandelColors.onBackground)
                    .multilineTextAlignment(.center)

                if !compact && !isAuthError {
                    HStack(spacing: 8) {
                        Link(destination: ShmandelWidgetURL.capture(source: "camera")) {
                            SecondaryGlassPill(text: "Camera", icon: "camera.fill", compact: true)
                        }
                        Link(destination: ShmandelWidgetURL.capture(source: "library")) {
                            SecondaryGlassPill(text: "Upload", icon: "photo.on.rectangle", compact: true)
                        }
                    }
                }
            }
            .padding(12)
        }
    }
}

struct ShmandelPolaroidWidget: Widget {
    let kind: String = "ShmandelPolaroidWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: ShmandelWidgetConfigIntent.self,
            provider: ShmandelAppIntentProvider(target: "polaroid")
        ) { entry in
            ShmandelPolaroidWidgetView(entry: entry)
        }
        .configurationDisplayName("Shmandel Keepsakes")
        .description("Velvet Rouge dual-frame blush-satin keepsake showcase with direct camera capture.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
        .contentMarginsDisabled()
    }
}
