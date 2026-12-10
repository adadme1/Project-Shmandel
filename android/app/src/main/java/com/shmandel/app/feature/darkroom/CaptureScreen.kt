package com.shmandel.app.feature.darkroom

import android.Manifest
import android.content.pm.PackageManager
import android.net.Uri
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.runtime.LaunchedEffect
import androidx.core.content.ContextCompat
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.FileProvider
import coil.compose.AsyncImage
import com.shmandel.app.core.fcm.RedRoomHaptics
import com.shmandel.app.core.network.ShmandelRepository
import com.shmandel.app.core.theme.LiquidGlass
import com.shmandel.app.core.theme.RedRoomBackdrop
import com.shmandel.app.core.theme.RedRoomGlassCard
import com.shmandel.app.core.theme.RedRoomVinesOverlay
import com.shmandel.app.core.theme.SatinPolaroidFrame
import com.shmandel.app.core.theme.SectionEyebrow
import com.shmandel.app.core.theme.ShmandelColors
import com.shmandel.app.core.theme.ShmandelIcons
import com.shmandel.app.core.theme.VelvetAccentButton
import com.shmandel.app.core.theme.WaxSealBadge
import com.shmandel.app.core.theme.liquidClickable
import com.shmandel.app.feature.codex.extractClampedAspectRatio
import kotlinx.coroutines.launch
import java.io.File

@Composable
fun CaptureScreen(
    repository: ShmandelRepository,
    relicId: String?,
    questId: String? = null,
    initialSource: String? = null,
    lockedSpicy: Boolean = false,
    onSpicyChanged: (Boolean) -> Unit = {},
    onDone: () -> Unit,
    onCancel: () -> Unit,
) {
    val context = LocalContext.current
    val focusManager = LocalFocusManager.current
    val scope = rememberCoroutineScope()

    var pendingFile by remember { mutableStateOf<File?>(null) }
    var capturedFile by remember { mutableStateOf<File?>(null) }
    var capturedUri by remember { mutableStateOf<Uri?>(null) }
    var capturedAspectRatio by remember(capturedUri) { mutableFloatStateOf(0.86f) }
    var caption by remember { mutableStateOf("") }
    var uploading by remember { mutableStateOf(false) }
    var flipping by remember { mutableStateOf(false) }
    var errorMsg by remember { mutableStateOf<String?>(null) }
    var isSpicy by remember(relicId, lockedSpicy) { mutableStateOf(lockedSpicy) }
    var attachLocation by remember(lockedSpicy) {
        mutableStateOf(!lockedSpicy && hasLocationPermission(context))
    }
    var didAutoOpen by remember { mutableStateOf(false) }
    val voiceRecorder = remember { VoiceNoteRecorder(context) }

    DisposableEffect(Unit) {
        onDispose {
            voiceRecorder.release()
            VoiceNotePlayer.stop()
        }
    }

    LaunchedEffect(lockedSpicy) {
        if (lockedSpicy) {
            isSpicy = true
            attachLocation = false
            onSpicyChanged(true)
        }
    }

    LaunchedEffect(isSpicy) {
        onSpicyChanged(isSpicy)
    }

    val locationPermissionLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestMultiplePermissions(),
    ) { grants ->
        attachLocation = grants.values.any { it }
    }

    val pickImageLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.GetContent(),
    ) { uri ->
        if (uri != null) {
            scope.launch {
                val file = copyUriToCache(context, uri)
                if (file != null) {
                    capturedFile = file
                    capturedUri = Uri.fromFile(file)
                    errorMsg = null
                } else {
                    errorMsg = "Could not read selected photo."
                }
            }
        }
    }

    val takePictureLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.TakePicture(),
    ) { success ->
        if (success && pendingFile != null && pendingFile!!.length() > 0L) {
            capturedFile = pendingFile
            capturedUri = Uri.fromFile(pendingFile)
            errorMsg = null
        }
    }

    fun launchCamera() {
        val file = File.createTempFile("shmandel_", ".jpg", context.cacheDir)
        pendingFile = file
        val uri = FileProvider.getUriForFile(
            context,
            "${context.packageName}.fileprovider",
            file,
        )
        takePictureLauncher.launch(uri)
    }

    LaunchedEffect(capturedFile) {
        capturedFile?.let { file ->
            readImageAspectRatio(file)?.let { ratio ->
                capturedAspectRatio = ratio
            }
        }
    }

    LaunchedEffect(initialSource, relicId, questId) {
        if (didAutoOpen || capturedFile != null || initialSource == null) return@LaunchedEffect
        didAutoOpen = true
        when (initialSource) {
            "camera" -> launchCamera()
            "library" -> pickImageLauncher.launch("image/*")
        }
    }

    Box(modifier = Modifier.fillMaxSize()) {
        AnimatedVisibility(
            visible = isSpicy,
            enter = fadeIn(tween(380)),
            exit = fadeOut(tween(300)),
            modifier = Modifier.fillMaxSize(),
        ) {
            RedRoomBackdrop()
        }

        Column(
            modifier = Modifier
                .fillMaxSize()
                .verticalScroll(rememberScrollState())
                .padding(20.dp),
            verticalArrangement = Arrangement.SpaceBetween,
        ) {
            Column {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        SectionEyebrow(
                            text = if (isSpicy) "The Red Room" else "The Boudoir Darkroom",
                            tint = if (isSpicy) ShmandelColors.SpicyAccentGlow else ShmandelColors.ChampagneRose,
                        )
                        Text(
                            text = when {
                                isSpicy && relicId != null -> "Answer After Dark"
                                isSpicy -> "After Dark"
                                relicId != null -> "Expose Keepsake"
                                else -> "Silk & Candlelight"
                            },
                            style = MaterialTheme.typography.headlineMedium,
                            color = if (isSpicy) ShmandelColors.SpicyOnAccent else ShmandelColors.OnBackground,
                        )
                    }
                    LiquidGlass(
                        modifier = Modifier.liquidClickable(enabled = !uploading, onClick = {
                            voiceRecorder.release()
                            VoiceNotePlayer.stop()
                            onCancel()
                        }),
                        shape = RoundedCornerShape(999.dp),
                        tintAlpha = 0.88f,
                    ) {
                        Text(
                            text = "Cancel",
                            style = MaterialTheme.typography.labelMedium,
                            color = ShmandelColors.ChampagneRose,
                            modifier = Modifier.padding(horizontal = 14.dp, vertical = 9.dp),
                        )
                    }
                }

                Spacer(modifier = Modifier.height(14.dp))

                RedRoomToggleCard(
                    isSpicy = isSpicy,
                    lockedSpicy = lockedSpicy,
                    enabled = !uploading && !lockedSpicy,
                    onToggle = { next ->
                        if (lockedSpicy) return@RedRoomToggleCard
                        isSpicy = next
                        if (next) {
                            RedRoomHaptics.playTogglePulse(context)
                            attachLocation = false
                        }
                    },
                )

                Spacer(modifier = Modifier.height(16.dp))

                val viewfinderModifier = if (capturedUri == null) {
                    Modifier
                        .fillMaxWidth()
                        .aspectRatio(0.95f)
                        .liquidClickable { launchCamera() }
                } else {
                    Modifier.fillMaxWidth()
                }

                val viewfinderContent: @Composable () -> Unit = {
                    if (capturedUri != null) {
                        SatinPolaroidFrame(
                            caption = caption.ifBlank { null },
                            dateText = if (isSpicy) "AFTER DARK" else "TONIGHT",
                            badgeText = if (isSpicy) "Red Room" else null,
                            isSpicy = isSpicy,
                            modifier = Modifier.fillMaxWidth(),
                        ) {
                            BoxWithConstraints(
                                modifier = Modifier.fillMaxWidth(),
                                contentAlignment = Alignment.Center,
                            ) {
                                val availW = this.maxWidth
                                val availH = 380.dp
                                val r = capturedAspectRatio.coerceIn(0.38f, 2.60f)
                                val frameW = minOf(availW, availH * r)
                                val frameH = frameW / r

                                Box(
                                    modifier = Modifier
                                        .size(frameW, frameH)
                                        .clip(RoundedCornerShape(12.dp)),
                                ) {
                                    AsyncImage(
                                        model = capturedUri,
                                        contentDescription = "Captured photo",
                                        contentScale = ContentScale.Crop,
                                        onSuccess = { state ->
                                            extractClampedAspectRatio(state)?.let { ratio ->
                                                capturedAspectRatio = ratio
                                            }
                                        },
                                        modifier = Modifier.fillMaxSize(),
                                    )
                                    if (isSpicy) {
                                        Box(modifier = Modifier.matchParentSize()) {
                                            RedRoomVinesOverlay(intensity = 0.85f)
                                        }
                                    }
                                    Box(
                                        modifier = Modifier
                                            .align(Alignment.TopStart)
                                            .padding(10.dp)
                                            .size(44.dp)
                                            .clip(CircleShape)
                                            .background(ShmandelColors.Surface.copy(alpha = 0.85f))
                                            .border(0.9.dp, ShmandelColors.ChampagneRose.copy(alpha = 0.45f), CircleShape)
                                            .liquidClickable(enabled = !uploading && !flipping) {
                                                val current = capturedFile ?: return@liquidClickable
                                                flipping = true
                                                scope.launch {
                                                    runCatching { flipFileHorizontally(context, current) }
                                                        .onSuccess { flipped ->
                                                            capturedFile = flipped
                                                            capturedUri = Uri.fromFile(flipped)
                                                        }
                                                    flipping = false
                                                }
                                            },
                                        contentAlignment = Alignment.Center,
                                    ) {
                                        Text(
                                            text = "⇄",
                                            color = ShmandelColors.ChampagneRose,
                                            fontSize = 17.sp,
                                        )
                                    }
                                }
                            }
                        }
                    } else {
                        Box(modifier = Modifier.fillMaxSize()) {
                            Column(
                                modifier = Modifier.align(Alignment.Center),
                                horizontalAlignment = Alignment.CenterHorizontally,
                                verticalArrangement = Arrangement.spacedBy(14.dp),
                            ) {
                                Box(
                                    modifier = Modifier
                                        .size(68.dp)
                                        .clip(CircleShape)
                                        .background(
                                            if (isSpicy) {
                                                ShmandelColors.SpicySurfaceElevated.copy(alpha = 0.88f)
                                            } else {
                                                ShmandelColors.Surface.copy(alpha = 0.6f)
                                            }
                                        )
                                        .border(
                                            1.dp,
                                            if (isSpicy) ShmandelColors.SpicyAccent.copy(alpha = 0.7f) else ShmandelColors.Accent.copy(alpha = 0.6f),
                                            CircleShape,
                                        ),
                                    contentAlignment = Alignment.Center,
                                ) {
                                    ShmandelIcons.Camera(
                                        color = if (isSpicy) ShmandelColors.SpicyAccentGlow else ShmandelColors.Accent,
                                        size = 26.dp,
                                    )
                                }
                                Text(
                                    text = if (isSpicy) "Tap to expose velvet frame" else "Tap to open camera",
                                    style = MaterialTheme.typography.bodyMedium,
                                    color = if (isSpicy) ShmandelColors.SpicyOnAccent.copy(alpha = 0.82f) else ShmandelColors.OnSurfaceMuted,
                                )
                            }
                        }
                    }
                }

                if (isSpicy) {
                    RedRoomGlassCard(
                        modifier = viewfinderModifier,
                        shape = RoundedCornerShape(26.dp),
                        tintAlpha = 0.62f,
                        highlighted = true,
                        vineIntensity = 0.95f,
                    ) {
                        viewfinderContent()
                    }
                } else {
                    LiquidGlass(
                        modifier = viewfinderModifier,
                        shape = RoundedCornerShape(26.dp),
                        tintAlpha = 0.45f,
                    ) {
                        viewfinderContent()
                    }
                }

                Spacer(modifier = Modifier.height(16.dp))

                OutlinedTextField(
                    value = caption,
                    onValueChange = { caption = it },
                    placeholder = {
                        Text(
                            if (isSpicy) "Whisper a sealed line..." else "Write a line for the back of the print...",
                            color = ShmandelColors.OnSurfaceMuted,
                        )
                    },
                    singleLine = true,
                    enabled = !uploading,
                    keyboardOptions = KeyboardOptions(imeAction = ImeAction.Done),
                    keyboardActions = KeyboardActions(onDone = { focusManager.clearFocus() }),
                    shape = RoundedCornerShape(18.dp),
                    colors = OutlinedTextFieldDefaults.colors(
                        focusedBorderColor = ShmandelColors.ChampagneRose.copy(alpha = 0.72f),
                        unfocusedBorderColor = (if (isSpicy) ShmandelColors.SpicyOutline else ShmandelColors.Outline).copy(alpha = 0.72f),
                        focusedContainerColor = (if (isSpicy) ShmandelColors.SpicySurfaceElevated else ShmandelColors.SurfaceElevated).copy(alpha = 0.88f),
                        unfocusedContainerColor = (if (isSpicy) ShmandelColors.SpicySurface else ShmandelColors.Surface).copy(alpha = 0.80f),
                        focusedTextColor = ShmandelColors.OnBackground,
                        unfocusedTextColor = ShmandelColors.OnBackground,
                    ),
                    modifier = Modifier.fillMaxWidth(),
                )

                Spacer(modifier = Modifier.height(12.dp))
                VoiceNoteRecorderCard(
                    recorder = voiceRecorder,
                    isSpicy = isSpicy,
                    enabled = !uploading,
                )

                Spacer(modifier = Modifier.height(12.dp))
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Column {
                        Text(
                            text = "Attach GPS pin",
                            style = MaterialTheme.typography.bodyMedium,
                            color = if (isSpicy) ShmandelColors.OnSurfaceMuted else ShmandelColors.OnBackground,
                        )
                        if (isSpicy) {
                            Text(
                                text = "Location stays private in Red Room",
                                style = MaterialTheme.typography.labelSmall,
                                color = ShmandelColors.SpicyAccentGlow.copy(alpha = 0.8f),
                            )
                        }
                    }
                    Switch(
                        checked = attachLocation && !isSpicy,
                        enabled = !uploading && !isSpicy,
                        onCheckedChange = { on ->
                            if (!on) {
                                attachLocation = false
                            } else {
                                val granted = ContextCompat.checkSelfPermission(
                                    context, Manifest.permission.ACCESS_FINE_LOCATION,
                                ) == PackageManager.PERMISSION_GRANTED ||
                                    ContextCompat.checkSelfPermission(
                                        context, Manifest.permission.ACCESS_COARSE_LOCATION,
                                    ) == PackageManager.PERMISSION_GRANTED
                                if (granted) {
                                    attachLocation = true
                                } else {
                                    locationPermissionLauncher.launch(
                                        arrayOf(
                                            Manifest.permission.ACCESS_FINE_LOCATION,
                                            Manifest.permission.ACCESS_COARSE_LOCATION,
                                        ),
                                    )
                                }
                            }
                        },
                        colors = SwitchDefaults.colors(
                            checkedTrackColor = ShmandelColors.Accent,
                            checkedThumbColor = ShmandelColors.OnAccent,
                        ),
                    )
                }

                if (errorMsg != null) {
                    Spacer(modifier = Modifier.height(8.dp))
                    Text(
                        text = errorMsg!!,
                        style = MaterialTheme.typography.bodySmall,
                        color = if (isSpicy) ShmandelColors.SpicyAccentGlow else ShmandelColors.Accent,
                    )
                }
            }

            Spacer(modifier = Modifier.height(18.dp))

            Column(
                modifier = Modifier.fillMaxWidth(),
                verticalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                ) {
                    LiquidGlass(
                        modifier = Modifier
                            .weight(1f)
                            .height(48.dp)
                            .liquidClickable(enabled = !uploading && !flipping) {
                                focusManager.clearFocus()
                                launchCamera()
                            },
                        shape = RoundedCornerShape(999.dp),
                    ) {
                        Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                            Text(
                                text = if (capturedFile == null) "Camera" else "Retake",
                                style = MaterialTheme.typography.labelLarge,
                                color = ShmandelColors.OnBackground,
                            )
                        }
                    }
                    LiquidGlass(
                        modifier = Modifier
                            .weight(1f)
                            .height(48.dp)
                            .liquidClickable(enabled = !uploading && !flipping) {
                                focusManager.clearFocus()
                                pickImageLauncher.launch("image/*")
                            },
                        shape = RoundedCornerShape(999.dp),
                    ) {
                        Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                            Text(
                                text = "Library",
                                style = MaterialTheme.typography.labelLarge,
                                color = ShmandelColors.OnBackground,
                            )
                        }
                    }
                }

                val canUpload = capturedFile != null && !uploading && !flipping
                val ctaBrush = when {
                    !canUpload -> Brush.verticalGradient(
                        listOf(
                            ShmandelColors.SurfaceVariant.copy(alpha = 0.6f),
                            ShmandelColors.SurfaceVariant.copy(alpha = 0.4f),
                        )
                    )
                    isSpicy -> Brush.verticalGradient(
                        listOf(ShmandelColors.SpicyAccent, ShmandelColors.SpicyAccentDeep)
                    )
                    else -> Brush.verticalGradient(
                        listOf(ShmandelColors.Accent, ShmandelColors.Accent.copy(alpha = 0.8f))
                    )
                }
                val ctaText = when {
                    isSpicy && relicId != null -> "Unveil Red Room Pair"
                    isSpicy -> "Seal in Red Room"
                    relicId != null -> "Expose Keepsake Pair"
                    else -> "Seal Keepsake"
                }
                val ctaTextColor = when {
                    !canUpload -> ShmandelColors.OnSurfaceMuted
                    isSpicy -> ShmandelColors.SpicyOnAccent
                    else -> ShmandelColors.OnAccent
                }

                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(52.dp)
                        .clip(RoundedCornerShape(999.dp))
                        .background(ctaBrush)
                        .liquidClickable(enabled = canUpload && !voiceRecorder.isRecording) {
                            focusManager.clearFocus()
                            val file = capturedFile ?: return@liquidClickable
                            VoiceNotePlayer.stop()
                            uploading = true
                            errorMsg = null
                            scope.launch {
                                runCatching {
                                    val jpeg = prepareUploadFile(context, file)
                                    val coord = if (attachLocation && !isSpicy) requestOneShotLocation(context) else null
                                    repository.uploadRelic(
                                        jpegFile = jpeg,
                                        caption = caption.trim(),
                                        relicId = relicId,
                                        questId = questId,
                                        lat = coord?.first,
                                        lng = coord?.second,
                                        isSpicy = isSpicy,
                                        audioFile = voiceRecorder.recordedFile,
                                        audioDurationMs = voiceRecorder.recordedFile?.let { voiceRecorder.recordedDurationMs },
                                    )
                                }.onSuccess {
                                    voiceRecorder.clear()
                                    uploading = false
                                    onDone()
                                }.onFailure { err ->
                                    uploading = false
                                    errorMsg = repository.formatApiError(err)
                                    if (err is retrofit2.HttpException && err.code() == 404) {
                                        scope.launch { runCatching { repository.syncRelics() } }
                                    }
                                }
                            }
                        },
                    contentAlignment = Alignment.Center,
                ) {
                    if (uploading) {
                        CircularProgressIndicator(
                            color = ctaTextColor,
                            strokeWidth = 2.dp,
                            modifier = Modifier.size(18.dp),
                        )
                    } else {
                        Text(
                            text = ctaText,
                            style = MaterialTheme.typography.labelLarge,
                            color = ctaTextColor,
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun RedRoomToggleCard(
    isSpicy: Boolean,
    lockedSpicy: Boolean,
    enabled: Boolean,
    onToggle: (Boolean) -> Unit,
) {
    val content: @Composable () -> Unit = {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 16.dp, vertical = 12.dp),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Column(
                modifier = Modifier
                    .weight(1f)
                    .padding(end = 12.dp),
                verticalArrangement = Arrangement.spacedBy(2.dp),
            ) {
                Text(
                    text = if (lockedSpicy) "RED ROOM · ANSWERING PARTNER" else if (isSpicy) "RED ROOM MODE" else "CANDLELIGHT MODE",
                    style = MaterialTheme.typography.labelMedium,
                    fontWeight = FontWeight.Bold,
                    color = if (isSpicy) ShmandelColors.SpicyAccentGlow else ShmandelColors.ChampagneRose,
                )
                Text(
                    text = if (isSpicy) {
                        "Silk veil active · Hold to unveil · GPS & screenshots blocked"
                    } else {
                        "Switch on for after-dark keepsakes behind silk"
                    },
                    style = MaterialTheme.typography.bodySmall,
                    color = if (isSpicy) ShmandelColors.SpicyTextMuted else ShmandelColors.OnSurfaceMuted,
                )
            }
            Switch(
                checked = isSpicy,
                enabled = enabled,
                onCheckedChange = onToggle,
                colors = SwitchDefaults.colors(
                    checkedTrackColor = ShmandelColors.SpicyAccent,
                    checkedThumbColor = ShmandelColors.SpicyOnAccent,
                    disabledCheckedTrackColor = ShmandelColors.SpicyAccentDeep,
                    disabledCheckedThumbColor = ShmandelColors.SpicyOnAccent,
                    uncheckedTrackColor = ShmandelColors.SurfaceVariant,
                    uncheckedThumbColor = ShmandelColors.OnSurfaceMuted,
                ),
            )
        }
    }

    if (isSpicy) {
        RedRoomGlassCard(
            modifier = Modifier
                .fillMaxWidth()
                .liquidClickable(enabled = enabled) { onToggle(!isSpicy) },
            shape = RoundedCornerShape(20.dp),
            tintAlpha = 0.78f,
            highlighted = true,
            vineIntensity = 0.72f,
        ) {
            content()
        }
    } else {
        LiquidGlass(
            modifier = Modifier
                .fillMaxWidth()
                .liquidClickable(enabled = enabled) { onToggle(!isSpicy) }
                .border(
                    1.dp,
                    ShmandelColors.SpicyOutline.copy(alpha = 0.6f),
                    RoundedCornerShape(20.dp),
                ),
            shape = RoundedCornerShape(20.dp),
            tintAlpha = 0.48f,
        ) {
            content()
        }
    }
}
