import SwiftUI

struct RedRoomBackdrop: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if reduceMotion {
            backdropContent(driftPhase: 0.4, flickerPhase: 0.3)
        } else {
            TimelineView(.animation(minimumInterval: 1.0 / 24.0)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                let driftPhase = (t / 28.0).truncatingRemainder(dividingBy: 1.0) * 2.0 * .pi
                let flickerPhase = (t / 8.0).truncatingRemainder(dividingBy: 1.0) * 2.0 * .pi
                backdropContent(driftPhase: driftPhase, flickerPhase: flickerPhase)
            }
        }
    }

    private func backdropContent(driftPhase: Double, flickerPhase: Double) -> some View {
        let zoom = reduceMotion ? 1.12 : (1.12 + 0.04 * sin(driftPhase))
        let panX = reduceMotion ? 0.0 : (11.0 * cos(driftPhase))
        let panY = reduceMotion ? 0.0 : (8.0 * sin(driftPhase * 0.5))
        let crimsonPulse = 0.14 + 0.06 * sin(flickerPhase)

        return GeometryReader { geo in
            ZStack {
                Color(hex: 0x080204)

                Image("bg_redroom")
                    .resizable()
                    .scaledToFill()
                    .frame(width: geo.size.width, height: geo.size.height)
                    .scaleEffect(zoom)
                    .offset(x: panX, y: panY)
                    .blur(radius: 12)
                    .opacity(0.68)
                    .clipped()

                Canvas { context, size in
                    context.fill(
                        Path(CGRect(origin: .zero, size: size)),
                        with: .linearGradient(
                            Gradient(colors: [
                                ShmandelColors.spicySurface.opacity(0.64),
                                ShmandelColors.spicySurfaceElevated.opacity(0.36),
                                Color(hex: 0x080204).opacity(0.84)
                            ]),
                            startPoint: .zero,
                            endPoint: CGPoint(x: 0, y: size.height)
                        )
                    )

                    let c1 = CGPoint(
                        x: size.width * (0.78 + 0.06 * cos(flickerPhase)),
                        y: size.height * (0.18 + 0.04 * sin(driftPhase))
                    )
                    let r1 = size.width * 0.76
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
                        x: size.width * (0.20 + 0.06 * sin(driftPhase)),
                        y: size.height * (0.82 + 0.04 * cos(flickerPhase))
                    )
                    let r2 = size.width * 0.70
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

struct RedRoomVinesOverlay: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var intensity: Double = 1.0
    var animated: Bool = true

    var body: some View {
        if animated && !reduceMotion {
            TimelineView(.animation(minimumInterval: 1.0 / 24.0)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                let pulse = 0.82 + 0.18 * sin(t * 1.65)
                Canvas { context, size in
                    drawVines(in: &context, size: size, pulse: pulse)
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        } else {
            Canvas { context, size in
                drawVines(in: &context, size: size, pulse: 0.92)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    private func drawVines(in context: inout GraphicsContext, size: CGSize, pulse: Double) {
        let clampedIntensity = max(0.0, min(1.0, intensity))
        guard clampedIntensity > 0, size.width > 0, size.height > 0 else { return }

        context.opacity = clampedIntensity
        let w = size.width
        let h = size.height
        let cw = min(w * 0.36, 122.0)
        let ch = min(h * 0.30, 102.0)

        for flipX in [false, true] {
            drawEdgyTopBriar(in: &context, w: w, h: h, cw: cw, ch: ch, flipX: flipX, pulse: pulse)
            drawBarbedBottomCorner(in: &context, w: w, h: h, cw: cw * 0.46, ch: ch * 0.40, flipX: flipX, pulse: pulse)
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

    private func drawEdgyTopBriar(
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

        // Primary whip-like horizontal obsidian briar
        let hRoot = p(0.00, 0.08)
        let hC1 = p(0.18, 0.01)
        let hC2 = p(0.36, 0.22)
        let hMid = p(0.62, 0.09)
        let hC3 = p(0.80, 0.01)
        let hC4 = p(0.96, 0.14)
        let hTip = p(0.98, 0.25)

        // Intertwined secondary crimson lash weaving around horizontal briar
        let h2Root = p(0.04, 0.02)
        let h2C1 = p(0.24, 0.19)
        let h2C2 = p(0.46, 0.01)
        let h2Mid = p(0.72, 0.16)
        let h2C3 = p(0.86, 0.23)
        let h2C4 = p(0.92, 0.12)
        let h2Tip = p(0.85, 0.07)

        // Primary vertical outer-edge briar
        let vRoot = p(0.07, 0.00)
        let vC1 = p(0.01, 0.20)
        let vC2 = p(0.20, 0.40)
        let vMid = p(0.09, 0.66)
        let vC3 = p(0.02, 0.84)
        let vC4 = p(0.15, 0.96)
        let vTip = p(0.23, 0.98)

        // Intertwined secondary vertical lash
        let v2Root = p(0.02, 0.05)
        let v2C1 = p(0.17, 0.26)
        let v2C2 = p(0.02, 0.48)
        let v2Mid = p(0.14, 0.76)
        let v2C3 = p(0.19, 0.88)
        let v2C4 = p(0.10, 0.92)
        let v2Tip = p(0.06, 0.84)

        var primaryBase = Path()
        primaryBase.move(to: hRoot)
        primaryBase.addCurve(to: hMid, control1: hC1, control2: hC2)
        primaryBase.move(to: vRoot)
        primaryBase.addCurve(to: vMid, control1: vC1, control2: vC2)

        var primaryTip = Path()
        primaryTip.move(to: hMid)
        primaryTip.addCurve(to: hTip, control1: hC3, control2: hC4)
        primaryTip.move(to: vMid)
        primaryTip.addCurve(to: vTip, control1: vC3, control2: vC4)

        var weaveStrand = Path()
        weaveStrand.move(to: h2Root)
        weaveStrand.addCurve(to: h2Mid, control1: h2C1, control2: h2C2)
        weaveStrand.addCurve(to: h2Tip, control1: h2C3, control2: h2C4)
        weaveStrand.move(to: v2Root)
        weaveStrand.addCurve(to: v2Mid, control1: v2C1, control2: v2C2)
        weaveStrand.addCurve(to: v2Tip, control1: v2C3, control2: v2C4)

        strokeBriarStrands(
            in: &context,
            primaryBase: primaryBase,
            primaryTip: primaryTip,
            weave: weaveStrand,
            start: p(0, 0),
            end: p(1, 1),
            flipX: flipX,
            flipY: false,
            pulse: pulse,
            scale: 1.0
        )

        // Wicked elongated dagger-thorns along primary + weaving strands
        drawDaggerThorn(in: &context, p0: hRoot, c1: hC1, c2: hC2, p3: hMid, t: 0.26, side: 1.0, scale: 1.15)
        drawDaggerThorn(in: &context, p0: hRoot, c1: hC1, c2: hC2, p3: hMid, t: 0.56, side: -1.0, scale: 1.05)
        drawDaggerThorn(in: &context, p0: hRoot, c1: hC1, c2: hC2, p3: hMid, t: 0.84, side: 1.0, scale: 0.92)
        drawDaggerThorn(in: &context, p0: hMid, c1: hC3, c2: hC4, p3: hTip, t: 0.45, side: -1.0, scale: 0.82)

        drawDaggerThorn(in: &context, p0: vRoot, c1: vC1, c2: vC2, p3: vMid, t: 0.28, side: -1.0, scale: 1.12)
        drawDaggerThorn(in: &context, p0: vRoot, c1: vC1, c2: vC2, p3: vMid, t: 0.58, side: 1.0, scale: 1.02)
        drawDaggerThorn(in: &context, p0: vRoot, c1: vC1, c2: vC2, p3: vMid, t: 0.86, side: -1.0, scale: 0.90)
        drawDaggerThorn(in: &context, p0: vMid, c1: vC3, c2: vC4, p3: vTip, t: 0.48, side: 1.0, scale: 0.80)

        // Sleek razor-tipped black-crimson leaves
        let leaves: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
            (0.32, 0.12, 0.44, 1.05),
            (0.54, 0.10, -0.36, 0.85),
            (0.11, 0.34, 1.22, 1.00),
            (0.12, 0.58, 1.88, 0.82),
        ]
        for (lx, ly, baseAngle, scale) in leaves {
            let angle = flipX ? (.pi - baseAngle) : baseAngle
            drawRazorLeaf(in: &context, at: p(lx, ly), angle: angle, scale: scale)
        }

        // Dramatic dark-tattoo gothic rose in the corner + sharp ember bud on outer stem
        drawGothicRose(in: &context, at: p(0.20, 0.19), radius: 9.2, pulse: pulse, rotationSeed: flipX ? 1.2 : 0.25)
        drawGothicRose(in: &context, at: p(0.62, 0.09), radius: 4.8, pulse: pulse, rotationSeed: flipX ? 2.5 : 1.6)
    }

    private func drawBarbedBottomCorner(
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

        // Sleek barbed corner-bracket whips tucked tight to bottom corners (zero caption overlap)
        let h0 = p(0.00, 0.10)
        let hC1 = p(0.22, 0.02)
        let hC2 = p(0.52, 0.14)
        let h1 = p(0.88, 0.06)

        let v0 = p(0.09, 0.00)
        let vC1 = p(0.02, 0.24)
        let vC2 = p(0.14, 0.54)
        let v1 = p(0.07, 0.88)

        var primaryBase = Path()
        primaryBase.move(to: h0)
        primaryBase.addCurve(to: h1, control1: hC1, control2: hC2)
        primaryBase.move(to: v0)
        primaryBase.addCurve(to: v1, control1: vC1, control2: vC2)

        var weave = Path()
        weave.move(to: p(0.03, 0.03))
        weave.addCurve(to: p(0.66, 0.12), control1: p(0.24, 0.14), control2: p(0.46, 0.02))

        strokeBriarStrands(
            in: &context,
            primaryBase: primaryBase,
            primaryTip: Path(),
            weave: weave,
            start: p(0, 0),
            end: p(1, 1),
            flipX: flipX,
            flipY: true,
            pulse: pulse,
            scale: 0.70
        )

        drawDaggerThorn(in: &context, p0: h0, c1: hC1, c2: hC2, p3: h1, t: 0.44, side: -1.0, scale: 0.78)
        drawDaggerThorn(in: &context, p0: v0, c1: vC1, c2: vC2, p3: v1, t: 0.46, side: 1.0, scale: 0.78)
    }

    private func strokeBriarStrands(
        in context: inout GraphicsContext,
        primaryBase: Path,
        primaryTip: Path,
        weave: Path,
        start: CGPoint,
        end: CGPoint,
        flipX: Bool,
        flipY: Bool,
        pulse: Double,
        scale: CGFloat
    ) {
        let obsidian = Color(hex: 0x120206)
        let sx: CGFloat = (flipX ? -0.5 : 0.5) * scale
        let sy: CGFloat = (flipY ? -0.5 : 0.5) * scale
        let shift = CGAffineTransform(translationX: sx, y: sy)

        let neonRim = Gradient(colors: [
            ShmandelColors.spicyAccent.opacity(0.95),
            ShmandelColors.spicyAccentGlow.opacity(0.92),
            ShmandelColors.spicyVineMid.opacity(0.65)
        ])

        context.stroke(
            primaryBase,
            with: .color(ShmandelColors.spicyAccent.opacity(0.26 * pulse)),
            style: StrokeStyle(lineWidth: 6.2 * scale, lineCap: .round, lineJoin: .round)
        )
        context.stroke(
            weave,
            with: .color(ShmandelColors.spicyAccentGlow.opacity(0.18 * pulse)),
            style: StrokeStyle(lineWidth: 3.4 * scale, lineCap: .round, lineJoin: .round)
        )

        context.stroke(
            primaryBase,
            with: .color(obsidian.opacity(0.96)),
            style: StrokeStyle(lineWidth: 2.5 * scale, lineCap: .round, lineJoin: .round)
        )
        context.stroke(
            primaryTip,
            with: .color(obsidian.opacity(0.90)),
            style: StrokeStyle(lineWidth: 1.2 * scale, lineCap: .round, lineJoin: .round)
        )

        context.stroke(
            primaryBase.applying(shift),
            with: .linearGradient(neonRim, startPoint: start, endPoint: end),
            style: StrokeStyle(lineWidth: 1.05 * scale, lineCap: .round, lineJoin: .round)
        )
        context.stroke(
            primaryTip.applying(shift),
            with: .linearGradient(neonRim, startPoint: start, endPoint: end),
            style: StrokeStyle(lineWidth: 0.65 * scale, lineCap: .round, lineJoin: .round)
        )

        context.stroke(
            weave,
            with: .color(obsidian.opacity(0.88)),
            style: StrokeStyle(lineWidth: 1.4 * scale, lineCap: .round, lineJoin: .round)
        )
        context.stroke(
            weave.applying(shift),
            with: .linearGradient(neonRim, startPoint: start, endPoint: end),
            style: StrokeStyle(lineWidth: 0.85 * scale, lineCap: .round, lineJoin: .round)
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

    private func drawDaggerThorn(
        in context: inout GraphicsContext,
        p0: CGPoint,
        c1: CGPoint,
        c2: CGPoint,
        p3: CGPoint,
        t: CGFloat,
        side: CGFloat,
        scale: CGFloat
    ) {
        let (pt, tangent) = cubicPointAndTangent(p0: p0, c1: c1, c2: c2, p3: p3, t: t)
        let normal = CGVector(dx: -tangent.dy * side, dy: tangent.dx * side)

        let baseBack = CGPoint(x: pt.x - tangent.dx * (3.0 * scale), y: pt.y - tangent.dy * (3.0 * scale))
        let baseFwd = CGPoint(x: pt.x + tangent.dx * (1.8 * scale), y: pt.y + tangent.dy * (1.8 * scale))
        let tip = CGPoint(
            x: pt.x + normal.dx * (7.2 * scale) - tangent.dx * (2.8 * scale),
            y: pt.y + normal.dy * (7.2 * scale) - tangent.dy * (2.8 * scale)
        )
        let ctrlBack = CGPoint(
            x: pt.x + normal.dx * (1.8 * scale) - tangent.dx * (1.4 * scale),
            y: pt.y + normal.dy * (1.8 * scale) - tangent.dy * (1.4 * scale)
        )
        let ctrlFwd = CGPoint(
            x: pt.x + normal.dx * (3.2 * scale) + tangent.dx * (0.2 * scale),
            y: pt.y + normal.dy * (3.2 * scale) + tangent.dy * (0.2 * scale)
        )

        var thorn = Path()
        thorn.move(to: baseBack)
        thorn.addQuadCurve(to: tip, control: ctrlBack)
        thorn.addQuadCurve(to: baseFwd, control: ctrlFwd)
        thorn.closeSubpath()

        context.fill(thorn, with: .color(Color(hex: 0x120206).opacity(0.98)))
        context.stroke(
            thorn,
            with: .color(ShmandelColors.spicyAccentGlow.opacity(0.85)),
            style: StrokeStyle(lineWidth: 0.72, lineCap: .round, lineJoin: .round)
        )
    }

    private func drawRazorLeaf(in context: inout GraphicsContext, at anchor: CGPoint, angle: CGFloat, scale: CGFloat) {
        let len: CGFloat = 13.5 * scale
        let wid: CGFloat = 3.1 * scale
        let cosT = cos(angle)
        let sinT = sin(angle)
        let tip = CGPoint(x: anchor.x + cosT * len, y: anchor.y + sinT * len)
        let mid1 = CGPoint(x: anchor.x + cosT * (len * 0.34), y: anchor.y + sinT * (len * 0.34))
        let mid2 = CGPoint(x: anchor.x + cosT * (len * 0.44), y: anchor.y + sinT * (len * 0.44))
        let ctrl1 = CGPoint(x: mid1.x - sinT * wid, y: mid1.y + cosT * wid)
        let ctrl2 = CGPoint(x: mid2.x + sinT * (wid * 0.78), y: mid2.y - cosT * (wid * 0.78))

        var leaf = Path()
        leaf.move(to: anchor)
        leaf.addQuadCurve(to: tip, control: ctrl1)
        leaf.addQuadCurve(to: anchor, control: ctrl2)
        leaf.closeSubpath()

        context.fill(
            leaf,
            with: .linearGradient(
                Gradient(colors: [
                    Color(hex: 0x120206).opacity(0.96),
                    ShmandelColors.spicyVineDark.opacity(0.95),
                    ShmandelColors.spicyAccentDeep.opacity(0.85)
                ]),
                startPoint: anchor,
                endPoint: tip
            )
        )
        context.stroke(
            leaf,
            with: .color(ShmandelColors.spicyAccent.opacity(0.68)),
            style: StrokeStyle(lineWidth: 0.65, lineCap: .round)
        )

        var vein = Path()
        vein.move(to: anchor)
        vein.addLine(to: CGPoint(x: anchor.x + cosT * (len * 0.82), y: anchor.y + sinT * (len * 0.82)))
        context.stroke(
            vein,
            with: .color(ShmandelColors.spicyAccentGlow.opacity(0.55)),
            style: StrokeStyle(lineWidth: 0.55, lineCap: .round)
        )
    }

    private func drawGothicRose(
        in context: inout GraphicsContext,
        at center: CGPoint,
        radius: CGFloat,
        pulse: Double,
        rotationSeed: CGFloat
    ) {
        let obsidian = Color(hex: 0x120206)

        let haloR = radius * 2.3
        context.fill(
            Path(ellipseIn: CGRect(x: center.x - haloR, y: center.y - haloR, width: haloR * 2, height: haloR * 2)),
            with: .radialGradient(
                Gradient(colors: [
                    ShmandelColors.spicyAccent.opacity(0.38 * pulse),
                    ShmandelColors.spicyAccentDeep.opacity(0.12 * pulse),
                    .clear
                ]),
                center: center,
                startRadius: 0,
                endRadius: haloR
            )
        )

        for i in 0..<5 {
            let a = rotationSeed + CGFloat(i) * (.pi * 2.0 / 5.0)
            drawSharpPetal(
                in: &context,
                center: center,
                angle: a,
                reach: radius * 1.08,
                spread: radius * 0.66,
                fill: obsidian.opacity(0.96),
                rim: ShmandelColors.spicyAccent.opacity(0.85),
                rimWidth: 0.85
            )
        }

        for i in 0..<4 {
            let a = rotationSeed + 0.52 + CGFloat(i) * (.pi * 2.0 / 4.0)
            drawSharpPetal(
                in: &context,
                center: center,
                angle: a,
                reach: radius * 0.74,
                spread: radius * 0.50,
                fill: ShmandelColors.spicyVineDark.opacity(0.96),
                rim: ShmandelColors.spicyAccentGlow.opacity(0.88),
                rimWidth: 0.78
            )
        }

        for i in 0..<3 {
            let a = rotationSeed + 1.08 + CGFloat(i) * (.pi * 2.0 / 3.0)
            drawSharpPetal(
                in: &context,
                center: center,
                angle: a,
                reach: radius * 0.44,
                spread: radius * 0.30,
                fill: ShmandelColors.spicyAccent.opacity(0.95),
                rim: ShmandelColors.spicyVineTip.opacity(0.92),
                rimWidth: 0.7
            )
        }

        let coreR = max(1.2, radius * 0.15)
        context.fill(
            Path(ellipseIn: CGRect(x: center.x - coreR, y: center.y - coreR, width: coreR * 2, height: coreR * 2)),
            with: .color(obsidian)
        )
    }

    private func drawSharpPetal(
        in context: inout GraphicsContext,
        center: CGPoint,
        angle: CGFloat,
        reach: CGFloat,
        spread: CGFloat,
        fill: Color,
        rim: Color,
        rimWidth: CGFloat
    ) {
        let cosA = cos(angle)
        let sinA = sin(angle)
        let perpX = -sinA
        let perpY = cosA

        let tip = CGPoint(x: center.x + cosA * reach, y: center.y + sinA * reach)
        let c1 = CGPoint(
            x: center.x + cosA * (reach * 0.55) + perpX * spread,
            y: center.y + sinA * (reach * 0.55) + perpY * spread
        )
        let c2 = CGPoint(
            x: center.x + cosA * (reach * 0.72) - perpX * (spread * 0.75),
            y: center.y + sinA * (reach * 0.72) - perpY * (spread * 0.75)
        )

        var petal = Path()
        petal.move(to: center)
        petal.addQuadCurve(to: tip, control: c1)
        petal.addQuadCurve(to: center, control: c2)
        petal.closeSubpath()

        context.fill(petal, with: .color(fill))
        context.stroke(petal, with: .color(rim), style: StrokeStyle(lineWidth: rimWidth, lineCap: .round, lineJoin: .round))
    }
}

struct RedRoomGlassCard<Content: View>: View {
    var cornerRadius: CGFloat = ShmandelRadius.card
    var tintAlpha: Double = 0.78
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
                            .opacity(0.14)
                    }
                    shape.fill(
                        LinearGradient(
                            colors: [
                                ShmandelColors.spicyAccent.opacity(0.14),
                                ShmandelColors.spicySurfaceElevated.opacity(0.28),
                                Color.black.opacity(0.32)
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
                            ShmandelColors.spicyAccentGlow.opacity(0.70),
                            ShmandelColors.spicyAccent.opacity(0.34),
                            ShmandelColors.accent.opacity(0.28)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.1
                )
            )
            .shadow(color: ShmandelColors.spicyAccentDeep.opacity(0.35), radius: 14, x: 0, y: 6)
    }
}

struct RedRoomPrivacyVeil: View {
    var body: some View {
        ZStack {
            RedRoomBackdrop()
            RedRoomVinesOverlay(intensity: 0.95, animated: false)
                .ignoresSafeArea()
            VStack(spacing: 14) {
                ZStack {
                    Circle()
                        .fill(ShmandelColors.spicySurfaceElevated.opacity(0.92))
                        .frame(width: 76, height: 76)
                        .overlay(
                            Circle()
                                .stroke(ShmandelColors.spicyAccentGlow.opacity(0.55), lineWidth: 1.2)
                        )
                    Image(systemName: "flame.fill")
                        .font(.system(size: 32, weight: .semibold))
                        .foregroundColor(ShmandelColors.spicyAccentGlow)
                }
                .accessibilityHidden(true)

                Text("RED ROOM · SEALED")
                    .font(.system(.callout, design: .serif).weight(.bold))
                    .tracking(2.4)
                    .foregroundColor(ShmandelColors.spicyOnAccent)

                Text("Return to Shmandel to view")
                    .font(.system(.footnote, design: .default))
                    .foregroundColor(ShmandelColors.onSurfaceMuted)
            }
            .padding(28)
        }
        .ignoresSafeArea()
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Red Room sealed. Return to Shmandel to view.")
    }
}
