package com.shmandel.app.feature.darkroom

import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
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
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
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
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.core.content.FileProvider
import coil.compose.AsyncImage
import com.shmandel.app.core.network.ShmandelRepository
import com.shmandel.app.core.theme.ShmandelColors
import kotlinx.coroutines.launch
import java.io.File

@Composable
fun CaptureScreen(
    repository: ShmandelRepository,
    relicId: String?,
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
                Text(
                    text = if (relicId != null) "Expose Your Frame" else "New Polaroid",
                    style = MaterialTheme.typography.headlineSmall,
                    color = ShmandelColors.OnBackground,
                )
                OutlinedButton(onClick = onCancel, enabled = !uploading) {
                    Text("Close")
                }
            }

            Spacer(modifier = Modifier.height(16.dp))

            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .aspectRatio(1f)
                    .clip(RoundedCornerShape(16.dp))
                    .background(ShmandelColors.Surface),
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
                    Column(horizontalAlignment = Alignment.CenterHorizontally) {
                        Text(
                            text = "No exposure yet",
                            style = MaterialTheme.typography.bodyMedium,
                            color = ShmandelColors.OnSurfaceMuted,
                        )
                        Spacer(modifier = Modifier.height(12.dp))
                        Button(
                            onClick = { launchCamera() },
                            colors = ButtonDefaults.buttonColors(
                                containerColor = ShmandelColors.Accent,
                                contentColor = ShmandelColors.OnAccent,
                            ),
                        ) {
                            Text("Take Picture")
                        }
                    }
                }
            }

            Spacer(modifier = Modifier.height(16.dp))

            OutlinedTextField(
                value = caption,
                onValueChange = { caption = it },
                label = { Text("Caption") },
                singleLine = true,
                enabled = !uploading,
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
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            if (capturedFile != null) {
                OutlinedButton(
                    onClick = { launchCamera() },
                    enabled = !uploading,
                    modifier = Modifier.weight(1f),
                ) {
                    Text("Retake")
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
                colors = ButtonDefaults.buttonColors(
                    containerColor = ShmandelColors.Accent,
                    contentColor = ShmandelColors.OnAccent,
                ),
                modifier = Modifier.weight(1f),
            ) {
                if (uploading) {
                    CircularProgressIndicator(
                        color = ShmandelColors.OnAccent,
                        strokeWidth = 2.dp,
                    )
                } else {
                    Text(if (relicId != null) "Develop Relic" else "Send to Darkroom")
                }
            }
        }
    }
}
