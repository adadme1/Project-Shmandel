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
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.shmandel.app.core.db.RelicEntity
import com.shmandel.app.core.theme.LiquidGlass
import com.shmandel.app.core.theme.RedRoomGlassCard
import com.shmandel.app.core.theme.ShmandelColors
import com.shmandel.app.core.theme.ShmandelIcons
import com.shmandel.app.core.theme.liquidClickable
import com.shmandel.app.core.update.UpdateInfo
import com.shmandel.app.feature.darkroom.DevelopingCard


@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun CodexListScreen(
    relics: List<RelicEntity>,
    syncing: Boolean,
    userName: String?,
    errorMessage: String?,
    availableUpdate: UpdateInfo? = null,
    updateDownloading: Boolean = false,
    updateProgress: Float = 0f,
    updateStatus: String? = null,
    mediaUrl: (String?) -> String?,
    fullPhotoUrl: (String?) -> String? = mediaUrl,
    onSync: () -> Unit,
    onInstallUpdate: (UpdateInfo) -> Unit = {},
    onDismissUpdate: () -> Unit = {},
    onOpenSettings: () -> Unit,
    onNewCapture: () -> Unit,
    onRespondCapture: (String) -> Unit,
    onSelectRelic: (RelicEntity) -> Unit,
) {
    val developing = relics.filter { it.status == "DEVELOPING" }
    val allCrystallized = relics.filter { it.status == "CRYSTALLIZED" }
    var filterMode by remember { mutableStateOf("all") }
    val crystallized = when (filterMode) {
        "moments" -> allCrystallized.filter { !it.isSpicy }
        "spicy" -> allCrystallized.filter { it.isSpicy }
        else -> allCrystallized
    }

    PullToRefreshBox(
        isRefreshing = syncing,
        onRefresh = onSync,
        modifier = Modifier.fillMaxSize(),
    ) {
        LazyColumn(
            modifier = Modifier.fillMaxSize(),
            contentPadding = PaddingValues(start = 18.dp, end = 18.dp, top = 18.dp, bottom = 112.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            item {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Column(modifier = Modifier.weight(1f)) {
                        Text(
                            text = "Codex",
                            style = MaterialTheme.typography.headlineLarge,
                            color = ShmandelColors.OnBackground,
                        )
                        Text(
                            text = userName?.let { "Signed in as $it" } ?: "Tap gear to set server & token",
                            style = MaterialTheme.typography.bodySmall,
                            color = ShmandelColors.OnSurfaceMuted,
                        )
                    }
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        LiquidGlass(
                            modifier = Modifier.liquidClickable(onClick = onOpenSettings),
                            shape = RoundedCornerShape(999.dp),
                            tintAlpha = 0.50f,
                        ) {
                            Text(
                                text = "Settings",
                                style = MaterialTheme.typography.labelMedium,
                                color = ShmandelColors.OnBackground,
                                modifier = Modifier.padding(horizontal = 14.dp, vertical = 10.dp),
                            )
                        }
                        LiquidGlass(
                            modifier = Modifier.liquidClickable(enabled = !syncing, onClick = onSync),
                            shape = RoundedCornerShape(999.dp),
                            tintAlpha = 0.50f,
                        ) {
                            Text(
                                text = if (syncing) "Syncing..." else "Refresh",
                                style = MaterialTheme.typography.labelMedium,
                                color = if (syncing) ShmandelColors.OnSurfaceMuted else ShmandelColors.Accent,
                                modifier = Modifier.padding(horizontal = 14.dp, vertical = 10.dp),
                            )
                        }
                    }
                }
            }

            if (availableUpdate != null) {
                item {
                    LiquidGlass(
                        modifier = Modifier.fillMaxWidth(),
                        shape = RoundedCornerShape(22.dp),
                        tintAlpha = 0.58f,
                        highlighted = true,
                    ) {
                        Column(
                            modifier = Modifier.padding(16.dp),
                            verticalArrangement = Arrangement.spacedBy(10.dp),
                        ) {
                            Text(
                                text = "Update available · ${availableUpdate.versionTag}",
                                style = MaterialTheme.typography.titleMedium,
                                color = ShmandelColors.Accent,
                            )
                            val subtitle = updateStatus ?: if (updateDownloading) {
                                "Downloading ${(updateProgress * 100).toInt()}%..."
                            } else {
                                val mb = if (availableUpdate.sizeBytes > 0L) {
                                    "%.1f MB · ".format(availableUpdate.sizeBytes / 1_048_576.0)
                                } else {
                                    ""
                                }
                                "${mb}Tap to install in place"
                            }
                            Text(
                                text = subtitle,
                                style = MaterialTheme.typography.bodySmall,
                                color = ShmandelColors.OnBackground,
                            )
                            if (updateDownloading) {
                                LinearProgressIndicator(
                                    progress = { updateProgress.coerceIn(0f, 1f) },
                                    color = ShmandelColors.Accent,
                                    trackColor = ShmandelColors.SurfaceVariant,
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .height(6.dp)
                                        .clip(RoundedCornerShape(999.dp)),
                                )
                            }
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.spacedBy(8.dp),
                            ) {
                                Box(
                                    modifier = Modifier
                                        .weight(1f)
                                        .height(42.dp)
                                        .clip(RoundedCornerShape(999.dp))
                                        .background(
                                            if (updateDownloading) {
                                                ShmandelColors.SurfaceVariant
                                            } else {
                                                ShmandelColors.Accent
                                            },
                                        )
                                        .liquidClickable(enabled = !updateDownloading) {
                                            onInstallUpdate(availableUpdate)
                                        },
                                    contentAlignment = Alignment.Center,
                                ) {
                                    Text(
                                        text = if (updateDownloading) "Downloading..." else "Update now",
                                        style = MaterialTheme.typography.labelLarge,
                                        color = if (updateDownloading) {
                                            ShmandelColors.OnSurfaceMuted
                                        } else {
                                            ShmandelColors.OnAccent
                                        },
                                    )
                                }
                                if (!updateDownloading) {
                                    LiquidGlass(
                                        modifier = Modifier
                                            .height(42.dp)
                                            .liquidClickable(onClick = onDismissUpdate),
                                        shape = RoundedCornerShape(999.dp),
                                        tintAlpha = 0.45f,
                                    ) {
                                        Box(
                                            modifier = Modifier.padding(horizontal = 16.dp, vertical = 10.dp),
                                            contentAlignment = Alignment.Center,
                                        ) {
                                            Text(
                                                text = "Later",
                                                style = MaterialTheme.typography.labelMedium,
                                                color = ShmandelColors.OnSurfaceMuted,
                                            )
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            if (errorMessage != null) {
                item {
                    LiquidGlass(
                        modifier = Modifier.fillMaxWidth(),
                        shape = RoundedCornerShape(16.dp),
                        highlighted = true,
                    ) {
                        Text(
                            text = errorMessage,
                            style = MaterialTheme.typography.bodySmall,
                            color = ShmandelColors.OnBackground,
                            maxLines = 3,
                            overflow = TextOverflow.Ellipsis,
                            modifier = Modifier.padding(12.dp),
                        )
                    }
                }
            }

            item {
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(52.dp)
                        .clip(RoundedCornerShape(999.dp))
                        .background(
                            Brush.verticalGradient(
                                listOf(ShmandelColors.Accent, ShmandelColors.Accent.copy(alpha = 0.8f)),
                            ),
                        )
                        .liquidClickable(onClick = onNewCapture),
                    contentAlignment = Alignment.Center,
                ) {
                    Row(
                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        ShmandelIcons.Camera(color = ShmandelColors.OnAccent, size = 20.dp)
                        Text(
                            text = "Snap Polaroid",
                            style = MaterialTheme.typography.labelLarge,
                            color = ShmandelColors.OnAccent,
                        )
                    }
                }
            }

            if (developing.isNotEmpty()) {
                item {
                    Text(
                        text = "DARKROOM",
                        style = MaterialTheme.typography.labelSmall,
                        color = ShmandelColors.Accent,
                    )
                }
                items(developing, key = { it.id }) { relic ->
                    DevelopingCard(
                        relic = relic,
                        onRespondCapture = onRespondCapture,
                    )
                }
            }

            item {
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(top = 4.dp),
                    verticalArrangement = Arrangement.spacedBy(10.dp),
                ) {
                    Text(
                        text = "CRYSTALLIZED (${crystallized.size})",
                        style = MaterialTheme.typography.labelSmall,
                        color = ShmandelColors.OnSurfaceMuted,
                    )
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        CodexFilterPill(
                            label = "All",
                            selected = filterMode == "all",
                            spicy = false,
                            onClick = { filterMode = "all" },
                        )
                        CodexFilterPill(
                            label = "Moments",
                            selected = filterMode == "moments",
                            spicy = false,
                            onClick = { filterMode = "moments" },
                        )
                        CodexFilterPill(
                            label = "Red Room",
                            selected = filterMode == "spicy",
                            spicy = true,
                            onClick = { filterMode = "spicy" },
                        )
                    }
                }
            }

            if (crystallized.isEmpty()) {
                item {
                    LiquidGlass(
                        modifier = Modifier.fillMaxWidth(),
                        shape = RoundedCornerShape(26.dp),
                    ) {
                        Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(24.dp),
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.spacedBy(8.dp),
                        ) {
                            Text(
                                text = when (filterMode) {
                                    "spicy" -> "No Red Room relics yet"
                                    "moments" -> "No standard moments yet"
                                    else -> "No crystallized relics yet"
                                },
                                style = MaterialTheme.typography.titleMedium,
                                color = ShmandelColors.OnBackground,
                            )
                            Text(
                                text = if (filterMode == "spicy") {
                                    "Toggle Red Room in capture to seal a velvet roll."
                                } else {
                                    "Snap a moment and wait for your partner's frame to expose both."
                                },
                                style = MaterialTheme.typography.bodySmall,
                                color = ShmandelColors.OnSurfaceMuted,
                            )
                        }
                    }
                }
            } else {
                items(crystallized, key = { it.id }) { relic ->
                    if (relic.isSpicy) {
                        RedRoomRelicCard(
                            relic = relic,
                            mediaUrl = mediaUrl,
                            onClick = { onSelectRelic(relic) },
                        )
                    } else {
                        LiquidRelicCard(
                            relic = relic,
                            mediaUrl = mediaUrl,
                            fullPhotoUrl = fullPhotoUrl,
                            onClick = { onSelectRelic(relic) },
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun CodexFilterPill(
    label: String,
    selected: Boolean,
    spicy: Boolean,
    onClick: () -> Unit,
) {
    val bgColor = when {
        selected && spicy -> ShmandelColors.SpicyAccent
        selected -> ShmandelColors.Accent
        spicy -> ShmandelColors.SpicySurface.copy(alpha = 0.7f)
        else -> ShmandelColors.Surface.copy(alpha = 0.55f)
    }
    val borderColor = when {
        selected && spicy -> ShmandelColors.SpicyAccentGlow.copy(alpha = 0.7f)
        selected -> ShmandelColors.Accent
        spicy -> ShmandelColors.SpicyOutline
        else -> Color.White.copy(alpha = 0.14f)
    }
    val textColor = when {
        selected && spicy -> ShmandelColors.SpicyOnAccent
        selected -> ShmandelColors.OnAccent
        spicy -> ShmandelColors.SpicyAccentGlow
        else -> ShmandelColors.OnSurfaceMuted
    }
    Box(
        modifier = Modifier
            .clip(RoundedCornerShape(999.dp))
            .background(bgColor)
            .border(BorderStroke(1.dp, borderColor), RoundedCornerShape(999.dp))
            .liquidClickable(onClick = onClick)
            .padding(horizontal = 14.dp, vertical = 7.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            text = label,
            style = MaterialTheme.typography.labelMedium,
            color = textColor,
        )
    }
}

@Composable
private fun RedRoomRelicCard(
    relic: RelicEntity,
    mediaUrl: (String?) -> String?,
    onClick: () -> Unit,
) {
    RedRoomGlassCard(
        modifier = Modifier
            .fillMaxWidth()
            .liquidClickable(onClick = onClick),
        shape = RoundedCornerShape(26.dp),
        tintAlpha = 0.78f,
        highlighted = true,
        vineIntensity = 0.9f,
    ) {
        Column(modifier = Modifier.padding(10.dp)) {
            RelicCardDeck(
                relicKey = relic.id,
                frame1Url = null,
                frame2Url = null,
                frame1BlurUrl = mediaUrl(relic.u1BlurThumb),
                frame2BlurUrl = mediaUrl(relic.u2BlurThumb),
                isSpicy = true,
                maxHeight = 320.dp,
                allowSwipe = false,
                interactiveReveal = false,
                frontIndex = 0,
                onFrontIndexChanged = {},
            )

            Spacer(modifier = Modifier.height(8.dp))
            Text(
                text = "Velvet Relic · Hold inside to reveal",
                style = MaterialTheme.typography.bodyMedium,
                fontStyle = FontStyle.Italic,
                color = ShmandelColors.SpicyAccentGlow.copy(alpha = 0.9f),
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp),
            )
        }
    }
}

@Composable
private fun LiquidRelicCard(
    relic: RelicEntity,
    mediaUrl: (String?) -> String?,
    fullPhotoUrl: (String?) -> String?,
    onClick: () -> Unit,
) {
    var frontIndex by remember(relic.id) { mutableIntStateOf(0) }
    val c1 = relic.u1Caption?.trim().orEmpty()
    val c2 = relic.u2Caption?.trim().orEmpty()
    val activeCaption = if (frontIndex == 0) c1 else c2

    LiquidGlass(
        modifier = Modifier
            .fillMaxWidth()
            .liquidClickable(onClick = onClick),
        shape = RoundedCornerShape(26.dp),
        tintAlpha = 0.48f,
    ) {
        Column(modifier = Modifier.padding(10.dp)) {
            RelicCardDeck(
                relicKey = relic.id,
                frame1Url = fullPhotoUrl(relic.u1Thumb) ?: mediaUrl(relic.u1Thumb),
                frame2Url = fullPhotoUrl(relic.u2Thumb) ?: mediaUrl(relic.u2Thumb),
                isSpicy = false,
                maxHeight = 360.dp,
                allowSwipe = true,
                frontIndex = frontIndex,
                onFrontIndexChanged = { frontIndex = it },
            )

            if (activeCaption.isNotEmpty()) {
                Spacer(modifier = Modifier.height(8.dp))
                Text(
                    text = activeCaption,
                    style = MaterialTheme.typography.bodyMedium,
                    color = if (frontIndex == 0) ShmandelColors.OnBackground else ShmandelColors.OnSurfaceMuted,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp),
                )
            }
        }
    }
}
