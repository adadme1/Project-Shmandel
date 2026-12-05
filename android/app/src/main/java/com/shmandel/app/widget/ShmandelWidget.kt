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
import com.shmandel.app.ShmandelApp
import com.shmandel.app.core.db.QuestEntity
import com.shmandel.app.core.db.RelicEntity
import com.shmandel.app.core.network.parseWaypoints
import com.shmandel.app.core.theme.ShmandelColors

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
private fun UnexposedPendingWidget(context: Context, relic: RelicEntity) {
    val intent = Intent(context, MainActivity::class.java).apply {
        flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        putExtra(MainActivity.EXTRA_OPEN_CAPTURE_RELIC_ID, relic.id)
    }
    Column(
        modifier = GlanceModifier
            .fillMaxSize()
            .background(ShmandelColors.Surface)
            .cornerRadius(16.dp)
            .clickable(actionStartActivity(intent))
            .padding(14.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(
            text = "DARKROOM · UNEXPOSED",
            style = TextStyle(
                color = ColorProvider(ShmandelColors.Accent),
                fontSize = 11.sp,
                fontWeight = FontWeight.Bold,
            ),
        )
        Spacer(modifier = GlanceModifier.height(6.dp))
        Text(
            text = "Partner snapped a moment",
            style = TextStyle(
                color = ColorProvider(ShmandelColors.OnBackground),
                fontSize = 16.sp,
                fontWeight = FontWeight.Bold,
            ),
        )
        Spacer(modifier = GlanceModifier.height(4.dp))
        Text(
            text = "Tap to capture your frame & develop",
            style = TextStyle(
                color = ColorProvider(ShmandelColors.OnSurfaceMuted),
                fontSize = 12.sp,
            ),
        )
    }
}

@Composable
private fun ActiveQuestWidget(context: Context, quest: QuestEntity) {
    val intent = Intent(context, MainActivity::class.java).apply {
        flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        putExtra(MainActivity.EXTRA_OPEN_TAB, MainActivity.TAB_FORGE)
    }
    val waypoints = parseWaypoints(quest.waypointsJson)
    val nextClue = waypoints.getOrNull(quest.currentStep)?.clue
        ?.takeIf { it.isNotBlank() }
        ?: "Tap to open active quest & check in"

    Column(
        modifier = GlanceModifier
            .fillMaxSize()
            .background(ShmandelColors.Surface)
            .cornerRadius(16.dp)
            .clickable(actionStartActivity(intent))
            .padding(14.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(
            text = "QUEST ACTIVE",
            style = TextStyle(
                color = ColorProvider(ShmandelColors.Accent),
                fontSize = 11.sp,
                fontWeight = FontWeight.Bold,
            ),
        )
        Spacer(modifier = GlanceModifier.height(6.dp))
        Text(
            text = quest.title,
            maxLines = 1,
            style = TextStyle(
                color = ColorProvider(ShmandelColors.OnBackground),
                fontSize = 16.sp,
                fontWeight = FontWeight.Bold,
            ),
        )
        Spacer(modifier = GlanceModifier.height(4.dp))
        Text(
            text = nextClue,
            maxLines = 2,
            style = TextStyle(
                color = ColorProvider(ShmandelColors.OnSurfaceMuted),
                fontSize = 12.sp,
            ),
        )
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
            .background(ShmandelColors.Surface)
            .cornerRadius(16.dp)
            .clickable(actionStartActivity(intent))
            .padding(14.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(
            text = "FORGE · DRAFT",
            style = TextStyle(
                color = ColorProvider(ShmandelColors.Accent),
                fontSize = 11.sp,
                fontWeight = FontWeight.Bold,
            ),
        )
        Spacer(modifier = GlanceModifier.height(6.dp))
        Text(
            text = "$partnerName locked in",
            style = TextStyle(
                color = ColorProvider(ShmandelColors.OnBackground),
                fontSize = 16.sp,
                fontWeight = FontWeight.Bold,
            ),
        )
        Spacer(modifier = GlanceModifier.height(4.dp))
        Text(
            text = "Tap to finish voting & lock in",
            style = TextStyle(
                color = ColorProvider(ShmandelColors.OnSurfaceMuted),
                fontSize = 12.sp,
            ),
        )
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
    ).joinToString(" · ")

    Column(
        modifier = GlanceModifier
            .fillMaxSize()
            .background(ShmandelColors.Surface)
            .cornerRadius(16.dp)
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
            modifier = modifier.cornerRadius(10.dp),
        )
    } else {
        Box(
            modifier = modifier
                .background(ShmandelColors.SurfaceVariant)
                .cornerRadius(10.dp),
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
    Box(
        modifier = GlanceModifier
            .fillMaxSize()
            .background(ShmandelColors.Surface)
            .cornerRadius(16.dp)
            .clickable(actionStartActivity(intent))
            .padding(14.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            text = "Shmandel · Tap to open Codex",
            style = TextStyle(
                color = ColorProvider(ShmandelColors.OnSurfaceMuted),
                fontSize = 13.sp,
            ),
        )
    }
}

class ShmandelWidgetReceiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = ShmandelWidget()
}
