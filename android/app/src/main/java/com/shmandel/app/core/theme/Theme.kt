package com.shmandel.app.core.theme

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.size
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

object ShmandelColors {
    val Background = Color(0xFF0A0B0D)
    val Surface = Color(0xFF12141A)
    val SurfaceVariant = Color(0xFF1A1D26)
    val SurfaceElevated = Color(0xFF232734)
    val OnBackground = Color(0xFFF3F0E8)
    val OnSurfaceMuted = Color(0xFF8C91A1)
    val Outline = Color(0xFF262A36)
    val Accent = Color(0xFFE8B954)
    val OnAccent = Color(0xFF14110A)
    const val ACCENT_HEX = "#E8B954"
    const val SURFACE_HEX = "#1A1D26"
    const val MUTED_HEX = "#8C91A1"
    const val INK_HEX = "#F3F0E8"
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
    headlineLarge = TextStyle(
        fontFamily = FontFamily.Serif,
        fontWeight = FontWeight.Normal,
        fontSize = 32.sp,
        lineHeight = 38.sp,
        letterSpacing = (-0.5).sp,
    ),
    headlineMedium = TextStyle(
        fontFamily = FontFamily.Serif,
        fontWeight = FontWeight.Normal,
        fontSize = 28.sp,
        lineHeight = 34.sp,
        letterSpacing = (-0.4).sp,
    ),
    headlineSmall = TextStyle(
        fontFamily = FontFamily.Serif,
        fontWeight = FontWeight.Normal,
        fontSize = 24.sp,
        lineHeight = 30.sp,
        letterSpacing = (-0.2).sp,
    ),
    titleLarge = TextStyle(
        fontFamily = FontFamily.Serif,
        fontWeight = FontWeight.Medium,
        fontSize = 20.sp,
        lineHeight = 26.sp,
    ),
    titleMedium = TextStyle(
        fontFamily = FontFamily.SansSerif,
        fontWeight = FontWeight.SemiBold,
        fontSize = 16.sp,
        lineHeight = 22.sp,
    ),
    titleSmall = TextStyle(
        fontFamily = FontFamily.SansSerif,
        fontWeight = FontWeight.SemiBold,
        fontSize = 14.sp,
        lineHeight = 20.sp,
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
        letterSpacing = 0.1.sp,
    ),
    labelMedium = TextStyle(
        fontFamily = FontFamily.SansSerif,
        fontWeight = FontWeight.Medium,
        fontSize = 12.sp,
        lineHeight = 16.sp,
        letterSpacing = 0.2.sp,
    ),
    labelSmall = TextStyle(
        fontFamily = FontFamily.Monospace,
        fontWeight = FontWeight.Medium,
        fontSize = 11.sp,
        lineHeight = 14.sp,
        letterSpacing = 0.3.sp,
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

object ShmandelIcons {

    @Composable
    fun Codex(color: Color, size: Dp = 20.dp) {
        Canvas(modifier = Modifier.size(size)) {
            val s = Stroke(width = 1.8.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round)
            val gap = this.size.width * 0.10f
            val w = (this.size.width - gap * 3f) / 2f
            val h = this.size.height * 0.72f
            val top = (this.size.height - h) / 2f
            drawRoundRect(
                color = color,
                topLeft = Offset(gap, top),
                size = Size(w, h),
                cornerRadius = CornerRadius(2.5.dp.toPx()),
                style = s,
            )
            drawRoundRect(
                color = color,
                topLeft = Offset(gap * 2f + w, top),
                size = Size(w, h),
                cornerRadius = CornerRadius(2.5.dp.toPx()),
                style = s,
            )
        }
    }

    @Composable
    fun Forge(color: Color, size: Dp = 20.dp) {
        Canvas(modifier = Modifier.size(size)) {
            val s = Stroke(width = 1.8.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round)
            val cx = this.size.width / 2f
            val cy = this.size.height / 2f
            val r = this.size.minDimension * 0.42f
            val diamond = Path().apply {
                moveTo(cx, cy - r)
                lineTo(cx + r, cy)
                lineTo(cx, cy + r)
                lineTo(cx - r, cy)
                close()
            }
            drawPath(diamond, color = color, style = s)
            drawCircle(color = color, radius = 2.dp.toPx(), center = Offset(cx, cy))
        }
    }

    @Composable
    fun MapPin(color: Color, size: Dp = 20.dp) {
        Canvas(modifier = Modifier.size(size)) {
            val s = Stroke(width = 1.8.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round)
            val cx = this.size.width / 2f
            val h = this.size.height
            val cy = h * 0.40f
            val r = this.size.minDimension * 0.28f
            val pin = Path().apply {
                moveTo(cx, h * 0.88f)
                cubicTo(cx - r * 1.4f, cy + r * 0.8f, cx - r * 1.2f, cy - r, cx, cy - r)
                cubicTo(cx + r * 1.2f, cy - r, cx + r * 1.4f, cy + r * 0.8f, cx, h * 0.88f)
                close()
            }
            drawPath(pin, color = color, style = s)
            drawCircle(color = color, radius = r * 0.36f, center = Offset(cx, cy))
        }
    }

    @Composable
    fun Shutter(color: Color, size: Dp = 22.dp) {
        Canvas(modifier = Modifier.size(size)) {
            val s = Stroke(width = 1.8.dp.toPx(), cap = StrokeCap.Round)
            val cx = this.size.width / 2f
            val cy = this.size.height / 2f
            val r = this.size.minDimension * 0.42f
            drawCircle(color = color, radius = r, center = Offset(cx, cy), style = s)
            drawCircle(color = color, radius = r * 0.42f, center = Offset(cx, cy))
        }
    }

    @Composable
    fun Target(color: Color, size: Dp = 18.dp) {
        Canvas(modifier = Modifier.size(size)) {
            val s = Stroke(width = 1.8.dp.toPx(), cap = StrokeCap.Round)
            val cx = this.size.width / 2f
            val cy = this.size.height / 2f
            val r = this.size.minDimension * 0.34f
            drawCircle(color = color, radius = r, center = Offset(cx, cy), style = s)
            drawCircle(color = color, radius = 2.dp.toPx(), center = Offset(cx, cy))
            val tick = this.size.minDimension * 0.14f
            drawLine(color, Offset(cx, cy - r - tick), Offset(cx, cy - r + 1.dp.toPx()), strokeWidth = s.width, cap = StrokeCap.Round)
            drawLine(color, Offset(cx, cy + r - 1.dp.toPx()), Offset(cx, cy + r + tick), strokeWidth = s.width, cap = StrokeCap.Round)
            drawLine(color, Offset(cx - r - tick, cy), Offset(cx - r + 1.dp.toPx(), cy), strokeWidth = s.width, cap = StrokeCap.Round)
            drawLine(color, Offset(cx + r - 1.dp.toPx(), cy), Offset(cx + r + tick, cy), strokeWidth = s.width, cap = StrokeCap.Round)
        }
    }

    @Composable
    fun Sliders(color: Color, size: Dp = 16.dp) {
        Canvas(modifier = Modifier.size(size)) {
            val sw = 1.6.dp.toPx()
            val y1 = this.size.height * 0.30f
            val y2 = this.size.height * 0.70f
            drawLine(color, Offset(1.dp.toPx(), y1), Offset(this.size.width - 1.dp.toPx(), y1), strokeWidth = sw, cap = StrokeCap.Round)
            drawLine(color, Offset(1.dp.toPx(), y2), Offset(this.size.width - 1.dp.toPx(), y2), strokeWidth = sw, cap = StrokeCap.Round)
            drawCircle(color, radius = 2.6.dp.toPx(), center = Offset(this.size.width * 0.35f, y1))
            drawCircle(color, radius = 2.6.dp.toPx(), center = Offset(this.size.width * 0.68f, y2))
        }
    }
}
