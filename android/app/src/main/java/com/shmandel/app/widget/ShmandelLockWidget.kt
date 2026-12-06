package com.shmandel.app.widget

import android.content.Context
import androidx.compose.runtime.Composable
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.ImageProvider
import androidx.glance.LocalSize
import androidx.glance.action.clickable
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.GlanceAppWidgetReceiver
import androidx.glance.appwidget.SizeMode
import androidx.glance.appwidget.action.actionStartActivity
import androidx.glance.appwidget.provideContent
import androidx.glance.background
import androidx.glance.layout.Alignment
import androidx.glance.layout.Column
import androidx.glance.layout.Row
import androidx.glance.layout.Spacer
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.fillMaxWidth
import androidx.glance.layout.height
import androidx.glance.layout.padding
import androidx.glance.text.FontFamily
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextStyle
import androidx.glance.unit.ColorProvider
import com.shmandel.app.R
import com.shmandel.app.ShmandelApp
import com.shmandel.app.core.db.RelicEntity
import com.shmandel.app.core.network.parseWaypoints
import com.shmandel.app.core.theme.ShmandelColors

class ShmandelLockWidget : GlanceAppWidget() {

    override val sizeMode: SizeMode = SizeMode.Responsive(
        setOf(
            DpSize(130.dp, 60.dp),
            DpSize(250.dp, 80.dp),
        )
    )

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        val app = context.applicationContext as ShmandelApp
        val snapshot = ShmandelWidgetState.buildSnapshot(app)
        val selectedRelic = if (snapshot.state == WidgetPriorityState.UNSEEN_RELIC) {
            snapshot.recentRelics.firstOrNull { !ShmandelWidgetState.isRelicSeen(app, it.id) }
                ?: snapshot.recentRelics.firstOrNull()
        } else {
            snapshot.recentRelics.firstOrNull()
        }

        val intent = when (snapshot.state) {
            WidgetPriorityState.UNEXPOSED_PENDING ->
                openCaptureIntent(context, relicId = snapshot.pendingUnexposed?.id, source = "camera")
            WidgetPriorityState.UNSEEN_RELIC, WidgetPriorityState.LATEST_RELIC ->
                openCodexIntent(context, relicId = selectedRelic?.id)
            WidgetPriorityState.PARTNER_LOCKED,
            WidgetPriorityState.UNSEEN_QUEST,
            WidgetPriorityState.QUEST_ACTIVE,
            WidgetPriorityState.UNSEEN_DRAFT,
            WidgetPriorityState.DRAFT_ACTIVE ->
                openForgeIntent(context)
            WidgetPriorityState.EMPTY ->
                openCaptureIntent(context, source = "camera")
        }

        provideContent {
            val isCompact = LocalSize.current.width < 200.dp
            val isSpicyMode = when (snapshot.state) {
                WidgetPriorityState.UNEXPOSED_PENDING -> snapshot.pendingUnexposed?.isSpicy == true
                WidgetPriorityState.UNSEEN_RELIC, WidgetPriorityState.LATEST_RELIC ->
                    (selectedRelic ?: snapshot.recentRelics.firstOrNull())?.isSpicy == true
                else -> false
            }
            Column(
                modifier = GlanceModifier
                    .fillMaxSize()
                    .background(
                        ImageProvider(if (isSpicyMode) R.drawable.widget_redroom_bg else R.drawable.widget_liquid_bg)
                    )
                    .clickable(actionStartActivity(intent))
                    .padding(horizontal = 12.dp, vertical = 10.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                if (isCompact) {
                    LockCompactContent(snapshot = snapshot, isSpicyMode = isSpicyMode)
                } else {
                    LockWideContent(snapshot = snapshot, selectedRelic = selectedRelic, isSpicyMode = isSpicyMode)
                }
            }
        }
    }
}

@Composable
private fun LockCompactContent(snapshot: WidgetSnapshot, isSpicyMode: Boolean) {
    val label: String
    val detail: String
    when (snapshot.state) {
        WidgetPriorityState.UNEXPOSED_PENDING -> {
            label = if (isSpicyMode) "RED ROOM" else "DARKROOM"
            detail = snapshot.pendingUnexposed?.let { ShmandelWidgetState.formatCountdown(it.expiresAtEpochMs) }
                ?: if (isSpicyMode) "Enter" else "Expose"
        }
        WidgetPriorityState.UNSEEN_RELIC -> {
            label = if (isSpicyMode) "RED ROOM" else "NEW RELIC"
            detail = if (isSpicyMode) "Hold in app" else "Tap to view"
        }
        WidgetPriorityState.UNSEEN_QUEST, WidgetPriorityState.QUEST_ACTIVE -> {
            val quest = snapshot.activeQuest
            val total = quest?.let { parseWaypoints(it.waypointsJson).size.coerceAtLeast(1) } ?: 1
            val step = ((quest?.currentStep ?: 0) + 1).coerceAtMost(total)
            label = "QUEST $step/$total"
            detail = quest?.title ?: "Active Quest"
        }
        WidgetPriorityState.PARTNER_LOCKED, WidgetPriorityState.UNSEEN_DRAFT, WidgetPriorityState.DRAFT_ACTIVE -> {
            label = "FORGE"
            detail = if (snapshot.state == WidgetPriorityState.PARTNER_LOCKED) "Partner locked" else "Vote"
        }
        WidgetPriorityState.LATEST_RELIC -> {
            label = if (isSpicyMode) "RED ROOM" else "CODEX"
            detail = if (isSpicyMode) "Hold in app" else "Relics: ${snapshot.totalRelicCount}"
        }
        WidgetPriorityState.EMPTY -> {
            label = "SHMANDEL"
            detail = "Ready"
        }
    }

    WidgetStatusPill(label, highlighted = snapshot.hasAnythingUnseen, spicy = isSpicyMode)
    Spacer(modifier = GlanceModifier.height(4.dp))
    Text(
        text = detail,
        maxLines = 1,
        style = TextStyle(
            color = ColorProvider(if (isSpicyMode) ShmandelColors.SpicyOnAccent else ShmandelColors.OnBackground),
            fontSize = 12.sp,
            fontWeight = FontWeight.Bold,
        ),
    )
}

@Composable
private fun LockWideContent(
    snapshot: WidgetSnapshot,
    selectedRelic: RelicEntity?,
    isSpicyMode: Boolean,
) {
    val latest = selectedRelic ?: snapshot.recentRelics.firstOrNull()
    val caption = if (isSpicyMode) {
        "Velvet Relic · Hold in app"
    } else {
        latest?.let { formatRelicCombinedCaption(it.u1Caption, it.u2Caption) }
    }
    val stamp = latest?.let { ShmandelWidgetState.formatFilmDate(it.crystallizedAtEpochMs ?: it.expiresAtEpochMs) } ?: "RELIC"

    when (snapshot.state) {
        WidgetPriorityState.UNEXPOSED_PENDING -> {
            val exp = snapshot.pendingUnexposed?.expiresAtEpochMs
            Row(modifier = GlanceModifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Text(
                    text = if (isSpicyMode) "RED ROOM" else "DARKROOM",
                    maxLines = 1,
                    style = TextStyle(
                        color = ColorProvider(if (isSpicyMode) ShmandelColors.SpicyAccentGlow else ShmandelColors.Accent),
                        fontSize = 9.5.sp,
                        fontWeight = FontWeight.Bold,
                    ),
                )
                Spacer(modifier = GlanceModifier.defaultWeight())
                if (exp != null) {
                    Text(
                        text = "${ShmandelWidgetState.formatCountdown(exp)} left",
                        maxLines = 1,
                        style = TextStyle(
                            color = ColorProvider(if (isSpicyMode) ShmandelColors.SpicyAccentGlow else ShmandelColors.Accent),
                            fontSize = 9.5.sp,
                            fontFamily = FontFamily.Monospace,
                            fontWeight = FontWeight.Bold,
                        ),
                    )
                }
            }
            Text(
                text = if (isSpicyMode) "Velvet film waiting" else "Partner snapped a moment",
                maxLines = 1,
                style = TextStyle(
                    color = ColorProvider(if (isSpicyMode) ShmandelColors.SpicyOnAccent else ShmandelColors.OnBackground),
                    fontSize = 12.5.sp,
                    fontWeight = FontWeight.Bold,
                ),
            )
            Text(
                text = if (isSpicyMode) "Expose your half · 24h seal" else "Tap to expose your half",
                maxLines = 1,
                style = TextStyle(
                    color = ColorProvider(ShmandelColors.OnSurfaceMuted),
                    fontSize = 10.5.sp,
                ),
            )
        }

        WidgetPriorityState.UNSEEN_RELIC -> {
            Text(
                text = if (isSpicyMode) "RED ROOM · $stamp" else "NEW RELIC · $stamp",
                maxLines = 1,
                style = TextStyle(
                    color = ColorProvider(if (isSpicyMode) ShmandelColors.SpicyAccentGlow else ShmandelColors.Accent),
                    fontSize = 9.5.sp,
                    fontWeight = FontWeight.Bold,
                ),
            )
            Text(
                text = caption ?: "Dual-Frame Relic developed",
                maxLines = 2,
                style = TextStyle(
                    color = ColorProvider(if (isSpicyMode) ShmandelColors.SpicyOnAccent else ShmandelColors.OnBackground),
                    fontSize = 12.5.sp,
                    fontWeight = FontWeight.Bold,
                ),
            )
        }

        WidgetPriorityState.UNSEEN_QUEST, WidgetPriorityState.QUEST_ACTIVE -> {
            val quest = snapshot.activeQuest
            val waypoints = quest?.let { parseWaypoints(it.waypointsJson) }.orEmpty()
            val total = waypoints.size.coerceAtLeast(1)
            val step = ((quest?.currentStep ?: 0) + 1).coerceAtMost(total)
            val clue = waypoints.firstOrNull { it.seq == (quest?.currentStep ?: 0) }?.clue?.takeIf { it.isNotBlank() }
                ?: waypoints.getOrNull(quest?.currentStep ?: 0)?.clue?.takeIf { it.isNotBlank() }
                ?: "Tap to check in"
            Text(
                text = if (snapshot.hasUnseenQuest) "NEW QUEST $step/$total" else "QUEST $step/$total",
                maxLines = 1,
                style = TextStyle(
                    color = ColorProvider(ShmandelColors.Accent),
                    fontSize = 9.5.sp,
                    fontWeight = FontWeight.Bold,
                ),
            )
            Text(
                text = quest?.title ?: "Active Quest",
                maxLines = 1,
                style = TextStyle(
                    color = ColorProvider(ShmandelColors.OnBackground),
                    fontSize = 12.5.sp,
                    fontWeight = FontWeight.Bold,
                ),
            )
            Text(
                text = clue,
                maxLines = 1,
                style = TextStyle(
                    color = ColorProvider(ShmandelColors.OnSurfaceMuted),
                    fontSize = 10.5.sp,
                ),
            )
        }

        WidgetPriorityState.PARTNER_LOCKED, WidgetPriorityState.UNSEEN_DRAFT, WidgetPriorityState.DRAFT_ACTIVE -> {
            val partnerLocked = snapshot.state == WidgetPriorityState.PARTNER_LOCKED
            val spotsCount = snapshot.activeDraft?.candidates?.size ?: 0
            Text(
                text = if (partnerLocked) "FORGE · PARTNER LOCKED" else "FORGE · DRAFT OPEN",
                maxLines = 1,
                style = TextStyle(
                    color = ColorProvider(ShmandelColors.Accent),
                    fontSize = 9.5.sp,
                    fontWeight = FontWeight.Bold,
                ),
            )
            Text(
                text = if (partnerLocked) "${snapshot.partnerLockedName ?: "Partner"} locked in" else "Vote on spots",
                maxLines = 1,
                style = TextStyle(
                    color = ColorProvider(ShmandelColors.OnBackground),
                    fontSize = 12.5.sp,
                    fontWeight = FontWeight.Bold,
                ),
            )
            Text(
                text = if (spotsCount > 0) "$spotsCount spots ready" else "Tap to open Forge",
                maxLines = 1,
                style = TextStyle(
                    color = ColorProvider(ShmandelColors.OnSurfaceMuted),
                    fontSize = 10.5.sp,
                ),
            )
        }

        WidgetPriorityState.LATEST_RELIC -> {
            Text(
                text = if (isSpicyMode) "RED ROOM · $stamp" else "CODEX · $stamp",
                maxLines = 1,
                style = TextStyle(
                    color = ColorProvider(if (isSpicyMode) ShmandelColors.SpicyAccentGlow else ShmandelColors.Accent),
                    fontSize = 9.5.sp,
                    fontWeight = FontWeight.Bold,
                ),
            )
            Text(
                text = caption ?: "Dual-Frame Relic",
                maxLines = 2,
                style = TextStyle(
                    color = ColorProvider(if (isSpicyMode) ShmandelColors.SpicyOnAccent else ShmandelColors.OnBackground),
                    fontSize = 12.sp,
                    fontWeight = FontWeight.Medium,
                ),
            )
        }

        WidgetPriorityState.EMPTY -> {
            Text(
                text = "SHMANDEL",
                maxLines = 1,
                style = TextStyle(
                    color = ColorProvider(ShmandelColors.Accent),
                    fontSize = 9.5.sp,
                    fontWeight = FontWeight.Bold,
                ),
            )
            Text(
                text = "Ready for your next moment",
                maxLines = 2,
                style = TextStyle(
                    color = ColorProvider(ShmandelColors.OnBackground),
                    fontSize = 12.sp,
                    fontWeight = FontWeight.Medium,
                ),
            )
        }
    }
}

class ShmandelLockWidgetReceiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = ShmandelLockWidget()
}
