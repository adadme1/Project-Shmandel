import SwiftUI

struct RedRoomBackdrop: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            let driftPhase = (t / 24.0).truncatingRemainder(dividingBy: 1.0) * 2.0 * .pi
            let flickerPhase = (t / 7.0).truncatingRemainder(dividingBy: 1.0) * 2.0 * .pi

            let zoom = 1.13 + 0.05 * sin(driftPhase)
            let panX = 14.0 * cos(driftPhase)
            let panY = 11.0 * sin(driftPhase * 0.5)
            let crimsonPulse = 0.16 + 0.07 * sin(flickerPhase)

            GeometryReader { geo in
                ZStack {
                    Color(hex: 0x090205)

                    Image("bg_redroom")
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
                                    ShmandelColors.spicySurface.opacity(0.56),
                                    ShmandelColors.spicySurfaceElevated.opacity(0.38),
                                    Color(hex: 0x090205).opacity(0.74)
                                ]),
                                startPoint: .zero,
                                endPoint: CGPoint(x: 0, y: size.height)
                            )
                        )

                        let c1 = CGPoint(
                            x: size.width * (0.78 + 0.08 * cos(flickerPhase)),
                            y: size.height * (0.20 + 0.05 * sin(driftPhase))
                        )
                        let r1 = size.width * 0.78
                        context.fill(
                            Path(ellipseIn: CGRect(x: c1.x - r1, y: c1.y - r1, width: r1 * 2, height: r1 * 2)),
                            with: .radialGradient(
                                Gradient(colors: [ShmandelColors.spicyAccent.opacity(crimsonPulse), .clear]),
                                center: c1,
                                startRadius: 0,
                                endRadius: r1
                            )
                        )

                        let c2 = CGPoint(
                            x: size.width * (0.22 + 0.08 * sin(driftPhase)),
                            y: size.height * (0.80 + 0.05 * cos(flickerPhase))
                        )
                        let r2 = size.width * 0.72
                        context.fill(
                            Path(ellipseIn: CGRect(x: c2.x - r2, y: c2.y - r2, width: r2 * 2, height: r2 * 2)),
                            with: .radialGradient(
                                Gradient(colors: [ShmandelColors.spicyAccentDeep.opacity(crimsonPulse * 1.15), .clear]),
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

struct RedRoomVinesOverlay: View {
    var intensity: Double = 1.0
    var animated: Bool = true

    var body: some View {
        if animated {
            TimelineView(.animation(minimumInterval: 1.0 / 24.0)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                let pulse = 0.86 + 0.14 * sin(t * 1.35)
                Canvas { context, size in
                    drawVines(in: &context, size: size, pulse: pulse)
                }
            }
            .allowsHitTesting(false)
        } else {
            Canvas { context, size in
                drawVines(in: &context, size: size, pulse: 1.0)
            }
            .allowsHitTesting(false)
        }
    }

    private func drawVines(in context: inout GraphicsContext, size: CGSize, pulse: Double) {
        let clampedIntensity = max(0.0, min(1.0, intensity))
        guard clampedIntensity > 0, size.width > 0, size.height > 0 else { return }

        context.opacity = clampedIntensity
        let w = size.width
        let h = size.height
        let cw = min(w * 0.34, 114.0)
        let ch = min(h * 0.28, 96.0)

        for flipX in [false, true] {
            drawLushTopCorner(in: &context, w: w, h: h, cw: cw, ch: ch, flipX: flipX, pulse: pulse)
            drawWhisperBottomCorner(in: &context, w: w, h: h, cw: cw * 0.50, ch: ch * 0.44, flipX: flipX, pulse: pulse)
        }
    }

    private func mapCorner(
        _ lx: CGFloat,
        _ ly: CGFloat,
        w: CGFloat,
        h: CGFloat,
        cw: CGFloat,
        ch: CGFloat,
        flipX: Bool,
        flipY: Bool
    ) -> CGPoint {
        let x = lx * cw
        let y = ly * ch
        return CGPoint(
            x: flipX ? (w - x) : x,
            y: flipY ? (h - y) : y
        )
    }

    private func drawLushTopCorner(
        in context: inout GraphicsContext,
        w: CGFloat,
        h: CGFloat,
        cw: CGFloat,
        ch: CGFloat,
        flipX: Bool,
        pulse: Double
    ) {
        func p(_ lx: CGFloat, _ ly: CGFloat) -> CGPoint {
            mapCorner(lx, ly, w: w, h: h, cw: cw, ch: ch, flipX: flipX, flipY: false)
        }

        // Upper sweeping velvet vine (root -> mid -> delicate curling tendril)
        let hRoot = p(0.00, 0.10)
        let hC1 = p(0.20, 0.02)
        let hC2 = p(0.42, 0.20)
        let hMid = p(0.64, 0.11)
        let hC3 = p(0.80, 0.04)
        let hC4 = p(0.95, 0.16)
        let hTip = p(0.92, 0.28)
        let hCurlC1 = p(0.90, 0.36)
        let hCurlC2 = p(0.80, 0.35)
        let hCurlEnd = p(0.82, 0.27)

        // Vertical outer-edge vine (hugs perimeter cleanly)
        let vRoot = p(0.08, 0.00)
        let vC1 = p(0.02, 0.22)
        let vC2 = p(0.18, 0.44)
        let vMid = p(0.10, 0.68)
        let vC3 = p(0.04, 0.84)
        let vC4 = p(0.15, 0.96)
        let vTip = p(0.24, 0.92)
        let vCurlC1 = p(0.30, 0.89)
        let vCurlC2 = p(0.28, 0.80)
        let vCurlEnd = p(0.22, 0.83)

        // Inner silk filigree flourish cradling the main rose
        let fP0 = p(0.04, 0.04)
        let fC1 = p(0.18, 0.12)
        let fC2 = p(0.22, 0.32)
        let fP1 = p(0.36, 0.30)

        var baseSeg = Path()
        baseSeg.move(to: hRoot)
        baseSeg.addCurve(to: hMid, control1: hC1, control2: hC2)
        baseSeg.move(to: vRoot)
        baseSeg.addCurve(to: vMid, control1: vC1, control2: vC2)

        var tipSeg = Path()
        tipSeg.move(to: hMid)
        tipSeg.addCurve(to: hTip, control1: hC3, control2: hC4)
        tipSeg.addCurve(to: hCurlEnd, control1: hCurlC1, control2: hCurlC2)
        tipSeg.move(to: vMid)
        tipSeg.addCurve(to: vTip, control1: vC3, control2: vC4)
        tipSeg.addCurve(to: vCurlEnd, control1: vCurlC1, control2: vCurlC2)
        tipSeg.move(to: fP0)
        tipSeg.addCurve(to: fP1, control1: fC1, control2: fC2)

        strokeTaperedStem(in: &context, base: baseSeg, tip: tipSeg, start: p(0, 0), end: p(1, 1), flipX: flipX, flipY: false, pulse: pulse, scale: 1.0)

        // Curved rose thorns along main stems
        drawCurvedThorn(in: &context, p0: hRoot, c1: hC1, c2: hC2, p3: hMid, t: 0.38, side: 1.0)
        drawCurvedThorn(in: &context, p0: hRoot, c1: hC1, c2: hC2, p3: hMid, t: 0.74, side: -1.0)
        drawCurvedThorn(in: &context, p0: vRoot, c1: vC1, c2: vC2, p3: vMid, t: 0.42, side: -1.0)
        drawCurvedThorn(in: &context, p0: vRoot, c1: vC1, c2: vC2, p3: vMid, t: 0.76, side: 1.0)

        // Graceful asymmetric velvet rose leaves flowing along stem direction
        let leaves: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
            (0.30, 0.11, 0.48, 1.05),
            (0.46, 0.14, -0.32, 0.88),
            (0.74, 0.10, 0.35, 0.76),
            (0.11, 0.32, 1.18, 1.02),
            (0.14, 0.52, 1.82, 0.86),
            (0.10, 0.74, 1.32, 0.72),
        ]
        for (lx, ly, baseAngle, scale) in leaves {
            let angle = flipX ? (.pi - baseAngle) : baseAngle
            drawVelvetLeaf(in: &context, at: p(lx, ly), angle: angle, scale: scale)
        }

        // Sculpted layered velvet roses (main corner rose + delicate tendril buds)
        drawSculptedRose(in: &context, at: p(0.23, 0.21), radius: 8.4, pulse: pulse, rotationSeed: flipX ? 1.1 : 0.3)
        drawSculptedRose(in: &context, at: p(0.64, 0.11), radius: 5.2, pulse: pulse, rotationSeed: flipX ? 2.4 : 1.7)
        drawSculptedRose(in: &context, at: p(0.10, 0.68), radius: 4.8, pulse: pulse, rotationSeed: flipX ? 0.6 : 2.9)
    }

    private func drawWhisperBottomCorner(
        in context: inout GraphicsContext,
        w: CGFloat,
        h: CGFloat,
        cw: CGFloat,
        ch: CGFloat,
        flipX: Bool,
        pulse: Double
    ) {
        func p(_ lx: CGFloat, _ ly: CGFloat) -> CGPoint {
            mapCorner(lx, ly, w: w, h: h, cw: cw, ch: ch, flipX: flipX, flipY: true)
        }

        // Subtle, ultra-delicate corner whisper curls hugged tight to the bottom corners (never crowds captions)
        var baseSeg = Path()
        baseSeg.move(to: p(0.00, 0.12))
        baseSeg.addCurve(to: p(0.58, 0.08), control1: p(0.18, 0.02), control2: p(0.40, 0.16))
        baseSeg.move(to: p(0.10, 0.00))
        baseSeg.addCurve(to: p(0.09, 0.60), control1: p(0.02, 0.20), control2: p(0.16, 0.42))

        var tipSeg = Path()
        tipSeg.move(to: p(0.58, 0.08))
        tipSeg.addCurve(to: p(0.86, 0.18), control1: p(0.74, 0.04), control2: p(0.88, 0.10))
        tipSeg.move(to: p(0.09, 0.60))
        tipSeg.addCurve(to: p(0.18, 0.84), control1: p(0.05, 0.74), control2: p(0.12, 0.86))

        strokeTaperedStem(in: &context, base: baseSeg, tip: tipSeg, start: p(0, 0), end: p(1, 1), flipX: flipX, flipY: true, pulse: pulse, scale: 0.72)

        let angle = flipX ? (.pi + 0.35) : -0.35
        drawVelvetLeaf(in: &context, at: p(0.32, 0.10), angle: angle, scale: 0.68)
        drawSculptedRose(in: &context, at: p(0.17, 0.16), radius: 4.6, pulse: pulse, rotationSeed: flipX ? 2.1 : 0.9)
    }

    private func strokeTaperedStem(
        in context: inout GraphicsContext,
        base: Path,
        tip: Path,
        start: CGPoint,
        end: CGPoint,
        flipX: Bool,
        flipY: Bool,
        pulse: Double,
        scale: CGFloat
    ) {
        let sx: CGFloat = (flipX ? -0.45 : 0.45) * scale
        let sy: CGFloat = (flipY ? -0.45 : 0.45) * scale
        let highlightGradient = Gradient(colors: [
            ShmandelColors.spicyVineMid.opacity(0.92),
            ShmandelColors.spicyAccentGlow.opacity(0.85),
            ShmandelColors.accent.opacity(0.52)
        ])

        // Soft ambient crimson aura
        context.stroke(
            base,
            with: .color(ShmandelColors.spicyAccent.opacity(0.18 * pulse)),
            style: StrokeStyle(lineWidth: 5.2 * scale, lineCap: .round, lineJoin: .round)
        )
        context.stroke(
            tip,
            with: .color(ShmandelColors.spicyAccent.opacity(0.13 * pulse)),
            style: StrokeStyle(lineWidth: 3.0 * scale, lineCap: .round, lineJoin: .round)
        )

        // Deep oxblood silk core (tapered from base to tip)
        context.stroke(
            base,
            with: .color(ShmandelColors.spicyVineDark.opacity(0.94)),
            style: StrokeStyle(lineWidth: 2.1 * scale, lineCap: .round, lineJoin: .round)
        )
        context.stroke(
            tip,
            with: .color(ShmandelColors.spicyVineDark.opacity(0.86)),
            style: StrokeStyle(lineWidth: 1.15 * scale, lineCap: .round, lineJoin: .round)
        )

        // Warm rose-crimson specular rim
        let shift = CGAffineTransform(translationX: sx, y: sy)
        context.stroke(
            base.applying(shift),
            with: .linearGradient(highlightGradient, startPoint: start, endPoint: end),
            style: StrokeStyle(lineWidth: 0.95 * scale, lineCap: .round, lineJoin: .round)
        )
        context.stroke(
            tip.applying(shift),
            with: .linearGradient(highlightGradient, startPoint: start, endPoint: end),
            style: StrokeStyle(lineWidth: 0.65 * scale, lineCap: .round, lineJoin: .round)
        )
    }

    private func cubicPointAndTangent(
        p0: CGPoint,
        c1: CGPoint,
        c2: CGPoint,
        p3: CGPoint,
        t: CGFloat
    ) -> (CGPoint, CGVector) {
        let u = 1.0 - t
        let uu = u * u
        let tt = t * t

        let x = uu * u * p0.x + 3 * uu * t * c1.x + 3 * u * tt * c2.x + tt * t * p3.x
        let y = uu * u * p0.y + 3 * uu * t * c1.y + 3 * u * tt * c2.y + tt * t * p3.y

        let dx = 3 * uu * (c1.x - p0.x) + 6 * u * t * (c2.x - c1.x) + 3 * tt * (p3.x - c2.x)
        let dy = 3 * uu * (c1.y - p0.y) + 6 * u * t * (c2.y - c1.y) + 3 * tt * (p3.y - c2.y)
        let len = max(0.0001, hypot(dx, dy))
        return (CGPoint(x: x, y: y), CGVector(dx: dx / len, dy: dy / len))
    }

    private func drawCurvedThorn(
        in context: inout GraphicsContext,
        p0: CGPoint,
        c1: CGPoint,
        c2: CGPoint,
        p3: CGPoint,
        t: CGFloat,
        side: CGFloat
    ) {
        let (pt, tangent) = cubicPointAndTangent(p0: p0, c1: c1, c2: c2, p3: p3, t: t)
        let normal = CGVector(dx: -tangent.dy * side, dy: tangent.dx * side)

        let baseBack = CGPoint(x: pt.x - tangent.dx * 2.4, y: pt.y - tangent.dy * 2.4)
        let baseFwd = CGPoint(x: pt.x + tangent.dx * 1.6, y: pt.y + tangent.dy * 1.6)
        let tip = CGPoint(
            x: pt.x + normal.dx * 4.6 - tangent.dx * 1.8,
            y: pt.y + normal.dy * 4.6 - tangent.dy * 1.8
        )
        let ctrlBack = CGPoint(
            x: pt.x + normal.dx * 1.4 - tangent.dx * 1.1,
            y: pt.y + normal.dy * 1.4 - tangent.dy * 1.1
        )
        let ctrlFwd = CGPoint(
            x: pt.x + normal.dx * 2.2 + tangent.dx * 0.4,
            y: pt.y + normal.dy * 2.2 + tangent.dy * 0.4
        )

        var thorn = Path()
        thorn.move(to: baseBack)
        thorn.addQuadCurve(to: tip, control: ctrlBack)
        thorn.addQuadCurve(to: baseFwd, control: ctrlFwd)
        thorn.closeSubpath()

        context.fill(thorn, with: .color(ShmandelColors.spicyVineDark.opacity(0.95)))
        context.stroke(
            thorn,
            with: .color(ShmandelColors.spicyVineMid.opacity(0.75)),
            style: StrokeStyle(lineWidth: 0.55, lineCap: .round, lineJoin: .round)
        )
    }

    private func drawVelvetLeaf(in context: inout GraphicsContext, at anchor: CGPoint, angle: CGFloat, scale: CGFloat) {
        let len: CGFloat = 11.5 * scale
        let wid: CGFloat = 3.9 * scale
        let cosT = cos(angle)
        let sinT = sin(angle)
        let tip = CGPoint(x: anchor.x + cosT * len, y: anchor.y + sinT * len)
        let mid1 = CGPoint(x: anchor.x + cosT * (len * 0.42), y: anchor.y + sinT * (len * 0.42))
        let mid2 = CGPoint(x: anchor.x + cosT * (len * 0.56), y: anchor.y + sinT * (len * 0.56))
        let ctrl1 = CGPoint(x: mid1.x - sinT * wid, y: mid1.y + cosT * wid)
        let ctrl2 = CGPoint(x: mid2.x + sinT * (wid * 0.82), y: mid2.y - cosT * (wid * 0.82))

        var leaf = Path()
        leaf.move(to: anchor)
        leaf.addQuadCurve(to: tip, control: ctrl1)
        leaf.addQuadCurve(to: anchor, control: ctrl2)
        leaf.closeSubpath()

        context.fill(
            leaf,
            with: .linearGradient(
                Gradient(colors: [
                    ShmandelColors.spicyVineDark.opacity(0.94),
                    ShmandelColors.spicyAccentDeep.opacity(0.88),
                    ShmandelColors.spicyVineMid.opacity(0.72)
                ]),
                startPoint: anchor,
                endPoint: tip
            )
        )
        context.stroke(
            leaf,
            with: .color(ShmandelColors.spicyAccentGlow.opacity(0.32)),
            style: StrokeStyle(lineWidth: 0.5, lineCap: .round)
        )

        var vein = Path()
        vein.move(to: anchor)
        vein.addQuadCurve(
            to: CGPoint(x: anchor.x + cosT * (len * 0.78), y: anchor.y + sinT * (len * 0.78)),
            control: CGPoint(x: mid1.x - sinT * (wid * 0.14), y: mid1.y + cosT * (wid * 0.14))
        )
        context.stroke(
            vein,
            with: .color(ShmandelColors.accent.opacity(0.38)),
            style: StrokeStyle(lineWidth: 0.55, lineCap: .round)
        )
    }

    private func drawSculptedRose(
        in context: inout GraphicsContext,
        at center: CGPoint,
        radius: CGFloat,
        pulse: Double,
        rotationSeed: CGFloat
    ) {
        // Warm crimson velvet halo
        let haloR = radius * 2.1
        context.fill(
            Path(ellipseIn: CGRect(x: center.x - haloR, y: center.y - haloR, width: haloR * 2, height: haloR * 2)),
            with: .radialGradient(
                Gradient(colors: [
                    ShmandelColors.spicyAccent.opacity(0.28 * pulse),
                    ShmandelColors.spicyAccentDeep.opacity(0.08 * pulse),
                    .clear
                ]),
                center: center,
                startRadius: 0,
                endRadius: haloR
            )
        )

        // Outer dark velvet petals (5 overlapping sculpted petals)
        for i in 0..<5 {
            let a = rotationSeed + CGFloat(i) * (.pi * 2.0 / 5.0)
            drawRosePetal(
                in: &context,
                center: center,
                angle: a,
                reach: radius,
                spread: radius * 0.72,
                fill: ShmandelColors.spicyAccentDeep.opacity(0.95),
                rim: ShmandelColors.spicyVineMid.opacity(0.65)
            )
        }

        // Mid ruby-crimson petals (4 offset petals)
        for i in 0..<4 {
            let a = rotationSeed + 0.55 + CGFloat(i) * (.pi * 2.0 / 4.0)
            drawRosePetal(
                in: &context,
                center: center,
                angle: a,
                reach: radius * 0.68,
                spread: radius * 0.54,
                fill: ShmandelColors.spicyAccent.opacity(0.94),
                rim: ShmandelColors.spicyAccentGlow.opacity(0.60)
            )
        }

        // Inner glowing bud swirl (3 tight petals)
        for i in 0..<3 {
            let a = rotationSeed + 1.1 + CGFloat(i) * (.pi * 2.0 / 3.0)
            drawRosePetal(
                in: &context,
                center: center,
                angle: a,
                reach: radius * 0.38,
                spread: radius * 0.32,
                fill: ShmandelColors.spicyVineTip.opacity(0.92),
                rim: ShmandelColors.accent.opacity(0.55)
            )
        }

        // Deep velvet core dot
        let coreR = max(1.1, radius * 0.16)
        context.fill(
            Path(ellipseIn: CGRect(x: center.x - coreR, y: center.y - coreR, width: coreR * 2, height: coreR * 2)),
            with: .color(ShmandelColors.spicyVineDark.opacity(0.9))
        )
    }

    private func drawRosePetal(
        in context: inout GraphicsContext,
        center: CGPoint,
        angle: CGFloat,
        reach: CGFloat,
        spread: CGFloat,
        fill: Color,
        rim: Color
    ) {
        let cosA = cos(angle)
        let sinA = sin(angle)
        let perpX = -sinA
        let perpY = cosA

        let tip = CGPoint(x: center.x + cosA * reach, y: center.y + sinA * reach)
        let c1 = CGPoint(
            x: center.x + cosA * (reach * 0.68) + perpX * spread,
            y: center.y + sinA * (reach * 0.68) + perpY * spread
        )
        let c2 = CGPoint(
            x: center.x + cosA * (reach * 0.68) - perpX * spread,
            y: center.y + sinA * (reach * 0.68) - perpY * spread
        )

        var petal = Path()
        petal.move(to: center)
        petal.addQuadCurve(to: tip, control: c1)
        petal.addQuadCurve(to: center, control: c2)
        petal.closeSubpath()

        context.fill(petal, with: .color(fill))
        context.stroke(petal, with: .color(rim), style: StrokeStyle(lineWidth: 0.55, lineCap: .round, lineJoin: .round))
    }
}

struct RedRoomGlassCard<Content: View>: View {
    var cornerRadius: CGFloat = 24
    var tintAlpha: Double = 0.72
    var vineIntensity: Double = 0.85
    var animated: Bool = true
    @ViewBuilder let content: () -> Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content()
            .background(
                ZStack {
                    shape.fill(ShmandelColors.spicySurface.opacity(tintAlpha))
                    GeometryReader { geo in
                        Image("redroom_seal_bg")
                            .resizable()
                            .scaledToFill()
                            .frame(width: geo.size.width, height: geo.size.height)
                            .clipped()
                            .opacity(0.16)
                    }
                    shape.fill(
                        LinearGradient(
                            colors: [
                                ShmandelColors.spicyAccent.opacity(0.18),
                                ShmandelColors.spicySurfaceElevated.opacity(0.24),
                                Color.black.opacity(0.24)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    RedRoomVinesOverlay(intensity: vineIntensity, animated: animated)
                        .clipShape(shape)
                }
            )
            .clipShape(shape)
            .overlay(
                shape.stroke(
                    LinearGradient(
                        colors: [
                            ShmandelColors.spicyAccent.opacity(0.75),
                            ShmandelColors.spicyAccentGlow.opacity(0.28),
                            ShmandelColors.accent.opacity(0.32)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.1
                )
            )
    }
}

struct RedRoomPrivacyVeil: View {
    var body: some View {
        ZStack {
            RedRoomBackdrop()
            RedRoomVinesOverlay(intensity: 0.95, animated: false)
                .ignoresSafeArea()
            VStack(spacing: 12) {
                Image(systemName: "flame.fill")
                    .font(.system(size: 36, weight: .semibold))
                    .foregroundColor(ShmandelColors.spicyAccentGlow)
                Text("RED ROOM · SEALED")
                    .font(.system(size: 15, weight: .bold))
                    .tracking(2.2)
                    .foregroundColor(ShmandelColors.spicyOnAccent)
                Text("Return to Shmandel to view")
                    .font(.system(size: 12))
                    .foregroundColor(ShmandelColors.onSurfaceMuted)
            }
            .padding(24)
        }
        .ignoresSafeArea()
    }
}
