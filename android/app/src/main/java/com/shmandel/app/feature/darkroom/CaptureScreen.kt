package com.shmandel.app.feature.darkroom

import android.Manifest
import android.content.pm.PackageManager
import android.net.Uri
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
import androidx.compose.runtime.getValue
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
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.FileProvider
import coil.compose.AsyncImage
import com.shmandel.app.core.network.ShmandelRepository
import com.shmandel.app.core.theme.LiquidGlass
import com.shmandel.app.core.theme.ShmandelColors
import com.shmandel.app.core.theme.ShmandelIcons
import com.shmandel.app.core.theme.liquidClickable
import kotlinx.coroutines.launch
import java.io.File

@Composable
fun CaptureScreen(
    repository: ShmandelRepository,
    relicId: String?,
    questId: String? = null,
    initialSource: String? = null,
    onDone: () -> Unit,
    onCancel: () -> Unit,
) {
    val context = LocalContext.current
    val focusManager = LocalFocusManager.current
    val scope = rememberCoroutineScope()

    var pendingFile by remember { mutableStateOf<File?>(null) }
    var capturedFile by remember { mutableStateOf<File?>(null) }
    var capturedUri by remember { mutableStateOf<Uri?>(null) }
    var caption by remember { mutableStateOf("") }
    var uploading by remember { mutableStateOf(false) }
    var flipping by remember { mutableStateOf(false) }
    var errorMsg by remember { mutableStateOf<String?>(null) }
    var attachLocation by remember { mutableStateOf(hasLocationPermission(context)) }
    var didAutoOpen by remember { mutableStateOf(false) }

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

    LaunchedEffect(initialSource, relicId, questId) {
        if (didAutoOpen || capturedFile != null || initialSource == null) return@LaunchedEffect
        didAutoOpen = true
        when (initialSource) {
            "camera" -> launchCamera()
            "library" -> pickImageLauncher.launch("image/*")
        }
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
                Text(
                    text = if (relicId != null) "Reveal moment" else "New photo",
                    style = MaterialTheme.typography.headlineMedium,
                    color = ShmandelColors.OnBackground,
                )
                LiquidGlass(
                    modifier = Modifier.liquidClickable(enabled = !uploading, onClick = onCancel),
                    shape = RoundedCornerShape(999.dp),
                ) {
                    Text(
                        text = "Cancel",
                        style = MaterialTheme.typography.labelMedium,
                        color = ShmandelColors.OnSurfaceMuted,
                        modifier = Modifier.padding(horizontal = 14.dp, vertical = 8.dp),
                    )
                }
            }

            Spacer(modifier = Modifier.height(18.dp))

            LiquidGlass(
                modifier = Modifier
                    .fillMaxWidth()
                    .aspectRatio(0.86f)
                    .liquidClickable(enabled = capturedUri == null) { launchCamera() },
                shape = RoundedCornerShape(26.dp),
                tintAlpha = 0.45f,
            ) {
                if (capturedUri != null) {
                    Box(modifier = Modifier.fillMaxSize()) {
                        AsyncImage(
                            model = capturedUri,
                            contentDescription = "Captured photo",
                            contentScale = ContentScale.Crop,
                            modifier = Modifier.fillMaxSize(),
                        )
                        Box(
                            modifier = Modifier
                                .align(Alignment.TopEnd)
                                .padding(12.dp)
                                .size(40.dp)
                                .clip(CircleShape)
                                .background(Color.Black.copy(alpha = 0.58f))
                                .border(1.dp, Color.White.copy(alpha = 0.25f), CircleShape)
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
                                color = Color.White,
                                fontSize = 16.sp,
                            )
                        }
                    }
                } else {
                    Column(
                        modifier = Modifier.align(Alignment.Center),
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.spacedBy(14.dp),
                    ) {
                        LiquidGlass(
                            modifier = Modifier.size(68.dp),
                            shape = CircleShape,
                            highlighted = true,
                        ) {
                            Box(
                                modifier = Modifier.fillMaxSize(),
                                contentAlignment = Alignment.Center,
                            ) {
                                ShmandelIcons.Camera(color = ShmandelColors.Accent, size = 26.dp)
                            }
                        }
                        Text(
                            text = "Tap to open camera",
                            style = MaterialTheme.typography.bodyMedium,
                            color = ShmandelColors.OnSurfaceMuted,
                        )
                    }
                }
            }

            Spacer(modifier = Modifier.height(16.dp))

            OutlinedTextField(
                value = caption,
                onValueChange = { caption = it },
                placeholder = { Text("Add a caption...", color = ShmandelColors.OnSurfaceMuted) },
                singleLine = true,
                enabled = !uploading,
                keyboardOptions = KeyboardOptions(imeAction = ImeAction.Done),
                keyboardActions = KeyboardActions(onDone = { focusManager.clearFocus() }),
                shape = RoundedCornerShape(18.dp),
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

            Spacer(modifier = Modifier.height(12.dp))
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(
                    text = "Attach GPS pin",
                    style = MaterialTheme.typography.bodyMedium,
                    color = ShmandelColors.OnBackground,
                )
                Switch(
                    checked = attachLocation,
                    enabled = !uploading,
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
                    color = ShmandelColors.Accent,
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
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(52.dp)
                    .clip(RoundedCornerShape(999.dp))
                    .background(
                        if (canUpload) {
                            Brush.verticalGradient(listOf(ShmandelColors.Accent, ShmandelColors.Accent.copy(alpha = 0.8f)))
                        } else {
                            Brush.verticalGradient(listOf(ShmandelColors.SurfaceVariant.copy(alpha = 0.6f), ShmandelColors.SurfaceVariant.copy(alpha = 0.4f)))
                        }
                    )
                    .liquidClickable(enabled = canUpload) {
                        focusManager.clearFocus()
                        val file = capturedFile ?: return@liquidClickable
                        uploading = true
                        errorMsg = null
                        scope.launch {
                            runCatching {
                                val jpeg = prepareUploadFile(context, file)
                                val coord = if (attachLocation) requestOneShotLocation(context) else null
                                repository.uploadRelic(
                                    jpegFile = jpeg,
                                    caption = caption.trim(),
                                    relicId = relicId,
                                    questId = questId,
                                    lat = coord?.first,
                                    lng = coord?.second,
                                )
                            }.onSuccess {
                                uploading = false
                                onDone()
                            }.onFailure { err ->
                                uploading = false
                                errorMsg = repository.formatApiError(err)
                            }
                        }
                    },
                contentAlignment = Alignment.Center,
            ) {
                if (uploading) {
                    CircularProgressIndicator(
                        color = ShmandelColors.OnAccent,
                        strokeWidth = 2.dp,
                        modifier = Modifier.size(18.dp),
                    )
                } else {
                    Text(
                        text = if (relicId != null) "Reveal both photos" else "Send photo",
                        style = MaterialTheme.typography.labelLarge,
                        color = if (canUpload) ShmandelColors.OnAccent else ShmandelColors.OnSurfaceMuted,
                    )
                }
            }
        }
    }
}
