package com.shmandel.app.feature.darkroom

import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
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
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import com.shmandel.app.core.db.RelicEntity
import com.shmandel.app.core.theme.LiquidGlass
import com.shmandel.app.core.theme.ShmandelColors
import com.shmandel.app.core.theme.liquidClickable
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
            animation = tween(1100),
            repeatMode = RepeatMode.Reverse,
        ),
        label = "dotAlpha",
    )

    LiquidGlass(
        modifier = modifier.fillMaxWidth(),
        shape = RoundedCornerShape(24.dp),
        tintAlpha = 0.56f,
        highlighted = waitingOnMe,
    ) {
        Column(modifier = Modifier.padding(18.dp)) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(9.dp),
                ) {
                    Box(
                        modifier = Modifier
                            .size(9.dp)
                            .clip(CircleShape)
                            .background(
                                if (waitingOnMe) {
                                    ShmandelColors.Accent.copy(alpha = dotAlpha)
                                } else {
                                    ShmandelColors.OnSurfaceMuted
                                }
                            ),
                    )
                    Text(
                        text = if (waitingOnMe) "Partner snapped a moment" else "Waiting for partner",
                        style = MaterialTheme.typography.titleMedium,
                        color = ShmandelColors.OnBackground,
                    )
                }
                LiquidGlass(
                    shape = RoundedCornerShape(999.dp),
                    tintAlpha = 0.45f,
                ) {
                    Text(
                        text = "${hoursLeft}h ${minsLeft}m",
                        style = MaterialTheme.typography.labelSmall,
                        color = ShmandelColors.OnSurfaceMuted,
                        modifier = Modifier.padding(horizontal = 10.dp, vertical = 4.dp),
                    )
                }
            }

            Spacer(modifier = Modifier.height(6.dp))

            Text(
                text = if (waitingOnMe) {
                    "Take your photo to unlock and reveal both frames together."
                } else {
                    "Your photo stays sealed until your partner uploads."
                },
                style = MaterialTheme.typography.bodySmall,
                color = ShmandelColors.OnSurfaceMuted,
            )

            if (waitingOnMe) {
                Spacer(modifier = Modifier.height(14.dp))
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(48.dp)
                        .clip(RoundedCornerShape(999.dp))
                        .background(
                            Brush.verticalGradient(
                                colors = listOf(
                                    Color.White,
                                    Color.White.copy(alpha = 0.88f),
                                )
                            )
                        )
                        .liquidClickable { onRespondCapture(relic.id) },
                    contentAlignment = Alignment.Center,
                ) {
                    Text(
                        text = "Take photo to reveal",
                        style = MaterialTheme.typography.labelLarge,
                        color = ShmandelColors.Background,
                    )
                }
            }
        }
    }
}
