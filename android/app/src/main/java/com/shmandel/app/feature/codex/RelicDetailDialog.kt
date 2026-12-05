package com.shmandel.app.feature.codex

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import coil.compose.AsyncImage
import com.shmandel.app.core.db.RelicEntity
import com.shmandel.app.core.theme.ShmandelColors

@Composable
fun RelicDetailDialog(
    relic: RelicEntity,
    mediaUrl: (String?) -> String?,
    onDismiss: () -> Unit,
) {
    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false),
    ) {
        Surface(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 18.dp),
            shape = RoundedCornerShape(24.dp),
            color = ShmandelColors.Surface,
            border = BorderStroke(1.dp, ShmandelColors.Outline),
        ) {
            Column(modifier = Modifier.padding(18.dp)) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Column {
                        Text(
                            text = "Crystallized Relic",
                            style = MaterialTheme.typography.titleLarge,
                            color = ShmandelColors.OnBackground,
                        )
                        if (relic.lat != null && relic.lng != null) {
                            Text(
                                text = "%.4f, %.4f".format(relic.lat, relic.lng),
                                style = MaterialTheme.typography.labelSmall,
                                color = ShmandelColors.OnSurfaceMuted,
                            )
                        }
                    }
                    Surface(
                        onClick = onDismiss,
                        shape = RoundedCornerShape(999.dp),
                        color = ShmandelColors.SurfaceVariant,
                        border = BorderStroke(1.dp, ShmandelColors.Outline),
                    ) {
                        Text(
                            text = "Close",
                            style = MaterialTheme.typography.labelMedium,
                            color = ShmandelColors.OnBackground,
                            modifier = Modifier.padding(horizontal = 14.dp, vertical = 7.dp),
                        )
                    }
                }

                Spacer(modifier = Modifier.height(16.dp))

                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                ) {
                    FrameColumn(
                        imageUrl = mediaUrl(relic.u1Thumb),
                        caption = relic.u1Caption,
                        label = "Frame A",
                        modifier = Modifier.weight(1f),
                    )
                    FrameColumn(
                        imageUrl = mediaUrl(relic.u2Thumb),
                        caption = relic.u2Caption,
                        label = "Frame B",
                        modifier = Modifier.weight(1f),
                    )
                }
            }
        }
    }
}

@Composable
private fun FrameColumn(
    imageUrl: String?,
    caption: String?,
    label: String,
    modifier: Modifier = Modifier,
) {
    Column(modifier = modifier) {
        AsyncImage(
            model = imageUrl,
            contentDescription = "$label exposure",
            contentScale = ContentScale.Crop,
            modifier = Modifier
                .fillMaxWidth()
                .aspectRatio(0.8f)
                .clip(RoundedCornerShape(14.dp))
                .background(ShmandelColors.SurfaceVariant)
                .border(1.dp, ShmandelColors.Outline, RoundedCornerShape(14.dp)),
        )
        Spacer(modifier = Modifier.height(8.dp))
        Text(
            text = label,
            style = MaterialTheme.typography.labelSmall,
            color = ShmandelColors.Accent,
        )
        Spacer(modifier = Modifier.height(2.dp))
        Text(
            text = caption?.takeIf { it.isNotBlank() } ?: "No caption",
            style = MaterialTheme.typography.bodySmall,
            color = if (caption.isNullOrBlank()) ShmandelColors.OnSurfaceMuted else ShmandelColors.OnBackground,
        )
    }
}
