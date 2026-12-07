package com.shmandel.app.feature.codex

import android.view.WindowManager
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.waitForUpOrCancellation
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLifecycleOwner
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.compose.ui.window.DialogWindowProvider
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import coil.compose.AsyncImage
import com.shmandel.app.core.db.RelicEntity
import com.shmandel.app.core.fcm.RedRoomHaptics
import com.shmandel.app.core.theme.LiquidGlass
import com.shmandel.app.core.theme.RedRoomBackdrop
import com.shmandel.app.core.theme.RedRoomVinesOverlay
import com.shmandel.app.core.theme.SatinPolaroidFrame
import com.shmandel.app.core.theme.SectionEyebrow
import com.shmandel.app.core.theme.ShmandelColors
import com.shmandel.app.core.theme.liquidClickable
import com.shmandel.app.feature.darkroom.VoiceNotePlayer
import com.shmandel.app.feature.darkroom.VoiceNotePlayerPill
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

@Composable
fun RelicDetailDialog(
    relic: RelicEntity,
    mediaUrl: (String?) -> String?,
    fullPhotoUrl: (String?) -> String?,
    onFetchAudio: (suspend (String) -> File?)? = null,
    onDismiss: () -> Unit,
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val lifecycleOwner = LocalLifecycleOwner.current
    val screenHeightDp = LocalConfiguration.current.screenHeightDp
    val deckMaxHeight = if (relic.isSpicy) {
        (screenHeightDp * 0.48f).dp.coerceIn(240.dp, 460.dp)
    } else {
        (screenHeightDp * 0.56f).dp.coerceIn(260.dp, 520.dp)
    }

    var frontIndex by remember(relic.id) { mutableIntStateOf(0) }
    var salonLayout by remember(relic.id) { mutableStateOf("deck") }
    var holdCard by remember(relic.id) { mutableStateOf(false) }
    var holdButton by remember(relic.id) { mutableStateOf(false) }

    val dateLabel = remember(relic.id, relic.crystallizedAtEpochMs, relic.expiresAtEpochMs) {
        val ms = relic.crystallizedAtEpochMs ?: relic.expiresAtEpochMs
        if (ms > 0L) SimpleDateFormat("dd MMM", Locale.US).format(Date(ms)).uppercase(Locale.US) else null
    }

    DisposableEffect(lifecycleOwner) {
        val observer = LifecycleEventObserver { _, event ->
            if (event == Lifecycle.Event.ON_PAUSE || event == Lifecycle.Event.ON_STOP) {
                holdCard = false
                holdButton = false
                RedRoomHaptics.stopHoldHeartbeat()
            }
        }
        lifecycleOwner.lifecycle.addObserver(observer)
        onDispose {
            lifecycleOwner.lifecycle.removeObserver(observer)
            RedRoomHaptics.stopHoldHeartbeat()
            VoiceNotePlayer.stop()
        }
    }

    Dialog(
        onDismissRequest = {
            RedRoomHaptics.stopHoldHeartbeat()
            onDismiss()
        },
        properties = DialogProperties(usePlatformDefaultWidth = false),
    ) {
        val dialogView = LocalView.current
        DisposableEffect(dialogView, relic.isSpicy) {
            val dialogWindow = (dialogView.parent as? DialogWindowProvider)?.window
            if (relic.isSpicy) {
                dialogWindow?.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
            }
            onDispose {
                dialogWindow?.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                RedRoomHaptics.stopHoldHeartbeat()
            }
        }

        val frame1Url = fullPhotoUrl(relic.u1Thumb) ?: mediaUrl(relic.u1Thumb)
        val frame2Url = fullPhotoUrl(relic.u2Thumb) ?: mediaUrl(relic.u2Thumb)
        val activeCaption = (if (frontIndex == 0) relic.u1Caption else relic.u2Caption)?.trim()

        if (relic.isSpicy) {
            val anyRevealed = holdCard || holdButton
            val dialogShape = RoundedCornerShape(28.dp)
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 16.dp, vertical = 22.dp)
                    .clip(dialogShape)
                    .border(
                        BorderStroke(
                            1.1.dp,
                            Brush.linearGradient(
                                listOf(
                                    ShmandelColors.SpicyAccentGlow.copy(alpha = 0.78f),
                                    ShmandelColors.SpicyAccent,
                                    ShmandelColors.ChampagneRose.copy(alpha = 0.34f),
                                )
                            ),
                        ),
                        dialogShape,
                    ),
            ) {
                RedRoomBackdrop(modifier = Modifier.matchParentSize())
                Box(modifier = Modifier.matchParentSize()) {
                    RedRoomVinesOverlay(intensity = 0.90f)
                }

                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(18.dp),
                    verticalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                            SectionEyebrow("Red Room", tint = ShmandelColors.SpicyAccentGlow)
                            Text(
                                text = "After Dark",
                                style = MaterialTheme.typography.headlineMedium,
                                color = ShmandelColors.SpicyOnAccent,
                            )
                        }
                        Box(
                            modifier = Modifier
                                .clip(RoundedCornerShape(999.dp))
                                .background(ShmandelColors.SpicySurfaceElevated.copy(alpha = 0.92f))
                                .border(1.dp, ShmandelColors.ChampagneRose.copy(alpha = 0.45f), RoundedCornerShape(999.dp))
                                .liquidClickable {
                                    RedRoomHaptics.stopHoldHeartbeat()
                                    onDismiss()
                                }
                                .padding(horizontal = 14.dp, vertical = 8.dp),
                        ) {
                            Text(
                                text = "Done",
                                style = MaterialTheme.typography.labelMedium,
                                color = ShmandelColors.ChampagneRose,
                            )
                        }
                    }

                    RelicCardDeck(
                        relicKey = relic.id,
                        frame1Url = frame1Url,
                        frame2Url = frame2Url,
                        frame1BlurUrl = mediaUrl(relic.u1BlurThumb),
                        frame2BlurUrl = mediaUrl(relic.u2BlurThumb),
                        isSpicy = true,
                        caption1 = relic.u1Caption,
                        caption2 = relic.u2Caption,
                        audio1Filename = relic.u1Audio,
                        audio1DurationMs = relic.u1AudioDurationMs,
                        audio2Filename = relic.u2Audio,
                        audio2DurationMs = relic.u2AudioDurationMs,
                        onFetchAudio = onFetchAudio,
                        dateText = dateLabel,
                        maxHeight = deckMaxHeight,
                        allowSwipe = true,
                        interactiveReveal = true,
                        externalRevealed = holdButton,
                        frontIndex = frontIndex,
                        onFrontIndexChanged = { frontIndex = it },
                        onHoldRevealChanged = { held ->
                            holdCard = held
                            if (held) {
                                RedRoomHaptics.startHoldHeartbeat(context, scope)
                            } else if (!holdButton) {
                                RedRoomHaptics.stopHoldHeartbeat()
                            }
                        },
                    )

                    if (!activeCaption.isNullOrEmpty()) {
                        Text(
                            text = if (anyRevealed) "“$activeCaption”" else "Sealed whisper · Hold to read",
                            fontFamily = FontFamily.Serif,
                            fontStyle = FontStyle.Italic,
                            style = MaterialTheme.typography.bodyLarge,
                            color = if (anyRevealed) ShmandelColors.SpicyOnAccent else ShmandelColors.SpicyTextMuted,
                            maxLines = 2,
                            overflow = TextOverflow.Ellipsis,
                            modifier = Modifier.padding(horizontal = 4.dp),
                        )
                    }

                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(52.dp)
                            .clip(RoundedCornerShape(999.dp))
                            .background(
                                Brush.linearGradient(
                                    colors = if (holdButton) {
                                        listOf(ShmandelColors.SpicyAccentDeep, ShmandelColors.SpicyAccent)
                                    } else {
                                        listOf(ShmandelColors.SpicyAccent, ShmandelColors.SpicyAccentDeep)
                                    }
                                )
                            )
                            .border(
                                1.dp,
                                ShmandelColors.ChampagneRose.copy(alpha = if (holdButton) 0.85f else 0.55f),
                                RoundedCornerShape(999.dp),
                            )
                            .pointerInput(Unit) {
                                awaitEachGesture {
                                    awaitFirstDown(requireUnconsumed = false)
                                    holdButton = true
                                    RedRoomHaptics.startHoldHeartbeat(context, scope)
                                    try {
                                        waitForUpOrCancellation()
                                    } finally {
                                        holdButton = false
                                        if (!holdCard) {
                                            RedRoomHaptics.stopHoldHeartbeat()
                                        }
                                    }
                                }
                            },
                        contentAlignment = Alignment.Center,
                    ) {
                        Text(
                            text = if (holdButton) "Unveiling..." else "Hold to Part the Silk",
                            style = MaterialTheme.typography.labelLarge,
                            fontWeight = FontWeight.Bold,
                            color = ShmandelColors.SpicyOnAccent,
                        )
                    }
                }
            }
        } else {
            LiquidGlass(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 16.dp, vertical = 22.dp),
                shape = RoundedCornerShape(28.dp),
                tintAlpha = 0.94f,
                highlighted = true,
            ) {
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(18.dp),
                    verticalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                            SectionEyebrow("Velvet Salon")
                            Text(
                                text = "Keepsake",
                                style = MaterialTheme.typography.headlineMedium,
                                color = ShmandelColors.OnBackground,
                            )
                        }
                        Box(
                            modifier = Modifier
                                .clip(RoundedCornerShape(999.dp))
                                .background(ShmandelColors.SurfaceElevated)
                                .border(0.9.dp, ShmandelColors.ChampagneRose.copy(alpha = 0.38f), RoundedCornerShape(999.dp))
                                .liquidClickable(onClick = onDismiss)
                                .padding(horizontal = 14.dp, vertical = 8.dp),
                        ) {
                            Text(
                                text = "Done",
                                style = MaterialTheme.typography.labelMedium,
                                color = ShmandelColors.ChampagneRose,
                            )
                        }
                    }

                    Row(
                        modifier = Modifier
                            .align(Alignment.CenterHorizontally)
                            .clip(RoundedCornerShape(999.dp))
                            .background(ShmandelColors.SurfaceVariant)
                            .border(0.8.dp, ShmandelColors.ChampagneRose.copy(alpha = 0.28f), RoundedCornerShape(999.dp))
                            .padding(4.dp),
                        horizontalArrangement = Arrangement.spacedBy(4.dp),
                    ) {
                        listOf("deck" to "Stacked", "diptych" to "Diptych").forEach { (key, title) ->
                            val selected = salonLayout == key
                            Box(
                                modifier = Modifier
                                    .clip(RoundedCornerShape(999.dp))
                                    .background(if (selected) ShmandelColors.Accent else Color.Transparent)
                                    .liquidClickable { salonLayout = key }
                                    .padding(horizontal = 16.dp, vertical = 7.dp),
                            ) {
                                Text(
                                    text = title,
                                    style = MaterialTheme.typography.labelMedium,
                                    color = if (selected) ShmandelColors.OnAccent else ShmandelColors.OnSurfaceMuted,
                                )
                            }
                        }
                    }

                    if (salonLayout == "diptych") {
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .verticalScroll(rememberScrollState()),
                            horizontalArrangement = Arrangement.spacedBy(10.dp),
                        ) {
                            Column(
                                modifier = Modifier.weight(1f),
                                verticalArrangement = Arrangement.spacedBy(8.dp),
                            ) {
                                SatinPolaroidFrame(
                                    caption = relic.u1Caption,
                                    dateText = dateLabel,
                                    badgeText = "Half I",
                                    isSpicy = false,
                                    modifier = Modifier.fillMaxWidth(),
                                ) {
                                    AsyncImage(
                                        model = frame1Url,
                                        contentDescription = "Half I",
                                        contentScale = ContentScale.Crop,
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .height(220.dp),
                                    )
                                }
                                VoiceNotePlayerPill(
                                    playbackKey = "${relic.id}-diptych-0",
                                    audioFilename = relic.u1Audio,
                                    durationMs = relic.u1AudioDurationMs,
                                    isSpicy = false,
                                    revealed = true,
                                    onFetchAudio = onFetchAudio,
                                )
                            }
                            Column(
                                modifier = Modifier.weight(1f),
                                verticalArrangement = Arrangement.spacedBy(8.dp),
                            ) {
                                SatinPolaroidFrame(
                                    caption = relic.u2Caption,
                                    dateText = dateLabel,
                                    badgeText = "Half II",
                                    isSpicy = false,
                                    modifier = Modifier.fillMaxWidth(),
                                ) {
                                    AsyncImage(
                                        model = frame2Url,
                                        contentDescription = "Half II",
                                        contentScale = ContentScale.Crop,
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .height(220.dp),
                                    )
                                }
                                VoiceNotePlayerPill(
                                    playbackKey = "${relic.id}-diptych-1",
                                    audioFilename = relic.u2Audio,
                                    durationMs = relic.u2AudioDurationMs,
                                    isSpicy = false,
                                    revealed = true,
                                    onFetchAudio = onFetchAudio,
                                )
                            }
                        }
                    } else {
                        RelicCardDeck(
                            relicKey = relic.id,
                            frame1Url = frame1Url,
                            frame2Url = frame2Url,
                            isSpicy = false,
                            caption1 = relic.u1Caption,
                            caption2 = relic.u2Caption,
                            audio1Filename = relic.u1Audio,
                            audio1DurationMs = relic.u1AudioDurationMs,
                            audio2Filename = relic.u2Audio,
                            audio2DurationMs = relic.u2AudioDurationMs,
                            onFetchAudio = onFetchAudio,
                            dateText = dateLabel,
                            maxHeight = deckMaxHeight,
                            allowSwipe = true,
                            frontIndex = frontIndex,
                            onFrontIndexChanged = { frontIndex = it },
                        )
                    }
                }
            }
        }
    }
}
