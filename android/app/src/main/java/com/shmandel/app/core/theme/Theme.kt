package com.shmandel.app.core.theme

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color

object ShmandelColors {
    val Background = Color(0xFF0E0F12)
    val Surface = Color(0xFF17191F)
    val SurfaceVariant = Color(0xFF22252E)
    val OnBackground = Color(0xFFF2F3F5)
    val OnSurfaceMuted = Color(0xFF9AA0AE)
    val Outline = Color(0xFF2E323D)
    val Accent = Color(0xFFE07A5F)
    val OnAccent = Color(0xFF120C0A)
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

@Composable
fun ShmandelTheme(content: @Composable () -> Unit) {
    MaterialTheme(
        colorScheme = DarkScheme,
        content = content,
    )
}
