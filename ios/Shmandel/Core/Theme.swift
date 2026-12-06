import SwiftUI

enum ShmandelColors {
    static let background = Color(hex: 0x0C080A)
    static let surface = Color(hex: 0x1A1015)
    static let surfaceVariant = Color(hex: 0x29161F)
    static let surfaceElevated = Color(hex: 0x3C1D2B)
    static let onBackground = Color(hex: 0xFAF3EA)
    static let onSurfaceMuted = Color(hex: 0xC4B0B8)
    static let outline = Color(hex: 0x4A2736)
    static let accent = Color(hex: 0xE0B36A)
    static let onAccent = Color(hex: 0x170E07)

    static let spicyAccent = Color(hex: 0xE62E52)
    static let spicyAccentDeep = Color(hex: 0x8C102B)
    static let spicyAccentGlow = Color(hex: 0xFF5C7A)
    static let spicySurface = Color(hex: 0x1D070D)
    static let spicySurfaceElevated = Color(hex: 0x3A0C1A)
    static let spicyOutline = Color(hex: 0x6E1830)
    static let spicyOnAccent = Color(hex: 0xFFF5F7)
    static let spicyVineDark = Color(hex: 0x470817)
    static let spicyVineMid = Color(hex: 0xB8193B)
    static let spicyVineTip = Color(hex: 0xFF6B88)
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
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            let driftPhase = (t / 24.0).truncatingRemainder(dividingBy: 1.0) * 2.0 * .pi
            let flickerPhase = (t / 7.0).truncatingRemainder(dividingBy: 1.0) * 2.0 * .pi

            let zoom = 1.13 + 0.05 * sin(driftPhase)
            let panX = 14.0 * cos(driftPhase)
            let panY = 11.0 * sin(driftPhase * 0.5)
            let candlePulse = 0.14 + 0.06 * sin(flickerPhase)

            GeometryReader { geo in
                ZStack {
                    ShmandelColors.background

                    Image("bg_candlelight")
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .scaleEffect(zoom)
                        .offset(x: panX, y: panY)
                        .blur(radius: 10)
                        .clipped()

                    Canvas { context, size in
                        context.fill(
                            Path(CGRect(origin: .zero, size: size)),
                            with: .linearGradient(
                                Gradient(colors: [
                                    ShmandelColors.background.opacity(0.54),
                                    ShmandelColors.surfaceElevated.opacity(0.34),
                                    ShmandelColors.background.opacity(0.68)
                                ]),
                                startPoint: .zero,
                                endPoint: CGPoint(x: 0, y: size.height)
                            )
                        )

                        let c1 = CGPoint(
                            x: size.width * (0.78 + 0.08 * cos(flickerPhase)),
                            y: size.height * (0.20 + 0.05 * sin(driftPhase))
                        )
                        let r1 = size.width * 0.75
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
                            x: size.width * (0.22 + 0.08 * sin(driftPhase)),
                            y: size.height * (0.80 + 0.05 * cos(flickerPhase))
                        )
                        let r2 = size.width * 0.70
                        context.fill(
                            Path(ellipseIn: CGRect(x: c2.x - r2, y: c2.y - r2, width: r2 * 2, height: r2 * 2)),
                            with: .radialGradient(
                                Gradient(colors: [ShmandelColors.accent.opacity(candlePulse * 0.85), .clear]),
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
}

struct LiquidGlassCard<Content: View>: View {
    var cornerRadius: CGFloat = 24
    var tintAlpha: Double = 0.50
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
                                Color.white.opacity(highlighted ? 0.14 : 0.10),
                                Color.white.opacity(0.03),
                                .clear
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                }
            )
            .clipShape(shape)
            .overlay(
                shape.stroke(
                    LinearGradient(
                        colors: highlighted
                            ? [ShmandelColors.accent.opacity(0.65), Color.white.opacity(0.16), ShmandelColors.accent.opacity(0.28)]
                            : [Color.white.opacity(0.28), Color.white.opacity(0.05), Color.white.opacity(0.14)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
            )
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
                }
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
            }
            .foregroundColor(ShmandelColors.onAccent)
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
            .background(ShmandelColors.accent.opacity(disabled ? 0.4 : 1.0))
            .clipShape(Capsule())
        }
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
                        .font(.system(size: 13, weight: .medium))
                }
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
            }
            .foregroundColor(ShmandelColors.onBackground)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(ShmandelColors.surfaceVariant.opacity(0.85))
            .clipShape(Capsule())
            .overlay(Capsule().stroke(Color.white.opacity(0.18), lineWidth: 1))
        }
        .disabled(disabled)
    }
}
