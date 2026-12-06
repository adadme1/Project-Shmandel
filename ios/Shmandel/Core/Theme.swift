import SwiftUI

enum ShmandelColors {
    // Normal Mode — Velvet Mulberry & Blush Satin
    static let background = Color(hex: 0x1A0812)
    static let surface = Color(hex: 0x270D1B)
    static let surfaceVariant = Color(hex: 0x311223)
    static let surfaceElevated = Color(hex: 0x391529)
    static let onBackground = Color(hex: 0xFFF1F4)
    static let onSurfaceMuted = Color(hex: 0xE8B4C4)
    static let outline = Color(hex: 0x7A2E4D)

    static let accent = Color(hex: 0xC8144E)
    static let accentDeep = Color(hex: 0x8E0B38)
    static let accentGlow = Color(hex: 0xFF5C8D)
    static let champagneRose = Color(hex: 0xF6C6B8)
    static let onAccent = Color(hex: 0xFFFFFF)

    // Blush Satin Polaroid / Love-Note Paper
    static let satinPaper = Color(hex: 0xFFF2F5)
    static let satinPaperInk = Color(hex: 0x3B0D1E)
    static let satinPaperMuted = Color(hex: 0x7A324B)

    // Semantic Tokens
    static let success = Color(hex: 0x5EC99A)
    static let warning = Color(hex: 0xF4B07A)
    static let danger = Color(hex: 0xFF5C77)

    // Red Room (isSpicy) — Forbidden Scarlet & Obsidian Lace
    static let spicyAccent = Color(hex: 0xD40F3A)
    static let spicyAccentDeep = Color(hex: 0x820523)
    static let spicyAccentGlow = Color(hex: 0xFF4D79)
    static let spicySurface = Color(hex: 0x18030A)
    static let spicySurfaceElevated = Color(hex: 0x340816)
    static let spicyOutline = Color(hex: 0x991338)
    static let spicyOnAccent = Color(hex: 0xFFFFFF)
    static let spicyTextMuted = Color(hex: 0xF2A8BA)
    static let spicyVineDark = Color(hex: 0x4B0516)
    static let spicyVineMid = Color(hex: 0xBD0F3B)
    static let spicyVineTip = Color(hex: 0xFF6B93)
}

enum ShmandelTypography {
    static func scriptDisplay(_ size: CGFloat = 34) -> Font {
        .system(size: size, weight: .semibold, design: .serif).italic()
    }

    static func editorialHeader(_ size: CGFloat = 22) -> Font {
        .system(size: size, weight: .bold, design: .serif)
    }

    static func handwrittenCaption(_ size: CGFloat = 15) -> Font {
        .system(size: size, weight: .medium, design: .serif).italic()
    }

    static let silkEyebrow = Font.system(size: 10, weight: .semibold)
    static let body = Font.system(size: 15, weight: .regular)
    static let bodyMedium = Font.system(size: 14, weight: .medium)
    static let caption = Font.system(size: 12, weight: .medium)
    static let filmDate = Font.system(size: 10, weight: .semibold, design: .monospaced)
}

enum ShmandelSpacing {
    static let xs: CGFloat = 6
    static let sm: CGFloat = 10
    static let md: CGFloat = 16
    static let lg: CGFloat = 22
    static let xl: CGFloat = 28
}

enum ShmandelRadius {
    static let pill: CGFloat = 999
    static let polaroid: CGFloat = 18
    static let card: CGFloat = 26
    static let dock: CGFloat = 30
}

enum ShmandelMotion {
    static let tactile = Animation.spring(response: 0.34, dampingFraction: 0.78)
    static let velvetEase = Animation.easeInOut(duration: 0.28)
}

struct ShmandelPressStyle: ButtonStyle {
    var scale: CGFloat = 0.97

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1.0)
            .opacity(configuration.isPressed ? 0.90 : 1.0)
            .animation(.easeOut(duration: 0.16), value: configuration.isPressed)
    }
}

extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }
}

struct LiquidBackdrop: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if reduceMotion {
                backdropCanvas(drift: 0, flicker: 0)
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 24.0)) { timeline in
                    let t = timeline.date.timeIntervalSinceReferenceDate
                    let drift = (t / 22.0).truncatingRemainder(dividingBy: 1.0) * 2.0 * .pi
                    let flicker = (t / 8.0).truncatingRemainder(dividingBy: 1.0) * 2.0 * .pi
                    backdropCanvas(drift: drift, flicker: flicker)
                }
            }
        }
        .ignoresSafeArea()
    }

    @ViewBuilder
    private func backdropCanvas(drift: Double, flicker: Double) -> some View {
        let rosePulse = 0.22 + 0.05 * sin(flicker)
        let champagnePulse = 0.12 + 0.04 * cos(drift)

        ZStack {
            LinearGradient(
                colors: [
                    Color(hex: 0x280A19),
                    ShmandelColors.background,
                    Color(hex: 0x11040B)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            Canvas { context, size in
                let roseCenter = CGPoint(
                    x: size.width * (0.82 + 0.06 * cos(flicker)),
                    y: size.height * (0.16 + 0.04 * sin(drift))
                )
                let roseRadius = size.width * 0.85
                context.fill(
                    Path(ellipseIn: CGRect(
                        x: roseCenter.x - roseRadius,
                        y: roseCenter.y - roseRadius,
                        width: roseRadius * 2,
                        height: roseRadius * 2
                    )),
                    with: .radialGradient(
                        Gradient(colors: [
                            ShmandelColors.accent.opacity(rosePulse),
                            ShmandelColors.accentGlow.opacity(rosePulse * 0.35),
                            .clear
                        ]),
                        center: roseCenter,
                        startRadius: 0,
                        endRadius: roseRadius
                    )
                )

                let warmCenter = CGPoint(
                    x: size.width * (0.18 + 0.06 * sin(drift)),
                    y: size.height * (0.76 + 0.04 * cos(flicker))
                )
                let warmRadius = size.width * 0.78
                context.fill(
                    Path(ellipseIn: CGRect(
                        x: warmCenter.x - warmRadius,
                        y: warmCenter.y - warmRadius,
                        width: warmRadius * 2,
                        height: warmRadius * 2
                    )),
                    with: .radialGradient(
                        Gradient(colors: [
                            ShmandelColors.champagneRose.opacity(champagnePulse),
                            ShmandelColors.accentDeep.opacity(rosePulse * 0.45),
                            .clear
                        ]),
                        center: warmCenter,
                        startRadius: 0,
                        endRadius: warmRadius
                    )
                )

                // Diagonal silk sheen across crushed velvet
                var drape = Path()
                drape.move(to: CGPoint(x: -size.width * 0.1, y: size.height * 0.38))
                drape.addCurve(
                    to: CGPoint(x: size.width * 1.1, y: size.height * 0.62),
                    control1: CGPoint(x: size.width * 0.32, y: size.height * 0.24),
                    control2: CGPoint(x: size.width * 0.68, y: size.height * 0.72)
                )
                context.stroke(
                    drape,
                    with: .linearGradient(
                        Gradient(colors: [
                            .clear,
                            ShmandelColors.champagneRose.opacity(0.08),
                            ShmandelColors.accentGlow.opacity(0.06),
                            .clear
                        ]),
                        startPoint: CGPoint(x: 0, y: size.height * 0.3),
                        endPoint: CGPoint(x: size.width, y: size.height * 0.7)
                    ),
                    style: StrokeStyle(lineWidth: 110, lineCap: .round)
                )

                // Subtle boudoir arch framing hairline near top
                let inset: CGFloat = 18
                let archRect = CGRect(
                    x: inset,
                    y: inset,
                    width: max(0, size.width - inset * 2),
                    height: max(0, size.height - inset * 2)
                )
                context.stroke(
                    RoundedRectangle(cornerRadius: 34, style: .continuous).path(in: archRect),
                    with: .color(ShmandelColors.champagneRose.opacity(0.07)),
                    lineWidth: 0.75
                )
            }
        }
    }
}

struct LiquidGlassCard<Content: View>: View {
    var cornerRadius: CGFloat = ShmandelRadius.card
    var tintAlpha: Double = 0.84
    var highlighted: Bool = false
    @ViewBuilder let content: () -> Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let innerShape = RoundedRectangle(cornerRadius: max(8, cornerRadius - 4), style: .continuous)
        content()
            .background(
                ZStack {
                    shape.fill(ShmandelColors.surface.opacity(tintAlpha))
                    shape.fill(
                        LinearGradient(
                            colors: [
                                ShmandelColors.surfaceElevated.opacity(highlighted ? 0.82 : 0.45),
                                ShmandelColors.surface.opacity(0.28),
                                Color.black.opacity(0.18)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    if highlighted {
                        shape.fill(
                            RadialGradient(
                                colors: [
                                    ShmandelColors.accent.opacity(0.22),
                                    .clear
                                ],
                                center: .topTrailing,
                                startRadius: 8,
                                endRadius: 240
                            )
                        )
                    }
                }
            )
            .clipShape(shape)
            .overlay(
                innerShape
                    .stroke(
                        ShmandelColors.champagneRose.opacity(highlighted ? 0.16 : 0.08),
                        lineWidth: 0.6
                    )
                    .padding(4)
            )
            .overlay(
                shape.stroke(
                    LinearGradient(
                        colors: highlighted
                            ? [
                                ShmandelColors.champagneRose.opacity(0.65),
                                ShmandelColors.accentGlow.opacity(0.55),
                                ShmandelColors.outline.opacity(0.75)
                            ]
                            : [
                                ShmandelColors.champagneRose.opacity(0.32),
                                ShmandelColors.outline.opacity(0.58),
                                ShmandelColors.champagneRose.opacity(0.18)
                            ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: highlighted ? 1.2 : 0.9
                )
            )
            .shadow(color: Color.black.opacity(0.34), radius: 14, x: 0, y: 8)
    }
}

typealias SilkArchCard = LiquidGlassCard

struct SilkArchFrameOverlay: View {
    var cornerRadius: CGFloat = 24
    var tint: Color = ShmandelColors.champagneRose

    var body: some View {
        let outer = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let inner = RoundedRectangle(cornerRadius: max(8, cornerRadius - 5), style: .continuous)
        ZStack {
            outer.stroke(tint.opacity(0.26), lineWidth: 0.9)
            inner
                .stroke(tint.opacity(0.14), lineWidth: 0.6)
                .padding(5)
        }
        .allowsHitTesting(false)
    }
}

struct WaxSealBadge: View {
    let text: String
    var icon: String? = nil
    var spicy: Bool = false

    var body: some View {
        HStack(spacing: 6) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .bold))
            }
            Text(text)
                .font(.system(size: 10, weight: .bold))
                .tracking(0.8)
        }
        .foregroundColor(spicy ? ShmandelColors.spicyOnAccent : ShmandelColors.onAccent)
        .padding(.horizontal, 11)
        .padding(.vertical, 6)
        .background(
            Capsule()
                .fill(
                    LinearGradient(
                        colors: spicy
                            ? [ShmandelColors.spicyAccent, ShmandelColors.spicyAccentDeep]
                            : [ShmandelColors.accent, ShmandelColors.accentDeep],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay(
            Capsule()
                .stroke(
                    (spicy ? ShmandelColors.spicyAccentGlow : ShmandelColors.champagneRose).opacity(0.55),
                    lineWidth: 0.9
                )
        )
        .overlay(
            Capsule()
                .stroke(Color.white.opacity(0.16), lineWidth: 0.5)
                .padding(2)
        )
        .shadow(
            color: (spicy ? ShmandelColors.spicyAccent : ShmandelColors.accent).opacity(0.35),
            radius: 6,
            x: 0,
            y: 3
        )
    }
}

struct SatinPolaroidFrame<Media: View>: View {
    var caption: String?
    var dateText: String?
    var spotName: String?
    var badgeText: String?
    var isSpicy: Bool = false
    @ViewBuilder let media: () -> Media

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack(alignment: .topTrailing) {
                media()
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(
                                (isSpicy ? ShmandelColors.spicyOutline : ShmandelColors.satinPaperInk).opacity(0.18),
                                lineWidth: 0.8
                            )
                    )

                if let badgeText, !badgeText.isEmpty {
                    WaxSealBadge(
                        text: badgeText.uppercased(),
                        icon: isSpicy ? "flame.fill" : "heart.fill",
                        spicy: isSpicy
                    )
                    .padding(10)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                if let caption, !caption.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text("“\(caption)”")
                        .font(ShmandelTypography.handwrittenCaption(15))
                        .foregroundColor(isSpicy ? ShmandelColors.onBackground : ShmandelColors.satinPaperInk)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text(isSpicy ? "Kept after dark" : "Held in velvet")
                        .font(ShmandelTypography.handwrittenCaption(14))
                        .foregroundColor(isSpicy ? ShmandelColors.spicyTextMuted : ShmandelColors.satinPaperMuted)
                }

                HStack(spacing: 6) {
                    if let spotName, !spotName.isEmpty {
                        Image(systemName: "mappin.and.ellipse")
                            .font(.system(size: 10, weight: .semibold))
                        Text(spotName)
                            .font(.system(size: 11, weight: .semibold))
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    if let dateText, !dateText.isEmpty {
                        Text(dateText)
                            .font(ShmandelTypography.filmDate)
                    }
                }
                .foregroundColor(isSpicy ? ShmandelColors.spicyTextMuted : ShmandelColors.satinPaperMuted)
            }
            .padding(.horizontal, 4)
            .padding(.bottom, 2)
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: ShmandelRadius.polaroid, style: .continuous)
                .fill(isSpicy ? ShmandelColors.spicySurfaceElevated : ShmandelColors.satinPaper)
        )
        .overlay(
            RoundedRectangle(cornerRadius: ShmandelRadius.polaroid, style: .continuous)
                .stroke(
                    isSpicy ? ShmandelColors.spicyOutline.opacity(0.9) : ShmandelColors.champagneRose.opacity(0.65),
                    lineWidth: 1
                )
        )
        .shadow(
            color: (isSpicy ? ShmandelColors.spicyAccent : Color.black).opacity(isSpicy ? 0.28 : 0.40),
            radius: 14,
            x: 0,
            y: 8
        )
    }
}

struct SectionEyebrow: View {
    let text: String
    var icon: String? = nil
    var tint: Color = ShmandelColors.champagneRose

    var body: some View {
        HStack(spacing: 6) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .bold))
            }
            Text(text.uppercased())
                .font(ShmandelTypography.silkEyebrow)
                .tracking(1.6)
        }
        .foregroundColor(tint)
    }
}

struct StatusBadgePill: View {
    let text: String
    var icon: String? = nil
    var foreground: Color = ShmandelColors.champagneRose
    var background: Color = ShmandelColors.surfaceElevated
    var border: Color = ShmandelColors.outline

    var body: some View {
        HStack(spacing: 5) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .semibold))
            }
            Text(text)
                .font(.system(size: 11, weight: .semibold))
                .lineLimit(1)
        }
        .foregroundColor(foreground)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Capsule().fill(background))
        .overlay(Capsule().stroke(border.opacity(0.7), lineWidth: 0.8))
    }
}

struct ShmandelIconButton: View {
    let systemName: String
    var accessibilityLabel: String
    var accessibilityHint: String? = nil
    var tint: Color = ShmandelColors.champagneRose
    var background: Color = ShmandelColors.surfaceElevated.opacity(0.88)
    var border: Color = ShmandelColors.champagneRose.opacity(0.35)
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(tint)
                .frame(width: 44, height: 44)
                .background(Circle().fill(background))
                .overlay(Circle().stroke(border, lineWidth: 1))
                .contentShape(Circle())
        }
        .buttonStyle(ShmandelPressStyle())
        .accessibilityLabel(accessibilityLabel)
        .accessibilityHint(accessibilityHint ?? "")
    }
}

struct EditorialDivider: View {
    var tint: Color = ShmandelColors.champagneRose
    var symbol: String = "heart.fill"

    var body: some View {
        HStack(spacing: 10) {
            Rectangle()
                .fill(
                    LinearGradient(
                        colors: [.clear, tint.opacity(0.45)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .frame(height: 0.8)
            Image(systemName: symbol)
                .font(.system(size: 8, weight: .semibold))
                .foregroundColor(tint.opacity(0.85))
            Rectangle()
                .fill(
                    LinearGradient(
                        colors: [tint.opacity(0.45), .clear],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .frame(height: 0.8)
        }
    }
}

struct AccentPillButton: View {
    let title: String
    var icon: String? = nil
    var disabled: Bool = false
    var spicy: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 14, weight: .semibold))
                }
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                    .tracking(0.3)
            }
            .foregroundColor(spicy ? ShmandelColors.spicyOnAccent : ShmandelColors.onAccent)
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: spicy
                                ? [ShmandelColors.spicyAccent, ShmandelColors.spicyAccentDeep]
                                : [ShmandelColors.accent, ShmandelColors.accentDeep],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .opacity(disabled ? 0.42 : 1.0)
            )
            .overlay(
                Capsule()
                    .stroke(
                        (spicy ? ShmandelColors.spicyAccentGlow : ShmandelColors.champagneRose).opacity(disabled ? 0.18 : 0.48),
                        lineWidth: 1
                    )
            )
            .shadow(
                color: (spicy ? ShmandelColors.spicyAccent : ShmandelColors.accent).opacity(disabled ? 0.0 : 0.34),
                radius: 12,
                x: 0,
                y: 6
            )
        }
        .buttonStyle(ShmandelPressStyle())
        .disabled(disabled)
    }
}

struct GlassPillButton: View {
    let title: String
    var icon: String? = nil
    var disabled: Bool = false
    var foreground: Color = ShmandelColors.onBackground
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 13, weight: .semibold))
                }
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
            }
            .foregroundColor(foreground.opacity(disabled ? 0.5 : 1.0))
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(minHeight: 46)
            .background(
                Capsule()
                    .fill(ShmandelColors.surfaceElevated.opacity(0.90))
            )
            .overlay(
                Capsule()
                    .stroke(ShmandelColors.champagneRose.opacity(0.32), lineWidth: 1)
            )
        }
        .buttonStyle(ShmandelPressStyle())
        .disabled(disabled)
    }
}
