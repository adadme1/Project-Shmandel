package com.shmandel.app.feature.codex

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.horizontalScroll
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
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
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
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil.compose.AsyncImage
import com.shmandel.app.core.db.RelicEntity
import com.shmandel.app.core.db.SpotEntity
import com.shmandel.app.core.network.ShmandelConfig
import com.shmandel.app.core.network.ShmandelRepository
import com.shmandel.app.core.theme.LiquidGlass
import com.shmandel.app.core.theme.RedRoomGlassCard
import com.shmandel.app.core.theme.RedRoomSilkVeilOverlay
import com.shmandel.app.core.theme.SatinPolaroidFrame
import com.shmandel.app.core.theme.SectionEyebrow
import com.shmandel.app.core.theme.ShmandelColors
import com.shmandel.app.core.theme.ShmandelIcons
import com.shmandel.app.core.theme.VelvetAccentButton
import com.shmandel.app.core.theme.VelvetGlassButton
import com.shmandel.app.core.theme.WaxSealBadge
import com.shmandel.app.core.theme.liquidClickable
import com.shmandel.app.core.update.UpdateInfo
import com.shmandel.app.feature.darkroom.DevelopingCard
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun CodexListScreen(
    relics: List<RelicEntity>,
    spots: List<SpotEntity> = emptyList(),
    syncing: Boolean,
    userName: String?,
    errorMessage: String?,
    vaultMode: String = "deck",
    onVaultModeChange: (String) -> Unit = {},
    repository: ShmandelRepository? = null,
    incomingMapQuery: String? = null,
    onConsumeIncomingMapQuery: () -> Unit = {},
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
    onAddSpotToDraft: (SpotEntity) -> Unit = {},
) {
    val developing = relics.filter { it.status == "DEVELOPING" }
    val allCrystallized = relics.filter { it.status == "CRYSTALLIZED" }
    val partnerPendingSpicyCount = developing.count { it.isSpicy && it.partnerSubmitted && !it.mySubmitted }
    val spicyCount = allCrystallized.count { it.isSpicy }

    var filterMode by remember { mutableStateOf("all") }
    var spotlightIdx by remember { mutableIntStateOf(0) }
    var spotlightHalf by remember { mutableIntStateOf(0) }

    val activeItems = when (filterMode) {
        "developing" -> developing
        "moments" -> allCrystallized.filter { !it.isSpicy }
        "spicy" -> allCrystallized.filter { it.isSpicy }
        else -> allCrystallized
    }

    val needsTokenSetup = !ShmandelConfig.hasConfiguredToken ||
        (errorMessage?.contains("401") == true || errorMessage?.contains("403") == true)

    Column(modifier = Modifier.fillMaxSize()) {
        // Editorial Masthead
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(start = 18.dp, end = 18.dp, top = 12.dp, bottom = 10.dp),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    Text(
                        text = "Shmandel",
                        style = MaterialTheme.typography.displaySmall,
                        color = ShmandelColors.OnBackground,
                    )
                    if (partnerPendingSpicyCount > 0) {
                        WaxSealBadge("Red Room", spicy = true)
                    }
                }
                Text(
                    text = userName?.let { "$it · Ours, after dark" }
                        ?: "Tap Settings to connect your private vault",
                    style = MaterialTheme.typography.bodySmall,
                    color = ShmandelColors.OnSurfaceMuted,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                LiquidGlass(
                    modifier = Modifier.liquidClickable(onClick = onOpenSettings),
                    shape = RoundedCornerShape(999.dp),
                    tintAlpha = 0.88f,
                ) {
                    Text(
                        text = "Settings",
                        style = MaterialTheme.typography.labelMedium,
                        color = ShmandelColors.ChampagneRose,
                        modifier = Modifier.padding(horizontal = 13.dp, vertical = 10.dp),
                    )
                }
                LiquidGlass(
                    modifier = Modifier.liquidClickable(enabled = !syncing, onClick = onSync),
                    shape = RoundedCornerShape(999.dp),
                    tintAlpha = 0.88f,
                ) {
                    Text(
                        text = if (syncing) "Sync..." else "Refresh",
                        style = MaterialTheme.typography.labelMedium,
                        color = if (syncing) ShmandelColors.OnSurfaceMuted else ShmandelColors.AccentGlow,
                        modifier = Modifier.padding(horizontal = 13.dp, vertical = 10.dp),
                    )
                }
            }
        }

        // View Mode Switcher: Deck | Scrapbook | Places
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 18.dp)
                .padding(bottom = 10.dp)
                .clip(RoundedCornerShape(999.dp))
                .background(ShmandelColors.Surface.copy(alpha = 0.90f))
                .border(0.9.dp, ShmandelColors.ChampagneRose.copy(alpha = 0.25f), RoundedCornerShape(999.dp))
                .padding(4.dp),
            horizontalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            listOf("deck" to "Deck", "scrapbook" to "Scrapbook", "places" to "Places").forEach { (key, title) ->
                val selected = vaultMode == key
                Box(
                    modifier = Modifier
                        .weight(1f)
                        .height(44.dp)
                        .clip(RoundedCornerShape(999.dp))
                        .then(
                            if (selected) {
                                Modifier
                                    .background(
                                        Brush.linearGradient(listOf(ShmandelColors.Accent, ShmandelColors.AccentDeep))
                                    )
                                    .border(0.9.dp, ShmandelColors.ChampagneRose.copy(alpha = 0.45f), RoundedCornerShape(999.dp))
                            } else {
                                Modifier
                            }
                        )
                        .liquidClickable { onVaultModeChange(key) },
                    contentAlignment = Alignment.Center,
                ) {
                    Text(
                        text = title,
                        style = MaterialTheme.typography.labelLarge,
                        color = if (selected) ShmandelColors.OnAccent else ShmandelColors.OnSurfaceMuted,
                    )
                }
            }
        }

        if (vaultMode == "places" && repository != null) {
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .weight(1f)
                    .padding(horizontal = 12.dp)
                    .padding(bottom = 78.dp)
                    .clip(RoundedCornerShape(24.dp))
                    .border(1.dp, ShmandelColors.ChampagneRose.copy(alpha = 0.28f), RoundedCornerShape(24.dp)),
            ) {
                CodexMapScreen(
                    repository = repository,
                    relics = relics,
                    spots = spots,
                    incomingMapQuery = incomingMapQuery,
                    onConsumeIncomingMapQuery = onConsumeIncomingMapQuery,
                    onSelectRelic = onSelectRelic,
                    onAddSpotToDraft = onAddSpotToDraft,
                )
            }
            return@Column
        }

        PullToRefreshBox(
            isRefreshing = syncing,
            onRefresh = onSync,
            modifier = Modifier
                .fillMaxWidth()
                .weight(1f),
        ) {
            LazyColumn(
                modifier = Modifier.fillMaxSize(),
                contentPadding = PaddingValues(start = 18.dp, end = 18.dp, top = 4.dp, bottom = 108.dp),
                verticalArrangement = Arrangement.spacedBy(16.dp),
            ) {
                if (needsTokenSetup) {
                    item {
                        LiquidGlass(
                            modifier = Modifier.fillMaxWidth(),
                            shape = RoundedCornerShape(24.dp),
                            highlighted = true,
                        ) {
                            Column(
                                modifier = Modifier.padding(18.dp),
                                verticalArrangement = Arrangement.spacedBy(10.dp),
                            ) {
                                WaxSealBadge("Connect Your Vault")
                                Text(
                                    text = "Paste your access token once",
                                    style = MaterialTheme.typography.titleLarge,
                                    color = ShmandelColors.OnBackground,
                                )
                                Text(
                                    text = "This public release APK does not bake private keys into the app. Tap below, hit Paste Token & Connect, and you are signed in.",
                                    style = MaterialTheme.typography.bodySmall,
                                    color = ShmandelColors.OnSurfaceMuted,
                                )
                                VelvetAccentButton(
                                    text = "Open Settings & Paste Token",
                                    onClick = onOpenSettings,
                                )
                            }
                        }
                    }
                } else if (errorMessage != null) {
                    item {
                        LiquidGlass(
                            modifier = Modifier.fillMaxWidth(),
                            shape = RoundedCornerShape(18.dp),
                            highlighted = true,
                        ) {
                            Text(
                                text = errorMessage,
                                style = MaterialTheme.typography.bodySmall,
                                color = ShmandelColors.OnBackground,
                                maxLines = 3,
                                overflow = TextOverflow.Ellipsis,
                                modifier = Modifier.padding(14.dp),
                            )
                        }
                    }
                }

                if (availableUpdate != null) {
                    item {
                        LiquidGlass(
                            modifier = Modifier.fillMaxWidth(),
                            shape = RoundedCornerShape(24.dp),
                            tintAlpha = 0.88f,
                            highlighted = true,
                        ) {
                            Column(
                                modifier = Modifier.padding(16.dp),
                                verticalArrangement = Arrangement.spacedBy(10.dp),
                            ) {
                                Text(
                                    text = "Update available · ${availableUpdate.versionTag}",
                                    style = MaterialTheme.typography.titleMedium,
                                    color = ShmandelColors.ChampagneRose,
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
                                        color = ShmandelColors.AccentGlow,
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
                                    Box(modifier = Modifier.weight(1f)) {
                                        VelvetAccentButton(
                                            text = if (updateDownloading) "Downloading..." else "Update Now",
                                            enabled = !updateDownloading,
                                            onClick = { onInstallUpdate(availableUpdate) },
                                        )
                                    }
                                    if (!updateDownloading) {
                                        VelvetGlassButton(
                                            text = "Later",
                                            textColor = ShmandelColors.OnSurfaceMuted,
                                            onClick = onDismissUpdate,
                                        )
                                    }
                                }
                            }
                        }
                    }
                }

                // Summary Ribbon
                item {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(999.dp))
                            .background(ShmandelColors.Surface.copy(alpha = 0.88f))
                            .border(0.8.dp, ShmandelColors.ChampagneRose.copy(alpha = 0.24f), RoundedCornerShape(999.dp))
                            .padding(horizontal = 14.dp, vertical = 9.dp),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(8.dp),
                            modifier = Modifier.weight(1f),
                        ) {
                            ShmandelIcons.Heart(color = ShmandelColors.AccentGlow, size = 13.dp)
                            Text(
                                text = "${allCrystallized.size} keepsakes · $spicyCount after dark · ${spots.size} spots",
                                style = MaterialTheme.typography.bodySmall,
                                color = ShmandelColors.ChampagneRose,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                        }
                        Box(
                            modifier = Modifier
                                .clip(RoundedCornerShape(999.dp))
                                .background(ShmandelColors.Accent)
                                .liquidClickable(onClick = onNewCapture)
                                .padding(horizontal = 12.dp, vertical = 6.dp),
                        ) {
                            Text(
                                text = "Snap",
                                style = MaterialTheme.typography.labelMedium,
                                color = ShmandelColors.OnAccent,
                            )
                        }
                    }
                }

                if (developing.isNotEmpty() && filterMode != "developing") {
                    item {
                        SectionEyebrow("Sealed Darkroom (${developing.size})")
                    }
                    items(developing, key = { it.id }) { relic ->
                        DevelopingCard(
                            relic = relic,
                            onRespondCapture = onRespondCapture,
                        )
                    }
                }

                // Filter Strip
                item {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .horizontalScroll(rememberScrollState()),
                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        CodexFilterPill("All", filterMode == "all", spicy = false) {
                            filterMode = "all"
                            spotlightIdx = 0
                            spotlightHalf = 0
                        }
                        CodexFilterPill("Waiting", filterMode == "developing", spicy = false) {
                            filterMode = "developing"
                            spotlightIdx = 0
                            spotlightHalf = 0
                        }
                        CodexFilterPill("Candlelight", filterMode == "moments", spicy = false) {
                            filterMode = "moments"
                            spotlightIdx = 0
                            spotlightHalf = 0
                        }
                        CodexFilterPill("After Dark", filterMode == "spicy", spicy = true) {
                            filterMode = "spicy"
                            spotlightIdx = 0
                            spotlightHalf = 0
                        }
                    }
                }

                if (activeItems.isEmpty()) {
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
                                verticalArrangement = Arrangement.spacedBy(10.dp),
                            ) {
                                ShmandelIcons.Heart(
                                    color = if (filterMode == "spicy") ShmandelColors.SpicyAccentGlow else ShmandelColors.ChampagneRose,
                                    size = 30.dp,
                                )
                                Text(
                                    text = when (filterMode) {
                                        "spicy" -> "No after-dark secrets yet"
                                        "developing" -> "No sealed frames waiting"
                                        else -> "Your vault awaits its first secret"
                                    },
                                    style = MaterialTheme.typography.titleLarge,
                                    color = ShmandelColors.OnBackground,
                                )
                                Text(
                                    text = "Capture a keepsake and invite your partner to expose both halves.",
                                    style = MaterialTheme.typography.bodySmall,
                                    color = ShmandelColors.OnSurfaceMuted,
                                )
                                VelvetAccentButton(
                                    text = "Capture Keepsake",
                                    onClick = onNewCapture,
                                )
                            }
                        }
                    }
                } else if (filterMode == "developing") {
                    items(activeItems, key = { it.id }) { relic ->
                        DevelopingCard(
                            relic = relic,
                            onRespondCapture = onRespondCapture,
                        )
                    }
                } else if (vaultMode == "deck") {
                    val safeIdx = spotlightIdx.coerceIn(0, activeItems.lastIndex)
                    val featured = activeItems[safeIdx]
                    item(key = "spotlight-header") {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            SectionEyebrow(
                                text = "Keepsake ${safeIdx + 1} of ${activeItems.size}",
                                tint = if (featured.isSpicy) ShmandelColors.SpicyAccentGlow else ShmandelColors.ChampagneRose,
                            )
                            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                DeckCircleNavButton("‹") {
                                    spotlightHalf = 0
                                    spotlightIdx = (safeIdx - 1 + activeItems.size) % activeItems.size
                                }
                                DeckCircleNavButton("›") {
                                    spotlightHalf = 0
                                    spotlightIdx = (safeIdx + 1) % activeItems.size
                                }
                            }
                        }
                    }

                    item(key = "spotlight-${featured.id}") {
                        SpotlightHeroCard(
                            relic = featured,
                            frontIndex = spotlightHalf,
                            onFrontIndexChanged = { spotlightHalf = it },
                            mediaUrl = mediaUrl,
                            fullPhotoUrl = fullPhotoUrl,
                            onFetchAudio = repository?.let { repo -> { fn -> repo.fetchAudioToCache(fn) } },
                            onOpenDetail = { onSelectRelic(featured) },
                        )
                    }

                    if (activeItems.size > 1) {
                        item(key = "thumb-strip") {
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .horizontalScroll(rememberScrollState()),
                                horizontalArrangement = Arrangement.spacedBy(10.dp),
                            ) {
                                activeItems.forEachIndexed { idx, item ->
                                    val active = idx == safeIdx
                                    Box(
                                        modifier = Modifier
                                            .size(width = 62.dp, height = 74.dp)
                                            .clip(RoundedCornerShape(13.dp))
                                            .background(if (item.isSpicy) ShmandelColors.SpicySurfaceElevated else ShmandelColors.SatinPaper)
                                            .border(
                                                width = if (active) 2.dp else 0.8.dp,
                                                color = if (active) ShmandelColors.AccentGlow else ShmandelColors.ChampagneRose.copy(alpha = 0.35f),
                                                shape = RoundedCornerShape(13.dp),
                                            )
                                            .liquidClickable {
                                                spotlightHalf = 0
                                                spotlightIdx = idx
                                            }
                                            .padding(3.dp),
                                    ) {
                                        val thumb = if (item.isSpicy) mediaUrl(item.u1BlurThumb) else mediaUrl(item.u1Thumb)
                                        AsyncImage(
                                            model = thumb,
                                            contentDescription = "Keepsake ${idx + 1}",
                                            contentScale = ContentScale.Crop,
                                            modifier = Modifier
                                                .fillMaxSize()
                                                .clip(RoundedCornerShape(10.dp))
                                                .then(if (item.isSpicy) Modifier.blur(8.dp) else Modifier),
                                        )
                                        if (item.isSpicy) {
                                            Box(
                                                modifier = Modifier
                                                    .fillMaxSize()
                                                    .clip(RoundedCornerShape(10.dp))
                                                    .background(ShmandelColors.SpicySurface.copy(alpha = 0.45f)),
                                                contentAlignment = Alignment.Center,
                                            ) {
                                                ShmandelIcons.Flame(color = ShmandelColors.SpicyAccentGlow, size = 16.dp)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                } else {
                    val pairs = activeItems.chunked(2)
                    item {
                        SectionEyebrow("Velvet Scrapbook · ${activeItems.size}")
                    }
                    items(pairs, key = { row -> row.joinToString("-") { it.id } }) { pair ->
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.spacedBy(12.dp),
                        ) {
                            pair.forEachIndexed { colIdx, relic ->
                                ScrapbookTile(
                                    relic = relic,
                                    tiltDeg = if (colIdx == 0) -1.2f else 1.2f,
                                    mediaUrl = mediaUrl,
                                    onSelect = { onSelectRelic(relic) },
                                    modifier = Modifier.weight(1f),
                                )
                            }
                            if (pair.size == 1) {
                                Spacer(modifier = Modifier.weight(1f))
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun DeckCircleNavButton(symbol: String, onClick: () -> Unit) {
    Box(
        modifier = Modifier
            .size(44.dp)
            .clip(CircleShape)
            .background(ShmandelColors.SurfaceElevated.copy(alpha = 0.90f))
            .border(0.9.dp, ShmandelColors.ChampagneRose.copy(alpha = 0.35f), CircleShape)
            .liquidClickable(onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            text = symbol,
            fontSize = 18.sp,
            fontWeight = FontWeight.SemiBold,
            color = ShmandelColors.ChampagneRose,
        )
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
        else -> ShmandelColors.Surface.copy(alpha = 0.85f)
    }
    val borderColor = when {
        selected -> ShmandelColors.ChampagneRose.copy(alpha = 0.65f)
        spicy -> ShmandelColors.SpicyOutline
        else -> ShmandelColors.Outline.copy(alpha = 0.65f)
    }
    val textColor = when {
        selected -> ShmandelColors.OnAccent
        spicy -> ShmandelColors.SpicyTextMuted
        else -> ShmandelColors.OnSurfaceMuted
    }
    Box(
        modifier = Modifier
            .height(40.dp)
            .clip(RoundedCornerShape(999.dp))
            .background(bgColor)
            .border(BorderStroke(0.9.dp, borderColor), RoundedCornerShape(999.dp))
            .liquidClickable(onClick = onClick)
            .padding(horizontal = 14.dp),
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
private fun SpotlightHeroCard(
    relic: RelicEntity,
    frontIndex: Int,
    onFrontIndexChanged: (Int) -> Unit,
    mediaUrl: (String?) -> String?,
    fullPhotoUrl: (String?) -> String?,
    onFetchAudio: (suspend (String) -> java.io.File?)? = null,
    onOpenDetail: () -> Unit,
) {
    val dateLabel = remember(relic.id, relic.crystallizedAtEpochMs, relic.expiresAtEpochMs) {
        val ms = relic.crystallizedAtEpochMs ?: relic.expiresAtEpochMs
        if (ms > 0L) SimpleDateFormat("dd MMM", Locale.US).format(Date(ms)).uppercase(Locale.US) else null
    }
    val body: @Composable () -> Unit = {
        Column(
            modifier = Modifier.padding(14.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            if (relic.isSpicy) {
                RelicCardDeck(
                    relicKey = relic.id,
                    frame1Url = null,
                    frame2Url = null,
                    frame1BlurUrl = mediaUrl(relic.u1BlurThumb),
                    frame2BlurUrl = mediaUrl(relic.u2BlurThumb),
                    isSpicy = true,
                    caption1 = relic.u1Caption,
                    caption2 = relic.u2Caption,
                    audio1Filename = relic.u1Audio,
                    audio1DurationMs = relic.u1AudioDurationMs,
                    audio2Filename = relic.u2Audio,
                    audio2DurationMs = relic.u2AudioDurationMs,
                    onFetchAudio = onFetchAudio,
                    dateText = dateLabel,
                    maxHeight = 360.dp,
                    allowSwipe = false,
                    interactiveReveal = false,
                    frontIndex = 0,
                    onFrontIndexChanged = {},
                )
            } else {
                RelicCardDeck(
                    relicKey = relic.id,
                    frame1Url = fullPhotoUrl(relic.u1Thumb) ?: mediaUrl(relic.u1Thumb),
                    frame2Url = fullPhotoUrl(relic.u2Thumb) ?: mediaUrl(relic.u2Thumb),
                    isSpicy = false,
                    caption1 = relic.u1Caption,
                    caption2 = relic.u2Caption,
                    audio1Filename = relic.u1Audio,
                    audio1DurationMs = relic.u1AudioDurationMs,
                    audio2Filename = relic.u2Audio,
                    audio2DurationMs = relic.u2AudioDurationMs,
                    onFetchAudio = onFetchAudio,
                    dateText = dateLabel,
                    maxHeight = 380.dp,
                    allowSwipe = true,
                    frontIndex = frontIndex,
                    onFrontIndexChanged = onFrontIndexChanged,
                )
            }

            VelvetGlassButton(
                text = if (relic.isSpicy) "Open Salon · Hold to unveil" else "Inspect Diptych & Notes",
                textColor = ShmandelColors.ChampagneRose,
                onClick = onOpenDetail,
                modifier = Modifier.fillMaxWidth(),
            )
        }
    }

    if (relic.isSpicy) {
        RedRoomGlassCard(
            modifier = Modifier
                .fillMaxWidth()
                .liquidClickable(onClick = onOpenDetail),
            shape = RoundedCornerShape(26.dp),
            tintAlpha = 0.86f,
            highlighted = true,
            vineIntensity = 0.82f,
        ) {
            body()
        }
    } else {
        LiquidGlass(
            modifier = Modifier
                .fillMaxWidth()
                .liquidClickable(onClick = onOpenDetail),
            shape = RoundedCornerShape(26.dp),
            tintAlpha = 0.86f,
        ) {
            body()
        }
    }
}

@Composable
private fun ScrapbookTile(
    relic: RelicEntity,
    tiltDeg: Float,
    mediaUrl: (String?) -> String?,
    onSelect: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val dateLabel = remember(relic.id, relic.crystallizedAtEpochMs, relic.expiresAtEpochMs) {
        val ms = relic.crystallizedAtEpochMs ?: relic.expiresAtEpochMs
        if (ms > 0L) SimpleDateFormat("dd MMM", Locale.US).format(Date(ms)).uppercase(Locale.US) else null
    }
    Box(
        modifier = modifier
            .graphicsLayer { rotationZ = tiltDeg }
            .liquidClickable(onClick = onSelect),
    ) {
        SatinPolaroidFrame(
            caption = if (relic.isSpicy) null else relic.u1Caption,
            dateText = dateLabel,
            badgeText = if (relic.isSpicy) "Red Room" else null,
            isSpicy = relic.isSpicy,
        ) {
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(155.dp),
            ) {
                if (relic.isSpicy) {
                    AsyncImage(
                        model = mediaUrl(relic.u1BlurThumb),
                        contentDescription = "Red Room preview",
                        contentScale = ContentScale.Crop,
                        modifier = Modifier
                            .fillMaxSize()
                            .blur(10.dp),
                    )
                    RedRoomSilkVeilOverlay(subtitle = "", compact = true)
                } else {
                    AsyncImage(
                        model = mediaUrl(relic.u1Thumb),
                        contentDescription = "Keepsake preview",
                        contentScale = ContentScale.Crop,
                        modifier = Modifier.fillMaxSize(),
                    )
                }
            }
        }
    }
}
