package com.shmandel.app.feature.codex

import android.view.WindowManager
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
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
import androidx.compose.foundation.layout.fillMaxSize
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
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLifecycleOwner
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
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
import com.shmandel.app.core.theme.RedRoomGlassCard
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

    var holdFrame1 by remember(relic.id) { mutableStateOf(false) }
    var holdFrame2 by remember(relic.id) { mutableStateOf(false) }
    var holdBoth by remember(relic.id) { mutableStateOf(false) }

    DisposableEffect(lifecycleOwner) {
        val observer = LifecycleEventObserver { _, event ->
            if (event == Lifecycle.Event.ON_PAUSE || event == Lifecycle.Event.ON_STOP) {
                holdFrame1 = false
                holdFrame2 = false
                holdBoth = false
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
        if (relic.isSpicy) {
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
                        .verticalScroll(rememberScrollState())
                        .padding(18.dp),
                    verticalArrangement = Arrangement.spacedBy(14.dp),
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

                    SpicyFrameCard(
                        title = "FRAME 1",
                        fullImageUrl = fullPhotoUrl(relic.u1Thumb) ?: mediaUrl(relic.u1Thumb),
                        blurImageUrl = mediaUrl(relic.u1BlurThumb),
                        caption = relic.u1Caption,
                        revealed = holdFrame1 || holdBoth,
                        onHoldChanged = { held ->
                            holdFrame1 = held
                            if (held) {
                                RedRoomHaptics.startHoldHeartbeat(context, scope)
                            } else if (!holdFrame2 && !holdBoth) {
                                RedRoomHaptics.stopHoldHeartbeat()
                            }
                        },
                    )

                    SpicyFrameCard(
                        title = "FRAME 2",
                        fullImageUrl = fullPhotoUrl(relic.u2Thumb) ?: mediaUrl(relic.u2Thumb),
                        blurImageUrl = mediaUrl(relic.u2BlurThumb),
                        caption = relic.u2Caption,
                        revealed = holdFrame2 || holdBoth,
                        onHoldChanged = { held ->
                            holdFrame2 = held
                            if (held) {
                                RedRoomHaptics.startHoldHeartbeat(context, scope)
                            } else if (!holdFrame1 && !holdBoth) {
                                RedRoomHaptics.stopHoldHeartbeat()
                            }
                        },
                    )

                    val bothRevealed = holdBoth
                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(50.dp)
                            .clip(RoundedCornerShape(999.dp))
                            .background(
                                Brush.verticalGradient(
                                    colors = if (bothRevealed) {
                                        listOf(ShmandelColors.SpicyAccentGlow, ShmandelColors.SpicyAccent)
                                    } else {
                                        listOf(ShmandelColors.SpicyAccent, ShmandelColors.SpicyAccentDeep)
                                    }
                                )
                            )
                            .border(
                                1.dp,
                                ShmandelColors.SpicyAccentGlow.copy(alpha = if (bothRevealed) 0.9f else 0.45f),
                                RoundedCornerShape(999.dp),
                            )
                            .pointerInput(Unit) {
                                awaitEachGesture {
                                    awaitFirstDown(requireUnconsumed = false)
                                    holdBoth = true
                                    RedRoomHaptics.startHoldHeartbeat(context, scope)
                                    try {
                                        waitForUpOrCancellation()
                                    } finally {
                                        holdBoth = false
                                        if (!holdFrame1 && !holdFrame2) {
                                            RedRoomHaptics.stopHoldHeartbeat()
                                        }
                                    }
                                }
                            },
                        contentAlignment = Alignment.Center,
                    ) {
                        Text(
                            text = if (bothRevealed) "Revealing Both Frames..." else "Hold to Reveal Both",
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
                        .verticalScroll(rememberScrollState())
                        .padding(18.dp),
                    verticalArrangement = Arrangement.spacedBy(14.dp),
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

                    FrameCard(
                        title = "FRAME 1",
                        imageUrl = fullPhotoUrl(relic.u1Thumb) ?: mediaUrl(relic.u1Thumb),
                        caption = relic.u1Caption,
                    )
                    FrameCard(
                        title = "FRAME 2",
                        imageUrl = fullPhotoUrl(relic.u2Thumb) ?: mediaUrl(relic.u2Thumb),
                        caption = relic.u2Caption,
                    )
                }
            }
        }
    }
}

@Composable
private fun SpicyFrameCard(
    title: String,
    fullImageUrl: String?,
    blurImageUrl: String?,
    caption: String?,
    revealed: Boolean,
    onHoldChanged: (Boolean) -> Unit,
) {
    RedRoomGlassCard(
        modifier = Modifier.fillMaxWidth(),
        shape = RoundedCornerShape(20.dp),
        tintAlpha = 0.72f,
        highlighted = revealed,
        vineIntensity = 0.65f,
    ) {
        Column(
            modifier = Modifier.padding(14.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(
                    text = title,
                    style = MaterialTheme.typography.labelSmall,
                    color = ShmandelColors.SpicyAccentGlow,
                )
                Text(
                    text = if (revealed) "EXPOSED" else "SEALED",
                    style = MaterialTheme.typography.labelSmall,
                    color = if (revealed) ShmandelColors.SpicyAccentGlow else ShmandelColors.OnSurfaceMuted,
                )
            }

            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(280.dp)
                    .clip(RoundedCornerShape(16.dp))
                    .background(ShmandelColors.SpicySurfaceElevated)
                    .pointerInput(Unit) {
                        awaitEachGesture {
                            awaitFirstDown(requireUnconsumed = false)
                            onHoldChanged(true)
                            try {
                                waitForUpOrCancellation()
                            } finally {
                                onHoldChanged(false)
                            }
                        }
                    },
                contentAlignment = Alignment.Center,
            ) {
                // Pre-load full photo underneath so hold-to-reveal is instantaneous.
                AsyncImage(
                    model = fullImageUrl,
                    contentDescription = title,
                    contentScale = ContentScale.Crop,
                    modifier = Modifier
                        .fillMaxSize()
                        .alpha(if (revealed) 1f else 0f),
                )

                androidx.compose.animation.AnimatedVisibility(
                    visible = !revealed,
                    enter = fadeIn(tween(80)),
                    exit = fadeOut(tween(200)),
                    modifier = Modifier.fillMaxSize(),
                ) {
                    Box(
                        modifier = Modifier.fillMaxSize(),
                        contentAlignment = Alignment.Center,
                    ) {
                        AsyncImage(
                            model = blurImageUrl,
                            contentDescription = "Sealed $title",
                            contentScale = ContentScale.Crop,
                            modifier = Modifier
                                .fillMaxSize()
                                .blur(22.dp),
                        )
                        Box(
                            modifier = Modifier
                                .fillMaxSize()
                                .background(ShmandelColors.SpicySurface.copy(alpha = 0.56f)),
                            contentAlignment = Alignment.Center,
                        ) {
                            Box(
                                modifier = Modifier
                                    .clip(RoundedCornerShape(999.dp))
                                    .background(ShmandelColors.SpicyAccentDeep.copy(alpha = 0.90f))
                                    .border(1.dp, ShmandelColors.SpicyAccent.copy(alpha = 0.7f), RoundedCornerShape(999.dp))
                                    .padding(horizontal = 16.dp, vertical = 8.dp),
                            ) {
                                Text(
                                    text = "HOLD TO REVEAL",
                                    style = MaterialTheme.typography.labelMedium,
                                    fontWeight = FontWeight.Bold,
                                    color = ShmandelColors.SpicyOnAccent,
                                )
                            }
                        }
                    }
                }
            }

            if (!caption.isNullOrBlank()) {
                Text(
                    text = if (revealed) caption else "Sealed · Hold frame to read",
                    style = if (revealed) MaterialTheme.typography.bodyLarge else MaterialTheme.typography.bodySmall,
                    fontStyle = if (revealed) FontStyle.Normal else FontStyle.Italic,
                    color = if (revealed) ShmandelColors.SpicyOnAccent else ShmandelColors.OnSurfaceMuted,
                )
            }
        }
    }
}

@Composable
private fun FrameCard(
    title: String,
    imageUrl: String?,
    caption: String?,
) {
    LiquidGlass(
        modifier = Modifier.fillMaxWidth(),
        shape = RoundedCornerShape(20.dp),
        tintAlpha = 0.50f,
    ) {
        Column(
            modifier = Modifier.padding(14.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            Text(
                text = title,
                style = MaterialTheme.typography.labelSmall,
                color = ShmandelColors.Accent,
            )
            AsyncImage(
                model = imageUrl,
                contentDescription = title,
                contentScale = ContentScale.Crop,
                modifier = Modifier
                    .fillMaxWidth()
                    .height(280.dp)
                    .clip(RoundedCornerShape(16.dp))
                    .background(ShmandelColors.SurfaceVariant),
            )
            if (!caption.isNullOrBlank()) {
                Text(
                    text = caption,
                    style = MaterialTheme.typography.bodyLarge,
                    color = ShmandelColors.OnBackground,
                )
            }
        }
    }
}
