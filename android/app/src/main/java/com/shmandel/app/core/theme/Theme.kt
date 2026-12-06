package com.shmandel.app.core.theme

import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin

object ShmandelColors {
    val Background = Color(0xFF090711)
    val Surface = Color(0xFF151221)
    val SurfaceVariant = Color(0xFF1F1A30)
    val SurfaceElevated = Color(0xFF2B2342)
    val OnBackground = Color(0xFFF7F5FC)
    val OnSurfaceMuted = Color(0xFFA098B8)
    val Outline = Color(0xFF332A4D)
    val Accent = Color(0xFFB388FF)
    val OnAccent = Color(0xFF120826)
    const val ACCENT_HEX = "#B388FF"
    const val SURFACE_HEX = "#1F1A30"
    const val MUTED_HEX = "#A098B8"
    const val INK_HEX = "#F7F5FC"
}

private val DarkScheme = darkColorScheme(
    primary = ShmandelColors.Accent,
    onPrimary = ShmandelColors.OnAccent,
    background = ShmandelColors.Background,
    onBackground = ShmandelColors.OnBackground,
    surface = ShmandelColors.Surface,
    onSurface = ShmandelColors.OnBackground,
    surfaceVariant = ShmandelColors.SurfaceVariant,
    onSurfaceVariant = ShmandelColors.OnSurfaceMuted,
    outline = ShmandelColors.Outline,
)

private val ShmandelTypography = Typography(
    displaySmall = TextStyle(
        fontFamily = FontFamily.SansSerif,
        fontWeight = FontWeight.Bold,
        fontSize = 34.sp,
        lineHeight = 39.sp,
        letterSpacing = (-0.9).sp,
    ),
    headlineLarge = TextStyle(
        fontFamily = FontFamily.SansSerif,
        fontWeight = FontWeight.Bold,
        fontSize = 30.sp,
        lineHeight = 35.sp,
        letterSpacing = (-0.7).sp,
    ),
    headlineMedium = TextStyle(
        fontFamily = FontFamily.SansSerif,
        fontWeight = FontWeight.SemiBold,
        fontSize = 24.sp,
        lineHeight = 29.sp,
        letterSpacing = (-0.5).sp,
    ),
    headlineSmall = TextStyle(
        fontFamily = FontFamily.SansSerif,
        fontWeight = FontWeight.SemiBold,
        fontSize = 20.sp,
        lineHeight = 25.sp,
        letterSpacing = (-0.3).sp,
    ),
    titleLarge = TextStyle(
        fontFamily = FontFamily.SansSerif,
        fontWeight = FontWeight.SemiBold,
        fontSize = 18.sp,
        lineHeight = 23.sp,
        letterSpacing = (-0.2).sp,
    ),
    titleMedium = TextStyle(
        fontFamily = FontFamily.SansSerif,
        fontWeight = FontWeight.SemiBold,
        fontSize = 15.sp,
        lineHeight = 20.sp,
    ),
    titleSmall = TextStyle(
        fontFamily = FontFamily.SansSerif,
        fontWeight = FontWeight.Medium,
        fontSize = 14.sp,
        lineHeight = 19.sp,
    ),
    bodyLarge = TextStyle(
        fontFamily = FontFamily.SansSerif,
        fontWeight = FontWeight.Normal,
        fontSize = 15.sp,
        lineHeight = 22.sp,
    ),
    bodyMedium = TextStyle(
        fontFamily = FontFamily.SansSerif,
        fontWeight = FontWeight.Normal,
        fontSize = 14.sp,
        lineHeight = 20.sp,
    ),
    bodySmall = TextStyle(
        fontFamily = FontFamily.SansSerif,
        fontWeight = FontWeight.Normal,
        fontSize = 13.sp,
        lineHeight = 18.sp,
    ),
    labelLarge = TextStyle(
        fontFamily = FontFamily.SansSerif,
        fontWeight = FontWeight.SemiBold,
        fontSize = 14.sp,
        lineHeight = 18.sp,
    ),
    labelMedium = TextStyle(
        fontFamily = FontFamily.SansSerif,
        fontWeight = FontWeight.Medium,
        fontSize = 12.sp,
        lineHeight = 16.sp,
    ),
    labelSmall = TextStyle(
        fontFamily = FontFamily.SansSerif,
        fontWeight = FontWeight.Medium,
        fontSize = 11.sp,
        lineHeight = 14.sp,
    ),
)

@Composable
fun ShmandelTheme(content: @Composable () -> Unit) {
    MaterialTheme(
        colorScheme = DarkScheme,
        typography = ShmandelTypography,
        content = content,
    )
}

/**
 * Alive, smoothly animated purple aurora backdrop so translucent Liquid Glass
 * panels refract shifting luminous light at 60fps with seamless harmonic loops.
 */
@Composable
fun LiquidBackdrop(modifier: Modifier = Modifier) {
    val bg = ShmandelColors.Background
    val accent = ShmandelColors.Accent
    val elevated = ShmandelColors.SurfaceElevated
    val ink = ShmandelColors.OnBackground

    val transition = rememberInfiniteTransition(label = "liquidAurora")
    val phaseA by transition.animateFloat(
        initialValue = 0f,
        targetValue = (2.0 * PI).toFloat(),
        animationSpec = infiniteRepeatable(
            animation = tween(durationMillis = 12000, easing = LinearEasing),
            repeatMode = RepeatMode.Restart,
        ),
        label = "phaseA",
    )
    val phaseB by transition.animateFloat(
        initialValue = 0f,
        targetValue = (2.0 * PI).toFloat(),
        animationSpec = infiniteRepeatable(
            animation = tween(durationMillis = 16500, easing = LinearEasing),
            repeatMode = RepeatMode.Restart,
        ),
        label = "phaseB",
    )
    val phaseC by transition.animateFloat(
        initialValue = 0f,
        targetValue = (2.0 * PI).toFloat(),
        animationSpec = infiniteRepeatable(
            animation = tween(durationMillis = 21000, easing = LinearEasing),
            repeatMode = RepeatMode.Restart,
        ),
        label = "phaseC",
    )

    Canvas(modifier = modifier.fillMaxSize()) {
        drawRect(bg)

        val w = size.width
        val h = size.height

        // Orb 1: Luminous top-right violet bloom drifting along an organic figure-8
        val c1 = Offset(
            x = w * (0.76f + 0.16f * cos(phaseA)),
            y = h * (0.14f + 0.08f * sin(phaseA * 2f)),
        )
        val r1 = w * (0.86f + 0.10f * sin(phaseB))
        drawCircle(
            brush = Brush.radialGradient(
                colors = listOf(accent.copy(alpha = 0.34f), accent.copy(alpha = 0.08f), Color.Transparent),
                center = c1,
                radius = r1,
            ),
            radius = r1,
            center = c1,
        )

        // Orb 2: Deep mid-left amethyst wave
        val c2 = Offset(
            x = w * (0.18f + 0.18f * sin(phaseB)),
            y = h * (0.46f + 0.11f * cos(phaseB)),
        )
        val r2 = w * (0.92f + 0.08f * cos(phaseA))
        drawCircle(
            brush = Brush.radialGradient(
                colors = listOf(accent.copy(alpha = 0.24f), elevated.copy(alpha = 0.35f), Color.Transparent),
                center = c2,
                radius = r2,
            ),
            radius = r2,
            center = c2,
        )

        // Orb 3: Lower-right glowing lavender mist behind the Liquid Glass dock
        val c3 = Offset(
            x = w * (0.68f + 0.20f * cos(phaseC)),
            y = h * (0.84f + 0.09f * sin(phaseC)),
        )
        val r3 = w * (0.82f + 0.12f * sin(phaseA))
        drawCircle(
            brush = Brush.radialGradient(
                colors = listOf(accent.copy(alpha = 0.28f), Color.Transparent),
                center = c3,
                radius = r3,
            ),
            radius = r3,
            center = c3,
        )

        // Orb 4: Soft pearlescent highlight drift for extra glass refraction depth
        val c4 = Offset(
            x = w * (0.45f + 0.25f * sin(phaseC)),
            y = h * (0.28f + 0.16f * cos(phaseA)),
        )
        val r4 = w * 0.55f
        drawCircle(
            brush = Brush.radialGradient(
                colors = listOf(ink.copy(alpha = 0.09f), Color.Transparent),
                center = c4,
                radius = r4,
            ),
            radius = r4,
            center = c4,
        )
    }
}

/**
 * Reusable Liquid Glass container with translucent fill, top-down inner specular sheen,
 * and diagonal refractive rim highlight.
 */
@Composable
fun LiquidGlass(
    modifier: Modifier = Modifier,
    shape: Shape = RoundedCornerShape(24.dp),
    tintAlpha: Float = 0.44f,
    highlighted: Boolean = false,
    content: @Composable BoxScope.() -> Unit,
) {
    val rimBrush = Brush.linearGradient(
        colors = if (highlighted) {
            listOf(
                ShmandelColors.Accent.copy(alpha = 0.65f),
                Color.White.copy(alpha = 0.16f),
                ShmandelColors.Accent.copy(alpha = 0.28f),
            )
        } else {
            listOf(
                Color.White.copy(alpha = 0.28f),
                Color.White.copy(alpha = 0.05f),
                Color.White.copy(alpha = 0.14f),
            )
        },
        start = Offset.Zero,
        end = Offset(600f, 600f),
    )
    val sheenBrush = Brush.verticalGradient(
        colors = listOf(
            Color.White.copy(alpha = if (highlighted) 0.14f else 0.10f),
            Color.White.copy(alpha = 0.03f),
            Color.Transparent,
        ),
    )
    Box(
        modifier = modifier
            .clip(shape)
            .background(ShmandelColors.Surface.copy(alpha = tintAlpha))
            .background(sheenBrush)
            .border(BorderStroke(1.dp, rimBrush), shape),
        content = content,
    )
}

/**
 * Spring-physics press scale for slick tactile Liquid Glass interactions.
 */
fun Modifier.liquidClickable(
    enabled: Boolean = true,
    onClick: () -> Unit,
): Modifier = composed {
    val interactionSource = remember { MutableInteractionSource() }
    val pressed by interactionSource.collectIsPressedAsState()
    val scale by animateFloatAsState(
        targetValue = if (pressed) 0.96f else 1f,
        animationSpec = spring(
            dampingRatio = Spring.DampingRatioMediumBouncy,
            stiffness = Spring.StiffnessMedium,
        ),
        label = "liquidScale",
    )
    this
        .graphicsLayer {
            scaleX = scale
            scaleY = scale
        }
        .clickable(
            interactionSource = interactionSource,
            indication = null,
            enabled = enabled,
            onClick = onClick,
        )
}

object ShmandelIcons {

    @Composable
    fun Codex(color: Color, size: Dp = 20.dp) {
        Canvas(modifier = Modifier.size(size)) {
            val s = Stroke(width = 1.7.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round)
            val gap = this.size.width * 0.11f
            val w = (this.size.width - gap * 3f) / 2f
            val h = this.size.height * 0.72f
            val top = (this.size.height - h) / 2f
            drawRoundRect(color, Offset(gap, top), Size(w, h), CornerRadius(3.dp.toPx()), style = s)
            drawRoundRect(color, Offset(gap * 2f + w, top), Size(w, h), CornerRadius(3.dp.toPx()), style = s)
        }
    }

    @Composable
    fun Forge(color: Color, size: Dp = 20.dp) {
        Canvas(modifier = Modifier.size(size)) {
            val s = Stroke(width = 1.7.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round)
            val w = this.size.width
            val h = this.size.height
            drawRoundRect(
                color = color,
                topLeft = Offset(w * 0.18f, h * 0.16f),
                size = Size(w * 0.56f, h * 0.68f),
                cornerRadius = CornerRadius(3.dp.toPx()),
                style = s,
            )
            drawLine(color, Offset(w * 0.84f, h * 0.28f), Offset(w * 0.84f, h * 0.76f), strokeWidth = s.width, cap = StrokeCap.Round)
        }
    }

    @Composable
    fun MapPin(color: Color, size: Dp = 20.dp) {
        Canvas(modifier = Modifier.size(size)) {
            val s = Stroke(width = 1.7.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round)
            val cx = this.size.width / 2f
            val h = this.size.height
            val cy = h * 0.40f
            val r = this.size.minDimension * 0.27f
            val pin = Path().apply {
                moveTo(cx, h * 0.88f)
                cubicTo(cx - r * 1.4f, cy + r * 0.8f, cx - r * 1.2f, cy - r, cx, cy - r)
                cubicTo(cx + r * 1.2f, cy - r, cx + r * 1.4f, cy + r * 0.8f, cx, h * 0.88f)
                close()
            }
            drawPath(pin, color = color, style = s)
            drawCircle(color = color, radius = r * 0.34f, center = Offset(cx, cy))
        }
    }

    @Composable
    fun Camera(color: Color, size: Dp = 20.dp) {
        Canvas(modifier = Modifier.size(size)) {
            val s = Stroke(width = 1.7.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round)
            val w = this.size.width
            val h = this.size.height
            drawRoundRect(
                color = color,
                topLeft = Offset(w * 0.10f, h * 0.26f),
                size = Size(w * 0.80f, h * 0.58f),
                cornerRadius = CornerRadius(3.5.dp.toPx()),
                style = s,
            )
            drawCircle(
                color = color,
                radius = h * 0.17f,
                center = Offset(w * 0.50f, h * 0.55f),
                style = s,
            )
            drawLine(
                color = color,
                start = Offset(w * 0.36f, h * 0.18f),
                end = Offset(w * 0.64f, h * 0.18f),
                strokeWidth = s.width,
                cap = StrokeCap.Round,
            )
        }
    }
}
