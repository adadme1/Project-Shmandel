import SwiftUI

enum ShmandelColors {
    static let background = Color(hex: 0x090711)
    static let surface = Color(hex: 0x151221)
    static let surfaceVariant = Color(hex: 0x1F1A30)
    static let surfaceElevated = Color(hex: 0x2B2342)
    static let onBackground = Color(hex: 0xF7F5FC)
    static let onSurfaceMuted = Color(hex: 0xA098B8)
    static let outline = Color(hex: 0x332A4D)
    static let accent = Color(hex: 0xB388FF)
    static let onAccent = Color(hex: 0x120826)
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
            let phaseA = (t / 12.0).truncatingRemainder(dividingBy: 1.0) * 2.0 * .pi
            let phaseB = (t / 16.5).truncatingRemainder(dividingBy: 1.0) * 2.0 * .pi
            let phaseC = (t / 21.0).truncatingRemainder(dividingBy: 1.0) * 2.0 * .pi

            Canvas { context, size in
                let w = size.width
                let h = size.height
                context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(ShmandelColors.background))

                let c1 = CGPoint(x: w * (0.76 + 0.16 * cos(phaseA)), y: h * (0.14 + 0.08 * sin(phaseA * 2)))
                let r1 = w * (0.86 + 0.10 * sin(phaseB))
                context.fill(
                    Path(ellipseIn: CGRect(x: c1.x - r1, y: c1.y - r1, width: r1 * 2, height: r1 * 2)),
                    with: .radialGradient(
                        Gradient(colors: [ShmandelColors.accent.opacity(0.34), ShmandelColors.accent.opacity(0.08), .clear]),
                        center: c1,
                        startRadius: 0,
                        endRadius: r1
                    )
                )

                let c2 = CGPoint(x: w * (0.18 + 0.18 * sin(phaseB)), y: h * (0.46 + 0.11 * cos(phaseB)))
                let r2 = w * (0.92 + 0.08 * cos(phaseA))
                context.fill(
                    Path(ellipseIn: CGRect(x: c2.x - r2, y: c2.y - r2, width: r2 * 2, height: r2 * 2)),
                    with: .radialGradient(
                        Gradient(colors: [ShmandelColors.accent.opacity(0.24), ShmandelColors.surfaceElevated.opacity(0.35), .clear]),
                        center: c2,
                        startRadius: 0,
                        endRadius: r2
                    )
                )

                let c3 = CGPoint(x: w * (0.68 + 0.20 * cos(phaseC)), y: h * (0.84 + 0.09 * sin(phaseC)))
                let r3 = w * (0.82 + 0.12 * sin(phaseA))
                context.fill(
                    Path(ellipseIn: CGRect(x: c3.x - r3, y: c3.y - r3, width: r3 * 2, height: r3 * 2)),
                    with: .radialGradient(
                        Gradient(colors: [ShmandelColors.accent.opacity(0.28), .clear]),
                        center: c3,
                        startRadius: 0,
                        endRadius: r3
                    )
                )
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
