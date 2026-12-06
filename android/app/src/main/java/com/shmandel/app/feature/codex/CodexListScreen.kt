package com.shmandel.app.feature.codex

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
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
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import coil.compose.AsyncImage
import com.shmandel.app.core.db.RelicEntity
import com.shmandel.app.core.theme.LiquidGlass
import com.shmandel.app.core.theme.ShmandelColors
import com.shmandel.app.core.theme.ShmandelIcons
import com.shmandel.app.core.theme.liquidClickable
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

    Box(modifier = Modifier.fillMaxSize()) {
        LazyColumn(
            modifier = Modifier.fillMaxSize(),
            contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 18.dp, bottom = 112.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            item {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 4.dp),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text(
                        text = "Codex",
                        style = MaterialTheme.typography.headlineLarge,
                        color = ShmandelColors.OnBackground,
                    )
                    LiquidGlass(
                        modifier = Modifier.liquidClickable(enabled = !syncing, onClick = onSync),
                        shape = RoundedCornerShape(999.dp),
                        tintAlpha = 0.50f,
                    ) {
                        Text(
                            text = if (syncing) "Syncing..." else "Refresh",
                            style = MaterialTheme.typography.labelMedium,
                            color = if (syncing) ShmandelColors.OnSurfaceMuted else ShmandelColors.OnBackground,
                            modifier = Modifier.padding(horizontal = 14.dp, vertical = 8.dp),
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
                    LiquidGlass(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(top = 12.dp),
                        shape = RoundedCornerShape(26.dp),
                    ) {
                        Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(28.dp),
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.spacedBy(8.dp),
                        ) {
                            Text(
                                text = "No moments yet",
                                style = MaterialTheme.typography.titleLarge,
                                color = ShmandelColors.OnBackground,
                            )
                            Text(
                                text = "Tap the camera button to capture your first double-blind frame.",
                                style = MaterialTheme.typography.bodySmall,
                                color = ShmandelColors.OnSurfaceMuted,
                            )
                        }
                    }
                }
            } else {
                items(crystallized, key = { it.id }) { relic ->
                    LiquidRelicCard(
                        relic = relic,
                        mediaUrl = mediaUrl,
                        onClick = { onSelectRelic(relic) },
                    )
                }
            }
        }

        // Luminous Liquid Glass Camera FAB
        Box(
            modifier = Modifier
                .align(Alignment.BottomEnd)
                .padding(end = 20.dp, bottom = 96.dp)
                .size(60.dp)
                .clip(CircleShape)
                .background(
                    Brush.verticalGradient(
                        colors = listOf(
                            ShmandelColors.Accent.copy(alpha = 0.95f),
                            ShmandelColors.Accent.copy(alpha = 0.72f),
                        )
                    )
                )
                .border(
                    BorderStroke(
                        1.dp,
                        Brush.verticalGradient(
                            colors = listOf(Color.White.copy(alpha = 0.55f), Color.White.copy(alpha = 0.12f))
                        ),
                    ),
                    CircleShape,
                )
                .liquidClickable(onClick = onNewCapture),
            contentAlignment = Alignment.Center,
        ) {
            ShmandelIcons.Camera(color = ShmandelColors.OnAccent, size = 23.dp)
        }
    }
}

@Composable
private fun LiquidRelicCard(
    relic: RelicEntity,
    mediaUrl: (String?) -> String?,
    onClick: () -> Unit,
) {
    LiquidGlass(
        modifier = Modifier
            .fillMaxWidth()
            .liquidClickable(onClick = onClick),
        shape = RoundedCornerShape(26.dp),
        tintAlpha = 0.48f,
    ) {
        Column(modifier = Modifier.padding(10.dp)) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                AsyncImage(
                    model = mediaUrl(relic.u1Thumb),
                    contentDescription = "First photo",
                    contentScale = ContentScale.Crop,
                    modifier = Modifier
                        .weight(1f)
                        .aspectRatio(0.80f)
                        .clip(RoundedCornerShape(topStart = 18.dp, bottomStart = 18.dp, topEnd = 8.dp, bottomEnd = 8.dp))
                        .background(ShmandelColors.SurfaceVariant),
                )
                AsyncImage(
                    model = mediaUrl(relic.u2Thumb),
                    contentDescription = "Second photo",
                    contentScale = ContentScale.Crop,
                    modifier = Modifier
                        .weight(1f)
                        .aspectRatio(0.80f)
                        .clip(RoundedCornerShape(topStart = 8.dp, bottomStart = 8.dp, topEnd = 18.dp, bottomEnd = 18.dp))
                        .background(ShmandelColors.SurfaceVariant),
                )
            }

            val c1 = relic.u1Caption?.trim().orEmpty()
            val c2 = relic.u2Caption?.trim().orEmpty()
            if (c1.isNotEmpty() || c2.isNotEmpty()) {
                Spacer(modifier = Modifier.height(10.dp))
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 6.dp, vertical = 2.dp),
                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                ) {
                    Text(
                        text = c1,
                        style = MaterialTheme.typography.bodyMedium,
                        color = ShmandelColors.OnBackground,
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f),
                    )
                    Text(
                        text = c2,
                        style = MaterialTheme.typography.bodyMedium,
                        color = ShmandelColors.OnSurfaceMuted,
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f),
                    )
                }
            }
        }
    }
}
