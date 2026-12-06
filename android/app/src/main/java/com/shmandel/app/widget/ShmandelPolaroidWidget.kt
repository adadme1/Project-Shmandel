package com.shmandel.app.widget

import android.content.Context
import android.graphics.Bitmap
import androidx.compose.runtime.Composable
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.Image
import androidx.glance.ImageProvider
import androidx.glance.LocalSize
import androidx.glance.action.actionParametersOf
import androidx.glance.action.clickable
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.GlanceAppWidgetReceiver
import androidx.glance.appwidget.SizeMode
import androidx.glance.appwidget.action.actionRunCallback
import androidx.glance.appwidget.action.actionStartActivity
import androidx.glance.appwidget.cornerRadius
import androidx.glance.appwidget.provideContent
import androidx.glance.background
import androidx.glance.layout.Alignment
import androidx.glance.layout.Box
import androidx.glance.layout.Column
import androidx.glance.layout.ContentScale
import androidx.glance.layout.Row
import androidx.glance.layout.Spacer
import androidx.glance.layout.fillMaxHeight
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.fillMaxWidth
import androidx.glance.layout.height
import androidx.glance.layout.padding
import androidx.glance.layout.width
import androidx.glance.text.FontFamily
import androidx.glance.text.FontStyle
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextAlign
import androidx.glance.text.TextStyle
import androidx.glance.unit.ColorProvider
import com.shmandel.app.R
import com.shmandel.app.ShmandelApp
import com.shmandel.app.core.db.RelicEntity
import com.shmandel.app.core.theme.ShmandelColors

class ShmandelPolaroidWidget : GlanceAppWidget() {

    override val sizeMode: SizeMode = SizeMode.Responsive(
        setOf(
            DpSize(140.dp, 130.dp),
            DpSize(270.dp, 130.dp),
            DpSize(270.dp, 260.dp),
        )
    )

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        val app = context.applicationContext as ShmandelApp
        val snapshot = ShmandelWidgetState.buildSnapshot(app)
        val rawIndex = ShmandelWidgetState.getPolaroidRelicIndex(app)
        val clampedIndex = snapshot.clampedIndex(rawIndex)
        val selected = snapshot.selectedRelic(clampedIndex)
        val frameMode = ShmandelWidgetState.getPolaroidFrameMode(app)

        // Strict Coil cap: <=2 bitmaps, 400x400 INEXACT allowHardware(false), CRYSTALLIZED relics only.
        // For spicy relics, load ONLY blurred thumbnails (never clear thumbs).
        val u1Bitmap = selected?.let {
            if (it.isSpicy) it.u1BlurThumb else it.u1Thumb
        }?.let { ShmandelWidgetState.loadWidgetBitmap(app, it) }
        val u2Bitmap = selected?.let {
            if (it.isSpicy) it.u2BlurThumb else it.u2Thumb
        }?.let { ShmandelWidgetState.loadWidgetBitmap(app, it) }

        provideContent {
            val size = LocalSize.current
            val isSmall = size.width < 210.dp && size.height < 200.dp
            val isLarge = size.height >= 210.dp
            val isSpicy = selected?.isSpicy == true
            val rootIntent = if (selected != null) {
                openCodexIntent(context, selected.id)
            } else {
                openCaptureIntent(context, source = "camera")
            }

            Box(
                modifier = GlanceModifier
                    .fillMaxSize()
                    .background(
                        ImageProvider(if (isSpicy) R.drawable.widget_redroom_bg else R.drawable.widget_liquid_bg)
                    )
                    .clickable(actionStartActivity(rootIntent))
                    .padding(if (isSmall) 10.dp else 12.dp),
            ) {
                if (selected != null) {
                    when {
                        isSmall -> PolaroidSmallBody(
                            context = context,
                            relic = selected,
                            relicCount = snapshot.recentRelics.size,
                            frameMode = frameMode,
                            u1Bitmap = u1Bitmap,
                            u2Bitmap = u2Bitmap,
                        )
                        isLarge -> PolaroidLargeBody(
                            context = context,
                            snapshot = snapshot,
                            relic = selected,
                            relicIndex = clampedIndex,
                            u1Bitmap = u1Bitmap,
                            u2Bitmap = u2Bitmap,
                        )
                        else -> PolaroidMediumBody(
                            context = context,
                            snapshot = snapshot,
                            relic = selected,
                            relicIndex = clampedIndex,
                            u1Bitmap = u1Bitmap,
                            u2Bitmap = u2Bitmap,
                        )
                    }
                } else {
                    PolaroidEmptyBody(context = context, syncError = snapshot.syncError, compact = isSmall)
                }
            }
        }
    }
}

@Composable
private fun PolaroidSmallBody(
    context: Context,
    relic: RelicEntity,
    relicCount: Int,
    frameMode: Int,
    u1Bitmap: Bitmap?,
    u2Bitmap: Bitmap?,
) {
    val isSpicy = relic.isSpicy
    val isUnseen = !ShmandelWidgetState.isRelicSeen(context, relic.id)
    val activeCaption = if (isSpicy) {
        "Velvet Relic · Hold in app"
    } else {
        when (frameMode) {
            1 -> relic.u1Caption?.takeIf { it.isNotBlank() }
            2 -> relic.u2Caption?.takeIf { it.isNotBlank() }
            else -> formatRelicCombinedCaption(relic.u1Caption, relic.u2Caption)
        }
    }
    val dateLabel = ShmandelWidgetState.formatFilmDate(relic.crystallizedAtEpochMs ?: relic.expiresAtEpochMs)
    val modeLabel = when (frameMode) {
        1 -> "1"
        2 -> "2"
        else -> "2x"
    }

    Box(modifier = GlanceModifier.fillMaxSize()) {
        Column(
            modifier = GlanceModifier
                .fillMaxSize()
                .background(
                    ImageProvider(if (isSpicy) R.drawable.widget_redroom_polaroid_paper else R.drawable.widget_polaroid_paper)
                )
                .padding(5.dp),
        ) {
            Row(modifier = GlanceModifier.fillMaxWidth().defaultWeight()) {
                when (frameMode) {
                    1 -> PolaroidPhotoFrame(u1Bitmap, GlanceModifier.fillMaxSize(), isSpicy = isSpicy)
                    2 -> PolaroidPhotoFrame(u2Bitmap, GlanceModifier.fillMaxSize(), isSpicy = isSpicy)
                    else -> {
                        PolaroidPhotoFrame(u1Bitmap, GlanceModifier.defaultWeight().fillMaxHeight(), isSpicy = isSpicy)
                        Spacer(modifier = GlanceModifier.width(3.dp))
                        PolaroidPhotoFrame(u2Bitmap, GlanceModifier.defaultWeight().fillMaxHeight(), isSpicy = isSpicy)
                    }
                }
            }
            Row(
                modifier = GlanceModifier
                    .fillMaxWidth()
                    .height(20.dp)
                    .padding(horizontal = 4.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(
                    text = activeCaption ?: "Dual Relic",
                    maxLines = 1,
                    modifier = GlanceModifier.defaultWeight(),
                    style = TextStyle(
                        color = ColorProvider(if (isSpicy) ShmandelColors.SpicyAccentGlow else ShmandelColors.SatinPaperInk),
                        fontSize = 9.5.sp,
                        fontFamily = FontFamily.Serif,
                        fontStyle = FontStyle.Italic,
                    ),
                )
                Spacer(modifier = GlanceModifier.width(3.dp))
                Text(
                    text = dateLabel,
                    maxLines = 1,
                    style = TextStyle(
                        color = ColorProvider(if (isSpicy) ShmandelColors.SpicyTextMuted else ShmandelColors.SatinPaperMuted),
                        fontSize = 7.5.sp,
                        fontFamily = FontFamily.Monospace,
                        fontWeight = FontWeight.Bold,
                    ),
                )
            }
        }

        Row(
            modifier = GlanceModifier.fillMaxWidth().padding(6.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            if (isSpicy) {
                WidgetStatusPill("RED ROOM", highlighted = true, spicy = true)
            } else if (isUnseen) {
                WidgetStatusPill("NEW", highlighted = true)
            }
            Spacer(modifier = GlanceModifier.defaultWeight())
            if (isUnseen) {
                WidgetCircleButton(
                    symbol = "✓",
                    onClick = actionRunCallback<MarkItemSeenAction>(
                        actionParametersOf(
                            WidgetActionParams.KIND to "relic",
                            WidgetActionParams.ITEM_ID to relic.id,
                        )
                    ),
                    size = 20.dp,
                    accent = true,
                    spicy = isSpicy,
                )
                Spacer(modifier = GlanceModifier.width(3.dp))
            }
            WidgetCircleButton(
                symbol = modeLabel,
                onClick = actionRunCallback<TogglePolaroidFrameAction>(),
                size = 20.dp,
            )
            if (relicCount > 1) {
                Spacer(modifier = GlanceModifier.width(3.dp))
                WidgetCircleButton(
                    symbol = "›",
                    onClick = actionRunCallback<CycleRelicAction>(
                        actionParametersOf(
                            WidgetActionParams.STEP to 1,
                            WidgetActionParams.TARGET to "polaroid",
                        )
                    ),
                    size = 20.dp,
                )
            }
        }
    }
}

@Composable
private fun PolaroidPhotoFrame(bitmap: Bitmap?, modifier: GlanceModifier, isSpicy: Boolean = false) {
    Box(
        modifier = modifier
            .background(if (isSpicy) ShmandelColors.SpicySurfaceElevated else ShmandelColors.SurfaceVariant)
            .cornerRadius(4.dp),
        contentAlignment = Alignment.Center,
    ) {
        if (bitmap != null) {
            Image(
                provider = ImageProvider(bitmap),
                contentDescription = if (isSpicy) "Red Room blurred thumbnail" else "Relic thumbnail",
                contentScale = ContentScale.Crop,
                modifier = GlanceModifier.fillMaxSize().cornerRadius(4.dp),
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
}

@Composable
private fun PolaroidMediumBody(
    context: Context,
    snapshot: WidgetSnapshot,
    relic: RelicEntity,
    relicIndex: Int,
    u1Bitmap: Bitmap?,
    u2Bitmap: Bitmap?,
) {
    val isSpicy = relic.isSpicy
    val count = snapshot.recentRelics.size.coerceAtLeast(1)
    val isUnseen = !ShmandelWidgetState.isRelicSeen(context, relic.id)
    val dateLabel = ShmandelWidgetState.formatFilmDate(relic.crystallizedAtEpochMs ?: relic.expiresAtEpochMs)
    val caption = if (isSpicy) {
        "Velvet Relic · Hold in app"
    } else {
        formatRelicCombinedCaption(relic.u1Caption, relic.u2Caption)
    }
    val codexAction = actionStartActivity(openCodexIntent(context, relic.id))
    val cameraAction = actionStartActivity(openCaptureIntent(context, source = "camera"))
    val libraryAction = actionStartActivity(openCaptureIntent(context, source = "library"))

    Column(modifier = GlanceModifier.fillMaxSize()) {
        Row(
            modifier = GlanceModifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            WidgetStatusPill(
                text = when {
                    isSpicy && isUnseen -> "RED ROOM · NEW"
                    isSpicy -> "RED ROOM"
                    isUnseen -> "NEW · Polaroid"
                    count > 1 -> "Polaroid ${relicIndex + 1}/$count"
                    else -> "Polaroid"
                },
                highlighted = isUnseen || isSpicy,
                spicy = isSpicy,
            )
            Spacer(modifier = GlanceModifier.defaultWeight())
            val toast = snapshot.actionFeedback
            if (toast != null) {
                WidgetToastPill(toast)
            } else {
                Text(
                    text = dateLabel,
                    maxLines = 1,
                    style = TextStyle(
                        color = ColorProvider(if (isSpicy) ShmandelColors.SpicyAccentGlow else ShmandelColors.Accent),
                        fontSize = 9.5.sp,
                        fontFamily = FontFamily.Monospace,
                        fontWeight = FontWeight.Bold,
                    ),
                )
            }
            Spacer(modifier = GlanceModifier.width(4.dp))
            if (isUnseen) {
                WidgetCircleButton(
                    symbol = "✓",
                    onClick = actionRunCallback<MarkItemSeenAction>(
                        actionParametersOf(
                            WidgetActionParams.KIND to "relic",
                            WidgetActionParams.ITEM_ID to relic.id,
                        )
                    ),
                    size = 20.dp,
                    accent = true,
                    spicy = isSpicy,
                )
                Spacer(modifier = GlanceModifier.width(3.dp))
            }
            if (count > 1) {
                WidgetCircleButton(
                    symbol = "‹",
                    onClick = actionRunCallback<CycleRelicAction>(
                        actionParametersOf(
                            WidgetActionParams.STEP to -1,
                            WidgetActionParams.TARGET to "polaroid",
                        )
                    ),
                    size = 20.dp,
                )
                Spacer(modifier = GlanceModifier.width(3.dp))
                WidgetCircleButton(
                    symbol = "›",
                    onClick = actionRunCallback<CycleRelicAction>(
                        actionParametersOf(
                            WidgetActionParams.STEP to 1,
                            WidgetActionParams.TARGET to "polaroid",
                        )
                    ),
                    size = 20.dp,
                )
                Spacer(modifier = GlanceModifier.width(3.dp))
            }
            WidgetCircleButton(
                symbol = "↻",
                onClick = actionRunCallback<RefreshWidgetAction>(),
                size = 20.dp,
            )
        }

        Spacer(modifier = GlanceModifier.height(6.dp))

        Row(
            modifier = GlanceModifier.fillMaxWidth().defaultWeight(),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Row(
                modifier = GlanceModifier.defaultWeight().fillMaxHeight().clickable(codexAction),
            ) {
                PolaroidPrintCard(
                    bitmap = u1Bitmap,
                    chinHeight = 10.dp,
                    isSpicy = isSpicy,
                    modifier = GlanceModifier.defaultWeight().fillMaxHeight(),
                )
                Spacer(modifier = GlanceModifier.width(6.dp))
                PolaroidPrintCard(
                    bitmap = u2Bitmap,
                    chinHeight = 10.dp,
                    isSpicy = isSpicy,
                    modifier = GlanceModifier.defaultWeight().fillMaxHeight(),
                )
            }
            Spacer(modifier = GlanceModifier.width(8.dp))
            Column(
                modifier = GlanceModifier
                    .width(52.dp)
                    .fillMaxHeight(),
            ) {
                Box(
                    modifier = GlanceModifier
                        .fillMaxWidth()
                        .defaultWeight()
                        .background(ImageProvider(if (isSpicy) R.drawable.widget_redroom_pill_accent else R.drawable.widget_pill_accent))
                        .clickable(cameraAction),
                    contentAlignment = Alignment.Center,
                ) {
                    Text(
                        text = "Snap",
                        maxLines = 1,
                        style = TextStyle(
                            color = ColorProvider(if (isSpicy) ShmandelColors.SpicyOnAccent else ShmandelColors.OnAccent),
                            fontSize = 10.sp,
                            fontWeight = FontWeight.Bold,
                            textAlign = TextAlign.Center,
                        ),
                    )
                }
                Spacer(modifier = GlanceModifier.height(5.dp))
                Box(
                    modifier = GlanceModifier
                        .fillMaxWidth()
                        .defaultWeight()
                        .background(ImageProvider(R.drawable.widget_pill_muted))
                        .clickable(libraryAction),
                    contentAlignment = Alignment.Center,
                ) {
                    Text(
                        text = "Upload",
                        maxLines = 1,
                        style = TextStyle(
                            color = ColorProvider(ShmandelColors.OnBackground),
                            fontSize = 9.5.sp,
                            fontWeight = FontWeight.Medium,
                            textAlign = TextAlign.Center,
                        ),
                    )
                }
            }
        }

        Spacer(modifier = GlanceModifier.height(5.dp))

        Text(
            text = caption ?: "Tap frames to open in Codex",
            maxLines = 1,
            style = TextStyle(
                color = ColorProvider(
                    when {
                        isSpicy -> ShmandelColors.SpicyAccentGlow
                        caption != null -> ShmandelColors.OnBackground
                        else -> ShmandelColors.OnSurfaceMuted
                    }
                ),
                fontSize = 11.sp,
                fontFamily = if (caption != null) FontFamily.Serif else FontFamily.SansSerif,
                fontStyle = if (caption != null) FontStyle.Italic else FontStyle.Normal,
            ),
        )
    }
}

@Composable
private fun PolaroidLargeBody(
    context: Context,
    snapshot: WidgetSnapshot,
    relic: RelicEntity,
    relicIndex: Int,
    u1Bitmap: Bitmap?,
    u2Bitmap: Bitmap?,
) {
    val isSpicy = relic.isSpicy
    val count = snapshot.recentRelics.size.coerceAtLeast(1)
    val isUnseen = !ShmandelWidgetState.isRelicSeen(context, relic.id)
    val dateLabel = ShmandelWidgetState.formatFilmDate(relic.crystallizedAtEpochMs ?: relic.expiresAtEpochMs)
    val caption = if (isSpicy) {
        "Velvet Relic · Hold in app"
    } else {
        formatRelicCombinedCaption(relic.u1Caption, relic.u2Caption)
    }
    val codexAction = actionStartActivity(openCodexIntent(context, relic.id))
    val cameraAction = actionStartActivity(openCaptureIntent(context, source = "camera"))
    val libraryAction = actionStartActivity(openCaptureIntent(context, source = "library"))

    Column(modifier = GlanceModifier.fillMaxSize()) {
        Row(
            modifier = GlanceModifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            WidgetStatusPill(
                text = when {
                    isSpicy && isUnseen -> "RED ROOM · NEW"
                    isSpicy -> "RED ROOM"
                    isUnseen -> "NEW · Polaroid"
                    count > 1 -> "Polaroid ${relicIndex + 1}/$count"
                    else -> "Polaroid"
                },
                highlighted = isUnseen || isSpicy,
                spicy = isSpicy,
            )
            Spacer(modifier = GlanceModifier.defaultWeight())
            val toast = snapshot.actionFeedback
            if (toast != null) {
                WidgetToastPill(toast)
            } else {
                Text(
                    text = dateLabel,
                    maxLines = 1,
                    style = TextStyle(
                        color = ColorProvider(if (isSpicy) ShmandelColors.SpicyAccentGlow else ShmandelColors.Accent),
                        fontSize = 10.sp,
                        fontFamily = FontFamily.Monospace,
                        fontWeight = FontWeight.Bold,
                    ),
                )
            }
            Spacer(modifier = GlanceModifier.width(4.dp))
            if (isUnseen) {
                WidgetCircleButton(
                    symbol = "✓",
                    onClick = actionRunCallback<MarkItemSeenAction>(
                        actionParametersOf(
                            WidgetActionParams.KIND to "relic",
                            WidgetActionParams.ITEM_ID to relic.id,
                        )
                    ),
                    size = 22.dp,
                    accent = true,
                    spicy = isSpicy,
                )
                Spacer(modifier = GlanceModifier.width(3.dp))
            }
            if (count > 1) {
                WidgetCircleButton(
                    symbol = "‹",
                    onClick = actionRunCallback<CycleRelicAction>(
                        actionParametersOf(
                            WidgetActionParams.STEP to -1,
                            WidgetActionParams.TARGET to "polaroid",
                        )
                    ),
                    size = 22.dp,
                )
                Spacer(modifier = GlanceModifier.width(3.dp))
                WidgetCircleButton(
                    symbol = "›",
                    onClick = actionRunCallback<CycleRelicAction>(
                        actionParametersOf(
                            WidgetActionParams.STEP to 1,
                            WidgetActionParams.TARGET to "polaroid",
                        )
                    ),
                    size = 22.dp,
                )
                Spacer(modifier = GlanceModifier.width(3.dp))
            }
            WidgetCircleButton(
                symbol = "↻",
                onClick = actionRunCallback<RefreshWidgetAction>(),
                size = 22.dp,
            )
        }

        Spacer(modifier = GlanceModifier.height(8.dp))

        Row(
            modifier = GlanceModifier.fillMaxWidth().defaultWeight().clickable(codexAction),
        ) {
            PolaroidPrintCard(
                bitmap = u1Bitmap,
                caption = if (isSpicy) null else relic.u1Caption,
                dateStamp = dateLabel,
                chinHeight = 22.dp,
                isSpicy = isSpicy,
                modifier = GlanceModifier.defaultWeight().fillMaxHeight(),
            )
            Spacer(modifier = GlanceModifier.width(10.dp))
            PolaroidPrintCard(
                bitmap = u2Bitmap,
                caption = if (isSpicy) null else relic.u2Caption,
                chinHeight = 22.dp,
                isSpicy = isSpicy,
                modifier = GlanceModifier.defaultWeight().fillMaxHeight(),
            )
        }

        if (caption != null) {
            Spacer(modifier = GlanceModifier.height(8.dp))
            Box(
                modifier = GlanceModifier
                    .fillMaxWidth()
                    .background(ImageProvider(if (isSpicy) R.drawable.widget_redroom_card_glass else R.drawable.widget_card_glass))
                    .padding(horizontal = 10.dp, vertical = 7.dp),
            ) {
                Text(
                    text = if (isSpicy) caption else "\"$caption\"",
                    maxLines = 2,
                    style = TextStyle(
                        color = ColorProvider(if (isSpicy) ShmandelColors.SpicyAccentGlow else ShmandelColors.OnBackground),
                        fontSize = 12.sp,
                        fontFamily = FontFamily.Serif,
                        fontStyle = FontStyle.Italic,
                    ),
                )
            }
        }

        Spacer(modifier = GlanceModifier.height(8.dp))

        Row(
            modifier = GlanceModifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                text = "${snapshot.totalRelicCount} crystallized",
                maxLines = 1,
                style = TextStyle(
                    color = ColorProvider(ShmandelColors.OnSurfaceMuted),
                    fontSize = 11.sp,
                    fontWeight = FontWeight.Medium,
                ),
            )
            Spacer(modifier = GlanceModifier.defaultWeight())
            WidgetMutedPill(
                text = "Upload",
                compact = true,
                onClick = libraryAction,
            )
            Spacer(modifier = GlanceModifier.width(6.dp))
            WidgetAccentPill(
                text = "Camera",
                compact = true,
                onClick = cameraAction,
                spicy = isSpicy,
            )
        }
    }
}

@Composable
private fun PolaroidEmptyBody(context: Context, syncError: String?, compact: Boolean) {
    val cameraAction = actionStartActivity(openCaptureIntent(context, source = "camera"))
    val libraryAction = actionStartActivity(openCaptureIntent(context, source = "library"))
    val isAuthError = syncError?.contains("401") == true || syncError?.contains("403") == true

    Column(
        modifier = GlanceModifier
            .fillMaxSize()
            .background(ImageProvider(R.drawable.widget_card_glass))
            .clickable(cameraAction)
            .padding(12.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        WidgetStatusPill(if (isAuthError) "Setup" else "Polaroids", highlighted = isAuthError)
        Spacer(modifier = GlanceModifier.height(8.dp))
        Text(
            text = if (isAuthError) "Open Settings & update token" else "Capture your first Relic",
            maxLines = 2,
            style = TextStyle(
                color = ColorProvider(ShmandelColors.OnBackground),
                fontSize = if (compact) 12.sp else 14.sp,
                fontWeight = FontWeight.Bold,
                textAlign = TextAlign.Center,
            ),
        )
        if (!compact && !isAuthError) {
            Spacer(modifier = GlanceModifier.height(8.dp))
            Row(verticalAlignment = Alignment.CenterVertically) {
                WidgetMutedPill(
                    text = "Camera",
                    compact = true,
                    onClick = cameraAction,
                )
                Spacer(modifier = GlanceModifier.width(8.dp))
                WidgetMutedPill(
                    text = "Upload",
                    compact = true,
                    onClick = libraryAction,
                )
            }
        }
    }
}

class ShmandelPolaroidWidgetReceiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = ShmandelPolaroidWidget()
}
