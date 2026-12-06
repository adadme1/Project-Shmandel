package com.shmandel.app.feature.codex

import androidx.compose.foundation.background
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
import com.shmandel.app.core.theme.LiquidGlass
import com.shmandel.app.core.theme.ShmandelColors
import com.shmandel.app.core.theme.liquidClickable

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
        LiquidGlass(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 16.dp),
            shape = RoundedCornerShape(28.dp),
            tintAlpha = 0.82f,
        ) {
            Column(modifier = Modifier.padding(18.dp)) {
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
                            text = "Close",
                            style = MaterialTheme.typography.labelMedium,
                            color = ShmandelColors.OnBackground,
                            modifier = Modifier.padding(horizontal = 14.dp, vertical = 7.dp),
                        )
                    }
                }

                Spacer(modifier = Modifier.height(14.dp))

                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    FrameColumn(
                        imageUrl = mediaUrl(relic.u1Thumb),
                        caption = relic.u1Caption,
                        modifier = Modifier.weight(1f),
                    )
                    FrameColumn(
                        imageUrl = mediaUrl(relic.u2Thumb),
                        caption = relic.u2Caption,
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
    modifier: Modifier = Modifier,
) {
    Column(modifier = modifier) {
        AsyncImage(
            model = imageUrl,
            contentDescription = "Photo",
            contentScale = ContentScale.Crop,
            modifier = Modifier
                .fillMaxWidth()
                .aspectRatio(0.80f)
                .clip(RoundedCornerShape(16.dp))
                .background(ShmandelColors.SurfaceVariant),
        )
        if (!caption.isNullOrBlank()) {
            Spacer(modifier = Modifier.height(8.dp))
            Text(
                text = caption,
                style = MaterialTheme.typography.bodySmall,
                color = ShmandelColors.OnBackground,
            )
        }
    }
}
