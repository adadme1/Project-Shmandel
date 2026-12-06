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
                let pulse = 0.84 + 0.16 * sin(t * 1.5)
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

        for flipX in [false, true] {
            for flipY in [false, true] {
                drawCornerVines(
                    in: &context,
                    w: w,
                    h: h,
                    flipX: flipX,
                    flipY: flipY,
                    pulse: pulse
                )
            }
        }
    }

    private func mapPoint(
        _ nx: CGFloat,
        _ ny: CGFloat,
        w: CGFloat,
        h: CGFloat,
        flipX: Bool,
        flipY: Bool
    ) -> CGPoint {
        CGPoint(
            x: flipX ? w * (1.0 - nx) : w * nx,
            y: flipY ? h * (1.0 - ny) : h * ny
        )
    }

    private func drawCornerVines(
        in context: inout GraphicsContext,
        w: CGFloat,
        h: CGFloat,
        flipX: Bool,
        flipY: Bool,
        pulse: Double
    ) {
        func p(_ nx: CGFloat, _ ny: CGFloat) -> CGPoint {
            mapPoint(nx, ny, w: w, h: h, flipX: flipX, flipY: flipY)
        }

        // 1. Primary Horizontal Tendril
        let hP0 = p(0.00, 0.04)
        let hC1 = p(0.11, 0.01)
        let hC2 = p(0.21, 0.10)
        let hP3 = p(0.34, 0.045)
        var horizPath = Path()
        horizPath.move(to: hP0)
        horizPath.addCurve(to: hP3, control1: hC1, control2: hC2)
        horizPath.addCurve(to: p(0.47, 0.03), control1: p(0.40, 0.02), control2: p(0.44, 0.055))

        // 2. Secondary Vertical Tendril
        let vP0 = p(0.035, 0.00)
        let vC1 = p(0.01, 0.12)
        let vC2 = p(0.095, 0.22)
        let vP3 = p(0.04, 0.36)
        var vertPath = Path()
        vertPath.move(to: vP0)
        vertPath.addCurve(to: vP3, control1: vC1, control2: vC2)
        vertPath.addCurve(to: p(0.03, 0.50), control1: p(0.02, 0.42), control2: p(0.055, 0.46))

        // 3. Inner Diagonal Curl
        var diagPath = Path()
        diagPath.move(to: p(0.02, 0.02))
        diagPath.addCurve(to: p(0.19, 0.11), control1: p(0.10, 0.06), control2: p(0.14, 0.14))

        // 4. Layered Tendril Passes
        let sx: CGFloat = flipX ? -0.6 : 0.6
        let sy: CGFloat = flipY ? -0.6 : 0.6
        let highlightGradient = Gradient(colors: [
            ShmandelColors.spicyVineMid,
            ShmandelColors.spicyAccentGlow
        ])

        for path in [horizPath, vertPath, diagPath] {
            context.stroke(
                path,
                with: .color(ShmandelColors.spicyAccent.opacity(0.24 * pulse)),
                style: StrokeStyle(lineWidth: 6.5, lineCap: .round, lineJoin: .round)
            )
            context.stroke(
                path,
                with: .color(ShmandelColors.spicyVineDark.opacity(0.92)),
                style: StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round)
            )
            let shifted = path.applying(CGAffineTransform(translationX: sx, y: sy))
            context.stroke(
                shifted,
                with: .linearGradient(
                    highlightGradient,
                    startPoint: p(0.0, 0.0),
                    endPoint: p(0.47, 0.50)
                ),
                style: StrokeStyle(lineWidth: 1.15, lineCap: .round, lineJoin: .round)
            )
        }

        // 5. Sharp 3-point thorns at t = [0.28, 0.55, 0.80] alternating sides
        let thornTs: [CGFloat] = [0.28, 0.55, 0.80]
        for (idx, t) in thornTs.enumerated() {
            let side: CGFloat = (idx % 2 == 0) ? 1.0 : -1.0
            drawThorn(in: &context, p0: hP0, c1: hC1, c2: hC2, p3: hP3, t: t, side: side)
            drawThorn(in: &context, p0: vP0, c1: vC1, c2: vC2, p3: vP3, t: t, side: -side)
        }

        // 6. Almond quad-Bezier leaf pairs
        let leafAnchors: [(CGFloat, CGFloat, CGFloat)] = [
            (0.14, 0.055, 0.35),
            (0.26, 0.075, -0.25),
            (0.06, 0.16, 1.25),
            (0.07, 0.29, 1.85)
        ]
        for (nx, ny, baseAngle) in leafAnchors {
            let anchor = p(nx, ny)
            let angleA = flipX ? (.pi - baseAngle) : baseAngle
            let finalAngle = flipY ? -angleA : angleA
            drawLeafPair(in: &context, at: anchor, angle: finalAngle)
        }

        // 7. Layered crimson rosebuds + glow halos
        let rosebudPoints = [
            p(0.19, 0.11),
            p(0.34, 0.045),
            p(0.04, 0.36)
        ]
        for center in rosebudPoints {
            drawRosebud(in: &context, at: center, pulse: pulse)
        }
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

    private func drawThorn(
        in context: inout GraphicsContext,
        p0: CGPoint,
        c1: CGPoint,
        c2: CGPoint,
        p3: CGPoint,
        t: CGFloat,
        side: CGFloat
    ) {
        let (pt, tangent) = cubicPointAndTangent(p0: p0, c1: c1, c2: c2, p3: p3, t: t)
        let normal = CGVector(dx: -tangent.dy, dy: tangent.dx)

        let base1 = CGPoint(x: pt.x - tangent.dx * 2.1, y: pt.y - tangent.dy * 2.1)
        let base2 = CGPoint(x: pt.x + tangent.dx * 2.1, y: pt.y + tangent.dy * 2.1)
        let tip = CGPoint(
            x: pt.x + normal.dx * (side * 5.5) + tangent.dx * 1.1,
            y: pt.y + normal.dy * (side * 5.5) + tangent.dy * 1.1
        )

        var thorn = Path()
        thorn.move(to: base1)
        thorn.addLine(to: tip)
        thorn.addLine(to: base2)
        thorn.closeSubpath()

        context.fill(thorn, with: .color(ShmandelColors.spicyVineDark))
        context.stroke(
            thorn,
            with: .color(ShmandelColors.spicyVineMid),
            style: StrokeStyle(lineWidth: 0.7, lineCap: .round, lineJoin: .round)
        )
    }

    private func drawLeafPair(in context: inout GraphicsContext, at anchor: CGPoint, angle: CGFloat) {
        for offset in [-0.55, 0.55] as [CGFloat] {
            let theta = angle + offset
            let len: CGFloat = 10.5
            let wid: CGFloat = 4.2
            let cosT = cos(theta)
            let sinT = sin(theta)
            let tip = CGPoint(x: anchor.x + cosT * len, y: anchor.y + sinT * len)
            let midX = anchor.x + cosT * (len * 0.5)
            let midY = anchor.y + sinT * (len * 0.5)
            let ctrl1 = CGPoint(x: midX - sinT * wid, y: midY + cosT * wid)
            let ctrl2 = CGPoint(x: midX + sinT * wid, y: midY - cosT * wid)

            var leaf = Path()
            leaf.move(to: anchor)
            leaf.addQuadCurve(to: tip, control: ctrl1)
            leaf.addQuadCurve(to: anchor, control: ctrl2)
            leaf.closeSubpath()

            context.fill(
                leaf,
                with: .linearGradient(
                    Gradient(colors: [ShmandelColors.spicySurfaceElevated, ShmandelColors.spicyAccentDeep]),
                    startPoint: anchor,
                    endPoint: tip
                )
            )

            var vein = Path()
            vein.move(to: anchor)
            vein.addLine(to: CGPoint(x: anchor.x + cosT * (len * 0.78), y: anchor.y + sinT * (len * 0.78)))
            context.stroke(
                vein,
                with: .color(ShmandelColors.spicyAccentGlow.opacity(0.45)),
                style: StrokeStyle(lineWidth: 0.7, lineCap: .round)
            )
        }
    }

    private func drawRosebud(in context: inout GraphicsContext, at center: CGPoint, pulse: Double) {
        let haloR: CGFloat = 9.0
        context.fill(
            Path(ellipseIn: CGRect(x: center.x - haloR, y: center.y - haloR, width: haloR * 2, height: haloR * 2)),
            with: .radialGradient(
                Gradient(colors: [ShmandelColors.spicyAccent.opacity(0.32 * pulse), .clear]),
                center: center,
                startRadius: 0,
                endRadius: haloR
            )
        )

        let outerR: CGFloat = 4.5
        context.fill(
            Path(ellipseIn: CGRect(x: center.x - outerR, y: center.y - outerR, width: outerR * 2, height: outerR * 2)),
            with: .color(ShmandelColors.spicyAccentDeep)
        )

        let midR: CGFloat = 2.6
        context.fill(
            Path(ellipseIn: CGRect(x: center.x - midR, y: center.y - midR, width: midR * 2, height: midR * 2)),
            with: .color(ShmandelColors.spicyAccent)
        )

        let tipR: CGFloat = 1.2
        context.fill(
            Path(ellipseIn: CGRect(x: center.x - tipR, y: center.y - tipR, width: tipR * 2, height: tipR * 2)),
            with: .color(ShmandelColors.spicyVineTip)
        )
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
                            .opacity(0.18)
                    }
                    shape.fill(
                        LinearGradient(
                            colors: [
                                ShmandelColors.spicyAccent.opacity(0.18),
                                ShmandelColors.spicySurfaceElevated.opacity(0.24),
                                Color.black.opacity(0.22)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                }
            )
            .clipShape(shape)
            .overlay(
                RedRoomVinesOverlay(intensity: vineIntensity, animated: animated)
                    .clipShape(shape)
            )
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
