package com.shmandel.app.widget

import android.content.Context
import android.graphics.Bitmap
import androidx.compose.runtime.Composable
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.ImageProvider
import androidx.glance.LocalSize
import androidx.glance.action.actionParametersOf
import androidx.glance.action.clickable
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.GlanceAppWidgetReceiver
import androidx.glance.appwidget.SizeMode
import androidx.glance.appwidget.action.actionRunCallback
import androidx.glance.appwidget.action.actionStartActivity
import androidx.glance.appwidget.provideContent
import androidx.glance.background
import androidx.glance.layout.Alignment
import androidx.glance.layout.Box
import androidx.glance.layout.Column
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
import androidx.glance.text.TextStyle
import androidx.glance.unit.ColorProvider
import com.shmandel.app.R
import com.shmandel.app.ShmandelApp
import com.shmandel.app.core.db.QuestEntity
import com.shmandel.app.core.db.RelicEntity
import com.shmandel.app.core.network.DraftDto
import com.shmandel.app.core.network.parseWaypoints
import com.shmandel.app.core.theme.ShmandelColors

private sealed interface PulseCard {
    data object AuthNeeded : PulseCard
    data object UnexposedPending : PulseCard
    data class Photos(val unseen: Boolean) : PulseCard
    data class ForgeDraft(val partnerLocked: Boolean, val unseen: Boolean) : PulseCard
    data class Quest(val unseen: Boolean) : PulseCard
    data object Empty : PulseCard
}

class ShmandelWidget : GlanceAppWidget() {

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
        val rawIndex = ShmandelWidgetState.getPulseRelicIndex(app)
        val clampedIndex = snapshot.clampedIndex(rawIndex)

        val selectedRelic = if (
            snapshot.viewMode != "forge" &&
            snapshot.state == WidgetPriorityState.UNSEEN_RELIC &&
            rawIndex == 0
        ) {
            snapshot.recentRelics.firstOrNull { !ShmandelWidgetState.isRelicSeen(app, it.id) }
                ?: snapshot.selectedRelic(clampedIndex)
        } else {
            snapshot.selectedRelic(clampedIndex)
        }

        // Load at most 2 downsampled thumbnails (400x400 INEXACT) from CRYSTALLIZED relics only.
        // For spicy relics, load ONLY blurred thumbnails (never clear thumbs).
        val u1Bitmap = selectedRelic?.let {
            if (it.isSpicy) it.u1BlurThumb else it.u1Thumb
        }?.let { ShmandelWidgetState.loadWidgetBitmap(app, it) }
        val u2Bitmap = selectedRelic?.let {
            if (it.isSpicy) it.u2BlurThumb else it.u2Thumb
        }?.let { ShmandelWidgetState.loadWidgetBitmap(app, it) }

        provideContent {
            val size = LocalSize.current
            val isSmall = size.width < 210.dp && size.height < 200.dp
            val isLarge = size.height >= 210.dp
            val card = resolveEffectiveCard(context, snapshot, selectedRelic)
            val isSpicyCard = (card is PulseCard.UnexposedPending && snapshot.pendingUnexposed?.isSpicy == true) ||
                (card is PulseCard.Photos && selectedRelic?.isSpicy == true)

            val rootIntent = when (card) {
                is PulseCard.AuthNeeded -> openCodexIntent(context)
                is PulseCard.UnexposedPending -> openCaptureIntent(
                    context,
                    relicId = snapshot.pendingUnexposed?.id,
                    source = "camera",
                )
                is PulseCard.Photos -> openCodexIntent(context, relicId = selectedRelic?.id)
                is PulseCard.ForgeDraft, is PulseCard.Quest -> openForgeIntent(context)
                is PulseCard.Empty -> openCaptureIntent(context, source = "camera")
            }

            Column(
                modifier = GlanceModifier
                    .fillMaxSize()
                    .background(
                        ImageProvider(if (isSpicyCard) R.drawable.widget_redroom_bg else R.drawable.widget_liquid_bg)
                    )
                    .clickable(actionStartActivity(rootIntent))
                    .padding(if (isSmall) 11.dp else 13.dp),
            ) {
                if (!isSmall) {
                    PulseTopBar(context = context, snapshot = snapshot, spicy = isSpicyCard)
                    Spacer(modifier = GlanceModifier.height(6.dp))
                }

                Box(modifier = GlanceModifier.fillMaxWidth().defaultWeight()) {
                    when (card) {
                        is PulseCard.AuthNeeded -> PulseAuthErrorBody(compact = isSmall)
                        is PulseCard.UnexposedPending -> snapshot.pendingUnexposed?.let {
                            PulseUnexposedBody(context = context, relic = it, compact = isSmall)
                        }
                        is PulseCard.Photos -> PulsePhotosBody(
                            context = context,
                            snapshot = snapshot,
                            relic = selectedRelic,
                            relicIndex = clampedIndex,
                            u1Bitmap = u1Bitmap,
                            u2Bitmap = u2Bitmap,
                            unseen = card.unseen,
                            compact = isSmall,
                            large = isLarge,
                        )
                        is PulseCard.ForgeDraft -> PulseForgeDraftBody(
                            context = context,
                            snapshot = snapshot,
                            partnerLocked = card.partnerLocked,
                            unseen = card.unseen,
                            compact = isSmall,
                        )
                        is PulseCard.Quest -> snapshot.activeQuest?.let {
                            PulseQuestBody(
                                context = context,
                                quest = it,
                                unseen = card.unseen,
                                compact = isSmall,
                            )
                        }
                        is PulseCard.Empty -> PulseEmptyBody(
                            context = context,
                            isForgeMode = snapshot.viewMode == "forge",
                            compact = isSmall,
                        )
                    }
                }

                if (isLarge && card !is PulseCard.Empty && card !is PulseCard.AuthNeeded) {
                    Spacer(modifier = GlanceModifier.height(6.dp))
                    PulseLargeBottomStrip(
                        context = context,
                        snapshot = snapshot,
                        showingPhotosAtTop = card is PulseCard.Photos,
                        selectedRelic = selectedRelic,
                        u1Bitmap = u1Bitmap,
                        u2Bitmap = u2Bitmap,
                    )
                }
            }
        }
    }

    private fun resolveEffectiveCard(
        context: Context,
        snapshot: WidgetSnapshot,
        selectedRelic: RelicEntity?,
    ): PulseCard {
        if (snapshot.state == WidgetPriorityState.EMPTY &&
            (snapshot.syncError?.contains("401") == true || snapshot.syncError?.contains("403") == true)
        ) {
            return PulseCard.AuthNeeded
        }
        return when (snapshot.viewMode) {
        "photos" -> when {
            snapshot.state == WidgetPriorityState.UNEXPOSED_PENDING -> PulseCard.UnexposedPending
            snapshot.recentRelics.isNotEmpty() -> PulseCard.Photos(
                unseen = selectedRelic?.let { !ShmandelWidgetState.isRelicSeen(context, it.id) }
                    ?: snapshot.hasUnseenRelic,
            )
            else -> PulseCard.Empty
        }

        "forge" -> when {
            snapshot.activeDraft != null &&
                !snapshot.activeDraft.myLocked &&
                (snapshot.activeDraft.partnerLocked || snapshot.activeQuest == null) ->
                PulseCard.ForgeDraft(
                    partnerLocked = snapshot.activeDraft.partnerLocked,
                    unseen = snapshot.hasUnseenDraft,
                )
            snapshot.activeQuest != null -> PulseCard.Quest(unseen = snapshot.hasUnseenQuest)
            snapshot.partnerLockedName != null -> PulseCard.ForgeDraft(partnerLocked = true, unseen = true)
            snapshot.activeDraft != null && !snapshot.activeDraft.myLocked ->
                PulseCard.ForgeDraft(
                    partnerLocked = snapshot.activeDraft.partnerLocked,
                    unseen = snapshot.hasUnseenDraft,
                )
            else -> PulseCard.Empty
        }

        else -> when (snapshot.state) {
            WidgetPriorityState.UNEXPOSED_PENDING -> PulseCard.UnexposedPending
            WidgetPriorityState.UNSEEN_RELIC -> PulseCard.Photos(unseen = true)
            WidgetPriorityState.PARTNER_LOCKED -> PulseCard.ForgeDraft(
                partnerLocked = true,
                unseen = snapshot.hasUnseenDraft || snapshot.partnerLockedName != null,
            )
            WidgetPriorityState.UNSEEN_QUEST -> PulseCard.Quest(unseen = true)
            WidgetPriorityState.UNSEEN_DRAFT -> PulseCard.ForgeDraft(
                partnerLocked = snapshot.activeDraft?.partnerLocked == true,
                unseen = true,
            )
            WidgetPriorityState.QUEST_ACTIVE -> PulseCard.Quest(unseen = false)
            WidgetPriorityState.DRAFT_ACTIVE -> PulseCard.ForgeDraft(
                partnerLocked = snapshot.activeDraft?.partnerLocked == true,
                unseen = false,
            )
            WidgetPriorityState.LATEST_RELIC -> PulseCard.Photos(unseen = false)
            WidgetPriorityState.EMPTY -> PulseCard.Empty
        }
    }
    }
}

@Composable
private fun PulseTopBar(context: Context, snapshot: WidgetSnapshot, spicy: Boolean = false) {
    val hasPhotosUnseen = snapshot.hasUnseenRelic || snapshot.state == WidgetPriorityState.UNEXPOSED_PENDING
    val hasForgeUnseen = snapshot.hasUnseenQuest ||
        snapshot.hasUnseenDraft ||
        snapshot.activeDraft?.partnerLocked == true ||
        snapshot.partnerLockedName != null

    Row(
        modifier = GlanceModifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        ModePill("Auto", "auto", snapshot.viewMode == "auto", snapshot.hasAnythingUnseen, spicy = spicy && snapshot.viewMode == "auto")
        Spacer(modifier = GlanceModifier.width(4.dp))
        ModePill("Vault", "photos", snapshot.viewMode == "photos", hasPhotosUnseen, spicy = spicy && snapshot.viewMode == "photos")
        Spacer(modifier = GlanceModifier.width(4.dp))
        ModePill("Tonight", "forge", snapshot.viewMode == "forge", hasForgeUnseen, spicy = false)

        Spacer(modifier = GlanceModifier.defaultWeight())

        val feedback = snapshot.actionFeedback
        val syncError = snapshot.syncError
        if (feedback != null) {
            WidgetToastPill(feedback)
            Spacer(modifier = GlanceModifier.width(4.dp))
        } else if (syncError != null) {
            WidgetStatusPill(
                text = if (syncError.contains("401") || syncError.contains("403")) "401" else "Offline",
                highlighted = false,
            )
            Spacer(modifier = GlanceModifier.width(4.dp))
        }

        WidgetCircleButton(
            symbol = "↻",
            onClick = actionRunCallback<RefreshWidgetAction>(),
            size = 21.dp,
        )
        Spacer(modifier = GlanceModifier.width(4.dp))
        Box(
            modifier = GlanceModifier
                .background(ImageProvider(if (spicy) R.drawable.widget_redroom_pill_accent else R.drawable.widget_pill_accent))
                .clickable(actionStartActivity(openCaptureIntent(context, source = "camera")))
                .padding(horizontal = 8.dp, vertical = 3.5.dp),
            contentAlignment = Alignment.Center,
        ) {
            Text(
                text = "Snap",
                maxLines = 1,
                style = TextStyle(
                    color = ColorProvider(if (spicy) ShmandelColors.SpicyOnAccent else ShmandelColors.OnAccent),
                    fontSize = 9.5.sp,
                    fontWeight = FontWeight.Bold,
                ),
            )
        }
    }
}

@Composable
private fun ModePill(
    label: String,
    mode: String,
    active: Boolean,
    dot: Boolean,
    spicy: Boolean = false,
) {
    val text = if (dot && !active) "• $label" else label
    val bgRes = when {
        active && spicy -> R.drawable.widget_redroom_pill_accent
        active -> R.drawable.widget_pill_accent
        else -> R.drawable.widget_pill_muted
    }
    val fgColor = when {
        active && spicy -> ShmandelColors.SpicyOnAccent
        active -> ShmandelColors.OnAccent
        else -> ShmandelColors.OnSurfaceMuted
    }
    Box(
        modifier = GlanceModifier
            .background(ImageProvider(bgRes))
            .clickable(
                actionRunCallback<SwitchWidgetModeAction>(
                    actionParametersOf(WidgetActionParams.MODE to mode)
                )
            )
            .padding(horizontal = 8.dp, vertical = 3.5.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            text = text,
            maxLines = 1,
            style = TextStyle(
                color = ColorProvider(fgColor),
                fontSize = 9.5.sp,
                fontWeight = FontWeight.Bold,
            ),
        )
    }
}

@Composable
private fun PulseAuthErrorBody(compact: Boolean) {
    val retryAction = actionRunCallback<RefreshWidgetAction>()
    Column(
        modifier = GlanceModifier.fillMaxSize(),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Row(modifier = GlanceModifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            WidgetStatusPill("Setup", highlighted = true)
            Spacer(modifier = GlanceModifier.defaultWeight())
            if (compact) {
                WidgetCircleButton(symbol = "↻", onClick = retryAction, size = 20.dp)
            }
        }
        Spacer(modifier = GlanceModifier.defaultWeight())
        Text(
            text = "Auth required",
            maxLines = 1,
            style = TextStyle(
                color = ColorProvider(ShmandelColors.OnBackground),
                fontSize = if (compact) 14.sp else 16.sp,
                fontWeight = FontWeight.Bold,
            ),
        )
        Spacer(modifier = GlanceModifier.height(2.dp))
        Text(
            text = "Open Settings and update your Bearer token.",
            maxLines = 3,
            style = TextStyle(
                color = ColorProvider(ShmandelColors.OnSurfaceMuted),
                fontSize = if (compact) 10.5.sp else 11.5.sp,
            ),
        )
        Spacer(modifier = GlanceModifier.defaultWeight())
        WidgetAccentPill(
            text = "Retry Sync",
            compact = compact,
            onClick = retryAction,
            modifier = GlanceModifier.fillMaxWidth(),
        )
    }
}

@Composable
private fun PulseUnexposedBody(context: Context, relic: RelicEntity, compact: Boolean) {
    val cameraAction = actionStartActivity(openCaptureIntent(context, relicId = relic.id, source = "camera"))
    val libraryAction = actionStartActivity(openCaptureIntent(context, relicId = relic.id, source = "library"))
    val countdown = "${ShmandelWidgetState.formatCountdown(relic.expiresAtEpochMs)} left"
    val isSpicy = relic.isSpicy

    Column(
        modifier = GlanceModifier.fillMaxSize().clickable(cameraAction),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Row(modifier = GlanceModifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            WidgetStatusPill(
                text = if (isSpicy) "RED ROOM · NEW" else "NEW · Darkroom",
                highlighted = true,
                spicy = isSpicy,
            )
            Spacer(modifier = GlanceModifier.defaultWeight())
            Text(
                text = countdown,
                maxLines = 1,
                style = TextStyle(
                    color = ColorProvider(if (isSpicy) ShmandelColors.SpicyAccentGlow else ShmandelColors.OnSurfaceMuted),
                    fontSize = 10.sp,
                    fontFamily = FontFamily.Monospace,
                    fontWeight = FontWeight.Medium,
                ),
            )
        }
        Spacer(modifier = GlanceModifier.defaultWeight())
        if (compact) {
            Text(
                text = if (isSpicy) "Velvet film waiting" else "Partner snapped a moment",
                maxLines = 2,
                style = TextStyle(
                    color = ColorProvider(if (isSpicy) ShmandelColors.SpicyOnAccent else ShmandelColors.OnBackground),
                    fontSize = 14.sp,
                    fontWeight = FontWeight.Bold,
                ),
            )
            Spacer(modifier = GlanceModifier.height(2.dp))
            Text(
                text = if (isSpicy) "Expose your half · 24h seal" else "Expose your half to reveal.",
                maxLines = 2,
                style = TextStyle(
                    color = ColorProvider(ShmandelColors.OnSurfaceMuted),
                    fontSize = 10.5.sp,
                ),
            )
            Spacer(modifier = GlanceModifier.defaultWeight())
            WidgetAccentPill(
                text = if (isSpicy) "Enter Red Room" else "Expose Now",
                compact = true,
                onClick = cameraAction,
                spicy = isSpicy,
                modifier = GlanceModifier.fillMaxWidth(),
            )
        } else {
            Row(modifier = GlanceModifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Column(modifier = GlanceModifier.defaultWeight()) {
                    Text(
                        text = if (isSpicy) "Velvet film waiting" else "Partner snapped a moment",
                        maxLines = 2,
                        style = TextStyle(
                            color = ColorProvider(if (isSpicy) ShmandelColors.SpicyOnAccent else ShmandelColors.OnBackground),
                            fontSize = 15.5.sp,
                            fontWeight = FontWeight.Bold,
                        ),
                    )
                    Spacer(modifier = GlanceModifier.height(2.dp))
                    Text(
                        text = if (isSpicy) {
                            "Expose your half · 24h seal"
                        } else {
                            "Snap with Camera or upload from Library to reveal both frames."
                        },
                        maxLines = 2,
                        style = TextStyle(
                            color = ColorProvider(ShmandelColors.OnSurfaceMuted),
                            fontSize = 11.5.sp,
                        ),
                    )
                }
                Spacer(modifier = GlanceModifier.width(8.dp))
                Column(
                    modifier = GlanceModifier
                        .width(68.dp)
                        .height(54.dp)
                        .background(
                            ImageProvider(if (isSpicy) R.drawable.widget_redroom_card_glass else R.drawable.widget_card_glass)
                        )
                        .padding(6.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text(
                        text = if (isSpicy) "RED ROOM" else "SEALED",
                        maxLines = 1,
                        style = TextStyle(
                            color = ColorProvider(if (isSpicy) ShmandelColors.SpicyAccentGlow else ShmandelColors.Accent),
                            fontSize = 9.sp,
                            fontWeight = FontWeight.Bold,
                        ),
                    )
                }
            }
            Spacer(modifier = GlanceModifier.defaultWeight())
            Row(modifier = GlanceModifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                WidgetAccentPill(
                    text = if (isSpicy) "Enter Red Room" else "Camera",
                    compact = false,
                    onClick = cameraAction,
                    spicy = isSpicy,
                    modifier = GlanceModifier.defaultWeight(),
                )
                Spacer(modifier = GlanceModifier.width(6.dp))
                WidgetMutedPill(
                    text = "Library",
                    compact = false,
                    onClick = libraryAction,
                )
            }
        }
    }
}

@Composable
private fun PulsePhotosBody(
    context: Context,
    snapshot: WidgetSnapshot,
    relic: RelicEntity?,
    relicIndex: Int,
    u1Bitmap: Bitmap?,
    u2Bitmap: Bitmap?,
    unseen: Boolean,
    compact: Boolean,
    large: Boolean,
) {
    if (relic == null) {
        PulseEmptyBody(context = context, isForgeMode = false, compact = compact)
        return
    }
    val isSpicy = relic.isSpicy
    val count = snapshot.recentRelics.size.coerceAtLeast(1)
    val dateLabel = ShmandelWidgetState.formatFilmDate(relic.crystallizedAtEpochMs ?: relic.expiresAtEpochMs)
    val combinedCaption = if (isSpicy) {
        "Velvet Relic · Hold in app"
    } else {
        formatRelicCombinedCaption(relic.u1Caption, relic.u2Caption)
    }
    val codexAction = actionStartActivity(openCodexIntent(context, relic.id))

    Column(modifier = GlanceModifier.fillMaxSize()) {
        Row(
            modifier = GlanceModifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            WidgetStatusPill(
                text = when {
                    isSpicy && unseen -> "RED ROOM · NEW"
                    isSpicy -> "RED ROOM"
                    unseen -> "NEW · Relic"
                    count > 1 -> "Codex ${relicIndex + 1}/$count"
                    else -> "Codex"
                },
                highlighted = unseen || isSpicy,
                spicy = isSpicy,
            )
            Spacer(modifier = GlanceModifier.defaultWeight())
            if (!compact) {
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
                Spacer(modifier = GlanceModifier.width(4.dp))
            }
            if (unseen) {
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
                if (!compact) {
                    WidgetCircleButton(
                        symbol = "‹",
                        onClick = actionRunCallback<CycleRelicAction>(
                            actionParametersOf(
                                WidgetActionParams.STEP to -1,
                                WidgetActionParams.TARGET to "pulse",
                            )
                        ),
                        size = 20.dp,
                    )
                    Spacer(modifier = GlanceModifier.width(3.dp))
                }
                WidgetCircleButton(
                    symbol = "›",
                    onClick = actionRunCallback<CycleRelicAction>(
                        actionParametersOf(
                            WidgetActionParams.STEP to 1,
                            WidgetActionParams.TARGET to "pulse",
                        )
                    ),
                    size = 20.dp,
                )
            }
        }

        Spacer(modifier = GlanceModifier.height(5.dp))

        Row(
            modifier = GlanceModifier.fillMaxWidth().defaultWeight(),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Row(
                modifier = GlanceModifier.defaultWeight().fillMaxHeight().clickable(codexAction),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                PolaroidPrintCard(
                    bitmap = u1Bitmap,
                    caption = if (large && !isSpicy) relic.u1Caption else null,
                    dateStamp = if (large) dateLabel else null,
                    chinHeight = if (large) 16.dp else 10.dp,
                    isSpicy = isSpicy,
                    modifier = GlanceModifier.defaultWeight().fillMaxHeight(),
                )
                Spacer(modifier = GlanceModifier.width(6.dp))
                PolaroidPrintCard(
                    bitmap = u2Bitmap,
                    caption = if (large && !isSpicy) relic.u2Caption else null,
                    chinHeight = if (large) 16.dp else 10.dp,
                    isSpicy = isSpicy,
                    modifier = GlanceModifier.defaultWeight().fillMaxHeight(),
                )
            }
            if (!compact && !large) {
                Spacer(modifier = GlanceModifier.width(6.dp))
                Column(
                    modifier = GlanceModifier.width(50.dp).fillMaxHeight(),
                ) {
                    Box(
                        modifier = GlanceModifier
                            .fillMaxWidth()
                            .defaultWeight()
                            .background(ImageProvider(if (isSpicy) R.drawable.widget_redroom_pill_accent else R.drawable.widget_pill_accent))
                            .clickable(actionStartActivity(openCaptureIntent(context, source = "camera"))),
                        contentAlignment = Alignment.Center,
                    ) {
                        Text(
                            text = "Snap",
                            maxLines = 1,
                            style = TextStyle(
                                color = ColorProvider(if (isSpicy) ShmandelColors.SpicyOnAccent else ShmandelColors.OnAccent),
                                fontSize = 9.5.sp,
                                fontWeight = FontWeight.Bold,
                            ),
                        )
                    }
                    Spacer(modifier = GlanceModifier.height(4.dp))
                    Box(
                        modifier = GlanceModifier
                            .fillMaxWidth()
                            .defaultWeight()
                            .background(ImageProvider(R.drawable.widget_pill_muted))
                            .clickable(actionStartActivity(openCaptureIntent(context, source = "library"))),
                        contentAlignment = Alignment.Center,
                    ) {
                        Text(
                            text = "Upload",
                            maxLines = 1,
                            style = TextStyle(
                                color = ColorProvider(ShmandelColors.OnBackground),
                                fontSize = 9.sp,
                                fontWeight = FontWeight.Medium,
                            ),
                        )
                    }
                }
            }
        }

        Spacer(modifier = GlanceModifier.height(4.dp))

        Row(
            modifier = GlanceModifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                text = combinedCaption ?: "Shared Dual-Frame Relic",
                maxLines = 1,
                modifier = GlanceModifier.defaultWeight(),
                style = TextStyle(
                    color = ColorProvider(if (isSpicy) ShmandelColors.SpicyAccentGlow else ShmandelColors.OnBackground),
                    fontSize = if (compact) 10.sp else 11.sp,
                    fontFamily = FontFamily.Serif,
                    fontStyle = FontStyle.Italic,
                ),
            )
            if (!compact && snapshot.waitingPartnerRelicCount > 0) {
                Spacer(modifier = GlanceModifier.width(6.dp))
                Text(
                    text = "+${snapshot.waitingPartnerRelicCount} developing",
                    maxLines = 1,
                    style = TextStyle(
                        color = ColorProvider(if (isSpicy) ShmandelColors.SpicyAccentGlow else ShmandelColors.Accent),
                        fontSize = 9.5.sp,
                        fontWeight = FontWeight.Medium,
                    ),
                )
            }
        }
    }
}

@Composable
private fun PulseForgeDraftBody(
    context: Context,
    snapshot: WidgetSnapshot,
    partnerLocked: Boolean,
    unseen: Boolean,
    compact: Boolean,
) {
    val draft: DraftDto? = snapshot.activeDraft
    val draftId = draft?.id ?: ""
    val votedIds = if (draftId.isNotEmpty()) ShmandelWidgetState.getVotedSpotIds(context, draftId) else emptySet()
    val unvoted = draft?.candidates?.filter { it.id !in votedIds }.orEmpty()
    val currentSpot = unvoted.firstOrNull()
    val forgeAction = actionStartActivity(openForgeIntent(context))

    Column(modifier = GlanceModifier.fillMaxSize()) {
        Row(
            modifier = GlanceModifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            WidgetStatusPill(
                text = when {
                    partnerLocked -> "Partner Locked"
                    unseen -> "NEW · Forge"
                    else -> "Forge"
                },
                highlighted = partnerLocked || unseen,
            )
            Spacer(modifier = GlanceModifier.defaultWeight())
            if (!compact && unvoted.isNotEmpty()) {
                Text(
                    text = "${unvoted.size} left",
                    maxLines = 1,
                    style = TextStyle(
                        color = ColorProvider(ShmandelColors.OnSurfaceMuted),
                        fontSize = 10.sp,
                        fontFamily = FontFamily.Monospace,
                    ),
                )
                Spacer(modifier = GlanceModifier.width(4.dp))
            }
            if (unseen && !partnerLocked && draft != null) {
                WidgetCircleButton(
                    symbol = "✓",
                    onClick = actionRunCallback<MarkItemSeenAction>(
                        actionParametersOf(
                            WidgetActionParams.KIND to "draft",
                            WidgetActionParams.ITEM_ID to draft.id,
                            WidgetActionParams.STATUS to draft.status,
                            WidgetActionParams.PARTNER_LOCKED to draft.partnerLocked,
                        )
                    ),
                    size = 20.dp,
                    accent = true,
                )
            }
        }

        if (currentSpot != null && draftId.isNotEmpty()) {
            Spacer(modifier = GlanceModifier.height(5.dp))
            Column(
                modifier = GlanceModifier
                    .fillMaxWidth()
                    .background(ImageProvider(R.drawable.widget_card_glass))
                    .clickable(forgeAction)
                    .padding(horizontal = 9.dp, vertical = 7.dp),
            ) {
                Row(modifier = GlanceModifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        text = currentSpot.title,
                        maxLines = 1,
                        modifier = GlanceModifier.defaultWeight(),
                        style = TextStyle(
                            color = ColorProvider(ShmandelColors.OnBackground),
                            fontSize = if (compact) 13.sp else 14.5.sp,
                            fontWeight = FontWeight.Bold,
                        ),
                    )
                    Spacer(modifier = GlanceModifier.width(4.dp))
                    Text(
                        text = "$".repeat(currentSpot.budget.coerceIn(1, 4)),
                        maxLines = 1,
                        style = TextStyle(
                            color = ColorProvider(ShmandelColors.Accent),
                            fontSize = 10.sp,
                            fontFamily = FontFamily.Monospace,
                            fontWeight = FontWeight.Bold,
                        ),
                    )
                }
                Text(
                    text = "${currentSpot.category} · ${currentSpot.environment} · ${currentSpot.vibe}",
                    maxLines = 1,
                    style = TextStyle(
                        color = ColorProvider(ShmandelColors.OnSurfaceMuted),
                        fontSize = if (compact) 9.5.sp else 10.5.sp,
                    ),
                )
            }

            Spacer(modifier = GlanceModifier.defaultWeight())

            Row(
                modifier = GlanceModifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                WidgetMutedPill(
                    text = if (compact) "✕" else "✕ Pass",
                    compact = true,
                    onClick = actionRunCallback<VoteDraftAction>(
                        actionParametersOf(
                            WidgetActionParams.DRAFT_ID to draftId,
                            WidgetActionParams.SPOT_ID to currentSpot.id,
                            WidgetActionParams.VOTE to "NO",
                        )
                    ),
                    modifier = GlanceModifier.defaultWeight(),
                )
                Spacer(modifier = GlanceModifier.width(4.dp))
                WidgetMutedPill(
                    text = if (compact) "✓" else "✓ Yes",
                    compact = true,
                    onClick = actionRunCallback<VoteDraftAction>(
                        actionParametersOf(
                            WidgetActionParams.DRAFT_ID to draftId,
                            WidgetActionParams.SPOT_ID to currentSpot.id,
                            WidgetActionParams.VOTE to "YES",
                        )
                    ),
                    modifier = GlanceModifier.defaultWeight(),
                )
                Spacer(modifier = GlanceModifier.width(4.dp))
                WidgetAccentPill(
                    text = if (compact) "★" else "★ Super",
                    compact = true,
                    onClick = actionRunCallback<VoteDraftAction>(
                        actionParametersOf(
                            WidgetActionParams.DRAFT_ID to draftId,
                            WidgetActionParams.SPOT_ID to currentSpot.id,
                            WidgetActionParams.VOTE to "SUPER",
                        )
                    ),
                    modifier = GlanceModifier.defaultWeight(),
                )
                if (!compact) {
                    Spacer(modifier = GlanceModifier.width(4.dp))
                    WidgetMutedPill(
                        text = "Lock",
                        compact = true,
                        onClick = actionRunCallback<LockDraftAction>(
                            actionParametersOf(WidgetActionParams.DRAFT_ID to draftId)
                        ),
                    )
                }
            }
        } else {
            val who = snapshot.partnerLockedName ?: "Partner"
            Spacer(modifier = GlanceModifier.defaultWeight())
            Text(
                text = if (partnerLocked) "$who locked in" else "All spots voted",
                maxLines = 1,
                style = TextStyle(
                    color = ColorProvider(ShmandelColors.OnBackground),
                    fontSize = if (compact) 14.sp else 16.sp,
                    fontWeight = FontWeight.Bold,
                ),
            )
            if (!compact) {
                Spacer(modifier = GlanceModifier.height(2.dp))
                Text(
                    text = if (draft?.candidates.isNullOrEmpty()) {
                        "Open Forge to set filters and lock in votes."
                    } else {
                        "Lock in your votes to reveal your match."
                    },
                    maxLines = 2,
                    style = TextStyle(
                        color = ColorProvider(ShmandelColors.OnSurfaceMuted),
                        fontSize = 11.sp,
                    ),
                )
            }
            Spacer(modifier = GlanceModifier.defaultWeight())
            if (draftId.isNotEmpty() && !draft?.candidates.isNullOrEmpty()) {
                WidgetAccentPill(
                    text = if (compact) "Lock In" else "Lock In Votes",
                    compact = compact,
                    onClick = actionRunCallback<LockDraftAction>(
                        actionParametersOf(WidgetActionParams.DRAFT_ID to draftId)
                    ),
                    modifier = GlanceModifier.fillMaxWidth(),
                )
            } else {
                WidgetAccentPill(
                    text = "Open Forge",
                    compact = compact,
                    onClick = forgeAction,
                    modifier = GlanceModifier.fillMaxWidth(),
                )
            }
        }
    }
}

@Composable
private fun PulseQuestBody(
    context: Context,
    quest: QuestEntity,
    unseen: Boolean,
    compact: Boolean,
) {
    val waypoints = parseWaypoints(quest.waypointsJson)
    val totalSteps = waypoints.size.coerceAtLeast(1)
    val maxUnlocked = quest.currentStep.coerceIn(0, totalSteps - 1)
    val activeViewStep = ShmandelWidgetState.getQuestClueStep(context, quest.id, maxUnlocked)
    val shownClue = waypoints.firstOrNull { it.seq == activeViewStep }?.clue
        ?.trim()
        ?.takeIf { it.isNotEmpty() }
        ?: waypoints.getOrNull(quest.currentStep)?.clue?.trim()?.takeIf { it.isNotEmpty() }
        ?: "Tap to open active quest & check in"
    val forgeAction = actionStartActivity(openForgeIntent(context))
    val captureAction = actionStartActivity(openCaptureIntent(context, questId = quest.id, source = "camera"))

    Column(modifier = GlanceModifier.fillMaxSize()) {
        Row(
            modifier = GlanceModifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            WidgetStatusPill(
                text = when {
                    unseen -> "NEW · Quest"
                    quest.fogOfWar -> "Fog of War"
                    else -> "Quest"
                },
                highlighted = unseen,
            )
            Spacer(modifier = GlanceModifier.defaultWeight())
            Text(
                text = "Step ${activeViewStep + 1}/$totalSteps",
                maxLines = 1,
                style = TextStyle(
                    color = ColorProvider(ShmandelColors.OnSurfaceMuted),
                    fontSize = 10.sp,
                    fontFamily = FontFamily.Monospace,
                    fontWeight = FontWeight.Medium,
                ),
            )
            if (unseen) {
                Spacer(modifier = GlanceModifier.width(4.dp))
                WidgetCircleButton(
                    symbol = "✓",
                    onClick = actionRunCallback<MarkItemSeenAction>(
                        actionParametersOf(
                            WidgetActionParams.KIND to "quest",
                            WidgetActionParams.ITEM_ID to quest.id,
                            WidgetActionParams.STEP_VALUE to quest.currentStep,
                        )
                    ),
                    size = 20.dp,
                    accent = true,
                )
            }
            if (!compact && maxUnlocked > 0) {
                Spacer(modifier = GlanceModifier.width(3.dp))
                WidgetCircleButton(
                    symbol = "‹",
                    onClick = actionRunCallback<CycleQuestClueAction>(
                        actionParametersOf(WidgetActionParams.STEP to -1)
                    ),
                    size = 20.dp,
                )
                Spacer(modifier = GlanceModifier.width(3.dp))
                WidgetCircleButton(
                    symbol = "›",
                    onClick = actionRunCallback<CycleQuestClueAction>(
                        actionParametersOf(WidgetActionParams.STEP to 1)
                    ),
                    size = 20.dp,
                )
            }
        }

        Spacer(modifier = GlanceModifier.height(5.dp))
        QuestProgressBar(currentStep = quest.currentStep, totalSteps = totalSteps)
        Spacer(modifier = GlanceModifier.height(5.dp))

        Text(
            text = quest.title,
            maxLines = 1,
            style = TextStyle(
                color = ColorProvider(ShmandelColors.OnBackground),
                fontSize = if (compact) 13.5.sp else 15.5.sp,
                fontWeight = FontWeight.Bold,
            ),
        )
        Text(
            text = shownClue,
            maxLines = 2,
            style = TextStyle(
                color = ColorProvider(ShmandelColors.OnSurfaceMuted),
                fontSize = if (compact) 10.sp else 11.sp,
                fontFamily = FontFamily.Serif,
                fontStyle = FontStyle.Italic,
            ),
        )

        Spacer(modifier = GlanceModifier.defaultWeight())

        if (compact) {
            WidgetAccentPill(
                text = "Open Quest",
                compact = true,
                onClick = forgeAction,
                modifier = GlanceModifier.fillMaxWidth(),
            )
        } else {
            Row(modifier = GlanceModifier.fillMaxWidth()) {
                WidgetAccentPill(
                    text = "GPS Check-In",
                    compact = false,
                    onClick = forgeAction,
                    modifier = GlanceModifier.defaultWeight(),
                )
                Spacer(modifier = GlanceModifier.width(6.dp))
                WidgetMutedPill(
                    text = "Snap",
                    compact = false,
                    onClick = captureAction,
                )
            }
        }
    }
}

@Composable
private fun PulseEmptyBody(context: Context, isForgeMode: Boolean, compact: Boolean) {
    val cameraAction = actionStartActivity(openCaptureIntent(context, source = "camera"))
    val libraryAction = actionStartActivity(openCaptureIntent(context, source = "library"))
    val forgeAction = actionStartActivity(openForgeIntent(context))

    Column(
        modifier = GlanceModifier.fillMaxSize(),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (compact) {
            Row(modifier = GlanceModifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                WidgetStatusPill(if (isForgeMode) "Forge" else "Shmandel")
                Spacer(modifier = GlanceModifier.defaultWeight())
                WidgetCircleButton(
                    symbol = "↻",
                    onClick = actionRunCallback<RefreshWidgetAction>(),
                    size = 20.dp,
                )
            }
        }
        Spacer(modifier = GlanceModifier.defaultWeight())
        Text(
            text = if (isForgeMode) "No active Quest or Draft" else "Ready for your next moment",
            maxLines = 2,
            style = TextStyle(
                color = ColorProvider(ShmandelColors.OnBackground),
                fontSize = if (compact) 13.5.sp else 15.5.sp,
                fontWeight = FontWeight.Bold,
            ),
        )
        if (!compact) {
            Spacer(modifier = GlanceModifier.height(2.dp))
            Text(
                text = if (isForgeMode) {
                    "Start a double-blind draft in Forge to match your next spot."
                } else {
                    "Snap a Polaroid, pick from Library, or start a Forge draft."
                },
                maxLines = 2,
                style = TextStyle(
                    color = ColorProvider(ShmandelColors.OnSurfaceMuted),
                    fontSize = 11.sp,
                ),
            )
        }
        Spacer(modifier = GlanceModifier.defaultWeight())
        if (compact) {
            WidgetAccentPill(
                text = if (isForgeMode) "Open Forge" else "Snap Polaroid",
                compact = true,
                onClick = if (isForgeMode) forgeAction else cameraAction,
                modifier = GlanceModifier.fillMaxWidth(),
            )
        } else if (isForgeMode) {
            WidgetAccentPill(
                text = "Start Draft in Forge",
                compact = false,
                onClick = forgeAction,
                modifier = GlanceModifier.fillMaxWidth(),
            )
        } else {
            Row(modifier = GlanceModifier.fillMaxWidth()) {
                WidgetAccentPill(
                    text = "Camera",
                    compact = false,
                    onClick = cameraAction,
                    modifier = GlanceModifier.defaultWeight(),
                )
                Spacer(modifier = GlanceModifier.width(5.dp))
                WidgetMutedPill(
                    text = "Library",
                    compact = false,
                    onClick = libraryAction,
                )
                Spacer(modifier = GlanceModifier.width(5.dp))
                WidgetMutedPill(
                    text = "Forge",
                    compact = false,
                    onClick = forgeAction,
                )
            }
        }
    }
}

@Composable
private fun PulseLargeBottomStrip(
    context: Context,
    snapshot: WidgetSnapshot,
    showingPhotosAtTop: Boolean,
    selectedRelic: RelicEntity?,
    u1Bitmap: Bitmap?,
    u2Bitmap: Bitmap?,
) {
    Column(modifier = GlanceModifier.fillMaxWidth()) {
        Box(
            modifier = GlanceModifier
                .fillMaxWidth()
                .height(1.dp)
                .background(ShmandelColors.Outline),
        ) {}
        Spacer(modifier = GlanceModifier.height(6.dp))

        if (!showingPhotosAtTop) {
            if (selectedRelic != null) {
                Row(
                    modifier = GlanceModifier.fillMaxWidth().height(84.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Row(
                        modifier = GlanceModifier
                            .width(126.dp)
                            .fillMaxHeight()
                            .clickable(actionStartActivity(openCodexIntent(context, selectedRelic.id))),
                    ) {
                        PolaroidPrintCard(
                            bitmap = u1Bitmap,
                            chinHeight = 8.dp,
                            isSpicy = selectedRelic.isSpicy,
                            modifier = GlanceModifier.defaultWeight().fillMaxHeight(),
                        )
                        Spacer(modifier = GlanceModifier.width(5.dp))
                        PolaroidPrintCard(
                            bitmap = u2Bitmap,
                            chinHeight = 8.dp,
                            isSpicy = selectedRelic.isSpicy,
                            modifier = GlanceModifier.defaultWeight().fillMaxHeight(),
                        )
                    }
                    Spacer(modifier = GlanceModifier.width(8.dp))
                    Column(modifier = GlanceModifier.defaultWeight().fillMaxHeight()) {
                        Row(
                            modifier = GlanceModifier.fillMaxWidth(),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Text(
                                text = when {
                                    selectedRelic.isSpicy -> "RED ROOM"
                                    snapshot.hasUnseenRelic -> "NEW RELIC"
                                    else -> "LATEST RELIC"
                                },
                                maxLines = 1,
                                style = TextStyle(
                                    color = ColorProvider(if (selectedRelic.isSpicy) ShmandelColors.SpicyAccentGlow else ShmandelColors.Accent),
                                    fontSize = 9.sp,
                                    fontWeight = FontWeight.Bold,
                                ),
                            )
                            Spacer(modifier = GlanceModifier.defaultWeight())
                            if (snapshot.recentRelics.size > 1) {
                                WidgetCircleButton(
                                    symbol = "‹",
                                    onClick = actionRunCallback<CycleRelicAction>(
                                        actionParametersOf(
                                            WidgetActionParams.STEP to -1,
                                            WidgetActionParams.TARGET to "pulse",
                                        )
                                    ),
                                    size = 18.dp,
                                )
                                Spacer(modifier = GlanceModifier.width(3.dp))
                                WidgetCircleButton(
                                    symbol = "›",
                                    onClick = actionRunCallback<CycleRelicAction>(
                                        actionParametersOf(
                                            WidgetActionParams.STEP to 1,
                                            WidgetActionParams.TARGET to "pulse",
                                        )
                                    ),
                                    size = 18.dp,
                                )
                            }
                        }
                        Spacer(modifier = GlanceModifier.height(2.dp))
                        Text(
                            text = if (selectedRelic.isSpicy) {
                                "Velvet Relic · Hold in app"
                            } else {
                                formatRelicCombinedCaption(selectedRelic.u1Caption, selectedRelic.u2Caption)
                                    ?: "Dual-Frame Memory"
                            },
                            maxLines = 2,
                            style = TextStyle(
                                color = ColorProvider(if (selectedRelic.isSpicy) ShmandelColors.SpicyAccentGlow else ShmandelColors.OnBackground),
                                fontSize = 11.sp,
                                fontFamily = FontFamily.Serif,
                                fontStyle = FontStyle.Italic,
                            ),
                        )
                        Spacer(modifier = GlanceModifier.defaultWeight())
                        Row(modifier = GlanceModifier.fillMaxWidth()) {
                            WidgetMutedPill(
                                text = "Camera",
                                compact = true,
                                onClick = actionStartActivity(openCaptureIntent(context, source = "camera")),
                                modifier = GlanceModifier.defaultWeight(),
                            )
                            Spacer(modifier = GlanceModifier.width(4.dp))
                            WidgetMutedPill(
                                text = "Upload",
                                compact = true,
                                onClick = actionStartActivity(openCaptureIntent(context, source = "library")),
                                modifier = GlanceModifier.defaultWeight(),
                            )
                        }
                    }
                }
            } else {
                Row(modifier = GlanceModifier.fillMaxWidth()) {
                    WidgetAccentPill(
                        text = "Snap Polaroid",
                        compact = true,
                        onClick = actionStartActivity(openCaptureIntent(context, source = "camera")),
                        modifier = GlanceModifier.defaultWeight(),
                    )
                    Spacer(modifier = GlanceModifier.width(6.dp))
                    WidgetMutedPill(
                        text = "Upload Photo",
                        compact = true,
                        onClick = actionStartActivity(openCaptureIntent(context, source = "library")),
                        modifier = GlanceModifier.defaultWeight(),
                    )
                }
            }
        } else {
            val quest = snapshot.activeQuest
            val draft = snapshot.activeDraft
            val label: String
            val title: String
            when {
                quest != null -> {
                    val total = parseWaypoints(quest.waypointsJson).size.coerceAtLeast(1)
                    label = "QUEST · STEP ${(quest.currentStep + 1).coerceAtMost(total)}/$total"
                    title = quest.title
                }
                draft != null && !draft.myLocked -> {
                    label = if (draft.partnerLocked) "FORGE · PARTNER LOCKED" else "FORGE · DRAFT OPEN"
                    title = "${draft.candidates.size} spots ready to vote"
                }
                else -> {
                    label = "FORGE"
                    title = "Start a secret spot draft"
                }
            }
            Row(
                modifier = GlanceModifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Column(
                    modifier = GlanceModifier
                        .defaultWeight()
                        .background(ImageProvider(R.drawable.widget_card_glass))
                        .clickable(actionStartActivity(openForgeIntent(context)))
                        .padding(9.dp),
                ) {
                    Text(
                        text = label,
                        maxLines = 1,
                        style = TextStyle(
                            color = ColorProvider(ShmandelColors.Accent),
                            fontSize = 9.sp,
                            fontWeight = FontWeight.Bold,
                        ),
                    )
                    Text(
                        text = title,
                        maxLines = 1,
                        style = TextStyle(
                            color = ColorProvider(ShmandelColors.OnBackground),
                            fontSize = 11.5.sp,
                            fontWeight = FontWeight.Bold,
                        ),
                    )
                }
                Spacer(modifier = GlanceModifier.width(6.dp))
                Column {
                    WidgetAccentPill(
                        text = "Camera",
                        compact = true,
                        onClick = actionStartActivity(openCaptureIntent(context, source = "camera")),
                    )
                    Spacer(modifier = GlanceModifier.height(4.dp))
                    WidgetMutedPill(
                        text = "Upload",
                        compact = true,
                        onClick = actionStartActivity(openCaptureIntent(context, source = "library")),
                    )
                }
            }
        }
    }
}

class ShmandelWidgetReceiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = ShmandelWidget()
}
