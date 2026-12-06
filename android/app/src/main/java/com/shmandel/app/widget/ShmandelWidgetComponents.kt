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
) {
    Box(
        modifier = GlanceModifier
            .background(
                ImageProvider(if (highlighted) R.drawable.widget_pill_accent else R.drawable.widget_pill_glass)
            )
            .padding(horizontal = 8.dp, vertical = 3.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            text = text.uppercase(),
            maxLines = 1,
            style = TextStyle(
                color = ColorProvider(if (highlighted) ShmandelColors.OnAccent else ShmandelColors.Accent),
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
) {
    Box(
        modifier = modifier
            .background(ImageProvider(R.drawable.widget_pill_accent))
            .clickable(onClick)
            .padding(horizontal = if (compact) 10.dp else 12.dp, vertical = if (compact) 6.dp else 8.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            text = text,
            maxLines = 1,
            style = TextStyle(
                color = ColorProvider(ShmandelColors.OnAccent),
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
) {
    Box(
        modifier = GlanceModifier
            .size(size)
            .background(
                ImageProvider(if (accent) R.drawable.widget_circle_accent else R.drawable.widget_circle_glass)
            )
            .clickable(onClick),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            text = symbol,
            maxLines = 1,
            style = TextStyle(
                color = ColorProvider(if (accent) ShmandelColors.OnAccent else ShmandelColors.OnBackground),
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
) {
    Column(
        modifier = modifier
            .background(ImageProvider(R.drawable.widget_polaroid_paper))
            .padding(4.dp),
    ) {
        Box(
            modifier = GlanceModifier
                .fillMaxWidth()
                .defaultWeight()
                .background(ShmandelColors.SurfaceVariant)
                .cornerRadius(6.dp),
            contentAlignment = Alignment.Center,
        ) {
            if (bitmap != null) {
                Image(
                    provider = ImageProvider(bitmap),
                    contentDescription = "Relic thumbnail",
                    contentScale = ContentScale.Crop,
                    modifier = GlanceModifier.fillMaxSize().cornerRadius(6.dp),
                )
            } else {
                Text(
                    text = "···",
                    style = TextStyle(color = ColorProvider(ShmandelColors.OnSurfaceMuted), fontSize = 12.sp),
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
            if (!caption.isNullOrBlank()) {
                Text(
                    text = caption,
                    maxLines = 1,
                    modifier = GlanceModifier.defaultWeight(),
                    style = TextStyle(
                        color = ColorProvider(ShmandelColors.OnAccent),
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
                        color = ColorProvider(ShmandelColors.SurfaceElevated),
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
                    .background(if (activeOrDone) ShmandelColors.Accent else ShmandelColors.Outline)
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
