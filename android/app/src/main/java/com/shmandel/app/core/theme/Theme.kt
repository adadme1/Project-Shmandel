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
import androidx.compose.foundation.Image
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
import androidx.compose.ui.draw.blur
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
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.shmandel.app.R
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin

object ShmandelColors {
    val Background = Color(0xFF0C080A)
    val Surface = Color(0xFF1A1015)
    val SurfaceVariant = Color(0xFF29161F)
    val SurfaceElevated = Color(0xFF3C1D2B)
    val OnBackground = Color(0xFFFAF3EA)
    val OnSurfaceMuted = Color(0xFFC4B0B8)
    val Outline = Color(0xFF4A2736)
    val Accent = Color(0xFFE0B36A)
    val OnAccent = Color(0xFF170E07)
    const val ACCENT_HEX = "#E0B36A"
    const val SURFACE_HEX = "#29161F"
    const val MUTED_HEX = "#C4B0B8"
    const val INK_HEX = "#FAF3EA"

    // Red Room (Spicy Mode) tokens
    val SpicyAccent = Color(0xFFE62E52)
    val SpicyAccentDeep = Color(0xFF8C102B)
    val SpicyAccentGlow = Color(0xFFFF5C7A)
    val SpicySurface = Color(0xFF1D070D)
    val SpicySurfaceElevated = Color(0xFF3A0C1A)
    val SpicyOutline = Color(0xFF6E1830)
    val SpicyOnAccent = Color(0xFFFFF5F7)
    val SpicyVineDark = Color(0xFF470817)
    val SpicyVineMid = Color(0xFFB8193B)
    val SpicyVineTip = Color(0xFFFF6B88)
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
 * Slightly blurred, slowly breathing candlelight-and-velvet-rose animated backdrop
 * with warm flickering ambient light refracting behind the Liquid Glass panels.
 */
@Composable
fun LiquidBackdrop(modifier: Modifier = Modifier) {
    val bg = ShmandelColors.Background
    val accent = ShmandelColors.Accent
    val wine = ShmandelColors.SurfaceElevated

    val transition = rememberInfiniteTransition(label = "candlelightBackdrop")
    val driftPhase by transition.animateFloat(
        initialValue = 0f,
        targetValue = (2.0 * PI).toFloat(),
        animationSpec = infiniteRepeatable(
            animation = tween(durationMillis = 24000, easing = LinearEasing),
            repeatMode = RepeatMode.Restart,
        ),
        label = "driftPhase",
    )
    val flickerPhase by transition.animateFloat(
        initialValue = 0f,
        targetValue = (2.0 * PI).toFloat(),
        animationSpec = infiniteRepeatable(
            animation = tween(durationMillis = 7000, easing = LinearEasing),
            repeatMode = RepeatMode.Restart,
        ),
        label = "flickerPhase",
    )

    val zoom = 1.13f + 0.05f * sin(driftPhase)
    val panX = 28f * cos(driftPhase)
    val panY = 22f * sin(driftPhase * 0.5f)
    val candlePulse = 0.14f + 0.06f * sin(flickerPhase)

    Box(
        modifier = modifier
            .fillMaxSize()
            .background(bg),
    ) {
        Image(
            painter = painterResource(id = R.drawable.bg_candlelight),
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

        // Moody wine-noir vignette + warm drifting candlelight glow
        Canvas(modifier = Modifier.fillMaxSize()) {
            drawRect(
                brush = Brush.verticalGradient(
                    colors = listOf(
                        bg.copy(alpha = 0.54f),
                        wine.copy(alpha = 0.34f),
                        bg.copy(alpha = 0.68f),
                    )
                )
            )
            val c1 = Offset(
                x = size.width * (0.78f + 0.08f * cos(flickerPhase)),
                y = size.height * (0.20f + 0.05f * sin(driftPhase)),
            )
            drawCircle(
                brush = Brush.radialGradient(
                    colors = listOf(accent.copy(alpha = candlePulse), Color.Transparent),
                    center = c1,
                    radius = size.width * 0.75f,
                ),
                radius = size.width * 0.75f,
                center = c1,
            )
            val c2 = Offset(
                x = size.width * (0.22f + 0.08f * sin(driftPhase)),
                y = size.height * (0.80f + 0.05f * cos(flickerPhase)),
            )
            drawCircle(
                brush = Brush.radialGradient(
                    colors = listOf(accent.copy(alpha = candlePulse * 0.85f), Color.Transparent),
                    center = c2,
                    radius = size.width * 0.70f,
                ),
                radius = size.width * 0.70f,
                center = c2,
            )
        }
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
