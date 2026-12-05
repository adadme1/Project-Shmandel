package com.shmandel.app.feature.forge

import android.Manifest
import android.annotation.SuppressLint
import android.content.pm.PackageManager
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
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
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.core.content.ContextCompat
import com.google.android.gms.location.LocationServices
import com.google.android.gms.location.Priority
import com.shmandel.app.core.db.QuestEntity
import com.shmandel.app.core.network.ShmandelRepository
import com.shmandel.app.core.network.parseWaypoints
import com.shmandel.app.core.theme.ShmandelColors
import com.shmandel.app.core.theme.ShmandelIcons
import kotlinx.coroutines.launch

@Composable
fun QuestScreen(
    quest: QuestEntity,
    repository: ShmandelRepository,
    onSnapForQuest: (String) -> Unit,
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val waypoints = remember(quest.waypointsJson) { parseWaypoints(quest.waypointsJson) }
    var checkingIn by remember { mutableStateOf(false) }
    var feedback by remember { mutableStateOf<String?>(null) }

    @SuppressLint("MissingPermission")
    fun performOneShotCheckin() {
        checkingIn = true
        feedback = "Acquiring GPS fix..."
        val client = LocationServices.getFusedLocationProviderClient(context)
        client.getCurrentLocation(Priority.PRIORITY_HIGH_ACCURACY, null)
            .addOnSuccessListener { loc ->
                if (loc != null) {
                    scope.launch {
                        runCatching { repository.checkinQuest(quest.id, loc.latitude, loc.longitude) }
                            .onSuccess { updated ->
                                feedback = if (updated.status == "COMPLETED") {
                                    "Quest completed"
                                } else {
                                    "Checked in — next waypoint unlocked"
                                }
                            }
                            .onFailure { feedback = it.message ?: "Check-in failed" }
                        checkingIn = false
                    }
                } else {
                    client.lastLocation.addOnSuccessListener { last ->
                        if (last != null) {
                            scope.launch {
                                runCatching { repository.checkinQuest(quest.id, last.latitude, last.longitude) }
                                    .onSuccess { feedback = "Checked in" }
                                    .onFailure { feedback = it.message ?: "Check-in failed" }
                                checkingIn = false
                            }
                        } else {
                            feedback = "Location unavailable. Set GPS on device."
                            checkingIn = false
                        }
                    }.addOnFailureListener {
                        feedback = "Location error: ${it.message}"
                        checkingIn = false
                    }
                }
            }
            .addOnFailureListener {
                feedback = "Location error: ${it.message}"
                checkingIn = false
            }
    }

    val permissionLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestMultiplePermissions()
    ) { grants ->
        val ok = grants[Manifest.permission.ACCESS_FINE_LOCATION] == true ||
            grants[Manifest.permission.ACCESS_COARSE_LOCATION] == true
        if (ok) performOneShotCheckin() else feedback = "Location permission required for check-in."
    }

    val totalSteps = waypoints.size.coerceAtLeast(1)

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(ShmandelColors.Background)
            .verticalScroll(rememberScrollState())
            .padding(start = 16.dp, end = 16.dp, top = 20.dp, bottom = 104.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        Column {
            Text(
                text = "Expedition",
                style = MaterialTheme.typography.headlineLarge,
                color = ShmandelColors.OnBackground,
            )
            Spacer(modifier = Modifier.height(2.dp))
            Text(
                text = "Active quest route",
                style = MaterialTheme.typography.bodySmall,
                color = ShmandelColors.OnSurfaceMuted,
            )
        }

        // Expedition Dossier Hero Card
        Surface(
            modifier = Modifier.fillMaxWidth(),
            shape = RoundedCornerShape(24.dp),
            color = ShmandelColors.Surface,
            border = BorderStroke(1.dp, ShmandelColors.Accent.copy(alpha = 0.4f)),
        ) {
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .background(
                        Brush.radialGradient(
                            colors = listOf(ShmandelColors.Accent.copy(alpha = 0.16f), Color.Transparent),
                            center = Offset(720f, 60f),
                            radius = 520f,
                        )
                    )
            ) {
                val accent = ShmandelColors.Accent
                val outline = ShmandelColors.Outline
                Canvas(
                    modifier = Modifier
                        .matchParentSize()
                ) {
                    val cx = size.width - 52.dp.toPx()
                    val cy = 52.dp.toPx()
                    drawCircle(outline, radius = 44.dp.toPx(), center = Offset(cx, cy), style = Stroke(1.dp.toPx()))
                    drawCircle(accent.copy(alpha = 0.3f), radius = 26.dp.toPx(), center = Offset(cx, cy), style = Stroke(1.2.dp.toPx()))
                    drawCircle(accent, radius = 3.5.dp.toPx(), center = Offset(cx, cy))
                }

                Column(
                    modifier = Modifier.padding(20.dp),
                    verticalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    Row(
                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Surface(
                            shape = RoundedCornerShape(999.dp),
                            color = ShmandelColors.Accent.copy(alpha = 0.16f),
                        ) {
                            Text(
                                text = if (quest.fogOfWar) "Fog of War" else "Open Route",
                                style = MaterialTheme.typography.labelMedium,
                                color = ShmandelColors.Accent,
                                modifier = Modifier.padding(horizontal = 10.dp, vertical = 4.dp),
                            )
                        }
                        Text(
                            text = "Step ${(quest.currentStep + 1).coerceAtMost(totalSteps)} of $totalSteps",
                            style = MaterialTheme.typography.labelSmall,
                            color = ShmandelColors.OnSurfaceMuted,
                        )
                    }

                    Text(
                        text = quest.title,
                        style = MaterialTheme.typography.headlineMedium,
                        color = ShmandelColors.OnBackground,
                    )

                    // Segmented progress track
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(6.dp),
                    ) {
                        for (step in 0 until totalSteps) {
                            val color = when {
                                step < quest.currentStep -> ShmandelColors.Accent
                                step == quest.currentStep -> ShmandelColors.Accent.copy(alpha = 0.6f)
                                else -> ShmandelColors.SurfaceElevated
                            }
                            Box(
                                modifier = Modifier
                                    .weight(1f)
                                    .height(4.dp)
                                    .clip(RoundedCornerShape(999.dp))
                                    .background(color),
                            )
                        }
                    }
                }
            }
        }

        // Connected Vertical Route Timeline
        Column(verticalArrangement = Arrangement.spacedBy(0.dp)) {
            waypoints.forEachIndexed { idx, wp ->
                val isCurrent = wp.seq == quest.currentStep
                val isDone = wp.seq < quest.currentStep
                val isVeiled = wp.title == "???"
                val isLast = idx == waypoints.lastIndex

                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(IntrinsicSize.Min),
                    horizontalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    // Left timeline rail
                    Column(
                        horizontalAlignment = Alignment.CenterHorizontally,
                        modifier = Modifier
                            .width(24.dp)
                            .fillMaxHeight(),
                    ) {
                        Spacer(modifier = Modifier.height(16.dp))
                        Box(
                            modifier = Modifier
                                .size(if (isCurrent) 16.dp else 12.dp)
                                .clip(CircleShape)
                                .background(
                                    when {
                                        isDone -> ShmandelColors.Accent
                                        isCurrent -> ShmandelColors.Accent.copy(alpha = 0.25f)
                                        else -> ShmandelColors.SurfaceVariant
                                    }
                                )
                                .border(
                                    width = if (isCurrent) 2.dp else 1.dp,
                                    color = if (isCurrent || isDone) ShmandelColors.Accent else ShmandelColors.Outline,
                                    shape = CircleShape,
                                ),
                            contentAlignment = Alignment.Center,
                        ) {
                            if (isCurrent) {
                                Box(
                                    modifier = Modifier
                                        .size(6.dp)
                                        .clip(CircleShape)
                                        .background(ShmandelColors.Accent),
                                )
                            }
                        }
                        if (!isLast) {
                            Box(
                                modifier = Modifier
                                    .width(1.5.dp)
                                    .weight(1f)
                                    .background(
                                        if (isDone) ShmandelColors.Accent.copy(alpha = 0.5f) else ShmandelColors.Outline
                                    ),
                            )
                        }
                    }

                    // Right waypoint card
                    Surface(
                        modifier = Modifier
                            .weight(1f)
                            .padding(bottom = if (isLast) 0.dp else 12.dp),
                        shape = RoundedCornerShape(18.dp),
                        color = when {
                            isCurrent -> ShmandelColors.SurfaceVariant
                            else -> ShmandelColors.Surface
                        },
                        border = BorderStroke(
                            width = 1.dp,
                            color = if (isCurrent) ShmandelColors.Accent.copy(alpha = 0.65f) else ShmandelColors.Outline,
                        ),
                    ) {
                        Column(
                            modifier = Modifier.padding(16.dp),
                            verticalArrangement = Arrangement.spacedBy(6.dp),
                        ) {
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                Text(
                                    text = if (isVeiled) "Hidden waypoint" else wp.title,
                                    style = MaterialTheme.typography.titleMedium,
                                    color = if (isVeiled) ShmandelColors.OnSurfaceMuted else ShmandelColors.OnBackground,
                                )
                                Text(
                                    text = when {
                                        isDone -> "Done"
                                        isCurrent -> "Now"
                                        else -> "Locked"
                                    },
                                    style = MaterialTheme.typography.labelSmall,
                                    color = if (isCurrent || isDone) ShmandelColors.Accent else ShmandelColors.OnSurfaceMuted,
                                )
                            }

                            if (wp.clue.isNotBlank()) {
                                Text(
                                    text = wp.clue,
                                    style = MaterialTheme.typography.bodySmall,
                                    color = ShmandelColors.OnSurfaceMuted,
                                )
                            }

                            if (wp.lat != null && wp.lng != null) {
                                Surface(
                                    shape = RoundedCornerShape(8.dp),
                                    color = ShmandelColors.Background.copy(alpha = 0.55f),
                                    border = BorderStroke(1.dp, ShmandelColors.Outline),
                                ) {
                                    Text(
                                        text = "%.5f, %.5f".format(wp.lat, wp.lng),
                                        style = MaterialTheme.typography.labelSmall,
                                        color = ShmandelColors.OnSurfaceMuted,
                                        modifier = Modifier.padding(horizontal = 8.dp, vertical = 4.dp),
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }

        feedback?.let {
            Surface(
                modifier = Modifier.fillMaxWidth(),
                shape = RoundedCornerShape(12.dp),
                color = ShmandelColors.SurfaceVariant,
                border = BorderStroke(1.dp, ShmandelColors.Accent.copy(alpha = 0.4f)),
            ) {
                Text(
                    text = it,
                    style = MaterialTheme.typography.bodySmall,
                    color = ShmandelColors.Accent,
                    modifier = Modifier.padding(horizontal = 14.dp, vertical = 10.dp),
                )
            }
        }

        // Actions
        Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Button(
                onClick = {
                    val fine = ContextCompat.checkSelfPermission(context, Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED
                    val coarse = ContextCompat.checkSelfPermission(context, Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED
                    if (fine || coarse) {
                        performOneShotCheckin()
                    } else {
                        permissionLauncher.launch(
                            arrayOf(
                                Manifest.permission.ACCESS_FINE_LOCATION,
                                Manifest.permission.ACCESS_COARSE_LOCATION,
                            )
                        )
                    }
                },
                enabled = !checkingIn,
                shape = RoundedCornerShape(16.dp),
                modifier = Modifier
                    .fillMaxWidth()
                    .height(52.dp),
                colors = ButtonDefaults.buttonColors(
                    containerColor = ShmandelColors.Accent,
                    contentColor = ShmandelColors.OnAccent,
                ),
            ) {
                ShmandelIcons.Target(color = ShmandelColors.OnAccent, size = 18.dp)
                Spacer(modifier = Modifier.width(8.dp))
                Text(
                    text = if (checkingIn) "Verifying location..." else "Check in (< 150m)",
                    style = MaterialTheme.typography.labelLarge,
                )
            }

            OutlinedButton(
                onClick = { onSnapForQuest(quest.id) },
                shape = RoundedCornerShape(16.dp),
                border = BorderStroke(1.dp, ShmandelColors.Outline),
                modifier = Modifier
                    .fillMaxWidth()
                    .height(50.dp),
            ) {
                ShmandelIcons.Shutter(color = ShmandelColors.OnBackground, size = 18.dp)
                Spacer(modifier = Modifier.width(8.dp))
                Text(
                    text = "Snap quest relic",
                    style = MaterialTheme.typography.labelLarge,
                    color = ShmandelColors.OnBackground,
                )
            }
        }
    }
}
