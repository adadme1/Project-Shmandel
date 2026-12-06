package com.shmandel.app.widget

import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import androidx.compose.runtime.Composable
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.glance.GlanceModifier
import androidx.glance.Image
import androidx.glance.ImageProvider
import androidx.glance.action.Action
import androidx.glance.action.clickable
import androidx.glance.appwidget.cornerRadius
import androidx.glance.background
import androidx.glance.layout.Alignment
import androidx.glance.layout.Box
import androidx.glance.layout.Column
import androidx.glance.layout.ContentScale
import androidx.glance.layout.Row
import androidx.glance.layout.Spacer
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.fillMaxWidth
import androidx.glance.layout.height
import androidx.glance.layout.padding
import androidx.glance.layout.size
import androidx.glance.layout.width
import androidx.glance.text.FontFamily
import androidx.glance.text.FontStyle
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextAlign
import androidx.glance.text.TextStyle
import androidx.glance.unit.ColorProvider
import com.shmandel.app.MainActivity
import com.shmandel.app.R
import com.shmandel.app.core.theme.ShmandelColors

fun openCodexIntent(context: Context, relicId: String? = null): Intent =
    Intent(context, MainActivity::class.java).apply {
        action = "com.shmandel.widget.CODEX_${relicId ?: "list"}"
        flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        if (!relicId.isNullOrBlank()) {
            putExtra(MainActivity.EXTRA_OPEN_RELIC_ID, relicId)
        } else {
            putExtra(MainActivity.EXTRA_OPEN_TAB, MainActivity.TAB_CODEX)
        }
    }

fun openForgeIntent(context: Context): Intent =
    Intent(context, MainActivity::class.java).apply {
        action = "com.shmandel.widget.FORGE"
        flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        putExtra(MainActivity.EXTRA_OPEN_TAB, MainActivity.TAB_FORGE)
    }

fun openCaptureIntent(
    context: Context,
    relicId: String? = null,
    questId: String? = null,
    source: String? = null,
): Intent =
    Intent(context, MainActivity::class.java).apply {
        action = "com.shmandel.widget.CAPTURE_${relicId ?: questId ?: "new"}_${source ?: "any"}"
        flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        if (!source.isNullOrBlank()) {
            putExtra(MainActivity.EXTRA_CAPTURE_SOURCE, source)
        }
        if (!relicId.isNullOrBlank()) {
            putExtra(MainActivity.EXTRA_OPEN_CAPTURE_RELIC_ID, relicId)
        } else {
            putExtra(MainActivity.EXTRA_OPEN_CAPTURE, true)
            if (!questId.isNullOrBlank()) {
                putExtra(MainActivity.EXTRA_OPEN_CAPTURE_QUEST_ID, questId)
            }
        }
    }

@Composable
fun WidgetStatusPill(
    text: String,
    highlighted: Boolean = false,
    spicy: Boolean = false,
) {
    val bgRes = when {
        spicy -> R.drawable.widget_redroom_pill_accent
        highlighted -> R.drawable.widget_pill_accent
        else -> R.drawable.widget_pill_glass
    }
    val textColor = when {
        spicy -> ShmandelColors.SpicyOnAccent
        highlighted -> ShmandelColors.OnAccent
        else -> ShmandelColors.ChampagneRose
    }
    Box(
        modifier = GlanceModifier
            .background(ImageProvider(bgRes))
            .padding(horizontal = 8.dp, vertical = 3.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            text = text.uppercase(),
            maxLines = 1,
            style = TextStyle(
                color = ColorProvider(textColor),
                fontSize = 9.sp,
                fontWeight = FontWeight.Bold,
            ),
        )
    }
}

@Composable
fun WidgetToastPill(text: String) {
    Box(
        modifier = GlanceModifier
            .background(ImageProvider(R.drawable.widget_pill_accent))
            .padding(horizontal = 7.dp, vertical = 2.5.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            text = text,
            maxLines = 1,
            style = TextStyle(
                color = ColorProvider(ShmandelColors.OnAccent),
                fontSize = 9.sp,
                fontWeight = FontWeight.Bold,
            ),
        )
    }
}

@Composable
fun WidgetAccentPill(
    text: String,
    compact: Boolean,
    onClick: Action,
    modifier: GlanceModifier = GlanceModifier,
    spicy: Boolean = false,
) {
    Box(
        modifier = modifier
            .background(
                ImageProvider(if (spicy) R.drawable.widget_redroom_pill_accent else R.drawable.widget_pill_accent)
            )
            .clickable(onClick)
            .padding(horizontal = if (compact) 10.dp else 12.dp, vertical = if (compact) 6.dp else 8.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            text = text,
            maxLines = 1,
            style = TextStyle(
                color = ColorProvider(if (spicy) ShmandelColors.SpicyOnAccent else ShmandelColors.OnAccent),
                fontSize = if (compact) 10.5.sp else 11.5.sp,
                fontWeight = FontWeight.Bold,
                textAlign = TextAlign.Center,
            ),
        )
    }
}

@Composable
fun WidgetMutedPill(
    text: String,
    compact: Boolean,
    onClick: Action,
    modifier: GlanceModifier = GlanceModifier,
) {
    Box(
        modifier = modifier
            .background(ImageProvider(R.drawable.widget_pill_muted))
            .clickable(onClick)
            .padding(horizontal = if (compact) 9.dp else 11.dp, vertical = if (compact) 6.dp else 8.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            text = text,
            maxLines = 1,
            style = TextStyle(
                color = ColorProvider(ShmandelColors.OnBackground),
                fontSize = if (compact) 10.sp else 11.sp,
                fontWeight = FontWeight.Medium,
                textAlign = TextAlign.Center,
            ),
        )
    }
}

@Composable
fun WidgetCircleButton(
    symbol: String,
    onClick: Action,
    size: Dp = 22.dp,
    accent: Boolean = false,
    spicy: Boolean = false,
) {
    val bgRes = when {
        spicy -> R.drawable.widget_redroom_circle_accent
        accent -> R.drawable.widget_circle_accent
        else -> R.drawable.widget_circle_glass
    }
    val fgColor = when {
        spicy -> ShmandelColors.SpicyOnAccent
        accent -> ShmandelColors.OnAccent
        else -> ShmandelColors.OnBackground
    }
    Box(
        modifier = GlanceModifier
            .size(size)
            .background(ImageProvider(bgRes))
            .clickable(onClick),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            text = symbol,
            maxLines = 1,
            style = TextStyle(
                color = ColorProvider(fgColor),
                fontSize = (size.value * 0.48f).sp,
                fontWeight = FontWeight.Bold,
                textAlign = TextAlign.Center,
            ),
        )
    }
}

@Composable
fun PolaroidPrintCard(
    bitmap: Bitmap?,
    caption: String? = null,
    dateStamp: String? = null,
    chinHeight: Dp = 12.dp,
    modifier: GlanceModifier = GlanceModifier,
    isSpicy: Boolean = false,
) {
    Column(
        modifier = modifier
            .background(
                ImageProvider(if (isSpicy) R.drawable.widget_redroom_polaroid_paper else R.drawable.widget_polaroid_paper)
            )
            .padding(4.dp),
    ) {
        Box(
            modifier = GlanceModifier
                .fillMaxWidth()
                .defaultWeight()
                .background(if (isSpicy) ShmandelColors.SpicySurfaceElevated else ShmandelColors.SurfaceVariant)
                .cornerRadius(6.dp),
            contentAlignment = Alignment.Center,
        ) {
            if (bitmap != null) {
                Image(
                    provider = ImageProvider(bitmap),
                    contentDescription = if (isSpicy) "Red Room blurred thumbnail" else "Relic thumbnail",
                    contentScale = ContentScale.Crop,
                    modifier = GlanceModifier.fillMaxSize().cornerRadius(6.dp),
                )
            } else {
                Text(
                    text = if (isSpicy) "RED ROOM" else "···",
                    style = TextStyle(
                        color = ColorProvider(if (isSpicy) ShmandelColors.SpicyAccentGlow else ShmandelColors.OnSurfaceMuted),
                        fontSize = if (isSpicy) 8.5.sp else 12.sp,
                        fontWeight = if (isSpicy) FontWeight.Bold else FontWeight.Normal,
                    ),
                )
            }
        }
        Row(
            modifier = GlanceModifier
                .fillMaxWidth()
                .height(chinHeight)
                .padding(horizontal = 3.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            if (isSpicy) {
                Text(
                    text = "RED ROOM",
                    maxLines = 1,
                    modifier = GlanceModifier.defaultWeight(),
                    style = TextStyle(
                        color = ColorProvider(ShmandelColors.SpicyAccentGlow),
                        fontSize = 7.5.sp,
                        fontWeight = FontWeight.Bold,
                    ),
                )
            } else if (!caption.isNullOrBlank()) {
                Text(
                    text = caption,
                    maxLines = 1,
                    modifier = GlanceModifier.defaultWeight(),
                    style = TextStyle(
                        color = ColorProvider(ShmandelColors.SatinPaperInk),
                        fontSize = 8.5.sp,
                        fontFamily = FontFamily.Serif,
                        fontStyle = FontStyle.Italic,
                    ),
                )
            } else {
                Spacer(modifier = GlanceModifier.defaultWeight())
            }
            if (!dateStamp.isNullOrBlank()) {
                Spacer(modifier = GlanceModifier.width(3.dp))
                Text(
                    text = dateStamp,
                    maxLines = 1,
                    style = TextStyle(
                        color = ColorProvider(if (isSpicy) ShmandelColors.SpicyTextMuted else ShmandelColors.SatinPaperMuted),
                        fontSize = 7.sp,
                        fontFamily = FontFamily.Monospace,
                        fontWeight = FontWeight.Bold,
                    ),
                )
            }
        }
    }
}

@Composable
fun QuestProgressBar(currentStep: Int, totalSteps: Int) {
    val count = totalSteps.coerceIn(1, 6)
    val clamped = currentStep.coerceIn(0, count - 1)
    Row(
        modifier = GlanceModifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        for (idx in 0 until count) {
            val activeOrDone = idx <= clamped
            Box(
                modifier = GlanceModifier
                    .defaultWeight()
                    .height(if (idx == clamped) 5.dp else 3.5.dp)
                    .background(if (activeOrDone) ShmandelColors.AccentGlow else ShmandelColors.Outline)
                    .cornerRadius(999.dp),
            ) {}
            if (idx < count - 1) {
                Spacer(modifier = GlanceModifier.width(4.dp))
            }
        }
    }
}

fun formatRelicCombinedCaption(u1Caption: String?, u2Caption: String?): String? {
    val parts = listOfNotNull(
        u1Caption?.trim()?.takeIf { it.isNotEmpty() },
        u2Caption?.trim()?.takeIf { it.isNotEmpty() },
    )
    return if (parts.isEmpty()) null else parts.joinToString(" / ")
}
