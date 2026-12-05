package com.shmandel.app.feature.codex

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import coil.compose.AsyncImage
import com.shmandel.app.core.db.RelicEntity
import com.shmandel.app.core.theme.ShmandelColors
import com.shmandel.app.core.theme.ShmandelIcons
import com.shmandel.app.feature.darkroom.DevelopingCard

@Composable
fun CodexListScreen(
    relics: List<RelicEntity>,
    syncing: Boolean,
    mediaUrl: (String?) -> String?,
    onSync: () -> Unit,
    onNewCapture: () -> Unit,
    onRespondCapture: (String) -> Unit,
    onSelectRelic: (RelicEntity) -> Unit,
) {
    val developing = relics.filter { it.status == "DEVELOPING" }
    val crystallized = relics.filter { it.status == "CRYSTALLIZED" }

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(ShmandelColors.Background),
    ) {
        LazyColumn(
            modifier = Modifier.fillMaxSize(),
            contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 20.dp, bottom = 112.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            item {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.Bottom,
                ) {
                    Column {
                        Text(
                            text = "Codex",
                            style = MaterialTheme.typography.headlineLarge,
                            color = ShmandelColors.OnBackground,
                        )
                        Spacer(modifier = Modifier.height(2.dp))
                        Text(
                            text = when {
                                crystallized.isEmpty() && developing.isEmpty() -> "Private darkroom archive"
                                else -> "${crystallized.size} crystallized" +
                                    if (developing.isNotEmpty()) ", ${developing.size} developing" else ""
                            },
                            style = MaterialTheme.typography.bodySmall,
                            color = ShmandelColors.OnSurfaceMuted,
                        )
                    }
                    Surface(
                        onClick = onSync,
                        enabled = !syncing,
                        shape = RoundedCornerShape(999.dp),
                        color = ShmandelColors.Surface,
                        border = BorderStroke(1.dp, ShmandelColors.Outline),
                    ) {
                        Text(
                            text = if (syncing) "Syncing" else "Refresh",
                            style = MaterialTheme.typography.labelMedium,
                            color = if (syncing) ShmandelColors.OnSurfaceMuted else ShmandelColors.Accent,
                            modifier = Modifier.padding(horizontal = 14.dp, vertical = 8.dp),
                        )
                    }
                }
            }

            if (developing.isNotEmpty()) {
                itemsIndexed(developing, key = { _, r -> r.id }) { _, relic ->
                    DevelopingCard(
                        relic = relic,
                        onRespondCapture = onRespondCapture,
                    )
                }
            }

            if (crystallized.isEmpty() && developing.isEmpty()) {
                item {
                    Surface(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(top = 24.dp),
                        shape = RoundedCornerShape(22.dp),
                        color = ShmandelColors.Surface,
                        border = BorderStroke(1.dp, ShmandelColors.Outline),
                    ) {
                        Column(
                            modifier = Modifier.padding(28.dp),
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.spacedBy(8.dp),
                        ) {
                            ShmandelIcons.Shutter(color = ShmandelColors.Accent, size = 32.dp)
                            Spacer(modifier = Modifier.height(4.dp))
                            Text(
                                text = "Archive is empty",
                                style = MaterialTheme.typography.titleLarge,
                                color = ShmandelColors.OnBackground,
                            )
                            Text(
                                text = "Tap the shutter below to expose the first double-blind frame.",
                                style = MaterialTheme.typography.bodySmall,
                                color = ShmandelColors.OnSurfaceMuted,
                            )
                        }
                    }
                }
            } else {
                itemsIndexed(crystallized, key = { _, r -> r.id }) { index, relic ->
                    CrystallizedRelicCard(
                        relic = relic,
                        rollNumber = crystallized.size - index,
                        mediaUrl = mediaUrl,
                        onClick = { onSelectRelic(relic) },
                    )
                }
            }
        }

        // Tactile concentric camera-shutter button
        Box(
            modifier = Modifier
                .align(Alignment.BottomEnd)
                .padding(end = 20.dp, bottom = 96.dp)
                .size(64.dp)
                .clip(CircleShape)
                .background(ShmandelColors.Surface)
                .border(1.5.dp, ShmandelColors.Accent.copy(alpha = 0.65f), CircleShape)
                .clickable(onClick = onNewCapture),
            contentAlignment = Alignment.Center,
        ) {
            Box(
                modifier = Modifier
                    .size(50.dp)
                    .clip(CircleShape)
                    .background(ShmandelColors.Accent),
                contentAlignment = Alignment.Center,
            ) {
                ShmandelIcons.Shutter(color = ShmandelColors.OnAccent, size = 24.dp)
            }
        }
    }
}

@Composable
private fun CrystallizedRelicCard(
    relic: RelicEntity,
    rollNumber: Int,
    mediaUrl: (String?) -> String?,
    onClick: () -> Unit,
) {
    Surface(
        modifier = Modifier
            .fillMaxWidth()
            .clickable(onClick = onClick),
        shape = RoundedCornerShape(22.dp),
        color = ShmandelColors.Surface,
        border = BorderStroke(1.dp, ShmandelColors.Outline),
    ) {
        Column(modifier = Modifier.padding(14.dp)) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(
                    text = "RELIC #${rollNumber.toString().padStart(2, '0')}",
                    style = MaterialTheme.typography.labelSmall,
                    color = ShmandelColors.Accent,
                )
                if (relic.lat != null && relic.lng != null) {
                    Text(
                        text = "%.3f, %.3f".format(relic.lat, relic.lng),
                        style = MaterialTheme.typography.labelSmall,
                        color = ShmandelColors.OnSurfaceMuted,
                    )
                }
            }

            Spacer(modifier = Modifier.height(10.dp))

            // Dual contact-sheet portrait exposures
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                DiptychFrame(
                    imageUrl = mediaUrl(relic.u1Thumb),
                    frameTag = "A",
                    caption = relic.u1Caption,
                    modifier = Modifier.weight(1f),
                )
                DiptychFrame(
                    imageUrl = mediaUrl(relic.u2Thumb),
                    frameTag = "B",
                    caption = relic.u2Caption,
                    modifier = Modifier.weight(1f),
                )
            }
        }
    }
}

@Composable
private fun DiptychFrame(
    imageUrl: String?,
    frameTag: String,
    caption: String?,
    modifier: Modifier = Modifier,
) {
    Column(modifier = modifier) {
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .aspectRatio(0.84f)
                .clip(RoundedCornerShape(12.dp))
                .background(ShmandelColors.SurfaceVariant)
                .border(1.dp, ShmandelColors.Outline, RoundedCornerShape(12.dp)),
        ) {
            AsyncImage(
                model = imageUrl,
                contentDescription = "Exposure $frameTag",
                contentScale = ContentScale.Crop,
                modifier = Modifier.fillMaxSize(),
            )
            Surface(
                modifier = Modifier
                    .align(Alignment.TopStart)
                    .padding(7.dp),
                shape = RoundedCornerShape(6.dp),
                color = ShmandelColors.Background.copy(alpha = 0.72f),
            ) {
                Text(
                    text = frameTag,
                    style = MaterialTheme.typography.labelSmall,
                    color = ShmandelColors.OnBackground,
                    modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp),
                )
            }
        }
        val clean = caption?.trim().orEmpty()
        if (clean.isNotEmpty()) {
            Spacer(modifier = Modifier.height(7.dp))
            Text(
                text = clean,
                style = MaterialTheme.typography.bodySmall,
                color = ShmandelColors.OnBackground,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
            )
        }
    }
}
