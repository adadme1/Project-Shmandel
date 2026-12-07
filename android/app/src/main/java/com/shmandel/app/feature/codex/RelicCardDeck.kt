package com.shmandel.app.feature.codex

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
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
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.changedToUpIgnoreConsumed
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.positionChange
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalViewConfiguration
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.zIndex
import coil.compose.AsyncImage
import coil.compose.AsyncImagePainter
import com.shmandel.app.core.theme.RedRoomSilkVeilOverlay
import com.shmandel.app.core.theme.ShmandelColors
import com.shmandel.app.core.theme.WaxSealBadge
import com.shmandel.app.core.theme.liquidClickable
import com.shmandel.app.feature.darkroom.VoiceNotePlayer
import com.shmandel.app.feature.darkroom.VoiceNotePlayerPill
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import java.io.File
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
    caption1: String? = null,
    caption2: String? = null,
    audio1Filename: String? = null,
    audio1DurationMs: Int? = null,
    audio2Filename: String? = null,
    audio2DurationMs: Int? = null,
    onFetchAudio: (suspend (String) -> File?)? = null,
    dateText: String? = null,
    maxHeight: Dp = 380.dp,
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
            val deckPadH = 14.dp
            val deckPadTop = 8.dp
            val deckPadBottom = 14.dp
            val indicatorReserve = if (allowSwipe) 54.dp else 0.dp
            val availW = (maxWidth - deckPadH * 2).coerceAtLeast(120.dp)
            val availH = (maxHeight - deckPadTop - deckPadBottom - indicatorReserve).coerceAtLeast(140.dp)
            val frameW = minOf(availW, availH * animatedRatio)
            val frameH = frameW / animatedRatio

            val swipeThresholdPx by rememberUpdatedState(with(density) { 78.dp.toPx() })
            val tossDistancePx by rememberUpdatedState(with(density) { minOf(frameW * 0.62f, 200.dp).toPx() })
            val maxDragPx by rememberUpdatedState(with(density) { (frameW * 0.9f).toPx() })
            val restOffsetXPx = with(density) { 11.dp.toPx() }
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
                        var mode = 0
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
                verticalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(start = deckPadH, end = deckPadH, top = deckPadTop, bottom = deckPadBottom)
                        .then(gestureModifier),
                    contentAlignment = Alignment.Center,
                ) {
                    val dragProgress = (abs(dragX.value) / swipeThresholdPx).coerceIn(0f, 1f)
                    val restingTilt = if (frontIndex == 0) 4.8f else -4.8f
                    val restingX = if (frontIndex == 0) restOffsetXPx else -restOffsetXPx
                    val cardShape = RoundedCornerShape(18.dp)
                    val innerShape = RoundedCornerShape(12.dp)

                    listOf(0, 1).forEach { idx ->
                        key(idx) {
                            val isFront = idx == frontIndex
                            val fullUrl = if (idx == 0) frame1Url else frame2Url
                            val blurUrl = if (idx == 0) frame1BlurUrl else frame2BlurUrl
                            val activeCaption = (if (idx == 0) caption1 else caption2)?.trim().orEmpty()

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
                                isSpicy && isFront -> ShmandelColors.SpicyAccentGlow.copy(alpha = 0.72f)
                                isSpicy -> ShmandelColors.SpicyOutline.copy(alpha = 0.85f)
                                isFront -> ShmandelColors.ChampagneRose.copy(alpha = 0.85f)
                                else -> ShmandelColors.ChampagneRose.copy(alpha = 0.35f)
                            }
                            val frameBg = if (isSpicy) ShmandelColors.SpicySurfaceElevated else ShmandelColors.SatinPaper

                            Column(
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
                                    .background(frameBg)
                                    .border(if (isFront) 1.15.dp else 0.8.dp, rimColor, cardShape)
                                    .padding(9.dp),
                                verticalArrangement = Arrangement.spacedBy(8.dp),
                            ) {
                                Box(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .weight(1f)
                                        .clip(innerShape)
                                        .border(
                                            0.75.dp,
                                            (if (isSpicy) ShmandelColors.SpicyOutline else ShmandelColors.SatinPaperInk)
                                                .copy(alpha = 0.16f),
                                            innerShape,
                                        ),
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
                                                    .background(ShmandelColors.Background.copy(alpha = 0.26f * (1f - dragProgress))),
                                            )
                                        }
                                    } else if (interactiveReveal) {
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
                                            Box(modifier = Modifier.fillMaxSize()) {
                                                AsyncImage(
                                                    model = blurUrl,
                                                    contentDescription = "Sealed Frame ${idx + 1}",
                                                    contentScale = ContentScale.Crop,
                                                    onSuccess = onBlurSuccess,
                                                    modifier = Modifier
                                                        .fillMaxSize()
                                                        .blur(20.dp),
                                                )
                                                RedRoomSilkVeilOverlay(
                                                    subtitle = if (isFront) "Hold to part the velvet" else "",
                                                    compact = !isFront,
                                                )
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
                                        RedRoomSilkVeilOverlay(
                                            subtitle = if (isFront) "After Dark · Open to unveil" else "",
                                            compact = !isFront,
                                        )
                                    }

                                    if (isFront) {
                                        WaxSealBadge(
                                            text = if (isSpicy) "Red Room" else if (idx == 0) "Half I" else "Half II",
                                            spicy = isSpicy,
                                            modifier = Modifier
                                                .align(Alignment.TopEnd)
                                                .padding(8.dp),
                                        )
                                    }
                                }

                                if (caption1 != null || caption2 != null || dateText != null) {
                                    Row(
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .padding(horizontal = 3.dp),
                                        horizontalArrangement = Arrangement.SpaceBetween,
                                        verticalAlignment = Alignment.CenterVertically,
                                    ) {
                                        val noteText = when {
                                            isSpicy && !effectiveRevealed -> "Whisper sealed after dark..."
                                            activeCaption.isNotEmpty() -> "“$activeCaption”"
                                            isSpicy -> "Kept behind silk"
                                            else -> "Velvet keepsake"
                                        }
                                        val noteColor = when {
                                            isSpicy && effectiveRevealed -> ShmandelColors.OnBackground
                                            isSpicy -> ShmandelColors.SpicyTextMuted
                                            activeCaption.isNotEmpty() -> ShmandelColors.SatinPaperInk
                                            else -> ShmandelColors.SatinPaperMuted
                                        }
                                        Text(
                                            text = noteText,
                                            fontFamily = FontFamily.Serif,
                                            fontStyle = FontStyle.Italic,
                                            fontWeight = FontWeight.Medium,
                                            fontSize = 13.sp,
                                            color = noteColor,
                                            maxLines = 1,
                                            overflow = TextOverflow.Ellipsis,
                                            modifier = Modifier.weight(1f),
                                        )
                                        if (!dateText.isNullOrBlank()) {
                                            Text(
                                                text = dateText,
                                                fontFamily = FontFamily.Monospace,
                                                fontWeight = FontWeight.SemiBold,
                                                fontSize = 9.5.sp,
                                                color = if (isSpicy) ShmandelColors.SpicyTextMuted else ShmandelColors.SatinPaperMuted,
                                                maxLines = 1,
                                                modifier = Modifier.padding(start = 6.dp),
                                            )
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                if (allowSwipe) {
                    val chipBg = if (isSpicy) ShmandelColors.SpicySurfaceElevated else ShmandelColors.Surface
                    val chipRim = (if (isSpicy) ShmandelColors.SpicyOutline else ShmandelColors.ChampagneRose).copy(alpha = 0.42f)

                    Row(
                        horizontalArrangement = Arrangement.spacedBy(12.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Box(
                            modifier = Modifier
                                .size(44.dp)
                                .clip(CircleShape)
                                .background(chipBg.copy(alpha = 0.90f))
                                .border(0.9.dp, chipRim, CircleShape)
                                .liquidClickable { commitFlip(1f) },
                            contentAlignment = Alignment.Center,
                        ) {
                            Text(
                                text = "‹",
                                fontSize = 18.sp,
                                fontWeight = FontWeight.SemiBold,
                                color = ShmandelColors.ChampagneRose,
                            )
                        }

                        Row(
                            modifier = Modifier
                                .clip(RoundedCornerShape(999.dp))
                                .background(chipBg.copy(alpha = 0.88f))
                                .border(0.8.dp, chipRim, RoundedCornerShape(999.dp))
                                .liquidClickable { commitFlip(-1f) }
                                .padding(horizontal = 14.dp, vertical = 9.dp),
                            horizontalArrangement = Arrangement.spacedBy(7.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            val activeColor = if (isSpicy) ShmandelColors.SpicyAccentGlow else ShmandelColors.AccentGlow
                            val idleColor = ShmandelColors.ChampagneRose.copy(alpha = 0.28f)
                            listOf(0, 1).forEach { dotIdx ->
                                val active = dotIdx == frontIndex
                                Box(
                                    modifier = Modifier
                                        .height(6.dp)
                                        .width(if (active) 18.dp else 6.dp)
                                        .clip(CircleShape)
                                        .background(if (active) activeColor else idleColor),
                                )
                            }
                            Text(
                                text = if (frontIndex == 0) "Half I" else "Half II",
                                fontFamily = FontFamily.Monospace,
                                fontWeight = FontWeight.SemiBold,
                                fontSize = 10.sp,
                                color = ShmandelColors.ChampagneRose,
                            )
                        }

                        Box(
                            modifier = Modifier
                                .size(44.dp)
                                .clip(CircleShape)
                                .background(chipBg.copy(alpha = 0.90f))
                                .border(0.9.dp, chipRim, CircleShape)
                                .liquidClickable { commitFlip(-1f) },
                            contentAlignment = Alignment.Center,
                        ) {
                            Text(
                                text = "›",
                                fontSize = 18.sp,
                                fontWeight = FontWeight.SemiBold,
                                color = ShmandelColors.ChampagneRose,
                            )
                        }
                    }
                }
            }

            val activeAudioFilename = if (frontIndex == 0) audio1Filename else audio2Filename
            val activeAudioDurationMs = if (frontIndex == 0) audio1DurationMs else audio2DurationMs
            if (!activeAudioFilename.isNullOrBlank() && onFetchAudio != null) {
                VoiceNotePlayerPill(
                    playbackKey = "$relicKey-half-$frontIndex",
                    audioFilename = activeAudioFilename,
                    durationMs = activeAudioDurationMs,
                    isSpicy = isSpicy,
                    revealed = !isSpicy || (interactiveReveal && effectiveRevealed),
                    onFetchAudio = onFetchAudio,
                    modifier = Modifier.padding(horizontal = 6.dp),
                )
            }
        }
    }
}
