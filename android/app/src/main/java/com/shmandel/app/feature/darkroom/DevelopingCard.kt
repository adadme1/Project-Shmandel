package com.shmandel.app.feature.darkroom

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.shmandel.app.core.db.RelicEntity
import com.shmandel.app.core.theme.ShmandelColors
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

    Card(
        modifier = modifier.fillMaxWidth(),
        shape = RoundedCornerShape(16.dp),
        colors = CardDefaults.cardColors(containerColor = ShmandelColors.Surface),
        border = BorderStroke(
            width = 1.dp,
            color = if (waitingOnMe) ShmandelColors.Accent else ShmandelColors.Outline,
        ),
    ) {
        Column(modifier = Modifier.padding(16.dp)) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(
                    text = if (waitingOnMe) "DEVELOPING · YOUR TURN" else "DEVELOPING",
                    style = MaterialTheme.typography.labelMedium,
                    color = if (waitingOnMe) ShmandelColors.Accent else ShmandelColors.OnSurfaceMuted,
                )
                Text(
                    text = "${hoursLeft}h ${minsLeft}m left",
                    style = MaterialTheme.typography.labelSmall,
                    color = ShmandelColors.OnSurfaceMuted,
                )
            }
            Spacer(modifier = Modifier.height(8.dp))
            Text(
                text = if (waitingOnMe) {
                    "Partner snapped a moment"
                } else {
                    "Waiting for partner's exposure"
                },
                style = MaterialTheme.typography.titleMedium,
                color = ShmandelColors.OnBackground,
            )
            Spacer(modifier = Modifier.height(4.dp))
            Text(
                text = if (waitingOnMe) {
                    "Capture your side to crystallize both frames."
                } else {
                    "Both frames stay sealed until your partner uploads."
                },
                style = MaterialTheme.typography.bodySmall,
                color = ShmandelColors.OnSurfaceMuted,
            )
            if (waitingOnMe) {
                Spacer(modifier = Modifier.height(12.dp))
                Button(
                    onClick = { onRespondCapture(relic.id) },
                    colors = ButtonDefaults.buttonColors(
                        containerColor = ShmandelColors.Accent,
                        contentColor = ShmandelColors.OnAccent,
                    ),
                    modifier = Modifier.fillMaxWidth(),
                ) {
                    Text("Capture to Develop")
                }
            }
        }
    }
}
