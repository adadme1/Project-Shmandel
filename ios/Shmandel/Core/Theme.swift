import SwiftUI

enum ShmandelColors {
    // Bauhaus Archival Paper World (Default Light Mode)
    static let paper = Color(hex: 0xF4EFE6)
    static let paperCard = Color(hex: 0xFFFDF9)
    static let paperMuted = Color(hex: 0xE9E1D3)
    static let paperRaised = Color(hex: 0xDFD5C3)
    static let ink = Color(hex: 0x111111)
    static let inkMuted = Color(hex: 0x4F4B45)

    // Bauhaus Primary Palette (all text pairs >= 4.5:1)
    static let vermilion = Color(hex: 0xC92420)
    static let onVermilion = Color(hex: 0xFFFDF9)
    static let cobalt = Color(hex: 0x1546C8)
    static let onCobalt = Color(hex: 0xFFFDF9)
    static let ochre = Color(hex: 0xF0C020)
    static let onOchre = Color(hex: 0x111111)
    static let emerald = Color(hex: 0x147A4B)
    static let onEmerald = Color(hex: 0xFFFDF9)

    // Semantic Theme Tokens
    static let background = paper
    static let surface = paperCard
    static let surfaceVariant = paperMuted
    static let surfaceElevated = paperRaised
    static let onBackground = ink
    static let onSurfaceMuted = inkMuted
    static let outline = ink
    static let accent = vermilion
    static let onAccent = onVermilion
    static let success = emerald
    static let warning = ochre
    static let danger = vermilion

    // Safelight Chemical Darkroom (Red Room Mode - Dark Polarity Flip)
    static let spicyBackground = Color(hex: 0x090405)
    static let spicySurface = Color(hex: 0x16080B)
    static let spicySurfaceElevated = Color(hex: 0x290C12)
    static let spicyOutline = Color(hex: 0xFF3B4E)
    static let spicyAccent = Color(hex: 0xC8192E)
    static let spicyAccentDeep = Color(hex: 0x6E0A16)
    static let spicyAccentGlow = Color(hex: 0xFF6B78)
    static let spicyOnAccent = Color(hex: 0xFFF5F6)
    static let spicyTextMuted = Color(hex: 0xD9A7AD)
    static let spicyVineDark = Color(hex: 0x470817)
    static let spicyVineMid = Color(hex: 0xC8192E)
    static let spicyVineTip = Color(hex: 0xFF6B78)
}

enum ShmandelTypography {
    static let masthead: Font = .system(.largeTitle, design: .default).weight(.black)
    static let headline: Font = .system(.title3, design: .default).weight(.heavy)
    static let cardTitle: Font = .system(.headline, design: .default).weight(.bold)
    static let body: Font = .system(.subheadline, design: .default).weight(.medium)
    static let quote: Font = .system(.subheadline, design: .serif).italic()
    static let quoteLarge: Font = .system(.body, design: .serif).italic()
    static let monoLabel: Font = .system(.caption2, design: .monospaced).weight(.bold)
    static let monoValue: Font = .system(.caption, design: .monospaced).weight(.bold)
    static let keycap: Font = .system(.footnote, design: .monospaced).weight(.bold)
}

enum ShmandelSpacing {
    static let xs: CGFloat = 4
    static let sm: CGFloat = 8
    static let md: CGFloat = 16
    static let lg: CGFloat = 24
    static let minTouchTarget: CGFloat = 44
}

enum ShmandelRadius {
    static let card: CGFloat = 4
    static let inner: CGFloat = 3
    static let stamp: CGFloat = 2
}

enum ShmandelMotion {
    static let mechanicalSnap = Animation.easeOut(duration: 0.07)
    static let crisp = Animation.easeOut(duration: 0.14)
}

extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }
}

struct BauhausPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var pressOffset: CGFloat = 2

    func makeBody(configuration: Configuration) -> some View {
        let shift = (configuration.isPressed && !reduceMotion) ? pressOffset : 0
        configuration.label
            .offset(x: shift, y: shift)
            .opacity(configuration.isPressed ? 0.92 : 1.0)
            .animation(reduceMotion ? nil : ShmandelMotion.mechanicalSnap, value: configuration.isPressed)
    }
}

struct BauhausPaperBackdrop: View {
    var body: some View {
        ZStack {
            ShmandelColors.paper

            Canvas { context, size in
                let step: CGFloat = 18
                var y: CGFloat = 12
                let dotColor = ShmandelColors.ink.opacity(0.085)
                while y < size.height {
                    var x: CGFloat = 12
                    while x < size.width {
                        context.fill(
                            Path(ellipseIn: CGRect(x: x - 0.75, y: y - 0.75, width: 1.5, height: 1.5)),
                            with: .color(dotColor)
                        )
                        x += step
                    }
                    y += step
                }

                // Subtle architectural print registration lines near top/bottom margins
                var topRule = Path()
                topRule.move(to: CGPoint(x: 16, y: 6))
                topRule.addLine(to: CGPoint(x: size.width - 16, y: 6))
                context.stroke(topRule, with: .color(ShmandelColors.ink.opacity(0.06)), lineWidth: 1)
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

struct LiquidBackdrop: View {
    var body: some View {
        BauhausPaperBackdrop()
    }
}

struct BauhausCard<Content: View>: View {
    var cornerRadius: CGFloat = ShmandelRadius.card
    var fill: Color = ShmandelColors.paperCard
    var borderColor: Color = ShmandelColors.ink
    var borderWidth: CGFloat = 2
    var shadowColor: Color = ShmandelColors.ink
    var shadowOffset: CGFloat = 4
    @ViewBuilder let content: () -> Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content()
            .background(fill)
            .clipShape(shape)
            .overlay(shape.stroke(borderColor, lineWidth: borderWidth))
            .background(
                shape
                    .fill(shadowColor)
                    .offset(x: shadowOffset, y: shadowOffset)
            )
    }
}

struct LiquidGlassCard<Content: View>: View {
    var cornerRadius: CGFloat = ShmandelRadius.card
    var tintAlpha: Double = 1.0
    var highlighted: Bool = false
    @ViewBuilder let content: () -> Content

    var body: some View {
        BauhausCard(
            cornerRadius: cornerRadius,
            fill: ShmandelColors.paperCard,
            borderColor: highlighted ? ShmandelColors.vermilion : ShmandelColors.ink,
            borderWidth: 2,
            shadowColor: ShmandelColors.ink,
            shadowOffset: 4,
            content: content
        )
    }
}

struct AccentPillButton: View {
    let title: String
    var icon: String? = nil
    var disabled: Bool = false
    var fillColor: Color = ShmandelColors.vermilion
    var textColor: Color = ShmandelColors.onVermilion
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 13, weight: .bold))
                        .accessibilityHidden(true)
                }
                Text(title.uppercased())
                    .font(ShmandelTypography.keycap)
                    .tracking(0.6)
                    .lineLimit(1)
            }
            .foregroundColor(textColor.opacity(disabled ? 0.65 : 1.0))
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(fillColor.opacity(disabled ? 0.45 : 1.0))
            .clipShape(RoundedRectangle(cornerRadius: ShmandelRadius.inner, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: ShmandelRadius.inner, style: .continuous)
                    .stroke(ShmandelColors.ink, lineWidth: 2)
            )
            .background(
                RoundedRectangle(cornerRadius: ShmandelRadius.inner, style: .continuous)
                    .fill(ShmandelColors.ink.opacity(disabled ? 0.35 : 1.0))
                    .offset(x: disabled ? 2 : 4, y: disabled ? 2 : 4)
            )
        }
        .buttonStyle(BauhausPressStyle())
        .disabled(disabled)
    }
}

struct GlassPillButton: View {
    let title: String
    var icon: String? = nil
    var disabled: Bool = false
    var fillColor: Color = ShmandelColors.paperCard
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(ShmandelColors.ink.opacity(disabled ? 0.45 : 1.0))
                        .accessibilityHidden(true)
                }
                Text(title.uppercased())
                    .font(ShmandelTypography.keycap)
                    .tracking(0.5)
                    .lineLimit(1)
            }
            .foregroundColor(ShmandelColors.ink.opacity(disabled ? 0.45 : 1.0))
            .padding(.horizontal, 14)
            .frame(minHeight: ShmandelSpacing.minTouchTarget)
            .background(fillColor)
            .clipShape(RoundedRectangle(cornerRadius: ShmandelRadius.inner, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: ShmandelRadius.inner, style: .continuous)
                    .stroke(ShmandelColors.ink, lineWidth: 2)
            )
            .background(
                RoundedRectangle(cornerRadius: ShmandelRadius.inner, style: .continuous)
                    .fill(ShmandelColors.ink.opacity(disabled ? 0.3 : 1.0))
                    .offset(x: 3, y: 3)
            )
        }
        .buttonStyle(BauhausPressStyle(pressOffset: 2))
        .disabled(disabled)
    }
}

struct BauhausIconKeycap: View {
    let systemName: String
    let accessibilityLabel: String
    var fillColor: Color = ShmandelColors.paperCard
    var iconColor: Color = ShmandelColors.ink
    var borderColor: Color = ShmandelColors.ink
    var disabled: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(iconColor.opacity(disabled ? 0.45 : 1.0))
                .frame(width: ShmandelSpacing.minTouchTarget, height: ShmandelSpacing.minTouchTarget)
                .background(fillColor)
                .clipShape(RoundedRectangle(cornerRadius: ShmandelRadius.stamp, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: ShmandelRadius.stamp, style: .continuous)
                        .stroke(borderColor, lineWidth: 2)
                )
                .background(
                    RoundedRectangle(cornerRadius: ShmandelRadius.stamp, style: .continuous)
                        .fill(borderColor)
                        .offset(x: 3, y: 3)
                )
        }
        .buttonStyle(BauhausPressStyle(pressOffset: 2))
        .disabled(disabled)
        .accessibilityLabel(accessibilityLabel)
    }
}

struct BauhausStampBadge: View {
    let text: String
    var icon: String? = nil
    var foreground: Color = ShmandelColors.onVermilion
    var background: Color = ShmandelColors.vermilion
    var borderColor: Color = ShmandelColors.ink

    var body: some View {
        HStack(spacing: 5) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .bold))
                    .accessibilityHidden(true)
            }
            Text(text.uppercased())
                .font(ShmandelTypography.monoLabel)
                .tracking(0.8)
                .lineLimit(1)
        }
        .foregroundColor(foreground)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(background)
        .clipShape(RoundedRectangle(cornerRadius: ShmandelRadius.stamp, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: ShmandelRadius.stamp, style: .continuous)
                .stroke(borderColor, lineWidth: 1.5)
        )
    }
}

struct BauhausHazardStripe: View {
    var primary: Color = ShmandelColors.ochre
    var secondary: Color = ShmandelColors.ink
    var height: CGFloat = 8

    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(primary))
            let stripeWidth: CGFloat = 10
            var x: CGFloat = -size.height
            while x < size.width + size.height {
                var stripe = Path()
                stripe.move(to: CGPoint(x: x, y: size.height))
                stripe.addLine(to: CGPoint(x: x + stripeWidth * 0.55, y: size.height))
                stripe.addLine(to: CGPoint(x: x + size.height + stripeWidth * 0.55, y: 0))
                stripe.addLine(to: CGPoint(x: x + size.height, y: 0))
                stripe.closeSubpath()
                context.fill(stripe, with: .color(secondary))
                x += stripeWidth * 1.25
            }
        }
        .frame(height: height)
        .clipped()
        .accessibilityHidden(true)
    }
}

struct FilmSprocketRail: View {
    var background: Color = ShmandelColors.ink
    var holeColor: Color = ShmandelColors.paper

    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(background))
            let holeW: CGFloat = 8
            let holeH: CGFloat = 6
            let spacing: CGFloat = 16
            var x: CGFloat = 8
            let y = (size.height - holeH) * 0.5
            while x + holeW < size.width {
                let rect = CGRect(x: x, y: y, width: holeW, height: holeH)
                context.fill(
                    Path(roundedRect: rect, cornerRadius: 1.5),
                    with: .color(holeColor)
                )
                x += spacing
            }
        }
        .frame(height: 12)
        .accessibilityHidden(true)
    }
}

struct BauhausRule: View {
    var color: Color = ShmandelColors.ink
    var thickness: CGFloat = 2

    var body: some View {
        Rectangle()
            .fill(color)
            .frame(height: thickness)
            .accessibilityHidden(true)
    }
}

struct BauhausTriadMark: View {
    var body: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(ShmandelColors.vermilion)
                .frame(width: 12, height: 12)
                .overlay(Circle().stroke(ShmandelColors.ink, lineWidth: 1.5))
            Rectangle()
                .fill(ShmandelColors.cobalt)
                .frame(width: 12, height: 12)
                .overlay(Rectangle().stroke(ShmandelColors.ink, lineWidth: 1.5))
            TriangleMark()
                .fill(ShmandelColors.ochre)
                .frame(width: 13, height: 12)
                .overlay(TriangleMark().stroke(ShmandelColors.ink, lineWidth: 1.5))
        }
        .accessibilityHidden(true)
    }
}

private struct TriangleMark: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.midX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}
