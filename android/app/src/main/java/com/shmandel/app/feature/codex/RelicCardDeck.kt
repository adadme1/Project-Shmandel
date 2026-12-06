package com.shmandel.app.feature.codex

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.changedToUpIgnoreConsumed
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.positionChange
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalViewConfiguration
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.zIndex
import coil.compose.AsyncImage
import coil.compose.AsyncImagePainter
import com.shmandel.app.core.theme.ShmandelColors
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import java.util.concurrent.ConcurrentHashMap
import kotlin.math.abs

const val DEFAULT_RELIC_ASPECT_RATIO = 0.85f
private const val MIN_ASPECT_RATIO = 0.38f
private const val MAX_ASPECT_RATIO = 2.60f

object RelicAspectRatioCache {
    private val map = ConcurrentHashMap<String, Float>()

    fun get(key: String?): Float? = if (key.isNullOrBlank()) null else map[key]

    fun put(key: String?, ratio: Float) {
        if (!key.isNullOrBlank() && ratio.isFinite() && ratio > 0f) {
            map[key] = ratio.coerceIn(MIN_ASPECT_RATIO, MAX_ASPECT_RATIO)
        }
    }
}

fun extractClampedAspectRatio(state: AsyncImagePainter.State.Success): Float? {
    val d = state.result.drawable
    val w = d.intrinsicWidth
    val h = d.intrinsicHeight
    if (w <= 0 || h <= 0) return null
    return (w.toFloat() / h.toFloat()).coerceIn(MIN_ASPECT_RATIO, MAX_ASPECT_RATIO)
}

@Composable
fun RelicCardDeck(
    relicKey: String,
    frame1Url: String?,
    frame2Url: String?,
    frame1BlurUrl: String? = null,
    frame2BlurUrl: String? = null,
    isSpicy: Boolean = false,
    maxHeight: Dp = 360.dp,
    allowSwipe: Boolean = true,
    interactiveReveal: Boolean = false,
    externalRevealed: Boolean = false,
    frontIndex: Int,
    onFrontIndexChanged: (Int) -> Unit,
    onHoldRevealChanged: (Boolean) -> Unit = {},
    modifier: Modifier = Modifier,
) {
    val scope = rememberCoroutineScope()
    val density = LocalDensity.current
    val viewConfiguration = LocalViewConfiguration.current

    var ratio1 by remember(relicKey, frame1Url, frame1BlurUrl) {
        mutableFloatStateOf(
            RelicAspectRatioCache.get(frame1Url)
                ?: RelicAspectRatioCache.get(frame1BlurUrl)
                ?: DEFAULT_RELIC_ASPECT_RATIO,
        )
    }
    var ratio2 by remember(relicKey, frame2Url, frame2BlurUrl) {
        mutableFloatStateOf(
            RelicAspectRatioCache.get(frame2Url)
                ?: RelicAspectRatioCache.get(frame2BlurUrl)
                ?: DEFAULT_RELIC_ASPECT_RATIO,
        )
    }

    val targetRatio = (if (frontIndex == 0) ratio1 else ratio2).coerceIn(MIN_ASPECT_RATIO, MAX_ASPECT_RATIO)
    val animatedRatio by animateFloatAsState(
        targetValue = targetRatio,
        animationSpec = spring(dampingRatio = 0.82f, stiffness = 380f),
        label = "relicDeckAspect",
    )

    val dragX = remember(relicKey) { Animatable(0f) }
    val tuckX = remember(relicKey) { Animatable(0f) }
    var isFlipping by remember(relicKey) { mutableStateOf(false) }
    var cardHoldRevealed by remember(relicKey) { mutableStateOf(false) }

    val currentFrontIndex by rememberUpdatedState(frontIndex)
    val currentOnFrontChanged by rememberUpdatedState(onFrontIndexChanged)
    val currentOnHoldChanged by rememberUpdatedState(onHoldRevealChanged)

    DisposableEffect(relicKey) {
        onDispose {
            cardHoldRevealed = false
            currentOnHoldChanged(false)
        }
    }

    val effectiveRevealed = externalRevealed || cardHoldRevealed

    Column(
        modifier = modifier.fillMaxWidth(),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        BoxWithConstraints(modifier = Modifier.fillMaxWidth()) {
            val deckPadH = 16.dp
            val deckPadTop = 10.dp
            val deckPadBottom = 18.dp
            val indicatorReserve = if (allowSwipe) 36.dp else 0.dp
            val availW = (maxWidth - deckPadH * 2).coerceAtLeast(120.dp)
            val availH = (maxHeight - deckPadTop - deckPadBottom - indicatorReserve).coerceAtLeast(130.dp)
            val frameW = minOf(availW, availH * animatedRatio)
            val frameH = frameW / animatedRatio

            val swipeThresholdPx by rememberUpdatedState(with(density) { 78.dp.toPx() })
            val tossDistancePx by rememberUpdatedState(with(density) { minOf(frameW * 0.62f, 200.dp).toPx() })
            val maxDragPx by rememberUpdatedState(with(density) { (frameW * 0.9f).toPx() })
            val restOffsetXPx = with(density) { 12.dp.toPx() }
            val restOffsetYPx = with(density) { 6.dp.toPx() }
            val touchSlop = viewConfiguration.touchSlop

            fun commitFlip(direction: Float) {
                if (isFlipping || !allowSwipe) return
                isFlipping = true
                val toss = tossDistancePx
                scope.launch {
                    dragX.animateTo(
                        targetValue = direction * toss,
                        animationSpec = tween(durationMillis = 130),
                    )
                    currentOnFrontChanged(1 - currentFrontIndex)
                    tuckX.snapTo(direction * toss)
                    dragX.snapTo(0f)
                    isFlipping = false
                    tuckX.animateTo(
                        targetValue = 0f,
                        animationSpec = spring(dampingRatio = 0.76f, stiffness = 380f),
                    )
                }
            }

            val gestureModifier = if (allowSwipe || (isSpicy && interactiveReveal)) {
                Modifier.pointerInput(relicKey, isSpicy, allowSwipe, interactiveReveal) {
                    awaitEachGesture {
                        val down = awaitFirstDown(requireUnconsumed = false)
                        if (isFlipping) return@awaitEachGesture
                        val pointerId = down.id
                        var totalDx = 0f
                        var totalDy = 0f
                        var mode = 0 // 0 = undecided, 1 = swiping, 2 = hold-reveal
                        val holdJob = if (isSpicy && interactiveReveal) {
                            scope.launch {
                                delay(120L)
                                if (mode == 0) {
                                    mode = 2
                                    cardHoldRevealed = true
                                    currentOnHoldChanged(true)
                                }
                            }
                        } else {
                            null
                        }

                        try {
                            while (true) {
                                val event = awaitPointerEvent(PointerEventPass.Main)
                                val change = event.changes.firstOrNull { it.id == pointerId } ?: break
                                if (change.changedToUpIgnoreConsumed()) {
                                    if (mode != 0) change.consume()
                                    break
                                }
                                val delta = change.positionChange()
                                totalDx += delta.x
                                totalDy += delta.y

                                if (mode == 0) {
                                    if (abs(totalDy) > touchSlop && abs(totalDy) > abs(totalDx)) {
                                        holdJob?.cancel()
                                        break
                                    }
                                    if (allowSwipe && abs(totalDx) > touchSlop && abs(totalDx) > abs(totalDy) * 1.15f) {
                                        holdJob?.cancel()
                                        mode = 1
                                        change.consume()
                                        val clamped = totalDx.coerceIn(-maxDragPx, maxDragPx)
                                        scope.launch { dragX.snapTo(clamped) }
                                    }
                                } else if (mode == 1) {
                                    change.consume()
                                    val clamped = totalDx.coerceIn(-maxDragPx, maxDragPx)
                                    scope.launch { dragX.snapTo(clamped) }
                                } else if (mode == 2) {
                                    change.consume()
                                }
                            }
                        } finally {
                            holdJob?.cancel()
                            if (mode == 2) {
                                cardHoldRevealed = false
                                currentOnHoldChanged(false)
                            } else if (mode == 1) {
                                val finalX = totalDx.coerceIn(-maxDragPx, maxDragPx)
                                if (abs(finalX) >= swipeThresholdPx) {
                                    commitFlip(if (finalX >= 0f) 1f else -1f)
                                } else {
                                    scope.launch {
                                        dragX.animateTo(
                                            targetValue = 0f,
                                            animationSpec = spring(dampingRatio = 0.72f, stiffness = 420f),
                                        )
                                    }
                                }
                            }
                        }
                    }
                }
            } else {
                Modifier
            }

            Column(
                modifier = Modifier.fillMaxWidth(),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(start = deckPadH, end = deckPadH, top = deckPadTop, bottom = deckPadBottom)
                        .then(gestureModifier),
                    contentAlignment = Alignment.Center,
                ) {
                    val dragProgress = (abs(dragX.value) / swipeThresholdPx).coerceIn(0f, 1f)
                    val restingTilt = if (frontIndex == 0) 5.5f else -5.5f
                    val restingX = if (frontIndex == 0) restOffsetXPx else -restOffsetXPx
                    val cardShape = RoundedCornerShape(18.dp)

                    listOf(0, 1).forEach { idx ->
                        key(idx) {
                            val isFront = idx == frontIndex
                            val fullUrl = if (idx == 0) frame1Url else frame2Url
                            val blurUrl = if (idx == 0) frame1BlurUrl else frame2BlurUrl
                            val onFullSuccess: (AsyncImagePainter.State.Success) -> Unit = { state ->
                                extractClampedAspectRatio(state)?.let { ratio ->
                                    if (idx == 0) ratio1 = ratio else ratio2 = ratio
                                    RelicAspectRatioCache.put(fullUrl, ratio)
                                    RelicAspectRatioCache.put(blurUrl, ratio)
                                }
                            }
                            val onBlurSuccess: (AsyncImagePainter.State.Success) -> Unit = { state ->
                                extractClampedAspectRatio(state)?.let { ratio ->
                                    if (idx == 0 && RelicAspectRatioCache.get(fullUrl) == null) ratio1 = ratio
                                    if (idx == 1 && RelicAspectRatioCache.get(fullUrl) == null) ratio2 = ratio
                                    RelicAspectRatioCache.put(blurUrl, ratio)
                                }
                            }

                            val rimColor = when {
                                isSpicy && isFront -> ShmandelColors.SpicyAccent.copy(alpha = 0.72f)
                                isSpicy -> ShmandelColors.SpicyOutline.copy(alpha = 0.85f)
                                isFront -> Color.White.copy(alpha = 0.30f)
                                else -> Color.White.copy(alpha = 0.16f)
                            }

                            Box(
                                modifier = Modifier
                                    .zIndex(if (isFront) 1f else 0f)
                                    .size(frameW, frameH)
                                    .graphicsLayer {
                                        if (isFront) {
                                            translationX = dragX.value
                                            translationY = abs(dragX.value) * 0.06f
                                            rotationZ = (dragX.value / 18f).coerceIn(-15f, 15f)
                                            scaleX = 1f
                                            scaleY = 1f
                                            shadowElevation = 14.dp.toPx()
                                        } else {
                                            val s = 0.93f + 0.07f * dragProgress
                                            scaleX = s
                                            scaleY = s
                                            rotationZ = restingTilt * (1f - dragProgress)
                                            translationX = restingX * (1f - dragProgress) + tuckX.value
                                            translationY = restOffsetYPx * (1f - dragProgress)
                                            shadowElevation = 6.dp.toPx()
                                        }
                                        shape = cardShape
                                        clip = false
                                    }
                                    .clip(cardShape)
                                    .background(
                                        if (isSpicy) ShmandelColors.SpicySurfaceElevated else ShmandelColors.SurfaceVariant,
                                    )
                                    .border(1.dp, rimColor, cardShape),
                            ) {
                                if (!isSpicy) {
                                    AsyncImage(
                                        model = fullUrl,
                                        contentDescription = "Frame ${idx + 1}",
                                        contentScale = ContentScale.Crop,
                                        onSuccess = onFullSuccess,
                                        modifier = Modifier.fillMaxSize(),
                                    )
                                    if (!isFront) {
                                        Box(
                                            modifier = Modifier
                                                .fillMaxSize()
                                                .background(Color.Black.copy(alpha = 0.24f * (1f - dragProgress))),
                                        )
                                    }
                                } else if (interactiveReveal) {
                                    // Pre-load full photo underneath so hold-to-reveal is instantaneous.
                                    AsyncImage(
                                        model = fullUrl,
                                        contentDescription = "Frame ${idx + 1}",
                                        contentScale = ContentScale.Crop,
                                        onSuccess = onFullSuccess,
                                        modifier = Modifier
                                            .fillMaxSize()
                                            .alpha(if (isFront && effectiveRevealed) 1f else 0f),
                                    )
                                    androidx.compose.animation.AnimatedVisibility(
                                        visible = !(isFront && effectiveRevealed),
                                        enter = fadeIn(tween(80)),
                                        exit = fadeOut(tween(200)),
                                        modifier = Modifier.fillMaxSize(),
                                    ) {
                                        Box(
                                            modifier = Modifier.fillMaxSize(),
                                            contentAlignment = Alignment.Center,
                                        ) {
                                            AsyncImage(
                                                model = blurUrl,
                                                contentDescription = "Sealed Frame ${idx + 1}",
                                                contentScale = ContentScale.Crop,
                                                onSuccess = onBlurSuccess,
                                                modifier = Modifier
                                                    .fillMaxSize()
                                                    .blur(22.dp),
                                            )
                                            Box(
                                                modifier = Modifier
                                                    .fillMaxSize()
                                                    .background(
                                                        ShmandelColors.SpicySurface.copy(
                                                            alpha = if (isFront) 0.56f else 0.72f,
                                                        ),
                                                    ),
                                                contentAlignment = Alignment.Center,
                                            ) {
                                                if (isFront) {
                                                    Box(
                                                        modifier = Modifier
                                                            .clip(RoundedCornerShape(999.dp))
                                                            .background(ShmandelColors.SpicyAccentDeep.copy(alpha = 0.90f))
                                                            .border(
                                                                1.dp,
                                                                ShmandelColors.SpicyAccent.copy(alpha = 0.7f),
                                                                RoundedCornerShape(999.dp),
                                                            )
                                                            .padding(horizontal = 16.dp, vertical = 8.dp),
                                                    ) {
                                                        Text(
                                                            text = "HOLD TO REVEAL",
                                                            style = MaterialTheme.typography.labelMedium,
                                                            fontWeight = FontWeight.Bold,
                                                            color = ShmandelColors.SpicyOnAccent,
                                                        )
                                                    }
                                                }
                                            }
                                        }
                                    }
                                } else {
                                    AsyncImage(
                                        model = blurUrl,
                                        contentDescription = "Red Room Frame ${idx + 1}",
                                        contentScale = ContentScale.Crop,
                                        onSuccess = onBlurSuccess,
                                        modifier = Modifier
                                            .fillMaxSize()
                                            .blur(12.dp),
                                    )
                                    Box(
                                        modifier = Modifier
                                            .fillMaxSize()
                                            .background(
                                                Brush.verticalGradient(
                                                    colors = listOf(
                                                        ShmandelColors.SpicySurface.copy(alpha = if (isFront) 0.56f else 0.72f),
                                                        ShmandelColors.Background.copy(alpha = if (isFront) 0.64f else 0.78f),
                                                        ShmandelColors.SpicySurface.copy(alpha = if (isFront) 0.56f else 0.72f),
                                                    ),
                                                ),
                                            ),
                                        contentAlignment = Alignment.Center,
                                    ) {
                                        if (isFront) {
                                            Column(
                                                horizontalAlignment = Alignment.CenterHorizontally,
                                                verticalArrangement = Arrangement.spacedBy(6.dp),
                                                modifier = Modifier.padding(horizontal = 16.dp),
                                            ) {
                                                Box(
                                                    modifier = Modifier
                                                        .clip(RoundedCornerShape(999.dp))
                                                        .background(ShmandelColors.SpicyAccentDeep.copy(alpha = 0.90f))
                                                        .border(
                                                            1.dp,
                                                            ShmandelColors.SpicyAccent.copy(alpha = 0.7f),
                                                            RoundedCornerShape(999.dp),
                                                        )
                                                        .padding(horizontal = 14.dp, vertical = 5.dp),
                                                ) {
                                                    Text(
                                                        text = "RED ROOM",
                                                        style = MaterialTheme.typography.labelMedium,
                                                        fontWeight = FontWeight.Bold,
                                                        color = ShmandelColors.SpicyOnAccent,
                                                    )
                                                }
                                                Text(
                                                    text = "Hold inside to reveal",
                                                    style = MaterialTheme.typography.bodySmall,
                                                    color = ShmandelColors.SpicyOnAccent.copy(alpha = 0.85f),
                                                    textAlign = TextAlign.Center,
                                                )
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                if (allowSwipe) {
                    Row(
                        modifier = Modifier
                            .clip(RoundedCornerShape(999.dp))
                            .background(
                                (if (isSpicy) ShmandelColors.SpicySurfaceElevated else ShmandelColors.Surface)
                                    .copy(alpha = 0.72f),
                            )
                            .border(
                                width = 0.8.dp,
                                color = if (isSpicy) ShmandelColors.SpicyOutline else Color.White.copy(alpha = 0.14f),
                                shape = RoundedCornerShape(999.dp),
                            )
                            .clickable(
                                interactionSource = remember { MutableInteractionSource() },
                                indication = null,
                                onClick = { commitFlip(-1f) },
                            )
                            .padding(horizontal = 12.dp, vertical = 5.dp),
                        horizontalArrangement = Arrangement.spacedBy(6.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        val activeColor = if (isSpicy) ShmandelColors.SpicyAccentGlow else ShmandelColors.Accent
                        val idleColor = Color.White.copy(alpha = 0.28f)
                        listOf(0, 1).forEach { dotIdx ->
                            val active = dotIdx == frontIndex
                            Box(
                                modifier = Modifier
                                    .height(6.dp)
                                    .width(if (active) 16.dp else 6.dp)
                                    .clip(CircleShape)
                                    .background(if (active) activeColor else idleColor),
                            )
                        }
                        Text(
                            text = "${frontIndex + 1} / 2 · Swipe",
                            style = MaterialTheme.typography.labelSmall,
                            color = ShmandelColors.OnSurfaceMuted,
                        )
                    }
                }
            }
        }
    }
}
