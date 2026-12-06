package com.shmandel.app.feature.darkroom

import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.unit.dp
import com.shmandel.app.core.db.RelicEntity
import com.shmandel.app.core.theme.LiquidGlass
import com.shmandel.app.core.theme.RedRoomGlassCard
import com.shmandel.app.core.theme.ShmandelColors
import com.shmandel.app.core.theme.VelvetAccentButton
import com.shmandel.app.core.theme.WaxSealBadge
import java.util.concurrent.TimeUnit

@Composable
fun DevelopingCard(
    relic: RelicEntity,
    onRespondCapture: (String) -> Unit,
    modifier: Modifier = Modifier,
) {
    val waitingOnMe = relic.partnerSubmitted && !relic.mySubmitted
    val remainingMs = (relic.expiresAtEpochMs - System.currentTimeMillis()).coerceAtLeast(0L)
    val hoursLeft = TimeUnit.MILLISECONDS.toHours(remainingMs)
    val minsLeft = TimeUnit.MILLISECONDS.toMinutes(remainingMs) % 60

    val pulseTransition = rememberInfiniteTransition(label = "pulse")
    val dotAlpha by pulseTransition.animateFloat(
        initialValue = 0.45f,
        targetValue = 1f,
        animationSpec = infiniteRepeatable(
            animation = tween(if (relic.isSpicy) 850 else 1100),
            repeatMode = RepeatMode.Reverse,
        ),
        label = "dotAlpha",
    )

    if (relic.isSpicy) {
        RedRoomGlassCard(
            modifier = modifier.fillMaxWidth(),
            shape = RoundedCornerShape(24.dp),
            tintAlpha = 0.86f,
            highlighted = waitingOnMe,
            vineIntensity = 0.9f,
        ) {
            DevelopingCardBody(
                relic = relic,
                waitingOnMe = waitingOnMe,
                hoursLeft = hoursLeft,
                minsLeft = minsLeft,
                dotAlpha = dotAlpha,
                onRespondCapture = onRespondCapture,
            )
        }
    } else {
        LiquidGlass(
            modifier = modifier.fillMaxWidth(),
            shape = RoundedCornerShape(24.dp),
            tintAlpha = 0.84f,
            highlighted = waitingOnMe,
        ) {
            DevelopingCardBody(
                relic = relic,
                waitingOnMe = waitingOnMe,
                hoursLeft = hoursLeft,
                minsLeft = minsLeft,
                dotAlpha = dotAlpha,
                onRespondCapture = onRespondCapture,
            )
        }
    }
}

@Composable
private fun DevelopingCardBody(
    relic: RelicEntity,
    waitingOnMe: Boolean,
    hoursLeft: Long,
    minsLeft: Long,
    dotAlpha: Float,
    onRespondCapture: (String) -> Unit,
) {
    val isSpicy = relic.isSpicy
    Column(modifier = Modifier.padding(18.dp)) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Box(
                    modifier = Modifier
                        .size(8.dp)
                        .clip(CircleShape)
                        .background(
                            (if (isSpicy) ShmandelColors.SpicyAccentGlow else ShmandelColors.AccentGlow)
                                .copy(alpha = if (waitingOnMe) dotAlpha else 0.65f)
                        ),
                )
                WaxSealBadge(
                    text = when {
                        isSpicy && waitingOnMe -> "Red Room · Waiting"
                        isSpicy -> "Red Room · Sealed"
                        waitingOnMe -> "Your Turn to Expose"
                        else -> "Developing"
                    },
                    spicy = isSpicy,
                )
            }
            Box(
                modifier = Modifier
                    .clip(RoundedCornerShape(999.dp))
                    .background(
                        (if (isSpicy) ShmandelColors.SpicySurfaceElevated else ShmandelColors.SurfaceElevated)
                            .copy(alpha = 0.90f)
                    )
                    .border(
                        0.8.dp,
                        ShmandelColors.ChampagneRose.copy(alpha = 0.30f),
                        RoundedCornerShape(999.dp),
                    ),
            ) {
                Text(
                    text = "${hoursLeft}h ${minsLeft}m",
                    style = MaterialTheme.typography.labelSmall,
                    color = ShmandelColors.ChampagneRose,
                    modifier = Modifier.padding(horizontal = 10.dp, vertical = 4.dp),
                )
            }
        }

        Spacer(modifier = Modifier.height(10.dp))

        Text(
            text = when {
                isSpicy && waitingOnMe -> "Silk invitation from them"
                isSpicy -> "Sealed in the Red Room"
                waitingOnMe -> "They sealed a keepsake for you"
                else -> "Waiting behind velvet"
            },
            style = MaterialTheme.typography.titleLarge,
            color = if (isSpicy) ShmandelColors.SpicyOnAccent else ShmandelColors.OnBackground,
        )
        Spacer(modifier = Modifier.height(4.dp))
        Text(
            text = when {
                isSpicy && waitingOnMe -> "Their half stays veiled until you answer with yours · 24h seal."
                isSpicy -> "Waiting for your partner to drop their matching frame."
                waitingOnMe -> "Add your frame to break the seal and unveil both keepsakes."
                else -> "Your frame stays completely hidden until your partner uploads."
            },
            style = MaterialTheme.typography.bodySmall,
            color = if (isSpicy) ShmandelColors.SpicyTextMuted else ShmandelColors.OnSurfaceMuted,
        )

        if (waitingOnMe) {
            Spacer(modifier = Modifier.height(14.dp))
            VelvetAccentButton(
                text = if (isSpicy) "Answer in Red Room" else "Expose With Your Frame",
                spicy = isSpicy,
                onClick = { onRespondCapture(relic.id) },
            )
        }
    }
}
