package com.shmandel.app.feature.darkroom

import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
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
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.core.content.FileProvider
import coil.compose.AsyncImage
import com.shmandel.app.core.network.ShmandelRepository
import com.shmandel.app.core.theme.ShmandelColors
import com.shmandel.app.core.theme.ShmandelIcons
import kotlinx.coroutines.launch
import java.io.File

@Composable
fun CaptureScreen(
    repository: ShmandelRepository,
    relicId: String?,
    questId: String? = null,
    onDone: () -> Unit,
    onCancel: () -> Unit,
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()

    var pendingFile by remember { mutableStateOf<File?>(null) }
    var capturedFile by remember { mutableStateOf<File?>(null) }
    var capturedUri by remember { mutableStateOf<Uri?>(null) }
    var caption by remember { mutableStateOf("") }
    var uploading by remember { mutableStateOf(false) }
    var errorMsg by remember { mutableStateOf<String?>(null) }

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

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(ShmandelColors.Background)
            .padding(20.dp),
        verticalArrangement = Arrangement.SpaceBetween,
    ) {
        Column {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Column {
                    Text(
                        text = if (relicId != null) "Expose your frame" else "New Polaroid",
                        style = MaterialTheme.typography.headlineSmall,
                        color = ShmandelColors.OnBackground,
                    )
                    Text(
                        text = if (relicId != null) "Seals and reveals both exposures" else "Stays hidden until partner responds",
                        style = MaterialTheme.typography.bodySmall,
                        color = ShmandelColors.OnSurfaceMuted,
                    )
                }
                Surface(
                    onClick = onCancel,
                    enabled = !uploading,
                    shape = RoundedCornerShape(999.dp),
                    color = ShmandelColors.Surface,
                    border = BorderStroke(1.dp, ShmandelColors.Outline),
                ) {
                    Text(
                        text = "Close",
                        style = MaterialTheme.typography.labelMedium,
                        color = ShmandelColors.OnSurfaceMuted,
                        modifier = Modifier.padding(horizontal = 14.dp, vertical = 8.dp),
                    )
                }
            }

            Spacer(modifier = Modifier.height(20.dp))

            // Viewfinder mat
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .aspectRatio(0.92f)
                    .clip(RoundedCornerShape(22.dp))
                    .background(ShmandelColors.Surface)
                    .border(1.dp, ShmandelColors.Outline, RoundedCornerShape(22.dp)),
                contentAlignment = Alignment.Center,
            ) {
                if (capturedUri != null) {
                    AsyncImage(
                        model = capturedUri,
                        contentDescription = "Captured photo",
                        contentScale = ContentScale.Crop,
                        modifier = Modifier.fillMaxSize(),
                    )
                } else {
                    val accent = ShmandelColors.Accent
                    val outline = ShmandelColors.Outline
                    Canvas(modifier = Modifier.fillMaxSize()) {
                        val pad = 24.dp.toPx()
                        val arm = 22.dp.toPx()
                        val sw = 1.8.dp.toPx()
                        // Corner focus brackets
                        drawLine(accent.copy(alpha = 0.65f), Offset(pad, pad), Offset(pad + arm, pad), sw, StrokeCap.Round)
                        drawLine(accent.copy(alpha = 0.65f), Offset(pad, pad), Offset(pad, pad + arm), sw, StrokeCap.Round)
                        drawLine(accent.copy(alpha = 0.65f), Offset(size.width - pad, pad), Offset(size.width - pad - arm, pad), sw, StrokeCap.Round)
                        drawLine(accent.copy(alpha = 0.65f), Offset(size.width - pad, pad), Offset(size.width - pad, pad + arm), sw, StrokeCap.Round)
                        drawLine(accent.copy(alpha = 0.65f), Offset(pad, size.height - pad), Offset(pad + arm, size.height - pad), sw, StrokeCap.Round)
                        drawLine(accent.copy(alpha = 0.65f), Offset(pad, size.height - pad), Offset(pad, size.height - pad - arm), sw, StrokeCap.Round)
                        drawLine(accent.copy(alpha = 0.65f), Offset(size.width - pad, size.height - pad), Offset(size.width - pad - arm, size.height - pad), sw, StrokeCap.Round)
                        drawLine(accent.copy(alpha = 0.65f), Offset(size.width - pad, size.height - pad), Offset(size.width - pad, size.height - pad - arm), sw, StrokeCap.Round)
                        // Subtle rule-of-thirds guides
                        drawLine(outline.copy(alpha = 0.5f), Offset(size.width / 3f, pad), Offset(size.width / 3f, size.height - pad), 1f)
                        drawLine(outline.copy(alpha = 0.5f), Offset(size.width * 2f / 3f, pad), Offset(size.width * 2f / 3f, size.height - pad), 1f)
                    }
                    Column(
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.spacedBy(14.dp),
                    ) {
                        Box(
                            modifier = Modifier
                                .size(72.dp)
                                .clip(CircleShape)
                                .background(ShmandelColors.SurfaceVariant)
                                .border(1.5.dp, ShmandelColors.Accent.copy(alpha = 0.7f), CircleShape)
                                .clickable { launchCamera() },
                            contentAlignment = Alignment.Center,
                        ) {
                            Box(
                                modifier = Modifier
                                    .size(56.dp)
                                    .clip(CircleShape)
                                    .background(ShmandelColors.Accent),
                                contentAlignment = Alignment.Center,
                            ) {
                                ShmandelIcons.Shutter(color = ShmandelColors.OnAccent, size = 26.dp)
                            }
                        }
                        Text(
                            text = "Tap to open camera",
                            style = MaterialTheme.typography.bodySmall,
                            color = ShmandelColors.OnSurfaceMuted,
                        )
                    }
                }
            }

            Spacer(modifier = Modifier.height(16.dp))

            OutlinedTextField(
                value = caption,
                onValueChange = { caption = it },
                placeholder = { Text("Write a short note for this frame...", color = ShmandelColors.OnSurfaceMuted) },
                singleLine = true,
                enabled = !uploading,
                shape = RoundedCornerShape(14.dp),
                colors = OutlinedTextFieldDefaults.colors(
                    focusedBorderColor = ShmandelColors.Accent,
                    unfocusedBorderColor = ShmandelColors.Outline,
                    focusedContainerColor = ShmandelColors.Surface,
                    unfocusedContainerColor = ShmandelColors.Surface,
                    focusedTextColor = ShmandelColors.OnBackground,
                    unfocusedTextColor = ShmandelColors.OnBackground,
                ),
                modifier = Modifier.fillMaxWidth(),
            )

            if (errorMsg != null) {
                Spacer(modifier = Modifier.height(8.dp))
                Text(
                    text = errorMsg!!,
                    style = MaterialTheme.typography.bodySmall,
                    color = ShmandelColors.Accent,
                )
            }
        }

        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            if (capturedFile != null) {
                OutlinedButton(
                    onClick = { launchCamera() },
                    enabled = !uploading,
                    shape = RoundedCornerShape(14.dp),
                    border = BorderStroke(1.dp, ShmandelColors.Outline),
                    modifier = Modifier
                        .weight(1f)
                        .height(52.dp),
                ) {
                    Text("Retake", color = ShmandelColors.OnBackground)
                }
            }
            Button(
                onClick = {
                    val file = capturedFile ?: return@Button
                    uploading = true
                    errorMsg = null
                    scope.launch {
                        runCatching {
                            repository.uploadRelic(
                                jpegFile = file,
                                caption = caption.trim(),
                                relicId = relicId,
                                questId = questId,
                            )
                        }.onSuccess {
                            uploading = false
                            onDone()
                        }.onFailure { err ->
                            uploading = false
                            errorMsg = err.message ?: "Upload failed"
                        }
                    }
                },
                enabled = capturedFile != null && !uploading,
                shape = RoundedCornerShape(14.dp),
                colors = ButtonDefaults.buttonColors(
                    containerColor = ShmandelColors.Accent,
                    contentColor = ShmandelColors.OnAccent,
                    disabledContainerColor = ShmandelColors.SurfaceVariant,
                    disabledContentColor = ShmandelColors.OnSurfaceMuted,
                ),
                modifier = Modifier
                    .weight(1f)
                    .height(52.dp),
            ) {
                if (uploading) {
                    CircularProgressIndicator(
                        color = ShmandelColors.OnAccent,
                        strokeWidth = 2.dp,
                        modifier = Modifier.size(20.dp),
                    )
                } else {
                    Text(
                        text = if (relicId != null) "Develop relic" else "Send to darkroom",
                        style = MaterialTheme.typography.labelLarge,
                    )
                }
            }
        }
    }
}
