import SwiftUI

enum ShmandelColors {
    static let background = Color(hex: 0x090708)
    static let surface = Color(hex: 0x151013)
    static let surfaceVariant = Color(hex: 0x22181E)
    static let surfaceElevated = Color(hex: 0x2F2029)
    static let surfaceRaised = Color(hex: 0x3C2934)
    static let onBackground = Color(hex: 0xFAF3EA)
    static let onSurfaceMuted = Color(hex: 0xC7B8BF)
    static let outline = Color(hex: 0x4A2E3C)
    static let borderSubtle = Color.white.opacity(0.12)
    static let borderStrong = Color.white.opacity(0.24)
    static let accent = Color(hex: 0xE2B872)
    static let accentDeep = Color(hex: 0xC4944A)
    static let accentSoft = Color(hex: 0xE2B872, alpha: 0.16)
    static let onAccent = Color(hex: 0x160E07)
    static let success = Color(hex: 0x62C992)
    static let warning = Color(hex: 0xF2A65A)
    static let danger = Color(hex: 0xF06A72)

    static let spicyAccent = Color(hex: 0xCC1F47)
    static let spicyAccentDeep = Color(hex: 0x820D29)
    static let spicyAccentGlow = Color(hex: 0xFF7893)
    static let spicySurface = Color(hex: 0x18060C)
    static let spicySurfaceElevated = Color(hex: 0x310B17)
    static let spicyOutline = Color(hex: 0x721B33)
    static let spicyOnAccent = Color(hex: 0xFFF5F7)
    static let spicyVineDark = Color(hex: 0x470817)
    static let spicyVineMid = Color(hex: 0xB8193B)
    static let spicyVineTip = Color(hex: 0xFF7893)
}

enum ShmandelTypography {
    static let screenTitle: Font = .system(.largeTitle, design: .serif).weight(.bold)
    static let sectionTitle: Font = .system(.title3, design: .serif).weight(.semibold)
    static let cardTitle: Font = .system(.headline, design: .default).weight(.semibold)
    static let body: Font = .system(.subheadline, design: .default)
    static let editorialQuote: Font = .system(.subheadline, design: .serif).italic()
    static let eyebrow: Font = .system(.caption2, design: .default).weight(.bold)
    static let monoStamp: Font = .system(.caption2, design: .monospaced).weight(.semibold)
    static let pillLabel: Font = .system(.footnote, design: .default).weight(.semibold)
}

enum ShmandelSpacing {
    static let xs: CGFloat = 4
    static let sm: CGFloat = 8
    static let md: CGFloat = 16
    static let lg: CGFloat = 24
    static let xl: CGFloat = 32
    static let minTouchTarget: CGFloat = 44
}

enum ShmandelRadius {
    static let card: CGFloat = 24
    static let innerCard: CGFloat = 18
    static let field: CGFloat = 14
    static let pill: CGFloat = 999
}

enum ShmandelMotion {
    static let snappy = Animation.spring(response: 0.28, dampingFraction: 0.82)
    static let smooth = Animation.easeInOut(duration: 0.26)
    static let gentle = Animation.easeInOut(duration: 0.40)
}

extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }
}

struct ShmandelPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var scaleAmount: CGFloat = 0.97

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? scaleAmount : 1.0)
            .opacity(configuration.isPressed ? 0.88 : 1.0)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.11), value: configuration.isPressed)
    }
}

struct LiquidBackdrop: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if reduceMotion {
            backdropContent(driftPhase: 0.4, flickerPhase: 0.3)
        } else {
            TimelineView(.animation(minimumInterval: 1.0 / 24.0)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                let driftPhase = (t / 28.0).truncatingRemainder(dividingBy: 1.0) * 2.0 * .pi
                let flickerPhase = (t / 9.0).truncatingRemainder(dividingBy: 1.0) * 2.0 * .pi
                backdropContent(driftPhase: driftPhase, flickerPhase: flickerPhase)
            }
        }
    }

    private func backdropContent(driftPhase: Double, flickerPhase: Double) -> some View {
        let zoom = reduceMotion ? 1.12 : (1.12 + 0.03 * sin(driftPhase))
        let panX = reduceMotion ? 0.0 : (10.0 * cos(driftPhase))
        let panY = reduceMotion ? 0.0 : (8.0 * sin(driftPhase * 0.5))
        let candlePulse = 0.13 + 0.04 * sin(flickerPhase)

        return GeometryReader { geo in
            ZStack {
                ShmandelColors.background

                Image("bg_candlelight")
                    .resizable()
                    .scaledToFill()
                    .frame(width: geo.size.width, height: geo.size.height)
                    .scaleEffect(zoom)
                    .offset(x: panX, y: panY)
                    .blur(radius: 14)
                    .opacity(0.62)
                    .clipped()

                Canvas { context, size in
                    context.fill(
                        Path(CGRect(origin: .zero, size: size)),
                        with: .linearGradient(
                            Gradient(colors: [
                                ShmandelColors.background.opacity(0.68),
                                ShmandelColors.surfaceElevated.opacity(0.28),
                                ShmandelColors.background.opacity(0.84)
                            ]),
                            startPoint: .zero,
                            endPoint: CGPoint(x: 0, y: size.height)
                        )
                    )

                    let c1 = CGPoint(
                        x: size.width * (0.80 + 0.06 * cos(flickerPhase)),
                        y: size.height * (0.16 + 0.04 * sin(driftPhase))
                    )
                    let r1 = size.width * 0.72
                    context.fill(
                        Path(ellipseIn: CGRect(x: c1.x - r1, y: c1.y - r1, width: r1 * 2, height: r1 * 2)),
                        with: .radialGradient(
                            Gradient(colors: [ShmandelColors.accent.opacity(candlePulse), .clear]),
                            center: c1,
                            startRadius: 0,
                            endRadius: r1
                        )
                    )

                    let c2 = CGPoint(
                        x: size.width * (0.18 + 0.06 * sin(driftPhase)),
                        y: size.height * (0.84 + 0.04 * cos(flickerPhase))
                    )
                    let r2 = size.width * 0.68
                    context.fill(
                        Path(ellipseIn: CGRect(x: c2.x - r2, y: c2.y - r2, width: r2 * 2, height: r2 * 2)),
                        with: .radialGradient(
                            Gradient(colors: [ShmandelColors.surfaceElevated.opacity(0.45), .clear]),
                            center: c2,
                            startRadius: 0,
                            endRadius: r2
                        )
                    )
                }
            }
        }
        .ignoresSafeArea()
    }
}

struct LiquidGlassCard<Content: View>: View {
    var cornerRadius: CGFloat = ShmandelRadius.card
    var tintAlpha: Double = 0.68
    var highlighted: Bool = false
    @ViewBuilder let content: () -> Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content()
            .background(
                ZStack {
                    shape.fill(ShmandelColors.surface.opacity(tintAlpha))
                    shape.fill(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(highlighted ? 0.11 : 0.07),
                                Color.white.opacity(0.02),
                                Color.black.opacity(0.14)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                }
            )
            .clipShape(shape)
            .overlay(
                shape.stroke(
                    LinearGradient(
                        colors: highlighted
                            ? [ShmandelColors.accent.opacity(0.75), Color.white.opacity(0.18), ShmandelColors.accent.opacity(0.30)]
                            : [Color.white.opacity(0.24), Color.white.opacity(0.06), Color.white.opacity(0.12)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: highlighted ? 1.15 : 0.9
                )
            )
            .shadow(color: Color.black.opacity(highlighted ? 0.42 : 0.28), radius: highlighted ? 16 : 10, x: 0, y: 6)
    }
}

struct AccentPillButton: View {
    let title: String
    var icon: String? = nil
    var disabled: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 14, weight: .semibold))
                        .accessibilityHidden(true)
                }
                Text(title)
                    .font(ShmandelTypography.pillLabel)
                    .lineLimit(1)
            }
            .foregroundColor(ShmandelColors.onAccent.opacity(disabled ? 0.65 : 1.0))
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: ShmandelSpacing.minTouchTarget)
            .background(
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [
                                ShmandelColors.accent.opacity(disabled ? 0.38 : 1.0),
                                ShmandelColors.accentDeep.opacity(disabled ? 0.35 : 0.96)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .overlay(
                        Capsule()
                            .stroke(Color.white.opacity(disabled ? 0.08 : 0.30), lineWidth: 0.8)
                    )
            )
            .shadow(color: ShmandelColors.accent.opacity(disabled ? 0 : 0.22), radius: 10, x: 0, y: 4)
        }
        .buttonStyle(ShmandelPressStyle())
        .disabled(disabled)
    }
}

struct GlassPillButton: View {
    let title: String
    var icon: String? = nil
    var disabled: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(ShmandelColors.accent.opacity(disabled ? 0.45 : 1.0))
                        .accessibilityHidden(true)
                }
                Text(title)
                    .font(ShmandelTypography.pillLabel)
                    .lineLimit(1)
            }
            .foregroundColor(ShmandelColors.onBackground.opacity(disabled ? 0.48 : 1.0))
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(minHeight: ShmandelSpacing.minTouchTarget)
            .background(ShmandelColors.surfaceVariant.opacity(disabled ? 0.55 : 0.90))
            .clipShape(Capsule())
            .overlay(Capsule().stroke(Color.white.opacity(disabled ? 0.10 : 0.20), lineWidth: 0.9))
        }
        .buttonStyle(ShmandelPressStyle())
        .disabled(disabled)
    }
}

struct ShmandelIconButton: View {
    let systemName: String
    let accessibilityLabel: String
    var tint: Color = ShmandelColors.onBackground
    var backgroundColor: Color = ShmandelColors.surfaceVariant.opacity(0.86)
    var highlighted: Bool = false
    var disabled: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(tint.opacity(disabled ? 0.45 : 1.0))
                .frame(width: ShmandelSpacing.minTouchTarget, height: ShmandelSpacing.minTouchTarget)
                .background(
                    Circle()
                        .fill(backgroundColor)
                        .overlay(
                            Circle()
                                .stroke(
                                    highlighted ? ShmandelColors.accent.opacity(0.65) : Color.white.opacity(0.18),
                                    lineWidth: 0.9
                                )
                        )
                )
        }
        .buttonStyle(ShmandelPressStyle(scaleAmount: 0.94))
        .disabled(disabled)
        .accessibilityLabel(accessibilityLabel)
    }
}

struct SectionEyebrow: View {
    let title: String
    var icon: String? = nil
    var tint: Color = ShmandelColors.accent

    var body: some View {
        HStack(spacing: 6) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(tint)
                    .accessibilityHidden(true)
            }
            Text(title.uppercased())
                .font(ShmandelTypography.eyebrow)
                .tracking(1.3)
                .foregroundColor(tint)
        }
    }
}

struct StatusBadgePill: View {
    let text: String
    var icon: String? = nil
    var foreground: Color = ShmandelColors.accent
    var background: Color = ShmandelColors.accentSoft
    var border: Color = ShmandelColors.accent.opacity(0.42)

    var body: some View {
        HStack(spacing: 5) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .bold))
                    .accessibilityHidden(true)
            }
            Text(text)
                .font(.system(.caption2, design: .default).weight(.bold))
                .tracking(0.6)
                .lineLimit(1)
        }
        .foregroundColor(foreground)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(
            Capsule()
                .fill(background)
                .overlay(Capsule().stroke(border, lineWidth: 0.8))
        )
    }
}

struct EditorialDivider: View {
    var opacity: Double = 0.12

    var body: some View {
        Rectangle()
            .fill(Color.white.opacity(opacity))
            .frame(height: 0.75)
            .accessibilityHidden(true)
    }
}
