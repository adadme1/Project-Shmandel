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
import androidx.compose.foundation.shape.RoundedCornerShape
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
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLifecycleOwner
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.compose.ui.window.DialogWindowProvider
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import com.shmandel.app.core.db.RelicEntity
import com.shmandel.app.core.fcm.RedRoomHaptics
import com.shmandel.app.core.theme.LiquidGlass
import com.shmandel.app.core.theme.RedRoomBackdrop
import com.shmandel.app.core.theme.RedRoomVinesOverlay
import com.shmandel.app.core.theme.ShmandelColors
import com.shmandel.app.core.theme.liquidClickable

@Composable
fun RelicDetailDialog(
    relic: RelicEntity,
    mediaUrl: (String?) -> String?,
    fullPhotoUrl: (String?) -> String?,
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
    var holdCard by remember(relic.id) { mutableStateOf(false) }
    var holdButton by remember(relic.id) { mutableStateOf(false) }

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
                    .padding(horizontal = 16.dp, vertical = 24.dp)
                    .clip(dialogShape)
                    .border(
                        BorderStroke(
                            1.dp,
                            Brush.linearGradient(
                                listOf(
                                    ShmandelColors.SpicyAccent.copy(alpha = 0.85f),
                                    ShmandelColors.SpicyOutline,
                                    ShmandelColors.SpicyAccentDeep.copy(alpha = 0.65f),
                                )
                            ),
                        ),
                        dialogShape,
                    ),
            ) {
                RedRoomBackdrop(modifier = Modifier.matchParentSize())
                Box(modifier = Modifier.matchParentSize()) {
                    RedRoomVinesOverlay(intensity = 0.95f)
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
                        Column {
                            Text(
                                text = "RED ROOM",
                                style = MaterialTheme.typography.labelSmall,
                                fontWeight = FontWeight.Bold,
                                color = ShmandelColors.SpicyAccentGlow,
                            )
                            Text(
                                text = "Velvet Relic",
                                style = MaterialTheme.typography.titleLarge,
                                color = ShmandelColors.SpicyOnAccent,
                            )
                        }
                        Box(
                            modifier = Modifier
                                .clip(RoundedCornerShape(999.dp))
                                .background(ShmandelColors.SpicySurfaceElevated.copy(alpha = 0.88f))
                                .border(1.dp, ShmandelColors.SpicyOutline, RoundedCornerShape(999.dp))
                                .liquidClickable {
                                    RedRoomHaptics.stopHoldHeartbeat()
                                    onDismiss()
                                }
                                .padding(horizontal = 14.dp, vertical = 7.dp),
                        ) {
                            Text(
                                text = "Done",
                                style = MaterialTheme.typography.labelMedium,
                                color = ShmandelColors.SpicyAccentGlow,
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
                            text = if (anyRevealed) activeCaption else "Sealed · Hold to read",
                            style = if (anyRevealed) MaterialTheme.typography.bodyLarge else MaterialTheme.typography.bodySmall,
                            fontStyle = if (anyRevealed) FontStyle.Normal else FontStyle.Italic,
                            color = if (anyRevealed) ShmandelColors.SpicyOnAccent else ShmandelColors.OnSurfaceMuted,
                            maxLines = 2,
                            overflow = TextOverflow.Ellipsis,
                            modifier = Modifier.padding(horizontal = 4.dp),
                        )
                    }

                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(50.dp)
                            .clip(RoundedCornerShape(999.dp))
                            .background(
                                Brush.verticalGradient(
                                    colors = if (holdButton) {
                                        listOf(ShmandelColors.SpicyAccentGlow, ShmandelColors.SpicyAccent)
                                    } else {
                                        listOf(ShmandelColors.SpicyAccent, ShmandelColors.SpicyAccentDeep)
                                    }
                                )
                            )
                            .border(
                                1.dp,
                                ShmandelColors.SpicyAccentGlow.copy(alpha = if (holdButton) 0.9f else 0.45f),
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
                            text = if (holdButton) "Revealing..." else "Hold to Reveal",
                            style = MaterialTheme.typography.labelLarge,
                            color = ShmandelColors.SpicyOnAccent,
                        )
                    }
                }
            }
        } else {
            LiquidGlass(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 16.dp, vertical = 24.dp),
                shape = RoundedCornerShape(28.dp),
                tintAlpha = 0.86f,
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
                        Text(
                            text = "Relic",
                            style = MaterialTheme.typography.titleLarge,
                            color = ShmandelColors.OnBackground,
                        )
                        LiquidGlass(
                            modifier = Modifier.liquidClickable(onClick = onDismiss),
                            shape = RoundedCornerShape(999.dp),
                            tintAlpha = 0.55f,
                        ) {
                            Text(
                                text = "Done",
                                style = MaterialTheme.typography.labelMedium,
                                color = ShmandelColors.Accent,
                                modifier = Modifier.padding(horizontal = 14.dp, vertical = 7.dp),
                            )
                        }
                    }

                    RelicCardDeck(
                        relicKey = relic.id,
                        frame1Url = frame1Url,
                        frame2Url = frame2Url,
                        isSpicy = false,
                        maxHeight = deckMaxHeight,
                        allowSwipe = true,
                        frontIndex = frontIndex,
                        onFrontIndexChanged = { frontIndex = it },
                    )

                    if (!activeCaption.isNullOrEmpty()) {
                        Text(
                            text = activeCaption,
                            style = MaterialTheme.typography.bodyLarge,
                            color = ShmandelColors.OnBackground,
                            maxLines = 3,
                            overflow = TextOverflow.Ellipsis,
                            modifier = Modifier.padding(horizontal = 4.dp),
                        )
                    }
                }
            }
        }
    }
}
