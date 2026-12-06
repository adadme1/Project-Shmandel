import SwiftUI

struct RedRoomBackdrop: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if reduceMotion {
            backdropContent(pulse: 0.16)
        } else {
            TimelineView(.animation(minimumInterval: 1.0 / 16.0)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                let phase = (t / 4.5).truncatingRemainder(dividingBy: 1.0) * 2.0 * .pi
                let pulse = 0.14 + 0.06 * sin(phase)
                backdropContent(pulse: pulse)
            }
        }
    }

    private func backdropContent(pulse: Double) -> some View {
        ZStack {
            ShmandelColors.spicyBackground

            Canvas { context, size in
                // Optical darkroom calibration dot grid
                let step: CGFloat = 20
                var y: CGFloat = 14
                let dotColor = ShmandelColors.spicyAccentGlow.opacity(0.11)
                while y < size.height {
                    var x: CGFloat = 14
                    while x < size.width {
                        context.fill(
                            Path(ellipseIn: CGRect(x: x - 0.75, y: y - 0.75, width: 1.5, height: 1.5)),
                            with: .color(dotColor)
                        )
                        x += step
                    }
                    y += step
                }

                // Overhead safelight bulb glow
                let c1 = CGPoint(x: size.width * 0.82, y: size.height * 0.14)
                let r1 = size.width * 0.65
                context.fill(
                    Path(ellipseIn: CGRect(x: c1.x - r1, y: c1.y - r1, width: r1 * 2, height: r1 * 2)),
                    with: .radialGradient(
                        Gradient(colors: [ShmandelColors.spicyAccent.opacity(pulse), .clear]),
                        center: c1,
                        startRadius: 0,
                        endRadius: r1
                    )
                )

                // Hairline calibration border
                let inset = CGRect(x: 10, y: 10, width: max(0, size.width - 20), height: max(0, size.height - 20))
                context.stroke(
                    Path(inset),
                    with: .color(ShmandelColors.spicyOutline.opacity(0.24)),
                    lineWidth: 1
                )
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

struct RedRoomVinesOverlay: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var intensity: Double = 1.0
    var animated: Bool = true

    var body: some View {
        if animated && !reduceMotion {
            TimelineView(.animation(minimumInterval: 1.0 / 16.0)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                let pulse = 0.72 + 0.28 * sin(t * 2.1)
                Canvas { context, size in
                    drawOpticalBrackets(in: &context, size: size, pulse: pulse)
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        } else {
            Canvas { context, size in
                drawOpticalBrackets(in: &context, size: size, pulse: 0.90)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    private func drawOpticalBrackets(in context: inout GraphicsContext, size: CGSize, pulse: Double) {
        let clamped = max(0.0, min(1.0, intensity))
        guard clamped > 0, size.width > 20, size.height > 20 else { return }

        context.opacity = clamped
        let w = size.width
        let h = size.height
        let m: CGFloat = 10
        let arm: CGFloat = min(22, min(w, h) * 0.16)
        let strokeColor = ShmandelColors.spicyOutline.opacity(0.90)
        let tickColor = ShmandelColors.spicyAccentGlow.opacity(0.55)

        var brackets = Path()
        // Top-left
        brackets.move(to: CGPoint(x: m, y: m + arm))
        brackets.addLine(to: CGPoint(x: m, y: m))
        brackets.addLine(to: CGPoint(x: m + arm, y: m))
        // Top-right
        brackets.move(to: CGPoint(x: w - m - arm, y: m))
        brackets.addLine(to: CGPoint(x: w - m, y: m))
        brackets.addLine(to: CGPoint(x: w - m, y: m + arm))
        // Bottom-left
        brackets.move(to: CGPoint(x: m, y: h - m - arm))
        brackets.addLine(to: CGPoint(x: m, y: h - m))
        brackets.addLine(to: CGPoint(x: m + arm, y: h - m))
        // Bottom-right
        brackets.move(to: CGPoint(x: w - m - arm, y: h - m))
        brackets.addLine(to: CGPoint(x: w - m, y: h - m))
        brackets.addLine(to: CGPoint(x: w - m, y: h - m - arm))

        context.stroke(brackets, with: .color(strokeColor), style: StrokeStyle(lineWidth: 2, lineCap: .square))

        // Optical registration ruler ticks at top center
        var ticks = Path()
        let midX = w * 0.5
        for i in -2...2 {
            let tx = midX + CGFloat(i) * 8
            let th: CGFloat = (i == 0) ? 7 : 4
            ticks.move(to: CGPoint(x: tx, y: m))
            ticks.addLine(to: CGPoint(x: tx, y: m + th))
        }
        context.stroke(ticks, with: .color(tickColor), lineWidth: 1.2)

        // Pulsing safelight corner dot
        let dotR: CGFloat = 3
        context.fill(
            Path(ellipseIn: CGRect(x: w - m - 8 - dotR, y: m + 8 - dotR, width: dotR * 2, height: dotR * 2)),
            with: .color(ShmandelColors.spicyAccentGlow.opacity(pulse))
        )
    }
}

struct RedRoomGlassCard<Content: View>: View {
    var cornerRadius: CGFloat = ShmandelRadius.card
    var tintAlpha: Double = 1.0
    var vineIntensity: Double = 0.85
    var animated: Bool = true
    @ViewBuilder let content: () -> Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content()
            .background(
                ZStack {
                    ShmandelColors.spicySurface
                    RedRoomVinesOverlay(intensity: vineIntensity, animated: animated)
                }
            )
            .clipShape(shape)
            .overlay(shape.stroke(ShmandelColors.spicyOutline, lineWidth: 2))
            .background(
                shape
                    .fill(ShmandelColors.spicyAccentDeep)
                    .offset(x: 4, y: 4)
            )
    }
}

struct RedRoomPrivacyVeil: View {
    var body: some View {
        ZStack {
            ShmandelColors.spicyBackground

            VStack(spacing: 0) {
                BauhausHazardStripe(primary: ShmandelColors.spicyAccent, secondary: ShmandelColors.spicyBackground, height: 14)
                Spacer()
                BauhausHazardStripe(primary: ShmandelColors.spicyAccent, secondary: ShmandelColors.spicyBackground, height: 14)
            }
            .ignoresSafeArea()

            VStack(spacing: 16) {
                ZStack {
                    Circle()
                        .fill(ShmandelColors.spicySurfaceElevated)
                        .frame(width: 82, height: 82)
                        .overlay(Circle().stroke(ShmandelColors.spicyOutline, lineWidth: 2.5))
                        .background(
                            Circle()
                                .fill(ShmandelColors.spicyAccentDeep)
                                .offset(x: 4, y: 4)
                        )
                    Image(systemName: "flame.fill")
                        .font(.system(size: 32, weight: .bold))
                        .foregroundColor(ShmandelColors.spicyAccentGlow)
                }
                .accessibilityHidden(true)

                Text("SAFELIGHT CHAMBER // SEALED")
                    .font(.system(.headline, design: .monospaced).weight(.black))
                    .tracking(1.6)
                    .foregroundColor(ShmandelColors.spicyOnAccent)

                Text("RETURN TO SHMANDEL TO EXPOSE")
                    .font(ShmandelTypography.monoLabel)
                    .tracking(1.2)
                    .foregroundColor(ShmandelColors.spicyTextMuted)
            }
            .padding(28)
        }
        .ignoresSafeArea()
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Safelight chamber sealed. Return to Shmandel to view.")
    }
}
