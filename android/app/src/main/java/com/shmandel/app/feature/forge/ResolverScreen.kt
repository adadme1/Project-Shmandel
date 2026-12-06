package com.shmandel.app.feature.forge

import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.expandVertically
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.animation.shrinkVertically
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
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
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.FilterChip
import androidx.compose.material3.FilterChipDefaults
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import com.shmandel.app.core.network.DraftDto
import com.shmandel.app.core.network.ShmandelRepository
import com.shmandel.app.core.network.SpotDto
import com.shmandel.app.core.theme.LiquidGlass
import com.shmandel.app.core.theme.ShmandelColors
import com.shmandel.app.core.theme.liquidClickable
import com.shmandel.app.feature.darkroom.hasLocationPermission
import com.shmandel.app.feature.darkroom.requestOneShotLocation
import com.shmandel.app.widget.ShmandelWidgetState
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
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val repoDraft by repository.activeDraft.collectAsState()
    var draft by remember { mutableStateOf<DraftDto?>(null) }
    var candidates by remember { mutableStateOf<List<SpotDto>>(emptyList()) }
    var cardIndex by remember { mutableIntStateOf(0) }
    var fogOfWar by remember { mutableStateOf(false) }
    var showFilters by remember { mutableStateOf(false) }
    var maxBudget by remember { mutableIntStateOf(4) }
    var environment by remember { mutableStateOf<String?>(null) }
    var maxRadiusKm by remember { mutableIntStateOf(15) }
    var vibe by remember { mutableStateOf("") }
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

    LaunchedEffect(repoDraft) {
        val updated = repoDraft
        if (updated == null) {
            if (draft != null && !busy) {
                draft = null
                candidates = emptyList()
                cardIndex = 0
            }
        } else {
            val sameCandidates = draft?.id == updated.id &&
                candidates.map { it.id } == updated.candidates.map { it.id }
            draft = updated
            if (!sameCandidates) {
                candidates = updated.candidates
                cardIndex = 0
            }
        }
    }

    LaunchedEffect(draft?.id, draft?.status, draft?.partnerLocked) {
        val d = draft ?: return@LaunchedEffect
        ShmandelWidgetState.markDraftSeen(context, d.id, d.status, d.partnerLocked)
        ShmandelWidgetState.updateAllWidgets(context)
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
                        statusMessage = "Spot added to draft"
                    }
            }
            onClearPreselected()
        }
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(start = 16.dp, end = 16.dp, top = 18.dp, bottom = 108.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        // Header
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 4.dp),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                text = "Forge",
                style = MaterialTheme.typography.headlineLarge,
                color = ShmandelColors.OnBackground,
            )
            if (draft != null) {
                LiquidGlass(
                    modifier = Modifier.liquidClickable { showFilters = !showFilters },
                    shape = RoundedCornerShape(999.dp),
                    highlighted = showFilters,
                ) {
                    Text(
                        text = if (showFilters) "Done" else "Filters",
                        style = MaterialTheme.typography.labelMedium,
                        color = if (showFilters) ShmandelColors.Accent else ShmandelColors.OnBackground,
                        modifier = Modifier.padding(horizontal = 14.dp, vertical = 8.dp),
                    )
                }
            }
        }

        val currentDraft = draft
        if (currentDraft == null) {
            LiquidGlass(
                modifier = Modifier.fillMaxWidth(),
                shape = RoundedCornerShape(28.dp),
                tintAlpha = 0.52f,
            ) {
                Column(
                    modifier = Modifier.padding(22.dp),
                    verticalArrangement = Arrangement.spacedBy(16.dp),
                ) {
                    Text(
                        text = "Double-Blind Draft",
                        style = MaterialTheme.typography.headlineMedium,
                        color = ShmandelColors.OnBackground,
                    )
                    Text(
                        text = "Swipe spots independently. Neither of you sees the other's picks until you both lock in.",
                        style = MaterialTheme.typography.bodyMedium,
                        color = ShmandelColors.OnSurfaceMuted,
                    )
                    LiquidGlass(
                        shape = RoundedCornerShape(18.dp),
                        tintAlpha = 0.42f,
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
                                    text = "Reveal quest steps one check-in at a time",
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
                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(50.dp)
                            .clip(RoundedCornerShape(999.dp))
                            .background(
                                Brush.verticalGradient(
                                    listOf(ShmandelColors.Accent, ShmandelColors.Accent.copy(alpha = 0.8f))
                                )
                            )
                            .liquidClickable(enabled = !busy) {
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
                                        .onFailure { statusMessage = repository.formatApiError(it) }
                                    busy = false
                                }
                            },
                        contentAlignment = Alignment.Center,
                    ) {
                        Text(
                            text = if (busy) "Starting..." else "Start draft",
                            style = MaterialTheme.typography.labelLarge,
                            color = ShmandelColors.OnAccent,
                        )
                    }
                }
            }
            return@Column
        }

        AnimatedVisibility(
            visible = currentDraft.partnerLocked && !currentDraft.myLocked,
            enter = fadeIn(tween(240)) + expandVertically(),
            exit = fadeOut(tween(180)) + shrinkVertically(),
        ) {
            LiquidGlass(
                modifier = Modifier.fillMaxWidth(),
                shape = RoundedCornerShape(18.dp),
                highlighted = true,
                tintAlpha = 0.48f,
            ) {
                Row(
                    modifier = Modifier.padding(horizontal = 14.dp, vertical = 12.dp),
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
                        text = "Partner locked in. Finish swiping and lock in to reveal.",
                        style = MaterialTheme.typography.bodySmall,
                        color = ShmandelColors.OnBackground,
                    )
                }
            }
        }

        AnimatedVisibility(
            visible = showFilters,
            enter = fadeIn(tween(220)) + expandVertically(spring(dampingRatio = 0.82f, stiffness = 360f)),
            exit = fadeOut(tween(180)) + shrinkVertically(),
        ) {
            LiquidGlass(
                modifier = Modifier.fillMaxWidth(),
                shape = RoundedCornerShape(24.dp),
                tintAlpha = 0.60f,
            ) {
                Column(
                    modifier = Modifier.padding(16.dp),
                    verticalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Text("FILTERS", style = MaterialTheme.typography.labelSmall, color = ShmandelColors.Accent)
                        Text(currentDraft.status, style = MaterialTheme.typography.labelSmall, color = ShmandelColors.OnSurfaceMuted)
                    }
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
                    Text("Radius: $maxRadiusKm km", style = MaterialTheme.typography.titleSmall, color = ShmandelColors.OnBackground)
                    Slider(
                        value = maxRadiusKm.toFloat(),
                        onValueChange = { maxRadiusKm = it.roundToInt().coerceIn(1, 50) },
                        valueRange = 1f..50f,
                        steps = 48,
                        colors = SliderDefaults.colors(
                            thumbColor = ShmandelColors.Accent,
                            activeTrackColor = ShmandelColors.Accent,
                            inactiveTrackColor = ShmandelColors.SurfaceVariant,
                        ),
                    )
                    Text("Setting", style = MaterialTheme.typography.titleSmall, color = ShmandelColors.OnBackground)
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
                    OutlinedTextField(
                        value = vibe,
                        onValueChange = { vibe = it },
                        placeholder = { Text("Optional vibe (e.g. cozy)", color = ShmandelColors.OnSurfaceMuted) },
                        singleLine = true,
                        shape = RoundedCornerShape(16.dp),
                        colors = OutlinedTextFieldDefaults.colors(
                            focusedBorderColor = ShmandelColors.Accent.copy(alpha = 0.7f),
                            unfocusedBorderColor = Color.White.copy(alpha = 0.14f),
                            focusedContainerColor = ShmandelColors.Surface.copy(alpha = 0.55f),
                            unfocusedContainerColor = ShmandelColors.Surface.copy(alpha = 0.45f),
                            focusedTextColor = ShmandelColors.OnBackground,
                            unfocusedTextColor = ShmandelColors.OnBackground,
                        ),
                        modifier = Modifier.fillMaxWidth(),
                    )
                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(44.dp)
                            .clip(RoundedCornerShape(999.dp))
                            .background(ShmandelColors.Accent)
                            .liquidClickable(enabled = !busy) {
                                scope.launch {
                                    busy = true
                                    val coord = if (hasLocationPermission(context)) {
                                        requestOneShotLocation(context)
                                    } else {
                                        null
                                    }
                                    val originLat = coord?.first ?: candidates.firstOrNull()?.lat ?: 0.0
                                    val originLng = coord?.second ?: candidates.firstOrNull()?.lng ?: 0.0
                                    runCatching {
                                        repository.updateDraftFilters(
                                            draftId = currentDraft.id,
                                            maxBudget = maxBudget,
                                            maxRadiusKm = maxRadiusKm.toDouble(),
                                            originLat = originLat,
                                            originLng = originLng,
                                            environment = environment,
                                            vibe = vibe.trim().takeIf { it.isNotEmpty() },
                                        )
                                    }.onSuccess { filtered ->
                                        candidates = filtered
                                        cardIndex = 0
                                        showFilters = false
                                        statusMessage = "${filtered.size} spots match"
                                    }.onFailure {
                                        statusMessage = repository.formatApiError(it)
                                    }
                                    busy = false
                                }
                            },
                        contentAlignment = Alignment.Center,
                    ) {
                        Text("Apply filters", style = MaterialTheme.typography.labelLarge, color = ShmandelColors.OnAccent)
                    }
                }
            }
        }

        statusMessage?.let { msg ->
            Text(
                text = msg,
                style = MaterialTheme.typography.bodySmall,
                color = ShmandelColors.OnSurfaceMuted,
                modifier = Modifier.padding(horizontal = 4.dp),
            )
        }

        val currentSpot = candidates.getOrNull(cardIndex)
        val hasNext = candidates.getOrNull(cardIndex + 1) != null

        if (currentSpot != null) {
            fun castVote(vote: String) {
                scope.launch {
                    busy = true
                    runCatching { repository.voteSpot(currentDraft.id, currentSpot.id, vote) }
                        .onSuccess {
                            votedCount++
                            cardIndex++
                            statusMessage = null
                        }
                        .onFailure { statusMessage = repository.formatApiError(it) }
                    busy = false
                }
            }

            // Smooth AnimatedContent glass card deck with spring drag physics
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(344.dp),
                contentAlignment = Alignment.TopCenter,
            ) {
                if (hasNext) {
                    LiquidGlass(
                        modifier = Modifier
                            .fillMaxWidth(0.92f)
                            .height(326.dp)
                            .offset(y = 14.dp),
                        shape = RoundedCornerShape(28.dp),
                        tintAlpha = 0.28f,
                    ) {}
                }

                AnimatedContent(
                    targetState = currentSpot,
                    transitionSpec = {
                        (fadeIn(tween(240)) + scaleIn(
                            initialScale = 0.94f,
                            animationSpec = spring(dampingRatio = 0.78f, stiffness = 360f),
                        )) togetherWith (fadeOut(tween(180)) + scaleOut(targetScale = 0.96f))
                    },
                    label = "spotCardTransition",
                ) { spot ->
                    val dragX = remember(spot.id) { Animatable(0f) }
                    val swipeProgress = (dragX.value / 150f).coerceIn(-1f, 1f)

                    LiquidGlass(
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(332.dp)
                            .offset { IntOffset(dragX.value.roundToInt(), 0) }
                            .graphicsLayer {
                                rotationZ = (dragX.value / 38f).coerceIn(-9f, 9f)
                            }
                            .pointerInput(spot.id) {
                                detectHorizontalDragGestures(
                                    onDragEnd = {
                                        val finalX = dragX.value
                                        when {
                                            finalX > 140f -> castVote("YES")
                                            finalX < -140f -> castVote("NO")
                                            else -> scope.launch {
                                                dragX.animateTo(
                                                    0f,
                                                    spring(
                                                        dampingRatio = Spring.DampingRatioMediumBouncy,
                                                        stiffness = Spring.StiffnessMedium,
                                                    ),
                                                )
                                            }
                                        }
                                    },
                                    onDragCancel = {
                                        scope.launch {
                                            dragX.animateTo(0f, spring(dampingRatio = Spring.DampingRatioMediumBouncy))
                                        }
                                    },
                                    onHorizontalDrag = { _, amount ->
                                        scope.launch { dragX.snapTo(dragX.value + amount) }
                                    },
                                )
                            },
                        shape = RoundedCornerShape(28.dp),
                        tintAlpha = 0.56f,
                        highlighted = abs(swipeProgress) > 0.25f,
                    ) {
                        Column(
                            modifier = Modifier
                                .fillMaxSize()
                                .padding(24.dp),
                            verticalArrangement = Arrangement.SpaceBetween,
                        ) {
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                LiquidGlass(
                                    shape = RoundedCornerShape(999.dp),
                                    tintAlpha = 0.45f,
                                    highlighted = true,
                                ) {
                                    Text(
                                        text = spot.category.replaceFirstChar { it.uppercase() },
                                        style = MaterialTheme.typography.labelMedium,
                                        color = ShmandelColors.Accent,
                                        modifier = Modifier.padding(horizontal = 12.dp, vertical = 5.dp),
                                    )
                                }
                                Text(
                                    text = "${cardIndex + 1} of ${candidates.size}",
                                    style = MaterialTheme.typography.labelMedium,
                                    color = ShmandelColors.OnSurfaceMuted,
                                )
                            }

                            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                                if (abs(swipeProgress) > 0.25f) {
                                    Text(
                                        text = if (swipeProgress > 0) "Yes" else "Pass",
                                        style = MaterialTheme.typography.labelLarge,
                                        color = ShmandelColors.Accent,
                                    )
                                }
                                Text(
                                    text = spot.title,
                                    style = MaterialTheme.typography.displaySmall,
                                    color = ShmandelColors.OnBackground,
                                )
                            }

                            Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
                                HorizontalDivider(thickness = 0.5.dp, color = Color.White.copy(alpha = 0.12f))
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.SpaceBetween,
                                ) {
                                    GlassSpec(
                                        label = "Setting",
                                        value = spot.environment.lowercase().replaceFirstChar { it.uppercase() },
                                    )
                                    GlassSpec(
                                        label = "Vibe",
                                        value = spot.vibe.replaceFirstChar { it.uppercase() },
                                    )
                                    GlassSpec(
                                        label = "Budget",
                                        value = "$".repeat(spot.budget),
                                    )
                                }
                            }
                        }
                    }
                }
            }

            // Liquid Glass vote bar
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                LiquidGlass(
                    modifier = Modifier
                        .weight(1f)
                        .height(52.dp)
                        .liquidClickable(enabled = !busy) { castVote("NO") },
                    shape = RoundedCornerShape(999.dp),
                    tintAlpha = 0.45f,
                ) {
                    Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                        Text("Pass", style = MaterialTheme.typography.labelLarge, color = ShmandelColors.OnSurfaceMuted)
                    }
                }
                LiquidGlass(
                    modifier = Modifier
                        .weight(1f)
                        .height(52.dp)
                        .liquidClickable(enabled = !busy) { castVote("YES") },
                    shape = RoundedCornerShape(999.dp),
                    tintAlpha = 0.62f,
                ) {
                    Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                        Text("Yes", style = MaterialTheme.typography.labelLarge, color = ShmandelColors.OnBackground)
                    }
                }
                Box(
                    modifier = Modifier
                        .weight(1.2f)
                        .height(52.dp)
                        .clip(RoundedCornerShape(999.dp))
                        .background(
                            Brush.verticalGradient(
                                listOf(
                                    ShmandelColors.Accent.copy(alpha = 0.95f),
                                    ShmandelColors.Accent.copy(alpha = 0.72f),
                                )
                            )
                        )
                        .border(
                            BorderStroke(
                                1.dp,
                                Brush.verticalGradient(
                                    listOf(Color.White.copy(alpha = 0.5f), Color.White.copy(alpha = 0.1f))
                                ),
                            ),
                            RoundedCornerShape(999.dp),
                        )
                        .liquidClickable(enabled = !busy) { castVote("SUPER") },
                    contentAlignment = Alignment.Center,
                ) {
                    Text("Super", style = MaterialTheme.typography.labelLarge, color = ShmandelColors.OnAccent)
                }
            }
        } else {
            LiquidGlass(
                modifier = Modifier.fillMaxWidth(),
                shape = RoundedCornerShape(24.dp),
            ) {
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(28.dp),
                    contentAlignment = Alignment.Center,
                ) {
                    Text(
                        text = if (candidates.isEmpty()) "No spots match your filters." else "Reviewed all ${candidates.size} spots ($votedCount voted).",
                        style = MaterialTheme.typography.bodyMedium,
                        color = ShmandelColors.OnSurfaceMuted,
                    )
                }
            }
        }

        // Frosted white capsule Lock-In CTA
        val canLock = !busy && !currentDraft.myLocked
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .height(52.dp)
                .clip(RoundedCornerShape(999.dp))
                .background(
                    if (canLock) {
                        Brush.verticalGradient(listOf(Color.White, Color.White.copy(alpha = 0.88f)))
                    } else {
                        Brush.verticalGradient(listOf(ShmandelColors.SurfaceVariant.copy(alpha = 0.5f), ShmandelColors.SurfaceVariant.copy(alpha = 0.35f)))
                    }
                )
                .liquidClickable(enabled = canLock) {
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
                                        statusMessage = "Locked in. Waiting for partner."
                                    }
                                    else -> {
                                        draft = null
                                        statusMessage = "No mutual match. Draft cancelled."
                                    }
                                }
                            }
                            .onFailure { statusMessage = repository.formatApiError(it) }
                        busy = false
                    }
                },
            contentAlignment = Alignment.Center,
        ) {
            Text(
                text = when {
                    currentDraft.myLocked -> "Waiting for partner..."
                    busy -> "Locking..."
                    else -> "Lock in votes"
                },
                style = MaterialTheme.typography.labelLarge,
                color = if (canLock) ShmandelColors.Background else ShmandelColors.OnSurfaceMuted,
            )
        }
    }
}

@Composable
private fun GlassSpec(label: String, value: String) {
    Column(verticalArrangement = Arrangement.spacedBy(3.dp)) {
        Text(
            text = label,
            style = MaterialTheme.typography.labelSmall,
            color = ShmandelColors.OnSurfaceMuted,
        )
        Text(
            text = value,
            style = MaterialTheme.typography.titleMedium,
            color = ShmandelColors.OnBackground,
        )
    }
}
