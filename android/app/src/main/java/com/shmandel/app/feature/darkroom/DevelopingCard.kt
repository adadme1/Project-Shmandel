package com.shmandel.app.feature.darkroom

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.unit.dp
import com.shmandel.app.core.db.RelicEntity
import com.shmandel.app.core.theme.ShmandelColors
import com.shmandel.app.core.theme.ShmandelIcons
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

    Surface(
        modifier = modifier.fillMaxWidth(),
        shape = RoundedCornerShape(22.dp),
        color = ShmandelColors.Surface,
        border = BorderStroke(
            width = 1.dp,
            color = if (waitingOnMe) ShmandelColors.Accent.copy(alpha = 0.55f) else ShmandelColors.Outline,
        ),
    ) {
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .background(
                    Brush.radialGradient(
                        colors = listOf(
                            ShmandelColors.Accent.copy(alpha = if (waitingOnMe) 0.16f else 0.06f),
                            Color.Transparent,
                        ),
                        center = Offset(120f, 40f),
                        radius = 520f,
                    )
                )
        ) {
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
                                    if (waitingOnMe) ShmandelColors.Accent else ShmandelColors.OnSurfaceMuted
                                )
                        )
                        Text(
                            text = if (waitingOnMe) "Darkroom ready" else "In the darkroom",
                            style = MaterialTheme.typography.labelMedium,
                            color = if (waitingOnMe) ShmandelColors.Accent else ShmandelColors.OnSurfaceMuted,
                        )
                    }
                    Surface(
                        shape = RoundedCornerShape(999.dp),
                        color = ShmandelColors.SurfaceVariant,
                        border = BorderStroke(1.dp, ShmandelColors.Outline),
                    ) {
                        Text(
                            text = "${hoursLeft}h ${minsLeft}m",
                            style = MaterialTheme.typography.labelSmall,
                            color = ShmandelColors.OnSurfaceMuted,
                            modifier = Modifier.padding(horizontal = 10.dp, vertical = 4.dp),
                        )
                    }
                }

                Spacer(modifier = Modifier.height(14.dp))

                // Visual dual-frame negative strip
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                ) {
                    NegativeFrameSlot(
                        exposed = relic.partnerSubmitted,
                        label = "Partner",
                        stateText = if (relic.partnerSubmitted) "Sealed" else "Waiting",
                        modifier = Modifier.weight(1f),
                    )
                    NegativeFrameSlot(
                        exposed = relic.mySubmitted,
                        label = "You",
                        stateText = if (relic.mySubmitted) "Sealed" else "Open",
                        highlight = waitingOnMe,
                        modifier = Modifier.weight(1f),
                    )
                }

                Spacer(modifier = Modifier.height(14.dp))

                Text(
                    text = if (waitingOnMe) {
                        "Partner snapped a moment"
                    } else {
                        "Waiting on your partner"
                    },
                    style = MaterialTheme.typography.titleLarge,
                    color = ShmandelColors.OnBackground,
                )
                Spacer(modifier = Modifier.height(4.dp))
                Text(
                    text = if (waitingOnMe) {
                        "Take your frame to develop and reveal both sides together."
                    } else {
                        "Both exposures stay sealed until your partner uploads."
                    },
                    style = MaterialTheme.typography.bodySmall,
                    color = ShmandelColors.OnSurfaceMuted,
                )

                if (waitingOnMe) {
                    Spacer(modifier = Modifier.height(16.dp))
                    Button(
                        onClick = { onRespondCapture(relic.id) },
                        shape = RoundedCornerShape(14.dp),
                        colors = ButtonDefaults.buttonColors(
                            containerColor = ShmandelColors.Accent,
                            contentColor = ShmandelColors.OnAccent,
                        ),
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(50.dp),
                    ) {
                        ShmandelIcons.Shutter(color = ShmandelColors.OnAccent, size = 18.dp)
                        Spacer(modifier = Modifier.width(8.dp))
                        Text(
                            text = "Expose your frame",
                            style = MaterialTheme.typography.labelLarge,
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun NegativeFrameSlot(
    exposed: Boolean,
    label: String,
    stateText: String,
    highlight: Boolean = false,
    modifier: Modifier = Modifier,
) {
    val accent = ShmandelColors.Accent
    val muted = ShmandelColors.OnSurfaceMuted
    val outline = ShmandelColors.Outline

    Box(
        modifier = modifier
            .aspectRatio(1.45f)
            .clip(RoundedCornerShape(12.dp))
            .background(ShmandelColors.SurfaceVariant),
    ) {
        Canvas(modifier = Modifier.fillMaxSize()) {
            val w = size.width
            val h = size.height
            if (exposed) {
                // Sealed darkroom exposure: concentric film-spool rings
                drawCircle(
                    color = accent.copy(alpha = 0.14f),
                    radius = h * 0.42f,
                    center = Offset(w * 0.5f, h * 0.45f),
                )
                drawCircle(
                    color = accent.copy(alpha = 0.45f),
                    radius = h * 0.24f,
                    center = Offset(w * 0.5f, h * 0.45f),
                    style = Stroke(width = 1.4.dp.toPx()),
                )
                drawCircle(
                    color = accent,
                    radius = 3.dp.toPx(),
                    center = Offset(w * 0.5f, h * 0.45f),
                )
            } else {
                // Open viewfinder frame with corner brackets (above bottom label row)
                val pad = 12.dp.toPx()
                val bottomPad = 28.dp.toPx()
                val arm = 10.dp.toPx()
                val bracketColor = if (highlight) accent.copy(alpha = 0.8f) else muted.copy(alpha = 0.4f)
                val sw = 1.5.dp.toPx()
                // Top-left
                drawLine(bracketColor, Offset(pad, pad), Offset(pad + arm, pad), sw, StrokeCap.Round)
                drawLine(bracketColor, Offset(pad, pad), Offset(pad, pad + arm), sw, StrokeCap.Round)
                // Top-right
                drawLine(bracketColor, Offset(w - pad, pad), Offset(w - pad - arm, pad), sw, StrokeCap.Round)
                drawLine(bracketColor, Offset(w - pad, pad), Offset(w - pad, pad + arm), sw, StrokeCap.Round)
                // Bottom-left
                drawLine(bracketColor, Offset(pad, h - bottomPad), Offset(pad + arm, h - bottomPad), sw, StrokeCap.Round)
                drawLine(bracketColor, Offset(pad, h - bottomPad), Offset(pad, h - bottomPad - arm), sw, StrokeCap.Round)
                // Bottom-right
                drawLine(bracketColor, Offset(w - pad, h - bottomPad), Offset(w - pad - arm, h - bottomPad), sw, StrokeCap.Round)
                drawLine(bracketColor, Offset(w - pad, h - bottomPad), Offset(w - pad, h - bottomPad - arm), sw, StrokeCap.Round)
                // Subtle dashed inner ring
                drawCircle(
                    color = outline,
                    radius = h * 0.18f,
                    center = Offset(w * 0.5f, (pad + (h - bottomPad)) / 2f),
                    style = Stroke(
                        width = 1.2.dp.toPx(),
                        pathEffect = PathEffect.dashPathEffect(floatArrayOf(6f, 6f)),
                    ),
                )
            }
        }
        Row(
            modifier = Modifier
                .align(Alignment.BottomCenter)
                .fillMaxWidth()
                .padding(horizontal = 10.dp, vertical = 7.dp),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                text = label,
                style = MaterialTheme.typography.labelSmall,
                color = ShmandelColors.OnSurfaceMuted,
            )
            Text(
                text = stateText,
                style = MaterialTheme.typography.labelSmall,
                color = if (exposed || highlight) ShmandelColors.Accent else ShmandelColors.OnSurfaceMuted,
            )
        }
    }
}
