package com.shmandel.app.core.theme

import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.blur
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
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.unit.dp
import com.shmandel.app.R
import kotlin.math.PI
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.sin

/**
 * Breathing darkroom-safelight backdrop for Red Room mode.
 */
@Composable
fun RedRoomBackdrop(modifier: Modifier = Modifier) {
    val bg = ShmandelColors.Background
    val spicySurface = ShmandelColors.SpicySurface
    val spicyAccent = ShmandelColors.SpicyAccent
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
            animation = tween(durationMillis = 5600, easing = LinearEasing),
            repeatMode = RepeatMode.Restart,
        ),
        label = "redFlickerPhase",
    )

    val zoom = 1.14f + 0.05f * sin(driftPhase)
    val panX = 26f * cos(driftPhase)
    val panY = 20f * sin(driftPhase * 0.5f)
    val safelightPulse = 0.22f + 0.08f * sin(flickerPhase)

    Box(
        modifier = modifier
            .fillMaxSize()
            .background(spicySurface),
    ) {
        Image(
            painter = painterResource(id = R.drawable.bg_redroom),
            contentDescription = null,
            contentScale = ContentScale.Crop,
            modifier = Modifier
                .fillMaxSize()
                .graphicsLayer {
                    scaleX = zoom
                    scaleY = zoom
                    translationX = panX
                    translationY = panY
                }
                .blur(10.dp),
        )

        Canvas(modifier = Modifier.fillMaxSize()) {
            drawRect(
                brush = Brush.verticalGradient(
                    colors = listOf(
                        bg.copy(alpha = 0.58f),
                        spicySurface.copy(alpha = 0.42f),
                        bg.copy(alpha = 0.72f),
                    )
                )
            )
            val c1 = Offset(
                x = size.width * (0.76f + 0.08f * cos(flickerPhase)),
                y = size.height * (0.18f + 0.05f * sin(driftPhase)),
            )
            drawCircle(
                brush = Brush.radialGradient(
                    colors = listOf(spicyAccent.copy(alpha = safelightPulse), Color.Transparent),
                    center = c1,
                    radius = size.width * 0.78f,
                ),
                radius = size.width * 0.78f,
                center = c1,
            )
            val c2 = Offset(
                x = size.width * (0.20f + 0.08f * sin(driftPhase)),
                y = size.height * (0.82f + 0.05f * cos(flickerPhase)),
            )
            drawCircle(
                brush = Brush.radialGradient(
                    colors = listOf(spicyDeep.copy(alpha = safelightPulse * 1.15f), Color.Transparent),
                    center = c2,
                    radius = size.width * 0.74f,
                ),
                radius = size.width * 0.74f,
                center = c2,
            )
        }
    }
}

/**
 * Sensual velvet-rose filigree vines: lush tapered tendrils, curved thorns, veined leaves,
 * and sculpted layered roses framing top corners, with minimal whisper curls at bottom corners
 * so captions stay unobstructed.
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
            initialValue = 0.84f,
            targetValue = 1.14f,
            animationSpec = infiniteRepeatable(
                animation = tween(durationMillis = 3600, easing = LinearEasing),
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
        val cw = minOf(w * 0.34f, 114.dp.toPx())
        val ch = minOf(h * 0.28f, 96.dp.toPx())

        for (flipX in listOf(false, true)) {
            drawLushTopCorner(w, h, cw, ch, flipX, pulse, clampedIntensity)
            drawWhisperBottomCorner(w, h, cw * 0.50f, ch * 0.44f, flipX, pulse, clampedIntensity)
        }
    }
}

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

private fun DrawScope.drawLushTopCorner(
    w: Float,
    h: Float,
    cw: Float,
    ch: Float,
    flipX: Boolean,
    pulse: Float,
    intensity: Float,
) {
    fun pt(lx: Float, ly: Float) = mapCorner(lx, ly, w, h, cw, ch, flipX, flipY = false)

    val hRoot = pt(0.00f, 0.10f)
    val hC1 = pt(0.20f, 0.02f)
    val hC2 = pt(0.42f, 0.20f)
    val hMid = pt(0.64f, 0.11f)
    val hC3 = pt(0.80f, 0.04f)
    val hC4 = pt(0.95f, 0.16f)
    val hTip = pt(0.92f, 0.28f)
    val hCurlC1 = pt(0.90f, 0.36f)
    val hCurlC2 = pt(0.80f, 0.35f)
    val hCurlEnd = pt(0.82f, 0.27f)

    val vRoot = pt(0.08f, 0.00f)
    val vC1 = pt(0.02f, 0.22f)
    val vC2 = pt(0.18f, 0.44f)
    val vMid = pt(0.10f, 0.68f)
    val vC3 = pt(0.04f, 0.84f)
    val vC4 = pt(0.15f, 0.96f)
    val vTip = pt(0.24f, 0.92f)
    val vCurlC1 = pt(0.30f, 0.89f)
    val vCurlC2 = pt(0.28f, 0.80f)
    val vCurlEnd = pt(0.22f, 0.83f)

    val fP0 = pt(0.04f, 0.04f)
    val fC1 = pt(0.18f, 0.12f)
    val fC2 = pt(0.22f, 0.32f)
    val fP1 = pt(0.36f, 0.30f)

    val baseSeg = Path().apply {
        moveTo(hRoot.x, hRoot.y)
        cubicTo(hC1.x, hC1.y, hC2.x, hC2.y, hMid.x, hMid.y)
        moveTo(vRoot.x, vRoot.y)
        cubicTo(vC1.x, vC1.y, vC2.x, vC2.y, vMid.x, vMid.y)
    }
    val tipSeg = Path().apply {
        moveTo(hMid.x, hMid.y)
        cubicTo(hC3.x, hC3.y, hC4.x, hC4.y, hTip.x, hTip.y)
        cubicTo(hCurlC1.x, hCurlC1.y, hCurlC2.x, hCurlC2.y, hCurlEnd.x, hCurlEnd.y)
        moveTo(vMid.x, vMid.y)
        cubicTo(vC3.x, vC3.y, vC4.x, vC4.y, vTip.x, vTip.y)
        cubicTo(vCurlC1.x, vCurlC1.y, vCurlC2.x, vCurlC2.y, vCurlEnd.x, vCurlEnd.y)
        moveTo(fP0.x, fP0.y)
        cubicTo(fC1.x, fC1.y, fC2.x, fC2.y, fP1.x, fP1.y)
    }

    val shift = Offset(if (flipX) -0.5.dp.toPx() else 0.5.dp.toPx(), 0.5.dp.toPx())
    val baseHi = Path().apply {
        moveTo(hRoot.x + shift.x, hRoot.y + shift.y)
        cubicTo(hC1.x + shift.x, hC1.y + shift.y, hC2.x + shift.x, hC2.y + shift.y, hMid.x + shift.x, hMid.y + shift.y)
        moveTo(vRoot.x + shift.x, vRoot.y + shift.y)
        cubicTo(vC1.x + shift.x, vC1.y + shift.y, vC2.x + shift.x, vC2.y + shift.y, vMid.x + shift.x, vMid.y + shift.y)
    }
    val tipHi = Path().apply {
        moveTo(hMid.x + shift.x, hMid.y + shift.y)
        cubicTo(hC3.x + shift.x, hC3.y + shift.y, hC4.x + shift.x, hC4.y + shift.y, hTip.x + shift.x, hTip.y + shift.y)
        cubicTo(hCurlC1.x + shift.x, hCurlC1.y + shift.y, hCurlC2.x + shift.x, hCurlC2.y + shift.y, hCurlEnd.x + shift.x, hCurlEnd.y + shift.y)
        moveTo(vMid.x + shift.x, vMid.y + shift.y)
        cubicTo(vC3.x + shift.x, vC3.y + shift.y, vC4.x + shift.x, vC4.y + shift.y, vTip.x + shift.x, vTip.y + shift.y)
        cubicTo(vCurlC1.x + shift.x, vCurlC1.y + shift.y, vCurlC2.x + shift.x, vCurlC2.y + shift.y, vCurlEnd.x + shift.x, vCurlEnd.y + shift.y)
        moveTo(fP0.x + shift.x, fP0.y + shift.y)
        cubicTo(fC1.x + shift.x, fC1.y + shift.y, fC2.x + shift.x, fC2.y + shift.y, fP1.x + shift.x, fP1.y + shift.y)
    }

    strokeTaperedStem(baseSeg, tipSeg, baseHi, tipHi, pt(0f, 0f), pt(1f, 1f), pulse, intensity, scale = 1f)

    drawCurvedThorn(hRoot, hC1, hC2, hMid, t = 0.38f, side = 1f, intensity = intensity)
    drawCurvedThorn(hRoot, hC1, hC2, hMid, t = 0.74f, side = -1f, intensity = intensity)
    drawCurvedThorn(vRoot, vC1, vC2, vMid, t = 0.42f, side = -1f, intensity = intensity)
    drawCurvedThorn(vRoot, vC1, vC2, vMid, t = 0.76f, side = 1f, intensity = intensity)

    val leaves = listOf(
        Triple(pt(0.30f, 0.11f), 0.48f, 1.05f),
        Triple(pt(0.46f, 0.14f), -0.32f, 0.88f),
        Triple(pt(0.74f, 0.10f), 0.35f, 0.76f),
        Triple(pt(0.11f, 0.32f), 1.18f, 1.02f),
        Triple(pt(0.14f, 0.52f), 1.82f, 0.86f),
        Triple(pt(0.10f, 0.74f), 1.32f, 0.72f),
    )
    for ((anchor, baseAngle, scale) in leaves) {
        val angle = mirrorAngle(baseAngle, flipX, flipY = false)
        drawVelvetLeaf(anchor, angle, scale, intensity)
    }

    drawSculptedRose(pt(0.23f, 0.21f), 8.4.dp.toPx(), pulse, intensity, if (flipX) 1.1f else 0.3f)
    drawSculptedRose(pt(0.64f, 0.11f), 5.2.dp.toPx(), pulse, intensity, if (flipX) 2.4f else 1.7f)
    drawSculptedRose(pt(0.10f, 0.68f), 4.8.dp.toPx(), pulse, intensity, if (flipX) 0.6f else 2.9f)
}

private fun DrawScope.drawWhisperBottomCorner(
    w: Float,
    h: Float,
    cw: Float,
    ch: Float,
    flipX: Boolean,
    pulse: Float,
    intensity: Float,
) {
    fun pt(lx: Float, ly: Float) = mapCorner(lx, ly, w, h, cw, ch, flipX, flipY = true)

    val h0 = pt(0.00f, 0.12f)
    val hC1 = pt(0.18f, 0.02f)
    val hC2 = pt(0.40f, 0.16f)
    val h1 = pt(0.58f, 0.08f)
    val hC3 = pt(0.74f, 0.04f)
    val hC4 = pt(0.88f, 0.10f)
    val h2 = pt(0.86f, 0.18f)

    val v0 = pt(0.10f, 0.00f)
    val vC1 = pt(0.02f, 0.20f)
    val vC2 = pt(0.16f, 0.42f)
    val v1 = pt(0.09f, 0.60f)
    val vC3 = pt(0.05f, 0.74f)
    val vC4 = pt(0.12f, 0.86f)
    val v2 = pt(0.18f, 0.84f)

    val baseSeg = Path().apply {
        moveTo(h0.x, h0.y)
        cubicTo(hC1.x, hC1.y, hC2.x, hC2.y, h1.x, h1.y)
        moveTo(v0.x, v0.y)
        cubicTo(vC1.x, vC1.y, vC2.x, vC2.y, v1.x, v1.y)
    }
    val tipSeg = Path().apply {
        moveTo(h1.x, h1.y)
        cubicTo(hC3.x, hC3.y, hC4.x, hC4.y, h2.x, h2.y)
        moveTo(v1.x, v1.y)
        cubicTo(vC3.x, vC3.y, vC4.x, vC4.y, v2.x, v2.y)
    }

    val shift = Offset(if (flipX) -0.35.dp.toPx() else 0.35.dp.toPx(), -0.35.dp.toPx())
    val baseHi = Path().apply {
        moveTo(h0.x + shift.x, h0.y + shift.y)
        cubicTo(hC1.x + shift.x, hC1.y + shift.y, hC2.x + shift.x, hC2.y + shift.y, h1.x + shift.x, h1.y + shift.y)
        moveTo(v0.x + shift.x, v0.y + shift.y)
        cubicTo(vC1.x + shift.x, vC1.y + shift.y, vC2.x + shift.x, vC2.y + shift.y, v1.x + shift.x, v1.y + shift.y)
    }
    val tipHi = Path().apply {
        moveTo(h1.x + shift.x, h1.y + shift.y)
        cubicTo(hC3.x + shift.x, hC3.y + shift.y, hC4.x + shift.x, hC4.y + shift.y, h2.x + shift.x, h2.y + shift.y)
        moveTo(v1.x + shift.x, v1.y + shift.y)
        cubicTo(vC3.x + shift.x, vC3.y + shift.y, vC4.x + shift.x, vC4.y + shift.y, v2.x + shift.x, v2.y + shift.y)
    }

    strokeTaperedStem(baseSeg, tipSeg, baseHi, tipHi, pt(0f, 0f), pt(1f, 1f), pulse, intensity, scale = 0.72f)
    drawVelvetLeaf(pt(0.32f, 0.10f), mirrorAngle(0.35f, flipX, flipY = true), 0.68f, intensity)
    drawSculptedRose(pt(0.17f, 0.16f), 4.6.dp.toPx(), pulse, intensity, if (flipX) 2.1f else 0.9f)
}

private fun DrawScope.strokeTaperedStem(
    base: Path,
    tip: Path,
    baseHi: Path,
    tipHi: Path,
    start: Offset,
    end: Offset,
    pulse: Float,
    intensity: Float,
    scale: Float,
) {
    val highlightBrush = Brush.linearGradient(
        colors = listOf(
            ShmandelColors.SpicyVineMid.copy(alpha = (0.90f * intensity).coerceIn(0f, 1f)),
            ShmandelColors.SpicyAccentGlow.copy(alpha = (0.84f * intensity).coerceIn(0f, 1f)),
            ShmandelColors.Accent.copy(alpha = (0.50f * intensity).coerceIn(0f, 1f)),
        ),
        start = start,
        end = end,
    )

    drawPath(
        path = base,
        color = ShmandelColors.SpicyAccent.copy(alpha = (0.18f * pulse * intensity).coerceIn(0f, 1f)),
        style = Stroke(width = (5.2f * scale).dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round),
    )
    drawPath(
        path = tip,
        color = ShmandelColors.SpicyAccent.copy(alpha = (0.13f * pulse * intensity).coerceIn(0f, 1f)),
        style = Stroke(width = (3.0f * scale).dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round),
    )
    drawPath(
        path = base,
        color = ShmandelColors.SpicyVineDark.copy(alpha = (0.94f * intensity).coerceIn(0f, 1f)),
        style = Stroke(width = (2.1f * scale).dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round),
    )
    drawPath(
        path = tip,
        color = ShmandelColors.SpicyVineDark.copy(alpha = (0.86f * intensity).coerceIn(0f, 1f)),
        style = Stroke(width = (1.15f * scale).dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round),
    )
    drawPath(
        path = baseHi,
        brush = highlightBrush,
        style = Stroke(width = (0.95f * scale).dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round),
    )
    drawPath(
        path = tipHi,
        brush = highlightBrush,
        style = Stroke(width = (0.65f * scale).dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round),
    )
}

private fun mirrorAngle(angleRad: Float, flipX: Boolean, flipY: Boolean): Float {
    val dx = if (flipX) -cos(angleRad) else cos(angleRad)
    val dy = if (flipY) -sin(angleRad) else sin(angleRad)
    return atan2(dy, dx)
}

private fun DrawScope.drawCurvedThorn(
    p0: Offset,
    c1: Offset,
    c2: Offset,
    p1: Offset,
    t: Float,
    side: Float,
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

    val d = 1.dp.toPx()
    val baseBack = Offset(pos.x - tx * 2.4f * d, pos.y - ty * 2.4f * d)
    val baseFwd = Offset(pos.x + tx * 1.6f * d, pos.y + ty * 1.6f * d)
    val tip = Offset(pos.x + nx * 4.6f * d - tx * 1.8f * d, pos.y + ny * 4.6f * d - ty * 1.8f * d)
    val ctrlBack = Offset(pos.x + nx * 1.4f * d - tx * 1.1f * d, pos.y + ny * 1.4f * d - ty * 1.1f * d)
    val ctrlFwd = Offset(pos.x + nx * 2.2f * d + tx * 0.4f * d, pos.y + ny * 2.2f * d + ty * 0.4f * d)

    val thornPath = Path().apply {
        moveTo(baseBack.x, baseBack.y)
        quadraticTo(ctrlBack.x, ctrlBack.y, tip.x, tip.y)
        quadraticTo(ctrlFwd.x, ctrlFwd.y, baseFwd.x, baseFwd.y)
        close()
    }
    drawPath(
        path = thornPath,
        color = ShmandelColors.SpicyVineDark.copy(alpha = (0.95f * intensity).coerceIn(0f, 1f)),
    )
    drawPath(
        path = thornPath,
        color = ShmandelColors.SpicyVineMid.copy(alpha = (0.75f * intensity).coerceIn(0f, 1f)),
        style = Stroke(width = 0.55.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round),
    )
}

private fun DrawScope.drawVelvetLeaf(
    anchor: Offset,
    angleRad: Float,
    scale: Float,
    intensity: Float,
) {
    val len = (11.5f * scale).dp.toPx()
    val wid = (3.9f * scale).dp.toPx()
    val dx = cos(angleRad)
    val dy = sin(angleRad)
    val nx = -dy
    val ny = dx

    val tip = Offset(anchor.x + dx * len, anchor.y + dy * len)
    val ctrl1 = Offset(anchor.x + dx * (len * 0.42f) + nx * wid, anchor.y + dy * (len * 0.42f) + ny * wid)
    val ctrl2 = Offset(anchor.x + dx * (len * 0.56f) - nx * (wid * 0.82f), anchor.y + dy * (len * 0.56f) - ny * (wid * 0.82f))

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
                ShmandelColors.SpicyVineDark.copy(alpha = (0.94f * intensity).coerceIn(0f, 1f)),
                ShmandelColors.SpicyAccentDeep.copy(alpha = (0.88f * intensity).coerceIn(0f, 1f)),
                ShmandelColors.SpicyVineMid.copy(alpha = (0.72f * intensity).coerceIn(0f, 1f)),
            ),
            start = anchor,
            end = tip,
        ),
    )
    drawPath(
        path = leafPath,
        color = ShmandelColors.SpicyAccentGlow.copy(alpha = (0.32f * intensity).coerceIn(0f, 1f)),
        style = Stroke(width = 0.5.dp.toPx(), cap = StrokeCap.Round),
    )
    val veinPath = Path().apply {
        moveTo(anchor.x, anchor.y)
        quadraticTo(
            anchor.x + dx * (len * 0.42f) + nx * (wid * 0.14f),
            anchor.y + dy * (len * 0.42f) + ny * (wid * 0.14f),
            anchor.x + dx * (len * 0.78f),
            anchor.y + dy * (len * 0.78f),
        )
    }
    drawPath(
        path = veinPath,
        color = ShmandelColors.Accent.copy(alpha = (0.38f * intensity).coerceIn(0f, 1f)),
        style = Stroke(width = 0.55.dp.toPx(), cap = StrokeCap.Round),
    )
}

private fun DrawScope.drawSculptedRose(
    center: Offset,
    radius: Float,
    pulse: Float,
    intensity: Float,
    rotationSeed: Float,
) {
    val haloR = radius * 2.1f
    drawCircle(
        brush = Brush.radialGradient(
            colors = listOf(
                ShmandelColors.SpicyAccent.copy(alpha = (0.28f * pulse * intensity).coerceIn(0f, 1f)),
                ShmandelColors.SpicyAccentDeep.copy(alpha = (0.08f * pulse * intensity).coerceIn(0f, 1f)),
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
        drawRosePetal(
            center = center,
            angle = a,
            reach = radius,
            spread = radius * 0.72f,
            fill = ShmandelColors.SpicyAccentDeep.copy(alpha = (0.95f * intensity).coerceIn(0f, 1f)),
            rim = ShmandelColors.SpicyVineMid.copy(alpha = (0.65f * intensity).coerceIn(0f, 1f)),
        )
    }
    for (i in 0 until 4) {
        val a = rotationSeed + 0.55f + i * (twoPi / 4f)
        drawRosePetal(
            center = center,
            angle = a,
            reach = radius * 0.68f,
            spread = radius * 0.54f,
            fill = ShmandelColors.SpicyAccent.copy(alpha = (0.94f * intensity).coerceIn(0f, 1f)),
            rim = ShmandelColors.SpicyAccentGlow.copy(alpha = (0.60f * intensity).coerceIn(0f, 1f)),
        )
    }
    for (i in 0 until 3) {
        val a = rotationSeed + 1.1f + i * (twoPi / 3f)
        drawRosePetal(
            center = center,
            angle = a,
            reach = radius * 0.38f,
            spread = radius * 0.32f,
            fill = ShmandelColors.SpicyVineTip.copy(alpha = (0.92f * intensity).coerceIn(0f, 1f)),
            rim = ShmandelColors.Accent.copy(alpha = (0.55f * intensity).coerceIn(0f, 1f)),
        )
    }
    drawCircle(
        color = ShmandelColors.SpicyVineDark.copy(alpha = (0.90f * intensity).coerceIn(0f, 1f)),
        radius = (radius * 0.16f).coerceAtLeast(1.1.dp.toPx()),
        center = center,
    )
}

private fun DrawScope.drawRosePetal(
    center: Offset,
    angle: Float,
    reach: Float,
    spread: Float,
    fill: Color,
    rim: Color,
) {
    val cosA = cos(angle)
    val sinA = sin(angle)
    val perpX = -sinA
    val perpY = cosA

    val tip = Offset(center.x + cosA * reach, center.y + sinA * reach)
    val c1 = Offset(center.x + cosA * (reach * 0.68f) + perpX * spread, center.y + sinA * (reach * 0.68f) + perpY * spread)
    val c2 = Offset(center.x + cosA * (reach * 0.68f) - perpX * spread, center.y + sinA * (reach * 0.68f) - perpY * spread)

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
        style = Stroke(width = 0.55.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round),
    )
}

/**
 * Deep oxblood translucent glass card with crimson seal texture, specular rim, and thorny vines overlay.
 */
@Composable
fun RedRoomGlassCard(
    modifier: Modifier = Modifier,
    shape: Shape = RoundedCornerShape(24.dp),
    tintAlpha: Float = 0.72f,
    highlighted: Boolean = true,
    vineIntensity: Float = 0.85f,
    animatedVines: Boolean = true,
    content: @Composable BoxScope.() -> Unit,
) {
    val rimBrush = Brush.linearGradient(
        colors = if (highlighted) {
            listOf(
                ShmandelColors.SpicyAccent.copy(alpha = 0.82f),
                ShmandelColors.SpicyAccentGlow.copy(alpha = 0.25f),
                ShmandelColors.SpicyAccentDeep.copy(alpha = 0.58f),
            )
        } else {
            listOf(
                ShmandelColors.SpicyOutline.copy(alpha = 0.75f),
                ShmandelColors.SpicyAccent.copy(alpha = 0.18f),
                ShmandelColors.SpicyOutline.copy(alpha = 0.45f),
            )
        },
        start = Offset.Zero,
        end = Offset(600f, 600f),
    )
    val sheenBrush = Brush.verticalGradient(
        colors = listOf(
            ShmandelColors.SpicyAccentGlow.copy(alpha = if (highlighted) 0.14f else 0.08f),
            ShmandelColors.SpicySurfaceElevated.copy(alpha = 0.12f),
            Color.Transparent,
        ),
    )
    Box(
        modifier = modifier
            .clip(shape)
            .background(ShmandelColors.SpicySurface.copy(alpha = tintAlpha))
            .background(sheenBrush)
            .border(BorderStroke(1.dp, rimBrush), shape),
    ) {
        Image(
            painter = painterResource(id = R.drawable.redroom_seal_bg),
            contentDescription = null,
            contentScale = ContentScale.Crop,
            modifier = Modifier
                .matchParentSize()
                .alpha(0.16f),
        )
        Box(modifier = Modifier.matchParentSize()) {
            RedRoomVinesOverlay(
                intensity = vineIntensity,
                animated = animatedVines,
            )
        }
        content()
    }
}
