package com.shmandel.app.widget

import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import androidx.compose.runtime.Composable
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.graphics.drawable.toBitmap
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.Image
import androidx.glance.ImageProvider
import androidx.glance.action.clickable
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.GlanceAppWidgetReceiver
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
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.fillMaxWidth
import androidx.glance.layout.height
import androidx.glance.layout.padding
import androidx.glance.layout.width
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextStyle
import androidx.glance.unit.ColorProvider
import coil.request.ImageRequest
import coil.request.SuccessResult
import coil.size.Precision
import com.shmandel.app.MainActivity
import com.shmandel.app.R
import com.shmandel.app.ShmandelApp
import com.shmandel.app.core.db.QuestEntity
import com.shmandel.app.core.db.RelicEntity
import com.shmandel.app.core.network.parseWaypoints
import com.shmandel.app.core.theme.ShmandelColors
import java.util.concurrent.TimeUnit

class ShmandelWidget : GlanceAppWidget() {

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        val app = context.applicationContext as ShmandelApp
        val dao = app.db.relicDao()
        val pendingUnexposed = dao.getPendingUnexposed()
        val activeQuest = if (pendingUnexposed == null) app.db.questDao().getActive() else null
        val partnerLockedName = if (pendingUnexposed == null && activeQuest == null) {
            app.repository.getPartnerLockedName()
        } else {
            null
        }
        val latestCrystallized = if (pendingUnexposed == null && activeQuest == null && partnerLockedName == null) {
            dao.getLatestCrystallized()
        } else {
            null
        }

        val u1Bitmap = latestCrystallized?.u1Thumb?.let { loadWidgetBitmap(app, app.repository.mediaUrl(it)) }
        val u2Bitmap = latestCrystallized?.u2Thumb?.let { loadWidgetBitmap(app, app.repository.mediaUrl(it)) }

        provideContent {
            when {
                pendingUnexposed != null -> UnexposedPendingWidget(context, pendingUnexposed)
                activeQuest != null -> ActiveQuestWidget(context, activeQuest)
                partnerLockedName != null -> PartnerLockedWidget(context, partnerLockedName)
                latestCrystallized != null -> LatestRelicWidget(context, latestCrystallized, u1Bitmap, u2Bitmap)
                else -> EmptyWidget(context)
            }
        }
    }

    private suspend fun loadWidgetBitmap(app: ShmandelApp, url: String?): Bitmap? {
        if (url.isNullOrBlank()) return null
        return runCatching {
            val request = ImageRequest.Builder(app)
                .data(url)
                .size(400, 400)
                .precision(Precision.INEXACT)
                .allowHardware(false)
                .build()
            val result = app.imageLoader.execute(request)
            (result as? SuccessResult)?.drawable?.toBitmap()
        }.getOrNull()
    }
}

@Composable
private fun GlassBadge(text: String) {
    Box(
        modifier = GlanceModifier
            .background(ImageProvider(R.drawable.widget_pill_glass))
            .padding(horizontal = 10.dp, vertical = 4.dp),
    ) {
        Text(
            text = text,
            style = TextStyle(
                color = ColorProvider(ShmandelColors.Accent),
                fontSize = 11.sp,
                fontWeight = FontWeight.Medium,
            ),
        )
    }
}

@Composable
private fun GlassCtaButton(text: String) {
    Box(
        modifier = GlanceModifier
            .fillMaxWidth()
            .background(ImageProvider(R.drawable.widget_cta_pill))
            .padding(vertical = 10.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            text = text,
            style = TextStyle(
                color = ColorProvider(ShmandelColors.Background),
                fontSize = 13.sp,
                fontWeight = FontWeight.Bold,
            ),
        )
    }
}

@Composable
private fun UnexposedPendingWidget(context: Context, relic: RelicEntity) {
    val intent = Intent(context, MainActivity::class.java).apply {
        flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        putExtra(MainActivity.EXTRA_OPEN_CAPTURE_RELIC_ID, relic.id)
    }
    val remainingMs = (relic.expiresAtEpochMs - System.currentTimeMillis()).coerceAtLeast(0L)
    val hoursLeft = TimeUnit.MILLISECONDS.toHours(remainingMs)
    val minsLeft = TimeUnit.MILLISECONDS.toMinutes(remainingMs) % 60

    Column(
        modifier = GlanceModifier
            .fillMaxSize()
            .background(ImageProvider(R.drawable.widget_liquid_bg))
            .clickable(actionStartActivity(intent))
            .padding(16.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Row(
            modifier = GlanceModifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            GlassBadge("Darkroom")
            Spacer(modifier = GlanceModifier.defaultWeight())
            Text(
                text = "${hoursLeft}h ${minsLeft}m left",
                style = TextStyle(
                    color = ColorProvider(ShmandelColors.OnSurfaceMuted),
                    fontSize = 11.sp,
                ),
            )
        }
        Spacer(modifier = GlanceModifier.height(10.dp))
        Text(
            text = "Partner snapped a moment",
            maxLines = 1,
            style = TextStyle(
                color = ColorProvider(ShmandelColors.OnBackground),
                fontSize = 17.sp,
                fontWeight = FontWeight.Bold,
            ),
        )
        Spacer(modifier = GlanceModifier.height(3.dp))
        Text(
            text = "Take your photo to reveal both frames together.",
            maxLines = 1,
            style = TextStyle(
                color = ColorProvider(ShmandelColors.OnSurfaceMuted),
                fontSize = 12.sp,
            ),
        )
        Spacer(modifier = GlanceModifier.defaultWeight())
        GlassCtaButton("Take photo to reveal")
    }
}

@Composable
private fun ActiveQuestWidget(context: Context, quest: QuestEntity) {
    val intent = Intent(context, MainActivity::class.java).apply {
        flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        putExtra(MainActivity.EXTRA_OPEN_TAB, MainActivity.TAB_FORGE)
    }
    val waypoints = parseWaypoints(quest.waypointsJson)
    val totalSteps = waypoints.size.coerceAtLeast(1)
    val nextClue = waypoints.getOrNull(quest.currentStep)?.clue
        ?.takeIf { it.isNotBlank() }
        ?: "Tap to open active quest & check in"

    Column(
        modifier = GlanceModifier
            .fillMaxSize()
            .background(ImageProvider(R.drawable.widget_liquid_bg))
            .clickable(actionStartActivity(intent))
            .padding(16.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Row(
            modifier = GlanceModifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            GlassBadge(if (quest.fogOfWar) "Fog of War" else "Active Quest")
            Spacer(modifier = GlanceModifier.defaultWeight())
            Text(
                text = "Step ${(quest.currentStep + 1).coerceAtMost(totalSteps)} of $totalSteps",
                style = TextStyle(
                    color = ColorProvider(ShmandelColors.OnSurfaceMuted),
                    fontSize = 11.sp,
                ),
            )
        }
        Spacer(modifier = GlanceModifier.height(10.dp))
        Text(
            text = quest.title,
            maxLines = 1,
            style = TextStyle(
                color = ColorProvider(ShmandelColors.OnBackground),
                fontSize = 18.sp,
                fontWeight = FontWeight.Bold,
            ),
        )
        Spacer(modifier = GlanceModifier.height(3.dp))
        Text(
            text = nextClue,
            maxLines = 2,
            style = TextStyle(
                color = ColorProvider(ShmandelColors.OnSurfaceMuted),
                fontSize = 12.sp,
            ),
        )
        Spacer(modifier = GlanceModifier.defaultWeight())
        GlassCtaButton("Open quest")
    }
}

@Composable
private fun PartnerLockedWidget(context: Context, partnerName: String) {
    val intent = Intent(context, MainActivity::class.java).apply {
        flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        putExtra(MainActivity.EXTRA_OPEN_TAB, MainActivity.TAB_FORGE)
    }
    Column(
        modifier = GlanceModifier
            .fillMaxSize()
            .background(ImageProvider(R.drawable.widget_liquid_bg))
            .clickable(actionStartActivity(intent))
            .padding(16.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        GlassBadge("Forge")
        Spacer(modifier = GlanceModifier.height(10.dp))
        Text(
            text = "$partnerName locked in",
            maxLines = 1,
            style = TextStyle(
                color = ColorProvider(ShmandelColors.OnBackground),
                fontSize = 18.sp,
                fontWeight = FontWeight.Bold,
            ),
        )
        Spacer(modifier = GlanceModifier.height(3.dp))
        Text(
            text = "Finish swiping and lock in to reveal your match.",
            maxLines = 1,
            style = TextStyle(
                color = ColorProvider(ShmandelColors.OnSurfaceMuted),
                fontSize = 12.sp,
            ),
        )
        Spacer(modifier = GlanceModifier.defaultWeight())
        GlassCtaButton("Finish voting")
    }
}

@Composable
private fun LatestRelicWidget(
    context: Context,
    relic: RelicEntity,
    u1Bitmap: Bitmap?,
    u2Bitmap: Bitmap?,
) {
    val intent = Intent(context, MainActivity::class.java).apply {
        flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
    }
    val caption = listOfNotNull(
        relic.u1Caption?.takeIf { it.isNotBlank() },
        relic.u2Caption?.takeIf { it.isNotBlank() },
    ).joinToString(" / ")

    Column(
        modifier = GlanceModifier
            .fillMaxSize()
            .background(ImageProvider(R.drawable.widget_liquid_bg))
            .clickable(actionStartActivity(intent))
            .padding(10.dp),
    ) {
        Row(
            modifier = GlanceModifier
                .fillMaxWidth()
                .defaultWeight(),
        ) {
            WidgetThumb(bitmap = u1Bitmap, modifier = GlanceModifier.defaultWeight().fillMaxSize())
            Spacer(modifier = GlanceModifier.width(6.dp))
            WidgetThumb(bitmap = u2Bitmap, modifier = GlanceModifier.defaultWeight().fillMaxSize())
        }
        if (caption.isNotBlank()) {
            Spacer(modifier = GlanceModifier.height(6.dp))
            Text(
                text = caption,
                maxLines = 1,
                style = TextStyle(
                    color = ColorProvider(ShmandelColors.OnBackground),
                    fontSize = 12.sp,
                    fontWeight = FontWeight.Medium,
                ),
            )
        }
    }
}

@Composable
private fun WidgetThumb(bitmap: Bitmap?, modifier: GlanceModifier) {
    if (bitmap != null) {
        Image(
            provider = ImageProvider(bitmap),
            contentDescription = "Relic thumbnail",
            contentScale = ContentScale.Crop,
            modifier = modifier.cornerRadius(16.dp),
        )
    } else {
        Box(
            modifier = modifier
                .background(ShmandelColors.SurfaceVariant)
                .cornerRadius(16.dp),
            contentAlignment = Alignment.Center,
        ) {
            Text(
                text = "···",
                style = TextStyle(color = ColorProvider(ShmandelColors.OnSurfaceMuted)),
            )
        }
    }
}

@Composable
private fun EmptyWidget(context: Context) {
    val intent = Intent(context, MainActivity::class.java).apply {
        flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
    }
    Column(
        modifier = GlanceModifier
            .fillMaxSize()
            .background(ImageProvider(R.drawable.widget_liquid_bg))
            .clickable(actionStartActivity(intent))
            .padding(16.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        GlassBadge("Shmandel")
        Spacer(modifier = GlanceModifier.height(10.dp))
        Text(
            text = "Ready for your next moment",
            style = TextStyle(
                color = ColorProvider(ShmandelColors.OnBackground),
                fontSize = 16.sp,
                fontWeight = FontWeight.Bold,
            ),
        )
        Spacer(modifier = GlanceModifier.defaultWeight())
        GlassCtaButton("Open Codex")
    }
}

class ShmandelWidgetReceiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = ShmandelWidget()
}
