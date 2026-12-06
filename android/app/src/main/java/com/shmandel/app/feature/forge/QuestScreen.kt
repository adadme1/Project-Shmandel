package com.shmandel.app.feature.forge

import android.Manifest
import android.annotation.SuppressLint
import android.content.pm.PackageManager
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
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
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.core.content.ContextCompat
import com.google.android.gms.location.LocationServices
import com.google.android.gms.location.Priority
import com.shmandel.app.core.db.QuestEntity
import com.shmandel.app.core.network.ShmandelRepository
import com.shmandel.app.core.network.parseWaypoints
import com.shmandel.app.core.theme.LiquidGlass
import com.shmandel.app.core.theme.ShmandelColors
import com.shmandel.app.core.theme.liquidClickable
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
        feedback = "Getting location..."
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
                                    "Checked in. Next step unlocked."
                                }
                            }
                            .onFailure { feedback = repository.formatApiError(it) }
                        checkingIn = false
                    }
                } else {
                    client.lastLocation.addOnSuccessListener { last ->
                        if (last != null) {
                            scope.launch {
                                runCatching { repository.checkinQuest(quest.id, last.latitude, last.longitude) }
                                    .onSuccess { updated ->
                                        feedback = if (updated.status == "COMPLETED") {
                                            "Quest completed"
                                        } else {
                                            "Checked in. Next step unlocked."
                                        }
                                    }
                                    .onFailure { feedback = repository.formatApiError(it) }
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
    val progress by animateFloatAsState(
        targetValue = ((quest.currentStep + 1).coerceAtMost(totalSteps).toFloat() / totalSteps.toFloat()),
        animationSpec = spring(dampingRatio = 0.8f, stiffness = 260f),
        label = "questProgress",
    )

    Column(
        modifier = Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(start = 16.dp, end = 16.dp, top = 18.dp, bottom = 108.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        // Liquid Glass Hero Dossier
        LiquidGlass(
            modifier = Modifier.fillMaxWidth(),
            shape = RoundedCornerShape(28.dp),
            tintAlpha = 0.56f,
            highlighted = true,
        ) {
            Column(
                modifier = Modifier.padding(22.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp),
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
                            text = if (quest.fogOfWar) "Fog of War" else "Active quest",
                            style = MaterialTheme.typography.labelMedium,
                            color = ShmandelColors.Accent,
                            modifier = Modifier.padding(horizontal = 12.dp, vertical = 5.dp),
                        )
                    }
                    Text(
                        text = "Step ${(quest.currentStep + 1).coerceAtMost(totalSteps)} of $totalSteps",
                        style = MaterialTheme.typography.labelMedium,
                        color = ShmandelColors.OnSurfaceMuted,
                    )
                }

                Text(
                    text = quest.title,
                    style = MaterialTheme.typography.displaySmall,
                    color = ShmandelColors.OnBackground,
                )

                // Smooth animated liquid progress track
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(5.dp)
                        .clip(RoundedCornerShape(999.dp))
                        .background(Color.White.copy(alpha = 0.10f)),
                ) {
                    Box(
                        modifier = Modifier
                            .fillMaxWidth(progress)
                            .height(5.dp)
                            .clip(RoundedCornerShape(999.dp))
                            .background(
                                Brush.horizontalGradient(
                                    listOf(ShmandelColors.Accent.copy(alpha = 0.7f), ShmandelColors.Accent)
                                )
                            ),
                    )
                }
            }
        }

        // Glass Waypoints
        waypoints.forEach { wp ->
            val isCurrent = wp.seq == quest.currentStep
            val isDone = wp.seq < quest.currentStep
            val isVeiled = wp.title == "???"

            LiquidGlass(
                modifier = Modifier.fillMaxWidth(),
                shape = RoundedCornerShape(22.dp),
                tintAlpha = if (isCurrent) 0.56f else 0.36f,
                highlighted = isCurrent,
            ) {
                Column(
                    modifier = Modifier.padding(18.dp),
                    verticalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(10.dp),
                        ) {
                            Box(
                                modifier = Modifier
                                    .size(8.dp)
                                    .clip(CircleShape)
                                    .background(
                                        when {
                                            isCurrent -> ShmandelColors.Accent
                                            isDone -> ShmandelColors.OnBackground
                                            else -> ShmandelColors.OnSurfaceMuted.copy(alpha = 0.4f)
                                        }
                                    ),
                            )
                            Text(
                                text = if (isVeiled) "Next waypoint locked" else wp.title,
                                style = MaterialTheme.typography.titleMedium,
                                color = if (isVeiled) ShmandelColors.OnSurfaceMuted else ShmandelColors.OnBackground,
                            )
                        }
                        Text(
                            text = when {
                                isDone -> "Done"
                                isCurrent -> "Current"
                                else -> "Step ${wp.seq + 1}"
                            },
                            style = MaterialTheme.typography.labelMedium,
                            color = if (isCurrent) ShmandelColors.Accent else ShmandelColors.OnSurfaceMuted,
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
                        Spacer(modifier = Modifier.height(2.dp))
                        Text(
                            text = "%.5f, %.5f".format(wp.lat, wp.lng),
                            style = MaterialTheme.typography.labelSmall,
                            color = ShmandelColors.OnSurfaceMuted.copy(alpha = 0.8f),
                        )
                    }
                }
            }
        }

        AnimatedVisibility(
            visible = feedback != null,
            enter = fadeIn(),
            exit = fadeOut(),
        ) {
            feedback?.let { msg ->
                LiquidGlass(
                    modifier = Modifier.fillMaxWidth(),
                    shape = RoundedCornerShape(16.dp),
                    highlighted = true,
                ) {
                    Text(
                        text = msg,
                        style = MaterialTheme.typography.bodySmall,
                        color = ShmandelColors.Accent,
                        modifier = Modifier.padding(horizontal = 16.dp, vertical = 12.dp),
                    )
                }
            }
        }

        Spacer(modifier = Modifier.height(2.dp))

        // Liquid Capsule Actions
        Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(52.dp)
                    .clip(RoundedCornerShape(999.dp))
                    .background(
                        Brush.verticalGradient(
                            listOf(
                                ShmandelColors.Accent.copy(alpha = 0.96f),
                                ShmandelColors.Accent.copy(alpha = 0.74f),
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
                    .liquidClickable(enabled = !checkingIn && quest.status != "COMPLETED") {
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
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    text = if (checkingIn) "Checking in..." else "Check in (< 150m)",
                    style = MaterialTheme.typography.labelLarge,
                    color = ShmandelColors.OnAccent,
                )
            }

            LiquidGlass(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(50.dp)
                    .liquidClickable { onSnapForQuest(quest.id) },
                shape = RoundedCornerShape(999.dp),
                tintAlpha = 0.48f,
            ) {
                Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                    Text(
                        text = "Take quest photo",
                        style = MaterialTheme.typography.labelLarge,
                        color = ShmandelColors.OnBackground,
                    )
                }
            }
        }
    }
}
