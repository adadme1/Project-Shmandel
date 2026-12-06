package com.shmandel.app.core.theme

import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlin.math.PI
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.sin

/**
 * Velvet Rouge Red Room backdrop: deep crimson-obsidian velvet + breathing scarlet candlelight glows
 * + diagonal crimson silk sheen.
 */
@Composable
fun RedRoomBackdrop(modifier: Modifier = Modifier) {
    val top = Color(0xFF26040D)
    val mid = ShmandelColors.SpicySurface
    val bottom = Color(0xFF0B0104)
    val spicyAccent = ShmandelColors.SpicyAccent
    val spicyGlow = ShmandelColors.SpicyAccentGlow
    val spicyDeep = ShmandelColors.SpicyAccentDeep

    val transition = rememberInfiniteTransition(label = "redRoomBackdrop")
    val driftPhase by transition.animateFloat(
        initialValue = 0f,
        targetValue = (2.0 * PI).toFloat(),
        animationSpec = infiniteRepeatable(
            animation = tween(durationMillis = 22000, easing = LinearEasing),
            repeatMode = RepeatMode.Restart,
        ),
        label = "redDriftPhase",
    )
    val flickerPhase by transition.animateFloat(
        initialValue = 0f,
        targetValue = (2.0 * PI).toFloat(),
        animationSpec = infiniteRepeatable(
            animation = tween(durationMillis = 6200, easing = LinearEasing),
            repeatMode = RepeatMode.Restart,
        ),
        label = "redFlickerPhase",
    )

    val crimsonPulse = 0.24f + 0.08f * sin(flickerPhase)

    Box(
        modifier = modifier
            .fillMaxSize()
            .background(
                Brush.linearGradient(
                    colors = listOf(top, mid, bottom),
                    start = Offset.Zero,
                    end = Offset(1200f, 2200f),
                )
            ),
    ) {
        Canvas(modifier = Modifier.fillMaxSize()) {
            val c1 = Offset(
                x = size.width * (0.78f + 0.07f * cos(flickerPhase)),
                y = size.height * (0.18f + 0.04f * sin(driftPhase)),
            )
            drawCircle(
                brush = Brush.radialGradient(
                    colors = listOf(
                        spicyAccent.copy(alpha = crimsonPulse),
                        spicyGlow.copy(alpha = crimsonPulse * 0.30f),
                        Color.Transparent,
                    ),
                    center = c1,
                    radius = size.width * 0.86f,
                ),
                radius = size.width * 0.86f,
                center = c1,
            )
            val c2 = Offset(
                x = size.width * (0.20f + 0.07f * sin(driftPhase)),
                y = size.height * (0.80f + 0.04f * cos(flickerPhase)),
            )
            drawCircle(
                brush = Brush.radialGradient(
                    colors = listOf(spicyDeep.copy(alpha = crimsonPulse * 1.25f), Color.Transparent),
                    center = c2,
                    radius = size.width * 0.78f,
                ),
                radius = size.width * 0.78f,
                center = c2,
            )

            val drape = Path().apply {
                moveTo(-size.width * 0.1f, size.height * 0.34f)
                cubicTo(
                    size.width * 0.34f, size.height * 0.22f,
                    size.width * 0.68f, size.height * 0.74f,
                    size.width * 1.1f, size.height * 0.66f,
                )
            }
            drawPath(
                path = drape,
                brush = Brush.linearGradient(
                    colors = listOf(
                        Color.Transparent,
                        spicyGlow.copy(alpha = 0.09f),
                        spicyAccent.copy(alpha = 0.05f),
                        Color.Transparent,
                    ),
                    start = Offset(0f, size.height * 0.3f),
                    end = Offset(size.width, size.height * 0.7f),
                ),
                style = Stroke(width = 115.dp.toPx(), cap = StrokeCap.Round),
            )
        }
    }
}

/**
 * Edgy gothic-crimson barbed briar: intertwined obsidian & neon-crimson strands,
 * elongated dagger thorns, razor leaves, and dark velvet-tattoo roses framing top corners,
 * with sleek barbed brackets at bottom corners so captions stay unobstructed.
 */
@Composable
fun RedRoomVinesOverlay(
    modifier: Modifier = Modifier,
    intensity: Float = 1f,
    animated: Boolean = true,
) {
    val pulse = if (animated) {
        val transition = rememberInfiniteTransition(label = "redRoomVines")
        val anim by transition.animateFloat(
            initialValue = 0.80f,
            targetValue = 1.20f,
            animationSpec = infiniteRepeatable(
                animation = tween(durationMillis = 3200, easing = LinearEasing),
                repeatMode = RepeatMode.Reverse,
            ),
            label = "vinePulse",
        )
        anim
    } else {
        1f
    }

    Canvas(modifier = modifier.fillMaxSize()) {
        val w = size.width
        val h = size.height
        if (w <= 0f || h <= 0f) return@Canvas

        val clampedIntensity = intensity.coerceIn(0f, 1.25f)
        val cw = minOf(w * 0.36f, 122.dp.toPx())
        val ch = minOf(h * 0.30f, 102.dp.toPx())

        for (flipX in listOf(false, true)) {
            drawEdgyTopBriar(w, h, cw, ch, flipX, pulse, clampedIntensity)
            drawBarbedBottomCorner(w, h, cw * 0.46f, ch * 0.40f, flipX, pulse, clampedIntensity)
        }
    }
}

private val BriarObsidian = Color(0xFF120206)

private fun mapCorner(
    lx: Float,
    ly: Float,
    w: Float,
    h: Float,
    cw: Float,
    ch: Float,
    flipX: Boolean,
    flipY: Boolean,
): Offset {
    val x = lx * cw
    val y = ly * ch
    return Offset(
        x = if (flipX) w - x else x,
        y = if (flipY) h - y else y,
    )
}

private fun DrawScope.drawEdgyTopBriar(
    w: Float,
    h: Float,
    cw: Float,
    ch: Float,
    flipX: Boolean,
    pulse: Float,
    intensity: Float,
) {
    fun pt(lx: Float, ly: Float) = mapCorner(lx, ly, w, h, cw, ch, flipX, flipY = false)

    val hRoot = pt(0.00f, 0.08f)
    val hC1 = pt(0.18f, 0.01f)
    val hC2 = pt(0.36f, 0.22f)
    val hMid = pt(0.62f, 0.09f)
    val hC3 = pt(0.80f, 0.01f)
    val hC4 = pt(0.96f, 0.14f)
    val hTip = pt(0.98f, 0.25f)

    val h2Root = pt(0.04f, 0.02f)
    val h2C1 = pt(0.24f, 0.19f)
    val h2C2 = pt(0.46f, 0.01f)
    val h2Mid = pt(0.72f, 0.16f)
    val h2C3 = pt(0.86f, 0.23f)
    val h2C4 = pt(0.92f, 0.12f)
    val h2Tip = pt(0.85f, 0.07f)

    val vRoot = pt(0.07f, 0.00f)
    val vC1 = pt(0.01f, 0.20f)
    val vC2 = pt(0.20f, 0.40f)
    val vMid = pt(0.09f, 0.66f)
    val vC3 = pt(0.02f, 0.84f)
    val vC4 = pt(0.15f, 0.96f)
    val vTip = pt(0.23f, 0.98f)

    val v2Root = pt(0.02f, 0.05f)
    val v2C1 = pt(0.17f, 0.26f)
    val v2C2 = pt(0.02f, 0.48f)
    val v2Mid = pt(0.14f, 0.76f)
    val v2C3 = pt(0.19f, 0.88f)
    val v2C4 = pt(0.10f, 0.92f)
    val v2Tip = pt(0.06f, 0.84f)

    fun buildPaths(ox: Float, oy: Float): Triple<Path, Path, Path> {
        val base = Path().apply {
            moveTo(hRoot.x + ox, hRoot.y + oy)
            cubicTo(hC1.x + ox, hC1.y + oy, hC2.x + ox, hC2.y + oy, hMid.x + ox, hMid.y + oy)
            moveTo(vRoot.x + ox, vRoot.y + oy)
            cubicTo(vC1.x + ox, vC1.y + oy, vC2.x + ox, vC2.y + oy, vMid.x + ox, vMid.y + oy)
        }
        val tip = Path().apply {
            moveTo(hMid.x + ox, hMid.y + oy)
            cubicTo(hC3.x + ox, hC3.y + oy, hC4.x + ox, hC4.y + oy, hTip.x + ox, hTip.y + oy)
            moveTo(vMid.x + ox, vMid.y + oy)
            cubicTo(vC3.x + ox, vC3.y + oy, vC4.x + ox, vC4.y + oy, vTip.x + ox, vTip.y + oy)
        }
        val weave = Path().apply {
            moveTo(h2Root.x + ox, h2Root.y + oy)
            cubicTo(h2C1.x + ox, h2C1.y + oy, h2C2.x + ox, h2C2.y + oy, h2Mid.x + ox, h2Mid.y + oy)
            cubicTo(h2C3.x + ox, h2C3.y + oy, h2C4.x + ox, h2C4.y + oy, h2Tip.x + ox, h2Tip.y + oy)
            moveTo(v2Root.x + ox, v2Root.y + oy)
            cubicTo(v2C1.x + ox, v2C1.y + oy, v2C2.x + ox, v2C2.y + oy, v2Mid.x + ox, v2Mid.y + oy)
            cubicTo(v2C3.x + ox, v2C3.y + oy, v2C4.x + ox, v2C4.y + oy, v2Tip.x + ox, v2Tip.y + oy)
        }
        return Triple(base, tip, weave)
    }

    val (base, tip, weave) = buildPaths(0f, 0f)
    val sx = if (flipX) -0.5.dp.toPx() else 0.5.dp.toPx()
    val sy = 0.5.dp.toPx()
    val (baseHi, tipHi, weaveHi) = buildPaths(sx, sy)

    strokeBriarStrands(base, tip, weave, baseHi, tipHi, weaveHi, pt(0f, 0f), pt(1f, 1f), pulse, intensity, scale = 1f)

    drawDaggerThorn(hRoot, hC1, hC2, hMid, t = 0.26f, side = 1f, scale = 1.15f, intensity = intensity)
    drawDaggerThorn(hRoot, hC1, hC2, hMid, t = 0.56f, side = -1f, scale = 1.05f, intensity = intensity)
    drawDaggerThorn(hRoot, hC1, hC2, hMid, t = 0.84f, side = 1f, scale = 0.92f, intensity = intensity)
    drawDaggerThorn(hMid, hC3, hC4, hTip, t = 0.45f, side = -1f, scale = 0.82f, intensity = intensity)

    drawDaggerThorn(vRoot, vC1, vC2, vMid, t = 0.28f, side = -1f, scale = 1.12f, intensity = intensity)
    drawDaggerThorn(vRoot, vC1, vC2, vMid, t = 0.58f, side = 1f, scale = 1.02f, intensity = intensity)
    drawDaggerThorn(vRoot, vC1, vC2, vMid, t = 0.86f, side = -1f, scale = 0.90f, intensity = intensity)
    drawDaggerThorn(vMid, vC3, vC4, vTip, t = 0.48f, side = 1f, scale = 0.80f, intensity = intensity)

    val leaves = listOf(
        Triple(pt(0.32f, 0.12f), 0.44f, 1.05f),
        Triple(pt(0.54f, 0.10f), -0.36f, 0.85f),
        Triple(pt(0.11f, 0.34f), 1.22f, 1.00f),
        Triple(pt(0.12f, 0.58f), 1.88f, 0.82f),
    )
    for ((anchor, baseAngle, scale) in leaves) {
        drawRazorLeaf(anchor, mirrorAngle(baseAngle, flipX, flipY = false), scale, intensity)
    }

    drawGothicRose(pt(0.20f, 0.19f), 9.2.dp.toPx(), pulse, intensity, if (flipX) 1.2f else 0.25f)
    drawGothicRose(pt(0.62f, 0.09f), 4.8.dp.toPx(), pulse, intensity, if (flipX) 2.5f else 1.6f)
}

private fun DrawScope.drawBarbedBottomCorner(
    w: Float,
    h: Float,
    cw: Float,
    ch: Float,
    flipX: Boolean,
    pulse: Float,
    intensity: Float,
) {
    fun pt(lx: Float, ly: Float) = mapCorner(lx, ly, w, h, cw, ch, flipX, flipY = true)

    val h0 = pt(0.00f, 0.10f)
    val hC1 = pt(0.22f, 0.02f)
    val hC2 = pt(0.52f, 0.14f)
    val h1 = pt(0.88f, 0.06f)

    val v0 = pt(0.09f, 0.00f)
    val vC1 = pt(0.02f, 0.24f)
    val vC2 = pt(0.14f, 0.54f)
    val v1 = pt(0.07f, 0.88f)

    val w0 = pt(0.03f, 0.03f)
    val wC1 = pt(0.24f, 0.14f)
    val wC2 = pt(0.46f, 0.02f)
    val w1 = pt(0.66f, 0.12f)

    fun buildPair(ox: Float, oy: Float): Pair<Path, Path> {
        val base = Path().apply {
            moveTo(h0.x + ox, h0.y + oy)
            cubicTo(hC1.x + ox, hC1.y + oy, hC2.x + ox, hC2.y + oy, h1.x + ox, h1.y + oy)
            moveTo(v0.x + ox, v0.y + oy)
            cubicTo(vC1.x + ox, vC1.y + oy, vC2.x + ox, vC2.y + oy, v1.x + ox, v1.y + oy)
        }
        val weave = Path().apply {
            moveTo(w0.x + ox, w0.y + oy)
            cubicTo(wC1.x + ox, wC1.y + oy, wC2.x + ox, wC2.y + oy, w1.x + ox, w1.y + oy)
        }
        return base to weave
    }

    val (base, weave) = buildPair(0f, 0f)
    val sx = if (flipX) -0.35.dp.toPx() else 0.35.dp.toPx()
    val sy = -0.35.dp.toPx()
    val (baseHi, weaveHi) = buildPair(sx, sy)

    strokeBriarStrands(base, Path(), weave, baseHi, Path(), weaveHi, pt(0f, 0f), pt(1f, 1f), pulse, intensity, scale = 0.70f)
    drawDaggerThorn(h0, hC1, hC2, h1, t = 0.44f, side = -1f, scale = 0.78f, intensity = intensity)
    drawDaggerThorn(v0, vC1, vC2, v1, t = 0.46f, side = 1f, scale = 0.78f, intensity = intensity)
}

private fun DrawScope.strokeBriarStrands(
    primaryBase: Path,
    primaryTip: Path,
    weave: Path,
    primaryBaseHi: Path,
    primaryTipHi: Path,
    weaveHi: Path,
    start: Offset,
    end: Offset,
    pulse: Float,
    intensity: Float,
    scale: Float,
) {
    val neonRim = Brush.linearGradient(
        colors = listOf(
            ShmandelColors.SpicyAccent.copy(alpha = (0.95f * intensity).coerceIn(0f, 1f)),
            ShmandelColors.SpicyAccentGlow.copy(alpha = (0.92f * intensity).coerceIn(0f, 1f)),
            ShmandelColors.SpicyVineMid.copy(alpha = (0.65f * intensity).coerceIn(0f, 1f)),
        ),
        start = start,
        end = end,
    )

    drawPath(
        path = primaryBase,
        color = ShmandelColors.SpicyAccent.copy(alpha = (0.26f * pulse * intensity).coerceIn(0f, 1f)),
        style = Stroke(width = (6.2f * scale).dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round),
    )
    drawPath(
        path = weave,
        color = ShmandelColors.SpicyAccentGlow.copy(alpha = (0.18f * pulse * intensity).coerceIn(0f, 1f)),
        style = Stroke(width = (3.4f * scale).dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round),
    )
    drawPath(
        path = primaryBase,
        color = BriarObsidian.copy(alpha = (0.96f * intensity).coerceIn(0f, 1f)),
        style = Stroke(width = (2.5f * scale).dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round),
    )
    drawPath(
        path = primaryTip,
        color = BriarObsidian.copy(alpha = (0.90f * intensity).coerceIn(0f, 1f)),
        style = Stroke(width = (1.2f * scale).dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round),
    )
    drawPath(
        path = primaryBaseHi,
        brush = neonRim,
        style = Stroke(width = (1.05f * scale).dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round),
    )
    drawPath(
        path = primaryTipHi,
        brush = neonRim,
        style = Stroke(width = (0.65f * scale).dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round),
    )
    drawPath(
        path = weave,
        color = BriarObsidian.copy(alpha = (0.88f * intensity).coerceIn(0f, 1f)),
        style = Stroke(width = (1.4f * scale).dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round),
    )
    drawPath(
        path = weaveHi,
        brush = neonRim,
        style = Stroke(width = (0.85f * scale).dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round),
    )
}

private fun mirrorAngle(angleRad: Float, flipX: Boolean, flipY: Boolean): Float {
    val dx = if (flipX) -cos(angleRad) else cos(angleRad)
    val dy = if (flipY) -sin(angleRad) else sin(angleRad)
    return atan2(dy, dx)
}

private fun DrawScope.drawDaggerThorn(
    p0: Offset,
    c1: Offset,
    c2: Offset,
    p1: Offset,
    t: Float,
    side: Float,
    scale: Float,
    intensity: Float,
) {
    val u = 1f - t
    val pos = Offset(
        x = u * u * u * p0.x + 3f * u * u * t * c1.x + 3f * u * t * t * c2.x + t * t * t * p1.x,
        y = u * u * u * p0.y + 3f * u * u * t * c1.y + 3f * u * t * t * c2.y + t * t * t * p1.y,
    )
    val tanX = 3f * u * u * (c1.x - p0.x) + 6f * u * t * (c2.x - c1.x) + 3f * t * t * (p1.x - c2.x)
    val tanY = 3f * u * u * (c1.y - p0.y) + 6f * u * t * (c2.y - c1.y) + 3f * t * t * (p1.y - c2.y)
    val mag = hypot(tanX, tanY).coerceAtLeast(0.001f)
    val tx = tanX / mag
    val ty = tanY / mag
    val nx = -ty * side
    val ny = tx * side

    val d = 1.dp.toPx() * scale
    val baseBack = Offset(pos.x - tx * 3.0f * d, pos.y - ty * 3.0f * d)
    val baseFwd = Offset(pos.x + tx * 1.8f * d, pos.y + ty * 1.8f * d)
    val tip = Offset(pos.x + nx * 7.2f * d - tx * 2.8f * d, pos.y + ny * 7.2f * d - ty * 2.8f * d)
    val ctrlBack = Offset(pos.x + nx * 1.8f * d - tx * 1.4f * d, pos.y + ny * 1.8f * d - ty * 1.4f * d)
    val ctrlFwd = Offset(pos.x + nx * 3.2f * d + tx * 0.2f * d, pos.y + ny * 3.2f * d + ty * 0.2f * d)

    val thornPath = Path().apply {
        moveTo(baseBack.x, baseBack.y)
        quadraticTo(ctrlBack.x, ctrlBack.y, tip.x, tip.y)
        quadraticTo(ctrlFwd.x, ctrlFwd.y, baseFwd.x, baseFwd.y)
        close()
    }
    drawPath(
        path = thornPath,
        color = BriarObsidian.copy(alpha = (0.98f * intensity).coerceIn(0f, 1f)),
    )
    drawPath(
        path = thornPath,
        color = ShmandelColors.SpicyAccentGlow.copy(alpha = (0.85f * intensity).coerceIn(0f, 1f)),
        style = Stroke(width = 0.72.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round),
    )
}

private fun DrawScope.drawRazorLeaf(
    anchor: Offset,
    angleRad: Float,
    scale: Float,
    intensity: Float,
) {
    val len = (13.5f * scale).dp.toPx()
    val wid = (3.1f * scale).dp.toPx()
    val dx = cos(angleRad)
    val dy = sin(angleRad)
    val nx = -dy
    val ny = dx

    val tip = Offset(anchor.x + dx * len, anchor.y + dy * len)
    val ctrl1 = Offset(anchor.x + dx * (len * 0.34f) + nx * wid, anchor.y + dy * (len * 0.34f) + ny * wid)
    val ctrl2 = Offset(anchor.x + dx * (len * 0.44f) - nx * (wid * 0.78f), anchor.y + dy * (len * 0.44f) - ny * (wid * 0.78f))

    val leafPath = Path().apply {
        moveTo(anchor.x, anchor.y)
        quadraticTo(ctrl1.x, ctrl1.y, tip.x, tip.y)
        quadraticTo(ctrl2.x, ctrl2.y, anchor.x, anchor.y)
        close()
    }

    drawPath(
        path = leafPath,
        brush = Brush.linearGradient(
            colors = listOf(
                BriarObsidian.copy(alpha = (0.96f * intensity).coerceIn(0f, 1f)),
                ShmandelColors.SpicyVineDark.copy(alpha = (0.95f * intensity).coerceIn(0f, 1f)),
                ShmandelColors.SpicyAccentDeep.copy(alpha = (0.85f * intensity).coerceIn(0f, 1f)),
            ),
            start = anchor,
            end = tip,
        ),
    )
    drawPath(
        path = leafPath,
        color = ShmandelColors.SpicyAccent.copy(alpha = (0.68f * intensity).coerceIn(0f, 1f)),
        style = Stroke(width = 0.65.dp.toPx(), cap = StrokeCap.Round),
    )
    drawLine(
        color = ShmandelColors.SpicyAccentGlow.copy(alpha = (0.55f * intensity).coerceIn(0f, 1f)),
        start = anchor,
        end = Offset(anchor.x + dx * (len * 0.82f), anchor.y + dy * (len * 0.82f)),
        strokeWidth = 0.55.dp.toPx(),
        cap = StrokeCap.Round,
    )
}

private fun DrawScope.drawGothicRose(
    center: Offset,
    radius: Float,
    pulse: Float,
    intensity: Float,
    rotationSeed: Float,
) {
    val haloR = radius * 2.3f
    drawCircle(
        brush = Brush.radialGradient(
            colors = listOf(
                ShmandelColors.SpicyAccent.copy(alpha = (0.38f * pulse * intensity).coerceIn(0f, 1f)),
                ShmandelColors.SpicyAccentDeep.copy(alpha = (0.12f * pulse * intensity).coerceIn(0f, 1f)),
                Color.Transparent,
            ),
            center = center,
            radius = haloR,
        ),
        radius = haloR,
        center = center,
    )

    val twoPi = (2.0 * PI).toFloat()
    for (i in 0 until 5) {
        val a = rotationSeed + i * (twoPi / 5f)
        drawSharpPetal(
            center = center,
            angle = a,
            reach = radius * 1.08f,
            spread = radius * 0.66f,
            fill = BriarObsidian.copy(alpha = (0.96f * intensity).coerceIn(0f, 1f)),
            rim = ShmandelColors.SpicyAccent.copy(alpha = (0.85f * intensity).coerceIn(0f, 1f)),
            rimWidth = 0.85.dp.toPx(),
        )
    }
    for (i in 0 until 4) {
        val a = rotationSeed + 0.52f + i * (twoPi / 4f)
        drawSharpPetal(
            center = center,
            angle = a,
            reach = radius * 0.74f,
            spread = radius * 0.50f,
            fill = ShmandelColors.SpicyVineDark.copy(alpha = (0.96f * intensity).coerceIn(0f, 1f)),
            rim = ShmandelColors.SpicyAccentGlow.copy(alpha = (0.88f * intensity).coerceIn(0f, 1f)),
            rimWidth = 0.78.dp.toPx(),
        )
    }
    for (i in 0 until 3) {
        val a = rotationSeed + 1.08f + i * (twoPi / 3f)
        drawSharpPetal(
            center = center,
            angle = a,
            reach = radius * 0.44f,
            spread = radius * 0.30f,
            fill = ShmandelColors.SpicyAccent.copy(alpha = (0.95f * intensity).coerceIn(0f, 1f)),
            rim = ShmandelColors.SpicyVineTip.copy(alpha = (0.92f * intensity).coerceIn(0f, 1f)),
            rimWidth = 0.70.dp.toPx(),
        )
    }
    drawCircle(
        color = BriarObsidian.copy(alpha = (0.96f * intensity).coerceIn(0f, 1f)),
        radius = (radius * 0.15f).coerceAtLeast(1.2.dp.toPx()),
        center = center,
    )
}

private fun DrawScope.drawSharpPetal(
    center: Offset,
    angle: Float,
    reach: Float,
    spread: Float,
    fill: Color,
    rim: Color,
    rimWidth: Float,
) {
    val cosA = cos(angle)
    val sinA = sin(angle)
    val perpX = -sinA
    val perpY = cosA

    val tip = Offset(center.x + cosA * reach, center.y + sinA * reach)
    val c1 = Offset(center.x + cosA * (reach * 0.55f) + perpX * spread, center.y + sinA * (reach * 0.55f) + perpY * spread)
    val c2 = Offset(center.x + cosA * (reach * 0.72f) - perpX * (spread * 0.75f), center.y + sinA * (reach * 0.72f) - perpY * (spread * 0.75f))

    val petal = Path().apply {
        moveTo(center.x, center.y)
        quadraticTo(c1.x, c1.y, tip.x, tip.y)
        quadraticTo(c2.x, c2.y, center.x, center.y)
        close()
    }
    drawPath(path = petal, color = fill)
    drawPath(
        path = petal,
        color = rim,
        style = Stroke(width = rimWidth, cap = StrokeCap.Round, join = StrokeJoin.Round),
    )
}

/**
 * Deep obsidian-crimson velvet glass card with glowing scarlet silk rim and thorny vines overlay.
 */
@Composable
fun RedRoomGlassCard(
    modifier: Modifier = Modifier,
    shape: Shape = RoundedCornerShape(26.dp),
    tintAlpha: Float = 0.84f,
    highlighted: Boolean = true,
    vineIntensity: Float = 0.85f,
    animatedVines: Boolean = true,
    content: @Composable BoxScope.() -> Unit,
) {
    val rimBrush = Brush.linearGradient(
        colors = if (highlighted) {
            listOf(
                ShmandelColors.SpicyAccentGlow.copy(alpha = 0.72f),
                ShmandelColors.SpicyAccent.copy(alpha = 0.85f),
                ShmandelColors.ChampagneRose.copy(alpha = 0.34f),
            )
        } else {
            listOf(
                ShmandelColors.SpicyOutline.copy(alpha = 0.82f),
                ShmandelColors.SpicyAccent.copy(alpha = 0.24f),
                ShmandelColors.SpicyOutline.copy(alpha = 0.50f),
            )
        },
        start = Offset.Zero,
        end = Offset(700f, 700f),
    )
    val sheenBrush = Brush.linearGradient(
        colors = listOf(
            ShmandelColors.SpicySurfaceElevated.copy(alpha = 0.68f),
            ShmandelColors.SpicyAccent.copy(alpha = 0.14f),
            Color.Black.copy(alpha = 0.30f),
        ),
        start = Offset.Zero,
        end = Offset(600f, 800f),
    )
    Box(
        modifier = modifier
            .clip(shape)
            .background(ShmandelColors.SpicySurface.copy(alpha = tintAlpha))
            .background(sheenBrush)
            .border(BorderStroke(1.1.dp, rimBrush), shape),
    ) {
        Box(modifier = Modifier.matchParentSize()) {
            RedRoomVinesOverlay(
                intensity = vineIntensity,
                animated = animatedVines,
            )
        }
        content()
    }
}

/**
 * Sheer-crimson silk & diagonal lace-weave veil over blurred spicy photos.
 */
@Composable
fun RedRoomSilkVeilOverlay(
    modifier: Modifier = Modifier,
    subtitle: String = "Hold to part the velvet",
    compact: Boolean = false,
) {
    Box(
        modifier = modifier
            .fillMaxSize()
            .background(
                Brush.linearGradient(
                    colors = listOf(
                        ShmandelColors.SpicySurface.copy(alpha = 0.62f),
                        ShmandelColors.SpicySurfaceElevated.copy(alpha = 0.46f),
                        Color.Black.copy(alpha = 0.62f),
                    )
                )
            ),
        contentAlignment = Alignment.Center,
    ) {
        Canvas(modifier = Modifier.fillMaxSize()) {
            val step = (if (compact) 16 else 22).dp.toPx()
            var x = -size.height
            while (x < size.width + size.height) {
                drawLine(
                    color = ShmandelColors.SpicyAccentGlow.copy(alpha = 0.09f),
                    start = Offset(x, 0f),
                    end = Offset(x + size.height, size.height),
                    strokeWidth = 0.8.dp.toPx(),
                )
                x += step
            }
        }
        androidx.compose.foundation.layout.Column(
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = androidx.compose.foundation.layout.Arrangement.spacedBy(if (compact) 6.dp else 10.dp),
        ) {
            Box(
                modifier = Modifier
                    .size(if (compact) 44.dp else 62.dp)
                    .clip(androidx.compose.foundation.shape.CircleShape)
                    .background(ShmandelColors.SpicySurface.copy(alpha = 0.86f))
                    .border(2.dp, ShmandelColors.ChampagneRose.copy(alpha = 0.65f), androidx.compose.foundation.shape.CircleShape),
                contentAlignment = Alignment.Center,
            ) {
                ShmandelIcons.Flame(
                    color = ShmandelColors.ChampagneRose,
                    size = if (compact) 18.dp else 24.dp,
                )
            }
            if (!compact && subtitle.isNotBlank()) {
                Box(
                    modifier = Modifier
                        .clip(RoundedCornerShape(999.dp))
                        .background(ShmandelColors.SpicySurface.copy(alpha = 0.86f))
                        .border(0.9.dp, ShmandelColors.SpicyAccentGlow.copy(alpha = 0.48f), RoundedCornerShape(999.dp))
                        .padding(horizontal = 14.dp, vertical = 6.dp),
                ) {
                    Text(
                        text = subtitle,
                        fontFamily = FontFamily.Serif,
                        fontStyle = FontStyle.Italic,
                        fontSize = 13.sp,
                        color = ShmandelColors.OnBackground,
                    )
                }
            }
        }
    }
}
