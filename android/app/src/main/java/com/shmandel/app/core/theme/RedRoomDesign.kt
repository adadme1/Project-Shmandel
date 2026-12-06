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
 * Procedural thorny crimson vines, almond rose leaves, and glowing rosebuds mirrored across all 4 corners.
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
            targetValue = 1.18f,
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
        val glowStroke = Stroke(width = 6.5.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round)
        val stemStroke = Stroke(width = 2.6.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round)
        val highlightStroke = Stroke(width = 1.15.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round)
        val thornStroke = Stroke(width = 0.8.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round)
        val veinStroke = Stroke(width = 0.85.dp.toPx(), cap = StrokeCap.Round)

        val thornLength = 5.5.dp.toPx()
        val thornHalfBase = 2.1.dp.toPx()
        val leafLength = 12.dp.toPx()
        val leafWidth = 5.2.dp.toPx()

        for (flipX in listOf(false, true)) {
            for (flipY in listOf(false, true)) {
                fun pt(nx: Float, ny: Float): Offset = Offset(
                    x = if (flipX) w * (1f - nx) else w * nx,
                    y = if (flipY) h * (1f - ny) else h * ny,
                )

                val hP0 = pt(0.00f, 0.04f)
                val hC1 = pt(0.11f, 0.01f)
                val hC2 = pt(0.21f, 0.10f)
                val hP1 = pt(0.34f, 0.045f)
                val hC3 = pt(0.40f, 0.02f)
                val hC4 = pt(0.44f, 0.055f)
                val hP2 = pt(0.47f, 0.03f)

                val vP0 = pt(0.035f, 0.00f)
                val vC1 = pt(0.01f, 0.12f)
                val vC2 = pt(0.095f, 0.22f)
                val vP1 = pt(0.04f, 0.36f)
                val vC3 = pt(0.02f, 0.42f)
                val vC4 = pt(0.055f, 0.46f)
                val vP2 = pt(0.03f, 0.50f)

                val dP0 = pt(0.02f, 0.02f)
                val dC1 = pt(0.10f, 0.06f)
                val dC2 = pt(0.14f, 0.14f)
                val dP1 = pt(0.19f, 0.11f)

                val mainPath = Path().apply {
                    moveTo(hP0.x, hP0.y)
                    cubicTo(hC1.x, hC1.y, hC2.x, hC2.y, hP1.x, hP1.y)
                    cubicTo(hC3.x, hC3.y, hC4.x, hC4.y, hP2.x, hP2.y)

                    moveTo(vP0.x, vP0.y)
                    cubicTo(vC1.x, vC1.y, vC2.x, vC2.y, vP1.x, vP1.y)
                    cubicTo(vC3.x, vC3.y, vC4.x, vC4.y, vP2.x, vP2.y)

                    moveTo(dP0.x, dP0.y)
                    cubicTo(dC1.x, dC1.y, dC2.x, dC2.y, dP1.x, dP1.y)
                }

                val shift = Offset(if (flipX) -0.7f.dp.toPx() else 0.7f.dp.toPx(), if (flipY) -0.7f.dp.toPx() else 0.7f.dp.toPx())
                val highlightPath = Path().apply {
                    moveTo(hP0.x + shift.x, hP0.y + shift.y)
                    cubicTo(hC1.x + shift.x, hC1.y + shift.y, hC2.x + shift.x, hC2.y + shift.y, hP1.x + shift.x, hP1.y + shift.y)
                    cubicTo(hC3.x + shift.x, hC3.y + shift.y, hC4.x + shift.x, hC4.y + shift.y, hP2.x + shift.x, hP2.y + shift.y)

                    moveTo(vP0.x + shift.x, vP0.y + shift.y)
                    cubicTo(vC1.x + shift.x, vC1.y + shift.y, vC2.x + shift.x, vC2.y + shift.y, vP1.x + shift.x, vP1.y + shift.y)
                    cubicTo(vC3.x + shift.x, vC3.y + shift.y, vC4.x + shift.x, vC4.y + shift.y, vP2.x + shift.x, vP2.y + shift.y)

                    moveTo(dP0.x + shift.x, dP0.y + shift.y)
                    cubicTo(dC1.x + shift.x, dC1.y + shift.y, dC2.x + shift.x, dC2.y + shift.y, dP1.x + shift.x, dP1.y + shift.y)
                }

                // 1. Ruby glow stroke
                drawPath(
                    path = mainPath,
                    color = ShmandelColors.SpicyAccent.copy(alpha = (0.24f * pulse * clampedIntensity).coerceIn(0f, 1f)),
                    style = glowStroke,
                )
                // 2. Dark oxblood stem
                drawPath(
                    path = mainPath,
                    color = ShmandelColors.SpicyVineDark.copy(alpha = (0.92f * clampedIntensity).coerceIn(0f, 1f)),
                    style = stemStroke,
                )
                // 3. Crimson highlight
                drawPath(
                    path = highlightPath,
                    brush = Brush.linearGradient(
                        colors = listOf(
                            ShmandelColors.SpicyVineMid.copy(alpha = (0.85f * clampedIntensity).coerceIn(0f, 1f)),
                            ShmandelColors.SpicyAccentGlow.copy(alpha = (0.85f * clampedIntensity).coerceIn(0f, 1f)),
                        ),
                        start = pt(0f, 0f),
                        end = pt(0.47f, 0.50f),
                    ),
                    style = highlightStroke,
                )

                // 4. Sharp 3-point thorns along tendrils at t=[0.28, 0.55, 0.80] alternating sides
                val thornTs = listOf(0.28f, 0.55f, 0.80f)
                thornTs.forEachIndexed { idx, t ->
                    val side = if (idx % 2 == 0) 1f else -1f
                    drawCubicThorn(
                        p0 = hP0, c1 = hC1, c2 = hC2, p1 = hP1,
                        t = t, side = side, length = thornLength, halfBase = thornHalfBase,
                        intensity = clampedIntensity, thornStroke = thornStroke,
                    )
                    drawCubicThorn(
                        p0 = vP0, c1 = vC1, c2 = vC2, p1 = vP1,
                        t = t, side = -side, length = thornLength, halfBase = thornHalfBase,
                        intensity = clampedIntensity, thornStroke = thornStroke,
                    )
                }

                // 5. Almond-shaped quad-Bézier rose leaf pairs
                val leafPairs = listOf(
                    Triple(pt(0.14f, 0.055f), 0.35f, 1f),
                    Triple(pt(0.26f, 0.075f), -0.45f, 0.9f),
                    Triple(pt(0.06f, 0.16f), 1.15f, 1f),
                    Triple(pt(0.07f, 0.29f), 1.85f, 0.9f),
                )
                for ((anchor, baseAngle, scale) in leafPairs) {
                    val mirroredAngle = mirrorAngle(baseAngle, flipX, flipY)
                    drawRoseLeaf(
                        anchor = anchor,
                        angleRad = mirroredAngle + 0.42f,
                        length = leafLength * scale,
                        width = leafWidth * scale,
                        intensity = clampedIntensity,
                        veinStroke = veinStroke,
                    )
                    drawRoseLeaf(
                        anchor = anchor,
                        angleRad = mirroredAngle - 0.55f,
                        length = leafLength * scale * 0.85f,
                        width = leafWidth * scale * 0.85f,
                        intensity = clampedIntensity,
                        veinStroke = veinStroke,
                    )
                }

                // 6. Layered crimson rosebuds + glow halos
                val budPoints = listOf(dP1, hP1, vP1)
                for (center in budPoints) {
                    drawCircle(
                        brush = Brush.radialGradient(
                            colors = listOf(
                                ShmandelColors.SpicyAccent.copy(alpha = (0.34f * pulse * clampedIntensity).coerceIn(0f, 1f)),
                                Color.Transparent,
                            ),
                            center = center,
                            radius = 10.dp.toPx(),
                        ),
                        radius = 10.dp.toPx(),
                        center = center,
                    )
                    drawCircle(
                        color = ShmandelColors.SpicyAccentDeep.copy(alpha = (0.95f * clampedIntensity).coerceIn(0f, 1f)),
                        radius = 4.5.dp.toPx(),
                        center = center,
                    )
                    drawCircle(
                        color = ShmandelColors.SpicyAccent.copy(alpha = (0.95f * clampedIntensity).coerceIn(0f, 1f)),
                        radius = 2.6.dp.toPx(),
                        center = center,
                    )
                    drawCircle(
                        color = ShmandelColors.SpicyVineTip.copy(alpha = (0.95f * clampedIntensity).coerceIn(0f, 1f)),
                        radius = 1.2.dp.toPx(),
                        center = center,
                    )
                }
            }
        }
    }
}

private fun mirrorAngle(angleRad: Float, flipX: Boolean, flipY: Boolean): Float {
    val dx = if (flipX) -cos(angleRad) else cos(angleRad)
    val dy = if (flipY) -sin(angleRad) else sin(angleRad)
    return atan2(dy, dx)
}

private fun DrawScope.drawCubicThorn(
    p0: Offset,
    c1: Offset,
    c2: Offset,
    p1: Offset,
    t: Float,
    side: Float,
    length: Float,
    halfBase: Float,
    intensity: Float,
    thornStroke: Stroke,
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

    val base1 = Offset(pos.x - tx * halfBase, pos.y - ty * halfBase)
    val base2 = Offset(pos.x + tx * halfBase, pos.y + ty * halfBase)
    val tip = Offset(pos.x + nx * length + tx * (length * 0.22f), pos.y + ny * length + ty * (length * 0.22f))

    val thornPath = Path().apply {
        moveTo(base1.x, base1.y)
        lineTo(tip.x, tip.y)
        lineTo(base2.x, base2.y)
        close()
    }
    drawPath(
        path = thornPath,
        color = ShmandelColors.SpicyVineDark.copy(alpha = (0.95f * intensity).coerceIn(0f, 1f)),
    )
    drawPath(
        path = thornPath,
        color = ShmandelColors.SpicyVineMid.copy(alpha = (0.85f * intensity).coerceIn(0f, 1f)),
        style = thornStroke,
    )
}

private fun DrawScope.drawRoseLeaf(
    anchor: Offset,
    angleRad: Float,
    length: Float,
    width: Float,
    intensity: Float,
    veinStroke: Stroke,
) {
    val dx = cos(angleRad)
    val dy = sin(angleRad)
    val nx = -dy
    val ny = dx

    val tip = Offset(anchor.x + dx * length, anchor.y + dy * length)
    val ctrl1 = Offset(anchor.x + dx * (length * 0.48f) + nx * width, anchor.y + dy * (length * 0.48f) + ny * width)
    val ctrl2 = Offset(anchor.x + dx * (length * 0.48f) - nx * width, anchor.y + dy * (length * 0.48f) - ny * width)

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
                ShmandelColors.SpicySurfaceElevated.copy(alpha = (0.92f * intensity).coerceIn(0f, 1f)),
                ShmandelColors.SpicyAccentDeep.copy(alpha = (0.90f * intensity).coerceIn(0f, 1f)),
            ),
            start = anchor,
            end = tip,
        ),
    )
    drawLine(
        color = ShmandelColors.SpicyAccentGlow.copy(alpha = (0.45f * intensity).coerceIn(0f, 1f)),
        start = anchor,
        end = Offset(anchor.x + dx * (length * 0.82f), anchor.y + dy * (length * 0.82f)),
        strokeWidth = veinStroke.width,
        cap = StrokeCap.Round,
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
