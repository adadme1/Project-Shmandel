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
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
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
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin

object ShmandelColors {
    // Normal Mode — Velvet Mulberry & Blush Satin
    val Background = Color(0xFF1A0812)
    val Surface = Color(0xFF270D1B)
    val SurfaceVariant = Color(0xFF311223)
    val SurfaceElevated = Color(0xFF391529)
    val OnBackground = Color(0xFFFFF1F4)
    val OnSurfaceMuted = Color(0xFFE8B4C4)
    val Outline = Color(0xFF7A2E4D)

    val Accent = Color(0xFFC8144E)
    val AccentDeep = Color(0xFF8E0B38)
    val AccentGlow = Color(0xFFFF5C8D)
    val ChampagneRose = Color(0xFFF6C6B8)
    val OnAccent = Color(0xFFFFFFFF)

    // Blush Satin Polaroid / Love-Note Paper
    val SatinPaper = Color(0xFFFFF2F5)
    val SatinPaperInk = Color(0xFF3B0D1E)
    val SatinPaperMuted = Color(0xFF7A324B)

    // Semantic
    val Success = Color(0xFF5EC99A)
    val Warning = Color(0xFFF4B07A)
    val Danger = Color(0xFFFF5C77)

    const val ACCENT_HEX = "#C8144E"
    const val SURFACE_HEX = "#311223"
    const val MUTED_HEX = "#E8B4C4"
    const val INK_HEX = "#FFF1F4"
    const val CHAMPAGNE_HEX = "#F6C6B8"

    // Red Room (Spicy Mode) — Forbidden Scarlet & Obsidian Lace
    val SpicyAccent = Color(0xFFD40F3A)
    val SpicyAccentDeep = Color(0xFF820523)
    val SpicyAccentGlow = Color(0xFFFF4D79)
    val SpicySurface = Color(0xFF18030A)
    val SpicySurfaceElevated = Color(0xFF340816)
    val SpicyOutline = Color(0xFF991338)
    val SpicyOnAccent = Color(0xFFFFFFFF)
    val SpicyTextMuted = Color(0xFFF2A8BA)
    val SpicyVineDark = Color(0xFF4B0516)
    val SpicyVineMid = Color(0xFFBD0F3B)
    val SpicyVineTip = Color(0xFFFF6B93)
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
        fontFamily = FontFamily.Serif,
        fontStyle = FontStyle.Italic,
        fontWeight = FontWeight.SemiBold,
        fontSize = 34.sp,
        lineHeight = 40.sp,
        letterSpacing = (-0.6).sp,
    ),
    headlineLarge = TextStyle(
        fontFamily = FontFamily.Serif,
        fontStyle = FontStyle.Italic,
        fontWeight = FontWeight.SemiBold,
        fontSize = 32.sp,
        lineHeight = 38.sp,
        letterSpacing = (-0.5).sp,
    ),
    headlineMedium = TextStyle(
        fontFamily = FontFamily.Serif,
        fontStyle = FontStyle.Italic,
        fontWeight = FontWeight.SemiBold,
        fontSize = 24.sp,
        lineHeight = 30.sp,
        letterSpacing = (-0.3).sp,
    ),
    headlineSmall = TextStyle(
        fontFamily = FontFamily.Serif,
        fontWeight = FontWeight.Bold,
        fontSize = 20.sp,
        lineHeight = 25.sp,
        letterSpacing = (-0.2).sp,
    ),
    titleLarge = TextStyle(
        fontFamily = FontFamily.Serif,
        fontWeight = FontWeight.Bold,
        fontSize = 18.sp,
        lineHeight = 23.sp,
        letterSpacing = (-0.2).sp,
    ),
    titleMedium = TextStyle(
        fontFamily = FontFamily.Serif,
        fontWeight = FontWeight.SemiBold,
        fontSize = 16.sp,
        lineHeight = 21.sp,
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
        fontWeight = FontWeight.SemiBold,
        fontSize = 12.sp,
        lineHeight = 16.sp,
    ),
    labelSmall = TextStyle(
        fontFamily = FontFamily.SansSerif,
        fontWeight = FontWeight.SemiBold,
        fontSize = 10.5.sp,
        lineHeight = 14.sp,
        letterSpacing = 1.1.sp,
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
 * Velvet Rouge boudoir backdrop: crushed mulberry-bordeaux silk gradient with softly breathing
 * crimson & champagne candlelight glows and delicate diagonal silk sheen.
 */
@Composable
fun LiquidBackdrop(modifier: Modifier = Modifier) {
    val bgTop = Color(0xFF280A19)
    val bgMid = ShmandelColors.Background
    val bgBot = Color(0xFF11040B)
    val accent = ShmandelColors.Accent
    val accentGlow = ShmandelColors.AccentGlow
    val champagne = ShmandelColors.ChampagneRose

    val transition = rememberInfiniteTransition(label = "velvetRougeBackdrop")
    val driftPhase by transition.animateFloat(
        initialValue = 0f,
        targetValue = (2.0 * PI).toFloat(),
        animationSpec = infiniteRepeatable(
            animation = tween(durationMillis = 22000, easing = LinearEasing),
            repeatMode = RepeatMode.Restart,
        ),
        label = "driftPhase",
    )
    val flickerPhase by transition.animateFloat(
        initialValue = 0f,
        targetValue = (2.0 * PI).toFloat(),
        animationSpec = infiniteRepeatable(
            animation = tween(durationMillis = 8000, easing = LinearEasing),
            repeatMode = RepeatMode.Restart,
        ),
        label = "flickerPhase",
    )

    val rosePulse = 0.22f + 0.05f * sin(flickerPhase)
    val champagnePulse = 0.12f + 0.04f * cos(driftPhase)

    Box(
        modifier = modifier
            .fillMaxSize()
            .background(
                Brush.linearGradient(
                    colors = listOf(bgTop, bgMid, bgBot),
                    start = Offset.Zero,
                    end = Offset(1200f, 2200f),
                )
            ),
    ) {
        Canvas(modifier = Modifier.fillMaxSize()) {
            val roseCenter = Offset(
                x = size.width * (0.82f + 0.06f * cos(flickerPhase)),
                y = size.height * (0.16f + 0.04f * sin(driftPhase)),
            )
            val roseRadius = size.width * 0.85f
            drawCircle(
                brush = Brush.radialGradient(
                    colors = listOf(
                        accent.copy(alpha = rosePulse),
                        accentGlow.copy(alpha = rosePulse * 0.35f),
                        Color.Transparent,
                    ),
                    center = roseCenter,
                    radius = roseRadius,
                ),
                radius = roseRadius,
                center = roseCenter,
            )

            val warmCenter = Offset(
                x = size.width * (0.18f + 0.06f * sin(driftPhase)),
                y = size.height * (0.76f + 0.04f * cos(flickerPhase)),
            )
            val warmRadius = size.width * 0.78f
            drawCircle(
                brush = Brush.radialGradient(
                    colors = listOf(
                        champagne.copy(alpha = champagnePulse),
                        ShmandelColors.AccentDeep.copy(alpha = rosePulse * 0.45f),
                        Color.Transparent,
                    ),
                    center = warmCenter,
                    radius = warmRadius,
                ),
                radius = warmRadius,
                center = warmCenter,
            )

            val drape = Path().apply {
                moveTo(-size.width * 0.1f, size.height * 0.38f)
                cubicTo(
                    size.width * 0.32f, size.height * 0.24f,
                    size.width * 0.68f, size.height * 0.72f,
                    size.width * 1.1f, size.height * 0.62f,
                )
            }
            drawPath(
                path = drape,
                brush = Brush.linearGradient(
                    colors = listOf(
                        Color.Transparent,
                        champagne.copy(alpha = 0.08f),
                        accentGlow.copy(alpha = 0.06f),
                        Color.Transparent,
                    ),
                    start = Offset(0f, size.height * 0.3f),
                    end = Offset(size.width, size.height * 0.7f),
                ),
                style = Stroke(width = 110.dp.toPx(), cap = StrokeCap.Round),
            )

            val inset = 18.dp.toPx()
            if (size.width > inset * 2f && size.height > inset * 2f) {
                drawRoundRect(
                    color = champagne.copy(alpha = 0.07f),
                    topLeft = Offset(inset, inset),
                    size = Size(size.width - inset * 2f, size.height - inset * 2f),
                    cornerRadius = CornerRadius(34.dp.toPx(), 34.dp.toPx()),
                    style = Stroke(width = 0.8.dp.toPx()),
                )
            }
        }
    }
}

/**
 * Velvet Mulberry silk card with Champagne Rose hairline border and subtle inner glow.
 */
@Composable
fun LiquidGlass(
    modifier: Modifier = Modifier,
    shape: Shape = RoundedCornerShape(26.dp),
    tintAlpha: Float = 0.84f,
    highlighted: Boolean = false,
    content: @Composable BoxScope.() -> Unit,
) {
    val rimBrush = Brush.linearGradient(
        colors = if (highlighted) {
            listOf(
                ShmandelColors.ChampagneRose.copy(alpha = 0.65f),
                ShmandelColors.AccentGlow.copy(alpha = 0.55f),
                ShmandelColors.Outline.copy(alpha = 0.75f),
            )
        } else {
            listOf(
                ShmandelColors.ChampagneRose.copy(alpha = 0.32f),
                ShmandelColors.Outline.copy(alpha = 0.58f),
                ShmandelColors.ChampagneRose.copy(alpha = 0.18f),
            )
        },
        start = Offset.Zero,
        end = Offset(700f, 700f),
    )
    val sheenBrush = Brush.linearGradient(
        colors = listOf(
            ShmandelColors.SurfaceElevated.copy(alpha = if (highlighted) 0.82f else 0.45f),
            ShmandelColors.Surface.copy(alpha = 0.28f),
            Color.Black.copy(alpha = 0.18f),
        ),
        start = Offset.Zero,
        end = Offset(600f, 800f),
    )
    Box(
        modifier = modifier
            .clip(shape)
            .background(ShmandelColors.Surface.copy(alpha = tintAlpha))
            .background(sheenBrush)
            .border(BorderStroke(if (highlighted) 1.1.dp else 0.9.dp, rimBrush), shape),
        content = content,
    )
}

@Composable
fun WaxSealBadge(
    text: String,
    modifier: Modifier = Modifier,
    spicy: Boolean = false,
) {
    val bgColors = if (spicy) {
        listOf(ShmandelColors.SpicyAccent, ShmandelColors.SpicyAccentDeep)
    } else {
        listOf(ShmandelColors.Accent, ShmandelColors.AccentDeep)
    }
    val rim = if (spicy) ShmandelColors.SpicyAccentGlow else ShmandelColors.ChampagneRose
    Box(
        modifier = modifier
            .clip(RoundedCornerShape(999.dp))
            .background(Brush.linearGradient(bgColors))
            .border(1.dp, rim.copy(alpha = 0.58f), RoundedCornerShape(999.dp))
            .padding(horizontal = 11.dp, vertical = 5.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            text = text.uppercase(),
            style = MaterialTheme.typography.labelSmall,
            fontWeight = FontWeight.Bold,
            color = if (spicy) ShmandelColors.SpicyOnAccent else ShmandelColors.OnAccent,
            maxLines = 1,
        )
    }
}

@Composable
fun SectionEyebrow(
    text: String,
    modifier: Modifier = Modifier,
    tint: Color = ShmandelColors.ChampagneRose,
) {
    Text(
        text = text.uppercase(),
        style = MaterialTheme.typography.labelSmall,
        color = tint,
        maxLines = 1,
        modifier = modifier,
    )
}

@Composable
fun VelvetAccentButton(
    text: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    spicy: Boolean = false,
) {
    val colors = if (spicy) {
        listOf(ShmandelColors.SpicyAccent, ShmandelColors.SpicyAccentDeep)
    } else {
        listOf(ShmandelColors.Accent, ShmandelColors.AccentDeep)
    }
    val borderTint = if (spicy) ShmandelColors.SpicyAccentGlow else ShmandelColors.ChampagneRose
    val fg = if (spicy) ShmandelColors.SpicyOnAccent else ShmandelColors.OnAccent

    Box(
        modifier = modifier
            .fillMaxWidth()
            .height(50.dp)
            .clip(RoundedCornerShape(999.dp))
            .background(Brush.linearGradient(colors), alpha = if (enabled) 1f else 0.42f)
            .border(1.dp, borderTint.copy(alpha = if (enabled) 0.50f else 0.20f), RoundedCornerShape(999.dp))
            .liquidClickable(enabled = enabled, onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            text = text,
            style = MaterialTheme.typography.labelLarge,
            color = fg.copy(alpha = if (enabled) 1f else 0.65f),
            maxLines = 1,
        )
    }
}

@Composable
fun VelvetGlassButton(
    text: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    textColor: Color = ShmandelColors.OnBackground,
) {
    Box(
        modifier = modifier
            .height(46.dp)
            .clip(RoundedCornerShape(999.dp))
            .background(ShmandelColors.SurfaceElevated.copy(alpha = if (enabled) 0.90f else 0.48f))
            .border(1.dp, ShmandelColors.ChampagneRose.copy(alpha = 0.34f), RoundedCornerShape(999.dp))
            .liquidClickable(enabled = enabled, onClick = onClick)
            .padding(horizontal = 16.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            text = text,
            style = MaterialTheme.typography.labelLarge,
            color = textColor.copy(alpha = if (enabled) 1f else 0.5f),
            maxLines = 1,
        )
    }
}

@Composable
fun SatinPolaroidFrame(
    caption: String?,
    dateText: String?,
    badgeText: String?,
    isSpicy: Boolean,
    modifier: Modifier = Modifier,
    mediaContent: @Composable BoxScope.() -> Unit,
) {
    val frameShape = RoundedCornerShape(18.dp)
    val bgColor = if (isSpicy) ShmandelColors.SpicySurfaceElevated else ShmandelColors.SatinPaper
    val borderTint = if (isSpicy) ShmandelColors.SpicyOutline else ShmandelColors.ChampagneRose.copy(alpha = 0.65f)
    val captionColor = if (isSpicy) ShmandelColors.OnBackground else ShmandelColors.SatinPaperInk
    val mutedColor = if (isSpicy) ShmandelColors.SpicyTextMuted else ShmandelColors.SatinPaperMuted

    Column(
        modifier = modifier
            .clip(frameShape)
            .background(bgColor)
            .border(1.dp, borderTint, frameShape)
            .padding(11.dp),
        verticalArrangement = Arrangement.spacedBy(9.dp),
    ) {
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(12.dp))
                .border(
                    0.8.dp,
                    (if (isSpicy) ShmandelColors.SpicyOutline else ShmandelColors.SatinPaperInk).copy(alpha = 0.16f),
                    RoundedCornerShape(12.dp),
                ),
        ) {
            mediaContent()
            if (!badgeText.isNullOrBlank()) {
                WaxSealBadge(
                    text = badgeText,
                    spicy = isSpicy,
                    modifier = Modifier
                        .align(Alignment.TopEnd)
                        .padding(8.dp),
                )
            }
        }

        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 3.dp),
            verticalArrangement = Arrangement.spacedBy(3.dp),
        ) {
            val cleanCap = caption?.trim().orEmpty()
            Text(
                text = when {
                    isSpicy && cleanCap.isEmpty() -> "Kept after dark"
                    cleanCap.isNotEmpty() -> "“$cleanCap”"
                    else -> "Held in velvet"
                },
                fontFamily = FontFamily.Serif,
                fontStyle = FontStyle.Italic,
                fontWeight = FontWeight.Medium,
                fontSize = 14.sp,
                color = if (cleanCap.isNotEmpty()) captionColor else mutedColor,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
            )

            if (!dateText.isNullOrBlank()) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.End,
                ) {
                    Text(
                        text = dateText,
                        fontFamily = FontFamily.Monospace,
                        fontWeight = FontWeight.SemiBold,
                        fontSize = 10.sp,
                        color = mutedColor,
                        maxLines = 1,
                    )
                }
            }
        }
    }
}

/**
 * Spring-physics press scale for tactile Velvet Rouge interactions.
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
            val cx = this.size.width * 0.5f
            val cy = this.size.height * 0.5f
            val r = this.size.minDimension * 0.36f
            val star = Path().apply {
                moveTo(cx, cy - r)
                quadraticTo(cx, cy, cx + r, cy)
                quadraticTo(cx, cy, cx, cy + r)
                quadraticTo(cx, cy, cx - r, cy)
                quadraticTo(cx, cy, cx, cy - r)
                close()
            }
            drawPath(star, color = color, style = s)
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

    @Composable
    fun Heart(color: Color, size: Dp = 18.dp, filled: Boolean = true) {
        Canvas(modifier = Modifier.size(size)) {
            val w = this.size.width
            val h = this.size.height
            val path = Path().apply {
                moveTo(w * 0.50f, h * 0.84f)
                cubicTo(w * 0.12f, h * 0.58f, w * 0.08f, h * 0.28f, w * 0.29f, h * 0.20f)
                cubicTo(w * 0.41f, h * 0.16f, w * 0.49f, h * 0.26f, w * 0.50f, h * 0.33f)
                cubicTo(w * 0.51f, h * 0.26f, w * 0.59f, h * 0.16f, w * 0.71f, h * 0.20f)
                cubicTo(w * 0.92f, h * 0.28f, w * 0.88f, h * 0.58f, w * 0.50f, h * 0.84f)
                close()
            }
            if (filled) {
                drawPath(path, color = color)
            } else {
                drawPath(path, color = color, style = Stroke(width = 1.6.dp.toPx(), join = StrokeJoin.Round))
            }
        }
    }

    @Composable
    fun Flame(color: Color, size: Dp = 18.dp) {
        Canvas(modifier = Modifier.size(size)) {
            val w = this.size.width
            val h = this.size.height
            val outer = Path().apply {
                moveTo(w * 0.52f, h * 0.10f)
                cubicTo(w * 0.82f, h * 0.38f, w * 0.84f, h * 0.74f, w * 0.50f, h * 0.90f)
                cubicTo(w * 0.18f, h * 0.76f, w * 0.20f, h * 0.44f, w * 0.38f, h * 0.28f)
                cubicTo(w * 0.40f, h * 0.42f, w * 0.48f, h * 0.42f, w * 0.52f, h * 0.10f)
                close()
            }
            drawPath(outer, color = color)
        }
    }
}
