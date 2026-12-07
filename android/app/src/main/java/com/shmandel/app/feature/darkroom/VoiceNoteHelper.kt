package com.shmandel.app.feature.darkroom

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.media.MediaRecorder
import android.os.Build
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.ContextCompat
import com.shmandel.app.core.theme.LiquidGlass
import com.shmandel.app.core.theme.RedRoomGlassCard
import com.shmandel.app.core.theme.SectionEyebrow
import com.shmandel.app.core.theme.ShmandelColors
import com.shmandel.app.core.theme.liquidClickable
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import java.io.File

const val MAX_VOICE_NOTE_MS = 60_000

fun formatVoiceDuration(ms: Int): String {
    val totalSec = (ms.coerceAtLeast(0) + 500) / 1000
    val m = totalSec / 60
    val s = totalSec % 60
    return "$m:%02d".format(s)
}

class VoiceNoteRecorder(private val context: Context) {
    private var recorder: MediaRecorder? = null
    private var currentFile: File? = null
    private var startMs: Long = 0L

    var isRecording by mutableStateOf(false)
        private set
    var elapsedMs by mutableIntStateOf(0)
        private set
    var recordedFile by mutableStateOf<File?>(null)
        private set
    var recordedDurationMs by mutableIntStateOf(0)
        private set
    var errorMsg by mutableStateOf<String?>(null)
        private set

    private var timerJob: Job? = null

    fun start(scope: CoroutineScope) {
        if (isRecording) return
        VoiceNotePlayer.stop()
        errorMsg = null
        recordedFile?.delete()
        recordedFile = null
        recordedDurationMs = 0

        val outFile = File.createTempFile("shmandel_voice_", ".m4a", context.cacheDir)
        val mr = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            MediaRecorder(context)
        } else {
            @Suppress("DEPRECATION")
            MediaRecorder()
        }
        try {
            mr.setAudioSource(MediaRecorder.AudioSource.MIC)
            mr.setOutputFormat(MediaRecorder.OutputFormat.MPEG_4)
            mr.setAudioEncoder(MediaRecorder.AudioEncoder.AAC)
            mr.setAudioSamplingRate(44_100)
            mr.setAudioEncodingBitRate(64_000)
            mr.setAudioChannels(1)
            mr.setMaxDuration(MAX_VOICE_NOTE_MS)
            mr.setOutputFile(outFile.absolutePath)
            mr.setOnInfoListener { _, what, _ ->
                if (what == MediaRecorder.MEDIA_RECORDER_INFO_MAX_DURATION_REACHED) {
                    stop()
                }
            }
            mr.prepare()
            mr.start()
            recorder = mr
            currentFile = outFile
            startMs = System.currentTimeMillis()
            elapsedMs = 0
            isRecording = true

            timerJob?.cancel()
            timerJob = scope.launch(Dispatchers.Main) {
                while (isActive && isRecording) {
                    val dt = (System.currentTimeMillis() - startMs).toInt().coerceIn(0, MAX_VOICE_NOTE_MS)
                    elapsedMs = dt
                    if (dt >= MAX_VOICE_NOTE_MS) {
                        stop()
                        break
                    }
                    delay(100L)
                }
            }
        } catch (e: Throwable) {
            runCatching { mr.release() }
            outFile.delete()
            recorder = null
            currentFile = null
            isRecording = false
            errorMsg = e.message ?: "Could not start microphone."
        }
    }

    fun stop() {
        timerJob?.cancel()
        timerJob = null
        val mr = recorder
        val file = currentFile
        recorder = null
        currentFile = null
        if (!isRecording && mr == null) return
        isRecording = false

        val duration = (System.currentTimeMillis() - startMs).toInt().coerceIn(0, MAX_VOICE_NOTE_MS)
        val stoppedOk = runCatching {
            mr?.stop()
        }.isSuccess
        runCatching { mr?.release() }

        if (stoppedOk && file != null && file.exists() && file.length() > 0L && duration >= 350) {
            recordedFile = file
            recordedDurationMs = duration
            elapsedMs = duration
        } else {
            file?.delete()
            if (duration < 350) {
                errorMsg = "Hold or record a little longer."
            }
        }
    }

    fun clear() {
        stop()
        VoiceNotePlayer.stop()
        recordedFile?.delete()
        recordedFile = null
        recordedDurationMs = 0
        elapsedMs = 0
        errorMsg = null
    }

    fun release() {
        timerJob?.cancel()
        timerJob = null
        runCatching {
            if (isRecording) recorder?.stop()
        }
        runCatching { recorder?.release() }
        recorder = null
        isRecording = false
    }
}

object VoiceNotePlayer {
    private var player: MediaPlayer? = null
    private var progressJob: Job? = null

    var activeKey by mutableStateOf<String?>(null)
        private set
    var isPlaying by mutableStateOf(false)
        private set
    var isLoading by mutableStateOf(false)
        private set
    var positionMs by mutableIntStateOf(0)
        private set
    var durationMs by mutableIntStateOf(0)
        private set

    fun stop() {
        progressJob?.cancel()
        progressJob = null
        runCatching { player?.stop() }
        runCatching { player?.release() }
        player = null
        isPlaying = false
        isLoading = false
        positionMs = 0
        durationMs = 0
        activeKey = null
    }

    fun toggleLocal(key: String, file: File, scope: CoroutineScope) {
        if (activeKey == key && player != null) {
            togglePauseResume(scope)
            return
        }
        playFile(key, file, scope)
    }

    fun toggleRemote(
        key: String,
        filename: String,
        fetcher: suspend (String) -> File?,
        scope: CoroutineScope,
    ) {
        if (activeKey == key && player != null) {
            togglePauseResume(scope)
            return
        }
        stop()
        activeKey = key
        isLoading = true
        scope.launch {
            val file = fetcher(filename)
            if (activeKey != key) return@launch
            isLoading = false
            if (file != null && file.isFile && file.length() > 0L) {
                playFile(key, file, scope)
            } else {
                activeKey = null
            }
        }
    }

    private fun togglePauseResume(scope: CoroutineScope) {
        val mp = player ?: return
        if (mp.isPlaying) {
            mp.pause()
            isPlaying = false
            progressJob?.cancel()
        } else {
            mp.start()
            isPlaying = true
            startProgressLoop(scope)
        }
    }

    private fun playFile(key: String, file: File, scope: CoroutineScope) {
        stop()
        activeKey = key
        val mp = MediaPlayer()
        try {
            mp.setAudioAttributes(
                AudioAttributes.Builder()
                    .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                    .setUsage(AudioAttributes.USAGE_MEDIA)
                    .build(),
            )
            mp.setDataSource(file.absolutePath)
            mp.prepare()
            val dur = mp.duration.coerceAtLeast(0)
            player = mp
            durationMs = dur
            positionMs = 0
            mp.setOnCompletionListener {
                stop()
            }
            mp.start()
            isPlaying = true
            startProgressLoop(scope)
        } catch (_: Throwable) {
            runCatching { mp.release() }
            stop()
        }
    }

    private fun startProgressLoop(scope: CoroutineScope) {
        progressJob?.cancel()
        progressJob = scope.launch(Dispatchers.Main) {
            while (isActive && player != null && isPlaying) {
                positionMs = runCatching { player?.currentPosition ?: 0 }.getOrDefault(0)
                delay(120L)
            }
        }
    }
}

@Composable
fun VoiceNoteRecorderCard(
    recorder: VoiceNoteRecorder,
    isSpicy: Boolean,
    enabled: Boolean,
    modifier: Modifier = Modifier,
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val previewKey = "capture-preview"

    val micPermissionLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestPermission(),
    ) { granted ->
        if (granted) {
            recorder.start(scope)
        }
    }

    val content: @Composable () -> Unit = {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(14.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                SectionEyebrow(
                    text = "Voice Note (Optional)",
                    tint = if (isSpicy) ShmandelColors.SpicyAccentGlow else ShmandelColors.ChampagneRose,
                )
                Text(
                    text = if (recorder.isRecording) {
                        "${formatVoiceDuration(recorder.elapsedMs)} / 1:00"
                    } else if (recorder.recordedFile != null) {
                        formatVoiceDuration(recorder.recordedDurationMs)
                    } else {
                        "Up to 1:00"
                    },
                    fontFamily = FontFamily.Monospace,
                    fontSize = 11.sp,
                    color = if (recorder.isRecording) {
                        if (isSpicy) ShmandelColors.SpicyAccentGlow else ShmandelColors.AccentGlow
                    } else {
                        ShmandelColors.OnSurfaceMuted
                    },
                )
            }

            if (recorder.recordedFile != null && !recorder.isRecording) {
                val active = VoiceNotePlayer.activeKey == previewKey
                val playing = active && VoiceNotePlayer.isPlaying
                val progress = if (active && VoiceNotePlayer.durationMs > 0) {
                    (VoiceNotePlayer.positionMs.toFloat() / VoiceNotePlayer.durationMs.toFloat()).coerceIn(0f, 1f)
                } else {
                    0f
                }

                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Box(
                        modifier = Modifier
                            .size(42.dp)
                            .clip(CircleShape)
                            .background(if (isSpicy) ShmandelColors.SpicyAccent else ShmandelColors.Accent)
                            .liquidClickable(enabled = enabled) {
                                recorder.recordedFile?.let { file ->
                                    VoiceNotePlayer.toggleLocal(previewKey, file, scope)
                                }
                            },
                        contentAlignment = Alignment.Center,
                    ) {
                        Text(
                            text = if (playing) "❚❚" else "▶",
                            fontSize = 13.sp,
                            fontWeight = FontWeight.Bold,
                            color = if (isSpicy) ShmandelColors.SpicyOnAccent else ShmandelColors.OnAccent,
                        )
                    }

                    Column(
                        modifier = Modifier.weight(1f),
                        verticalArrangement = Arrangement.spacedBy(5.dp),
                    ) {
                        Box(
                            modifier = Modifier
                                .fillMaxWidth()
                                .height(6.dp)
                                .clip(RoundedCornerShape(999.dp))
                                .background(ShmandelColors.SurfaceVariant),
                        ) {
                            Box(
                                modifier = Modifier
                                    .fillMaxWidth(progress.coerceAtLeast(0.03f))
                                    .fillMaxHeight()
                                    .clip(RoundedCornerShape(999.dp))
                                    .background(if (isSpicy) ShmandelColors.SpicyAccentGlow else ShmandelColors.AccentGlow),
                            )
                        }
                        Text(
                            text = if (playing) "Playing preview..." else "Voice note attached",
                            style = MaterialTheme.typography.bodySmall,
                            color = ShmandelColors.OnSurfaceMuted,
                        )
                    }

                    Box(
                        modifier = Modifier
                            .clip(RoundedCornerShape(999.dp))
                            .background(ShmandelColors.SurfaceElevated)
                            .border(0.8.dp, ShmandelColors.ChampagneRose.copy(alpha = 0.35f), RoundedCornerShape(999.dp))
                            .liquidClickable(enabled = enabled) { recorder.clear() }
                            .padding(horizontal = 12.dp, vertical = 8.dp),
                    ) {
                        Text(
                            text = "Remove",
                            style = MaterialTheme.typography.labelSmall,
                            color = ShmandelColors.ChampagneRose,
                        )
                    }
                }
            } else {
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(46.dp)
                        .clip(RoundedCornerShape(999.dp))
                        .background(
                            when {
                                recorder.isRecording -> ShmandelColors.SpicyAccent
                                isSpicy -> ShmandelColors.SpicySurfaceElevated
                                else -> ShmandelColors.SurfaceElevated
                            }
                        )
                        .border(
                            0.9.dp,
                            (if (isSpicy || recorder.isRecording) ShmandelColors.SpicyAccentGlow else ShmandelColors.ChampagneRose)
                                .copy(alpha = 0.45f),
                            RoundedCornerShape(999.dp),
                        )
                        .liquidClickable(enabled = enabled) {
                            if (recorder.isRecording) {
                                recorder.stop()
                            } else {
                                val granted = ContextCompat.checkSelfPermission(
                                    context,
                                    Manifest.permission.RECORD_AUDIO,
                                ) == PackageManager.PERMISSION_GRANTED
                                if (granted) {
                                    recorder.start(scope)
                                } else {
                                    micPermissionLauncher.launch(Manifest.permission.RECORD_AUDIO)
                                }
                            }
                        },
                    contentAlignment = Alignment.Center,
                ) {
                    Text(
                        text = if (recorder.isRecording) "● Stop Recording" else "● Record Voice Note",
                        style = MaterialTheme.typography.labelLarge,
                        color = if (recorder.isRecording) ShmandelColors.SpicyOnAccent else ShmandelColors.ChampagneRose,
                    )
                }
            }

            recorder.errorMsg?.let { msg ->
                Text(
                    text = msg,
                    style = MaterialTheme.typography.bodySmall,
                    color = ShmandelColors.AccentGlow,
                )
            }
        }
    }

    if (isSpicy) {
        RedRoomGlassCard(
            modifier = modifier.fillMaxWidth(),
            shape = RoundedCornerShape(20.dp),
            tintAlpha = 0.72f,
            vineIntensity = 0.45f,
        ) {
            content()
        }
    } else {
        LiquidGlass(
            modifier = modifier.fillMaxWidth(),
            shape = RoundedCornerShape(20.dp),
            tintAlpha = 0.78f,
        ) {
            content()
        }
    }
}

@Composable
fun VoiceNotePlayerPill(
    playbackKey: String,
    audioFilename: String?,
    durationMs: Int?,
    isSpicy: Boolean,
    revealed: Boolean,
    onFetchAudio: (suspend (String) -> File?)?,
    modifier: Modifier = Modifier,
) {
    if (audioFilename.isNullOrBlank()) return
    val scope = rememberCoroutineScope()
    val locked = isSpicy && !revealed

    LaunchedEffect(locked, playbackKey) {
        if (locked && VoiceNotePlayer.activeKey == playbackKey) {
            VoiceNotePlayer.stop()
        }
    }

    DisposableEffect(playbackKey) {
        onDispose {
            if (VoiceNotePlayer.activeKey == playbackKey) {
                VoiceNotePlayer.stop()
            }
        }
    }

    val isActive = VoiceNotePlayer.activeKey == playbackKey
    val isPlaying = isActive && VoiceNotePlayer.isPlaying
    val isLoading = isActive && VoiceNotePlayer.isLoading
    val totalMs = if (isActive && VoiceNotePlayer.durationMs > 0) {
        VoiceNotePlayer.durationMs
    } else {
        durationMs ?: 0
    }
    val progress = if (isActive && totalMs > 0) {
        (VoiceNotePlayer.positionMs.toFloat() / totalMs.toFloat()).coerceIn(0f, 1f)
    } else {
        0f
    }

    val pillBg = if (isSpicy) ShmandelColors.SpicySurfaceElevated else ShmandelColors.SurfaceElevated
    val pillBorder = (if (isSpicy) ShmandelColors.SpicyOutline else ShmandelColors.ChampagneRose).copy(alpha = 0.42f)
    val accentColor = if (isSpicy) ShmandelColors.SpicyAccentGlow else ShmandelColors.AccentGlow

    Row(
        modifier = modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(999.dp))
            .background(pillBg.copy(alpha = 0.92f))
            .border(0.9.dp, pillBorder, RoundedCornerShape(999.dp))
            .liquidClickable(enabled = !locked && onFetchAudio != null) {
                val fetcher = onFetchAudio ?: return@liquidClickable
                VoiceNotePlayer.toggleRemote(playbackKey, audioFilename, fetcher, scope)
            }
            .padding(horizontal = 10.dp, vertical = 8.dp),
        horizontalArrangement = Arrangement.spacedBy(10.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(
            modifier = Modifier
                .size(36.dp)
                .clip(CircleShape)
                .background(
                    if (locked) {
                        ShmandelColors.SpicySurface
                    } else if (isSpicy) {
                        ShmandelColors.SpicyAccent
                    } else {
                        ShmandelColors.Accent
                    }
                ),
            contentAlignment = Alignment.Center,
        ) {
            if (isLoading) {
                CircularProgressIndicator(
                    color = ShmandelColors.OnAccent,
                    strokeWidth = 2.dp,
                    modifier = Modifier.size(16.dp),
                )
            } else {
                Text(
                    text = if (locked) "🔒" else if (isPlaying) "❚❚" else "▶",
                    fontSize = 12.sp,
                    fontWeight = FontWeight.Bold,
                    color = if (isSpicy) ShmandelColors.SpicyOnAccent else ShmandelColors.OnAccent,
                )
            }
        }

        Column(
            modifier = Modifier.weight(1f),
            verticalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            Text(
                text = when {
                    locked -> "Sealed voice note · Hold to hear"
                    isPlaying -> "Playing voice note..."
                    else -> "Voice note"
                },
                style = MaterialTheme.typography.labelMedium,
                color = if (locked) ShmandelColors.SpicyTextMuted else ShmandelColors.OnBackground,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(4.dp)
                    .clip(RoundedCornerShape(999.dp))
                    .background(ShmandelColors.SurfaceVariant),
            ) {
                if (!locked) {
                    Box(
                        modifier = Modifier
                            .fillMaxWidth(progress.coerceAtLeast(0.02f))
                            .fillMaxHeight()
                            .clip(RoundedCornerShape(999.dp))
                            .background(accentColor),
                    )
                }
            }
        }

        Text(
            text = if (locked) {
                "••:••"
            } else if (isActive && VoiceNotePlayer.positionMs > 0) {
                "${formatVoiceDuration(VoiceNotePlayer.positionMs)} / ${formatVoiceDuration(totalMs)}"
            } else if (totalMs > 0) {
                formatVoiceDuration(totalMs)
            } else {
                "0:00"
            },
            fontFamily = FontFamily.Monospace,
            fontSize = 10.5.sp,
            color = ShmandelColors.ChampagneRose,
            modifier = Modifier.padding(end = 4.dp),
        )
    }
}
