package com.shmandel.app.feature.forge

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.FilterChip
import androidx.compose.material3.FilterChipDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.shmandel.app.core.network.DraftDto
import com.shmandel.app.core.network.ShmandelRepository
import com.shmandel.app.core.network.SpotDto
import com.shmandel.app.core.theme.ShmandelColors
import com.shmandel.app.core.theme.ShmandelIcons
import kotlinx.coroutines.launch
import kotlin.math.abs
import kotlin.math.roundToInt

@Composable
fun ResolverScreen(
    repository: ShmandelRepository,
    preselectedSpotId: String? = null,
    onClearPreselected: () -> Unit = {},
    onQuestMatched: () -> Unit,
) {
    val scope = rememberCoroutineScope()
    var draft by remember { mutableStateOf<DraftDto?>(null) }
    var candidates by remember { mutableStateOf<List<SpotDto>>(emptyList()) }
    var cardIndex by remember { mutableIntStateOf(0) }
    var fogOfWar by remember { mutableStateOf(false) }
    var showFilters by remember { mutableStateOf(false) }
    var maxBudget by remember { mutableIntStateOf(4) }
    var environment by remember { mutableStateOf<String?>(null) }
    var maxRadiusKm by remember { mutableIntStateOf(25) }
    var busy by remember { mutableStateOf(false) }
    var statusMessage by remember { mutableStateOf<String?>(null) }
    var votedCount by remember { mutableIntStateOf(0) }

    LaunchedEffect(Unit) {
        busy = true
        runCatching { repository.getActiveDraft() }
            .onSuccess { existing ->
                draft = existing
                candidates = existing?.candidates.orEmpty()
                cardIndex = 0
            }
        busy = false
    }

    LaunchedEffect(preselectedSpotId, draft?.id) {
        if (preselectedSpotId != null) {
            val active = draft ?: runCatching { repository.startDraft(fogOfWar) }.getOrNull()?.also {
                draft = it
                candidates = it.candidates
            }
            if (active != null) {
                runCatching { repository.voteSpot(active.id, preselectedSpotId, "YES") }
                    .onSuccess {
                        votedCount++
                        statusMessage = "Spot added to your draft"
                    }
            }
            onClearPreselected()
        }
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(ShmandelColors.Background)
            .verticalScroll(rememberScrollState())
            .padding(start = 16.dp, end = 16.dp, top = 20.dp, bottom = 104.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        // Editorial Masthead
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.Bottom,
        ) {
            Column {
                Text(
                    text = "Forge",
                    style = MaterialTheme.typography.headlineLarge,
                    color = ShmandelColors.OnBackground,
                )
                Spacer(modifier = Modifier.height(2.dp))
                Text(
                    text = if (draft != null) "Double-blind draft" else "Plan your next outing",
                    style = MaterialTheme.typography.bodySmall,
                    color = ShmandelColors.OnSurfaceMuted,
                )
            }
            if (draft != null) {
                Surface(
                    onClick = { showFilters = !showFilters },
                    shape = RoundedCornerShape(999.dp),
                    color = if (showFilters) ShmandelColors.SurfaceElevated else ShmandelColors.Surface,
                    border = BorderStroke(
                        1.dp,
                        if (showFilters) ShmandelColors.Accent else ShmandelColors.Outline,
                    ),
                ) {
                    Row(
                        modifier = Modifier.padding(horizontal = 13.dp, vertical = 8.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(7.dp),
                    ) {
                        ShmandelIcons.Sliders(
                            color = if (showFilters) ShmandelColors.Accent else ShmandelColors.OnBackground,
                            size = 14.dp,
                        )
                        Text(
                            text = if (showFilters) "Done" else "Filters",
                            style = MaterialTheme.typography.labelMedium,
                            color = if (showFilters) ShmandelColors.Accent else ShmandelColors.OnBackground,
                        )
                    }
                }
            }
        }

        val currentDraft = draft
        if (currentDraft == null) {
            Surface(
                modifier = Modifier.fillMaxWidth(),
                shape = RoundedCornerShape(24.dp),
                color = ShmandelColors.Surface,
                border = BorderStroke(1.dp, ShmandelColors.Outline),
            ) {
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .background(
                            Brush.radialGradient(
                                colors = listOf(ShmandelColors.Accent.copy(alpha = 0.14f), Color.Transparent),
                                center = Offset(500f, 80f),
                                radius = 560f,
                            )
                        )
                ) {
                    Column(
                        modifier = Modifier.padding(22.dp),
                        verticalArrangement = Arrangement.spacedBy(16.dp),
                    ) {
                        Text(
                            text = "Double-Blind Resolver",
                            style = MaterialTheme.typography.headlineSmall,
                            color = ShmandelColors.OnBackground,
                        )
                        Text(
                            text = "Swipe spots independently. Neither of you sees the other's picks or filters until you both lock in.",
                            style = MaterialTheme.typography.bodyMedium,
                            color = ShmandelColors.OnSurfaceMuted,
                        )
                        Surface(
                            shape = RoundedCornerShape(14.dp),
                            color = ShmandelColors.SurfaceVariant,
                            border = BorderStroke(1.dp, ShmandelColors.Outline),
                        ) {
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(horizontal = 14.dp, vertical = 10.dp),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                Column(modifier = Modifier.weight(1f)) {
                                    Text(
                                        text = "Fog of War",
                                        style = MaterialTheme.typography.titleSmall,
                                        color = ShmandelColors.OnBackground,
                                    )
                                    Text(
                                        text = "Keep future quest steps hidden until check-in",
                                        style = MaterialTheme.typography.bodySmall,
                                        color = ShmandelColors.OnSurfaceMuted,
                                    )
                                }
                                Switch(
                                    checked = fogOfWar,
                                    onCheckedChange = { fogOfWar = it },
                                    colors = SwitchDefaults.colors(
                                        checkedThumbColor = ShmandelColors.OnAccent,
                                        checkedTrackColor = ShmandelColors.Accent,
                                    ),
                                )
                            }
                        }
                        Button(
                            onClick = {
                                scope.launch {
                                    busy = true
                                    statusMessage = null
                                    runCatching { repository.startDraft(fogOfWar) }
                                        .onSuccess {
                                            draft = it
                                            candidates = it.candidates
                                            cardIndex = 0
                                            votedCount = 0
                                        }
                                        .onFailure { statusMessage = it.message ?: "Failed to start draft" }
                                    busy = false
                                }
                            },
                            enabled = !busy,
                            shape = RoundedCornerShape(14.dp),
                            modifier = Modifier
                                .fillMaxWidth()
                                .height(52.dp),
                            colors = ButtonDefaults.buttonColors(
                                containerColor = ShmandelColors.Accent,
                                contentColor = ShmandelColors.OnAccent,
                            ),
                        ) {
                            Text(
                                text = if (busy) "Starting draft..." else "Start new draft",
                                style = MaterialTheme.typography.labelLarge,
                            )
                        }
                    }
                }
            }
            return@Column
        }

        // Partner locked status strip
        if (currentDraft.partnerLocked && !currentDraft.myLocked) {
            Surface(
                modifier = Modifier.fillMaxWidth(),
                shape = RoundedCornerShape(14.dp),
                color = ShmandelColors.Accent.copy(alpha = 0.12f),
                border = BorderStroke(1.dp, ShmandelColors.Accent.copy(alpha = 0.45f)),
            ) {
                Row(
                    modifier = Modifier.padding(horizontal = 14.dp, vertical = 11.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                ) {
                    Box(
                        modifier = Modifier
                            .size(8.dp)
                            .clip(CircleShape)
                            .background(ShmandelColors.Accent),
                    )
                    Text(
                        text = "Partner locked in. Finish swiping and lock in to reveal the match.",
                        style = MaterialTheme.typography.bodySmall,
                        color = ShmandelColors.OnBackground,
                    )
                }
            }
        }

        statusMessage?.let { msg ->
            Text(
                text = msg,
                style = MaterialTheme.typography.bodySmall,
                color = ShmandelColors.Accent,
            )
        }

        if (showFilters) {
            Surface(
                modifier = Modifier.fillMaxWidth(),
                shape = RoundedCornerShape(20.dp),
                color = ShmandelColors.Surface,
                border = BorderStroke(1.dp, ShmandelColors.Outline),
            ) {
                Column(
                    modifier = Modifier.padding(16.dp),
                    verticalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    Text("Max budget", style = MaterialTheme.typography.titleSmall, color = ShmandelColors.OnBackground)
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        (1..4).forEach { b ->
                            FilterChip(
                                selected = maxBudget == b,
                                onClick = { maxBudget = b },
                                label = { Text("$".repeat(b)) },
                                colors = FilterChipDefaults.filterChipColors(
                                    selectedContainerColor = ShmandelColors.Accent,
                                    selectedLabelColor = ShmandelColors.OnAccent,
                                ),
                            )
                        }
                    }
                    Text("Environment", style = MaterialTheme.typography.titleSmall, color = ShmandelColors.OnBackground)
                    Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        listOf(null to "Any", "INDOOR" to "Indoor", "OUTDOOR" to "Outdoor", "HYBRID" to "Hybrid").forEach { (envVal, label) ->
                            FilterChip(
                                selected = environment == envVal,
                                onClick = { environment = envVal },
                                label = { Text(label) },
                                colors = FilterChipDefaults.filterChipColors(
                                    selectedContainerColor = ShmandelColors.Accent,
                                    selectedLabelColor = ShmandelColors.OnAccent,
                                ),
                            )
                        }
                    }
                    Button(
                        onClick = {
                            scope.launch {
                                busy = true
                                val originLat = candidates.firstOrNull()?.lat ?: 37.7749
                                val originLng = candidates.firstOrNull()?.lng ?: -122.4194
                                runCatching {
                                    repository.updateDraftFilters(
                                        draftId = currentDraft.id,
                                        maxBudget = maxBudget,
                                        maxRadiusKm = maxRadiusKm.toDouble(),
                                        originLat = originLat,
                                        originLng = originLng,
                                        environment = environment,
                                        vibe = null,
                                    )
                                }.onSuccess { filtered ->
                                    candidates = filtered
                                    cardIndex = 0
                                    showFilters = false
                                    statusMessage = "${filtered.size} spots match your filters"
                                }.onFailure {
                                    statusMessage = it.message ?: "Filter update failed"
                                }
                                busy = false
                            }
                        },
                        enabled = !busy,
                        shape = RoundedCornerShape(12.dp),
                        colors = ButtonDefaults.buttonColors(
                            containerColor = ShmandelColors.Accent,
                            contentColor = ShmandelColors.OnAccent,
                        ),
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        Text("Apply filters")
                    }
                }
            }
        }

        val currentSpot = candidates.getOrNull(cardIndex)
        val nextSpot = candidates.getOrNull(cardIndex + 1)

        if (currentSpot != null) {
            var dragX by remember(currentSpot.id) { mutableFloatStateOf(0f) }

            fun castVote(vote: String) {
                scope.launch {
                    busy = true
                    runCatching { repository.voteSpot(currentDraft.id, currentSpot.id, vote) }
                        .onSuccess {
                            votedCount++
                            cardIndex++
                            statusMessage = null
                        }
                        .onFailure { statusMessage = it.message ?: "Vote failed" }
                    busy = false
                }
            }

            // Stacked Card Deck
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(352.dp),
                contentAlignment = Alignment.TopCenter,
            ) {
                // Background peek card for deck depth
                if (nextSpot != null) {
                    Surface(
                        modifier = Modifier
                            .fillMaxWidth(0.92f)
                            .height(332.dp)
                            .offset(y = 16.dp),
                        shape = RoundedCornerShape(24.dp),
                        color = ShmandelColors.SurfaceVariant.copy(alpha = 0.55f),
                        border = BorderStroke(1.dp, ShmandelColors.Outline.copy(alpha = 0.7f)),
                    ) {}
                }

                // Active interactive card
                val swipeProgress = (dragX / 160f).coerceIn(-1f, 1f)
                Surface(
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(338.dp)
                        .offset { IntOffset(dragX.roundToInt(), 0) }
                        .graphicsLayer {
                            rotationZ = (dragX / 36f).coerceIn(-10f, 10f)
                        }
                        .pointerInput(currentSpot.id) {
                            detectHorizontalDragGestures(
                                onDragEnd = {
                                    when {
                                        dragX > 140f -> castVote("YES")
                                        dragX < -140f -> castVote("NO")
                                    }
                                    dragX = 0f
                                },
                                onDragCancel = { dragX = 0f },
                                onHorizontalDrag = { _, amount -> dragX += amount },
                            )
                        },
                    shape = RoundedCornerShape(24.dp),
                    color = ShmandelColors.Surface,
                    border = BorderStroke(
                        width = 1.dp,
                        color = if (abs(swipeProgress) > 0.25f) {
                            ShmandelColors.Accent.copy(alpha = 0.65f)
                        } else {
                            ShmandelColors.Outline
                        },
                    ),
                ) {
                    Column(
                        modifier = Modifier.fillMaxSize(),
                        verticalArrangement = Arrangement.SpaceBetween,
                    ) {
                        // Top atmospheric compass/topo visual header
                        Box(
                            modifier = Modifier
                                .fillMaxWidth()
                                .height(148.dp)
                                .background(
                                    Brush.verticalGradient(
                                        colors = listOf(
                                            ShmandelColors.SurfaceElevated,
                                            ShmandelColors.Surface,
                                        )
                                    )
                                ),
                        ) {
                            val accent = ShmandelColors.Accent
                            val outline = ShmandelColors.Outline
                            Canvas(modifier = Modifier.fillMaxSize()) {
                                val cx = size.width * 0.78f
                                val cy = size.height * 0.42f
                                drawCircle(accent.copy(alpha = 0.12f), radius = 84.dp.toPx(), center = Offset(cx, cy))
                                drawCircle(outline, radius = 64.dp.toPx(), center = Offset(cx, cy), style = Stroke(1.dp.toPx()))
                                drawCircle(accent.copy(alpha = 0.35f), radius = 38.dp.toPx(), center = Offset(cx, cy), style = Stroke(1.2.dp.toPx()))
                                drawCircle(accent, radius = 4.dp.toPx(), center = Offset(cx, cy))
                                // Subtle coordinate crosshair
                                drawLine(outline, Offset(cx - 82.dp.toPx(), cy), Offset(cx + 82.dp.toPx(), cy), 1f)
                                drawLine(outline, Offset(cx, cy - 58.dp.toPx()), Offset(cx, cy + 58.dp.toPx()), 1f)
                            }

                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(16.dp),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                Surface(
                                    shape = RoundedCornerShape(999.dp),
                                    color = ShmandelColors.Background.copy(alpha = 0.7f),
                                    border = BorderStroke(1.dp, ShmandelColors.Outline),
                                ) {
                                    Text(
                                        text = currentSpot.category.replaceFirstChar { it.uppercase() },
                                        style = MaterialTheme.typography.labelMedium,
                                        color = ShmandelColors.Accent,
                                        modifier = Modifier.padding(horizontal = 12.dp, vertical = 5.dp),
                                    )
                                }
                                Text(
                                    text = "${cardIndex + 1} / ${candidates.size}",
                                    style = MaterialTheme.typography.labelSmall,
                                    color = ShmandelColors.OnSurfaceMuted,
                                )
                            }

                            Text(
                                text = "%.4f, %.4f".format(currentSpot.lat, currentSpot.lng),
                                style = MaterialTheme.typography.labelSmall,
                                color = ShmandelColors.OnSurfaceMuted,
                                modifier = Modifier
                                    .align(Alignment.BottomStart)
                                    .padding(horizontal = 18.dp, vertical = 12.dp),
                            )

                            // Live swipe stamp overlay
                            if (abs(swipeProgress) > 0.25f) {
                                Surface(
                                    modifier = Modifier
                                        .align(Alignment.Center)
                                        .padding(8.dp),
                                    shape = RoundedCornerShape(10.dp),
                                    color = ShmandelColors.Background.copy(alpha = 0.88f),
                                    border = BorderStroke(1.5.dp, ShmandelColors.Accent),
                                ) {
                                    Text(
                                        text = if (swipeProgress > 0) "YES" else "PASS",
                                        style = MaterialTheme.typography.titleMedium,
                                        color = ShmandelColors.Accent,
                                        modifier = Modifier.padding(horizontal = 16.dp, vertical = 6.dp),
                                    )
                                }
                            }
                        }

                        // Card Details
                        Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(horizontal = 20.dp, vertical = 18.dp),
                            verticalArrangement = Arrangement.spacedBy(14.dp),
                        ) {
                            Text(
                                text = currentSpot.title,
                                style = MaterialTheme.typography.headlineMedium,
                                color = ShmandelColors.OnBackground,
                            )

                            // Structured metadata tags (no middle-dot strings)
                            Row(
                                horizontalArrangement = Arrangement.spacedBy(8.dp),
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                MetaPill(text = currentSpot.environment.lowercase().replaceFirstChar { it.uppercase() })
                                MetaPill(text = currentSpot.vibe.replaceFirstChar { it.uppercase() })
                                BudgetPill(level = currentSpot.budget)
                            }

                            Text(
                                text = "Swipe right for yes, left to pass, or tap below",
                                style = MaterialTheme.typography.bodySmall,
                                color = ShmandelColors.OnSurfaceMuted,
                            )
                        }
                    }
                }
            }

            // Tactile Vote Controls
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(vertical = 4.dp),
                horizontalArrangement = Arrangement.spacedBy(14.dp, Alignment.CenterHorizontally),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                VoteCircleButton(
                    symbol = "✕",
                    label = "Pass",
                    containerColor = ShmandelColors.Surface,
                    contentColor = ShmandelColors.OnSurfaceMuted,
                    borderColor = ShmandelColors.Outline,
                    sizeDp = 58,
                    enabled = !busy,
                    onClick = { castVote("NO") },
                )
                VoteCircleButton(
                    symbol = "★",
                    label = "Super",
                    containerColor = ShmandelColors.Accent,
                    contentColor = ShmandelColors.OnAccent,
                    borderColor = ShmandelColors.Accent,
                    sizeDp = 68,
                    enabled = !busy,
                    onClick = { castVote("SUPER") },
                )
                VoteCircleButton(
                    symbol = "✓",
                    label = "Yes",
                    containerColor = ShmandelColors.SurfaceElevated,
                    contentColor = ShmandelColors.OnBackground,
                    borderColor = ShmandelColors.Outline,
                    sizeDp = 58,
                    enabled = !busy,
                    onClick = { castVote("YES") },
                )
            }
        } else {
            Surface(
                modifier = Modifier.fillMaxWidth(),
                shape = RoundedCornerShape(22.dp),
                color = ShmandelColors.Surface,
                border = BorderStroke(1.dp, ShmandelColors.Outline),
            ) {
                Column(
                    modifier = Modifier.padding(28.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    Text(
                        text = if (candidates.isEmpty()) "No spots available" else "Deck complete",
                        style = MaterialTheme.typography.titleLarge,
                        color = ShmandelColors.OnBackground,
                    )
                    Text(
                        text = if (candidates.isEmpty()) {
                            "Adjust your filters or add spots from the map."
                        } else {
                            "Reviewed all ${candidates.size} spots ($votedCount voted). Lock in when ready."
                        },
                        style = MaterialTheme.typography.bodySmall,
                        color = ShmandelColors.OnSurfaceMuted,
                    )
                }
            }
        }

        Spacer(modifier = Modifier.height(4.dp))

        // Lock-In CTA
        Button(
            onClick = {
                scope.launch {
                    busy = true
                    runCatching { repository.lockDraft(currentDraft.id) }
                        .onSuccess { res ->
                            when (res.status) {
                                "MATCHED" -> {
                                    draft = null
                                    statusMessage = "Quest matched"
                                    onQuestMatched()
                                }
                                "LOCKED_ONE" -> {
                                    draft = currentDraft.copy(status = "LOCKED_ONE", myLocked = true)
                                    statusMessage = "Locked in — waiting for partner"
                                }
                                else -> {
                                    draft = null
                                    statusMessage = "No mutual match — draft cancelled"
                                }
                            }
                        }
                        .onFailure { statusMessage = it.message ?: "Lock failed" }
                    busy = false
                }
            },
            enabled = !busy && !currentDraft.myLocked,
            shape = RoundedCornerShape(16.dp),
            modifier = Modifier
                .fillMaxWidth()
                .height(52.dp),
            colors = ButtonDefaults.buttonColors(
                containerColor = ShmandelColors.Accent,
                contentColor = ShmandelColors.OnAccent,
                disabledContainerColor = ShmandelColors.SurfaceVariant,
                disabledContentColor = ShmandelColors.OnSurfaceMuted,
            ),
        ) {
            Text(
                text = when {
                    currentDraft.myLocked -> "Waiting for partner to lock in..."
                    busy -> "Locking votes..."
                    else -> "Lock in votes"
                },
                style = MaterialTheme.typography.labelLarge,
            )
        }
    }
}

@Composable
private fun MetaPill(text: String) {
    Surface(
        shape = RoundedCornerShape(8.dp),
        color = ShmandelColors.SurfaceVariant,
        border = BorderStroke(1.dp, ShmandelColors.Outline),
    ) {
        Text(
            text = text,
            style = MaterialTheme.typography.labelMedium,
            color = ShmandelColors.OnBackground,
            modifier = Modifier.padding(horizontal = 10.dp, vertical = 5.dp),
        )
    }
}

@Composable
private fun BudgetPill(level: Int) {
    Surface(
        shape = RoundedCornerShape(8.dp),
        color = ShmandelColors.SurfaceVariant,
        border = BorderStroke(1.dp, ShmandelColors.Outline),
    ) {
        Row(modifier = Modifier.padding(horizontal = 10.dp, vertical = 5.dp)) {
            for (i in 1..4) {
                Text(
                    text = "$",
                    style = MaterialTheme.typography.labelMedium,
                    color = if (i <= level) ShmandelColors.Accent else ShmandelColors.Outline,
                )
            }
        }
    }
}

@Composable
private fun VoteCircleButton(
    symbol: String,
    label: String,
    containerColor: Color,
    contentColor: Color,
    borderColor: Color,
    sizeDp: Int,
    enabled: Boolean,
    onClick: () -> Unit,
) {
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Box(
            modifier = Modifier
                .size(sizeDp.dp)
                .clip(CircleShape)
                .background(containerColor)
                .border(1.dp, borderColor, CircleShape)
                .clickable(enabled = enabled, onClick = onClick),
            contentAlignment = Alignment.Center,
        ) {
            Text(
                text = symbol,
                fontSize = if (sizeDp > 60) 24.sp else 20.sp,
                color = contentColor,
            )
        }
        Text(
            text = label,
            style = MaterialTheme.typography.labelSmall,
            color = ShmandelColors.OnSurfaceMuted,
        )
    }
}
