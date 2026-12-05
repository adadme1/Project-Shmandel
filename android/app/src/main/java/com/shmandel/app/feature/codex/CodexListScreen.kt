package com.shmandel.app.feature.codex

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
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
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.FloatingActionButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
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

    Scaffold(
        containerColor = ShmandelColors.Background,
        floatingActionButton = {
            FloatingActionButton(
                onClick = onNewCapture,
                containerColor = ShmandelColors.Accent,
                contentColor = ShmandelColors.OnAccent,
            ) {
                Text("Snap", modifier = Modifier.padding(horizontal = 16.dp))
            }
        },
    ) { innerPadding ->
        LazyColumn(
            modifier = Modifier
                .fillMaxSize()
                .padding(innerPadding),
            contentPadding = PaddingValues(horizontal = 16.dp, vertical = 16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            item {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text(
                        text = "Codex",
                        style = MaterialTheme.typography.headlineMedium,
                        color = ShmandelColors.OnBackground,
                    )
                    TextButton(onClick = onSync, enabled = !syncing) {
                        Text(
                            text = if (syncing) "Syncing..." else "Sync",
                            color = ShmandelColors.Accent,
                        )
                    }
                }
            }

            if (developing.isNotEmpty()) {
                items(developing, key = { it.id }) { relic ->
                    DevelopingCard(
                        relic = relic,
                        onRespondCapture = onRespondCapture,
                    )
                }
            }

            if (crystallized.isEmpty() && developing.isEmpty()) {
                item {
                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(vertical = 48.dp),
                        contentAlignment = Alignment.Center,
                    ) {
                        Text(
                            text = "No relics yet. Tap Snap to capture the first frame.",
                            style = MaterialTheme.typography.bodyMedium,
                            color = ShmandelColors.OnSurfaceMuted,
                        )
                    }
                }
            } else {
                items(crystallized, key = { it.id }) { relic ->
                    CrystallizedRelicCard(
                        relic = relic,
                        mediaUrl = mediaUrl,
                        onClick = { onSelectRelic(relic) },
                    )
                }
            }
        }
    }
}

@Composable
private fun CrystallizedRelicCard(
    relic: RelicEntity,
    mediaUrl: (String?) -> String?,
    onClick: () -> Unit,
) {
    Card(
        modifier = Modifier
            .fillMaxWidth()
            .clickable(onClick = onClick),
        shape = RoundedCornerShape(16.dp),
        colors = CardDefaults.cardColors(containerColor = ShmandelColors.Surface),
        border = BorderStroke(1.dp, ShmandelColors.Outline),
    ) {
        Column(modifier = Modifier.padding(12.dp)) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                AsyncImage(
                    model = mediaUrl(relic.u1Thumb),
                    contentDescription = "U1 thumbnail",
                    contentScale = ContentScale.Crop,
                    modifier = Modifier
                        .weight(1f)
                        .aspectRatio(1f)
                        .clip(RoundedCornerShape(10.dp))
                        .background(ShmandelColors.SurfaceVariant),
                )
                AsyncImage(
                    model = mediaUrl(relic.u2Thumb),
                    contentDescription = "U2 thumbnail",
                    contentScale = ContentScale.Crop,
                    modifier = Modifier
                        .weight(1f)
                        .aspectRatio(1f)
                        .clip(RoundedCornerShape(10.dp))
                        .background(ShmandelColors.SurfaceVariant),
                )
            }
            val captionLine = listOfNotNull(
                relic.u1Caption?.takeIf { it.isNotBlank() },
                relic.u2Caption?.takeIf { it.isNotBlank() },
            ).joinToString(" · ")
            if (captionLine.isNotBlank()) {
                Spacer(modifier = Modifier.height(8.dp))
                Text(
                    text = captionLine,
                    style = MaterialTheme.typography.bodySmall,
                    color = ShmandelColors.OnBackground,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
    }
}
