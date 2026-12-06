package com.shmandel.app

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import androidx.activity.ComponentActivity
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.compose.setContent
import androidx.activity.result.contract.ActivityResultContracts
import androidx.core.content.ContextCompat
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.Crossfade
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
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
import androidx.compose.ui.unit.dp
import com.shmandel.app.core.db.RelicEntity
import com.shmandel.app.core.theme.LiquidBackdrop
import com.shmandel.app.core.theme.LiquidGlass
import com.shmandel.app.core.theme.RedRoomBackdrop
import com.shmandel.app.core.theme.ShmandelColors
import com.shmandel.app.core.theme.ShmandelIcons
import com.shmandel.app.core.theme.ShmandelTheme
import com.shmandel.app.core.update.AppUpdater
import com.shmandel.app.core.update.UpdateInfo
import com.shmandel.app.feature.codex.CodexListScreen
import com.shmandel.app.feature.codex.CodexMapScreen
import com.shmandel.app.feature.codex.RelicDetailDialog
import com.shmandel.app.feature.darkroom.CaptureScreen
import com.shmandel.app.feature.forge.QuestScreen
import com.shmandel.app.feature.forge.ResolverScreen
import com.shmandel.app.feature.settings.SettingsDialog
import androidx.compose.ui.platform.LocalLifecycleOwner
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.repeatOnLifecycle
import kotlinx.coroutines.delay
import com.shmandel.app.widget.ShmandelWidgetState
import kotlinx.coroutines.launch
import java.io.File

class MainActivity : ComponentActivity() {

    private var deepLinkCaptureRelicId by mutableStateOf<String?>(null)
    private var deepLinkOpenRelicId by mutableStateOf<String?>(null)
    private var captureQuestId by mutableStateOf<String?>(null)
    private var captureSource by mutableStateOf<String?>(null)
    private var showCapture by mutableStateOf(false)
    private var activeTab by mutableStateOf(TAB_CODEX)
    private var incomingMapQuery by mutableStateOf<String?>(null)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        handleIntent(intent)

        val app = application as ShmandelApp
        val repo = app.repository

        setContent {
            ShmandelTheme {
                val relics by repo.observeRelics().collectAsState(initial = emptyList())
                val spots by repo.observeSpots().collectAsState(initial = emptyList())
                val activeQuest by repo.observeActiveQuest().collectAsState(initial = null)
                val scope = rememberCoroutineScope()
                var syncing by remember { mutableStateOf(false) }
                var errorMessage by remember { mutableStateOf<String?>(null) }
                var userName by remember { mutableStateOf<String?>(repo.currentUserName) }
                var showSettings by remember { mutableStateOf(false) }
                val lifecycleOwner = LocalLifecycleOwner.current

                suspend fun doSync() {
                    errorMessage = runCatching { repo.syncAll() }.exceptionOrNull()?.let {
                        repo.formatApiError(it).take(160)
                    }
                    userName = repo.currentUserName
                }
                var selectedRelic by remember { mutableStateOf<RelicEntity?>(null) }
                var preselectedSpotId by remember { mutableStateOf<String?>(null) }
                var initialSyncDone by remember { mutableStateOf(false) }
                var availableUpdate by remember { mutableStateOf<UpdateInfo?>(null) }
                var dismissedUpdateTag by remember { mutableStateOf<String?>(null) }
                var updateDownloading by remember { mutableStateOf(false) }
                var updateProgress by remember { mutableFloatStateOf(0f) }
                var updateStatus by remember { mutableStateOf<String?>(null) }
                var pendingInstallApk by remember { mutableStateOf<File?>(null) }
                val notificationPermissionLauncher = rememberLauncherForActivityResult(
                    ActivityResultContracts.RequestPermission(),
                ) {}

                fun startUpdate(info: UpdateInfo) {
                    if (updateDownloading) return
                    updateDownloading = true
                    updateProgress = 0f
                    updateStatus = null
                    scope.launch {
                        runCatching {
                            AppUpdater.downloadApk(this@MainActivity, info) { progress ->
                                updateProgress = progress
                            }
                        }.onSuccess { apk ->
                            updateDownloading = false
                            if (AppUpdater.canInstallPackages(this@MainActivity)) {
                                pendingInstallApk = null
                                updateStatus = null
                                AppUpdater.launchInstall(this@MainActivity, apk)
                            } else {
                                pendingInstallApk = apk
                                updateStatus = "Allow 'Install unknown apps' for Shmandel, then return"
                                AppUpdater.openUnknownSourcesSettings(this@MainActivity)
                            }
                        }.onFailure { err ->
                            updateDownloading = false
                            updateStatus = err.message ?: "Update download failed"
                        }
                    }
                }

                DisposableEffect(lifecycleOwner, pendingInstallApk) {
                    val observer = LifecycleEventObserver { _, event ->
                        if (event == Lifecycle.Event.ON_RESUME) {
                            val apk = pendingInstallApk
                            if (apk != null && AppUpdater.canInstallPackages(this@MainActivity)) {
                                pendingInstallApk = null
                                updateStatus = null
                                AppUpdater.launchInstall(this@MainActivity, apk)
                            }
                        }
                    }
                    lifecycleOwner.lifecycle.addObserver(observer)
                    onDispose { lifecycleOwner.lifecycle.removeObserver(observer) }
                }

                LaunchedEffect(Unit) {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
                        ContextCompat.checkSelfPermission(
                            this@MainActivity,
                            Manifest.permission.POST_NOTIFICATIONS,
                        ) != PackageManager.PERMISSION_GRANTED
                    ) {
                        notificationPermissionLauncher.launch(Manifest.permission.POST_NOTIFICATIONS)
                    }
                    repo.syncFcmToken(scope)
                    scope.launch {
                        runCatching { AppUpdater.checkForUpdate(this@MainActivity) }
                            .onSuccess { availableUpdate = it }
                    }
                    syncing = true
                    doSync()
                    syncing = false
                    initialSyncDone = true
                }

                // Silent foreground poll every 45s while resumed, plus sync on resume (mirrors iOS).
                LaunchedEffect(lifecycleOwner) {
                    lifecycleOwner.repeatOnLifecycle(Lifecycle.State.RESUMED) {
                        if (!initialSyncDone) {
                            delay(45_000L)
                        }
                        while (true) {
                            runCatching { repo.syncAll() }.onSuccess {
                                errorMessage = null
                                userName = repo.currentUserName
                            }
                            delay(45_000L)
                        }
                    }
                }

                var deepLinkSyncAttempted by remember { mutableStateOf<String?>(null) }
                LaunchedEffect(deepLinkOpenRelicId, relics) {
                    val targetId = deepLinkOpenRelicId ?: return@LaunchedEffect
                    val match = relics.firstOrNull { it.id == targetId }
                    if (match != null) {
                        selectedRelic = match
                        deepLinkOpenRelicId = null
                        deepLinkSyncAttempted = null
                    } else if (deepLinkSyncAttempted != targetId) {
                        deepLinkSyncAttempted = targetId
                        runCatching { repo.syncRelics() }
                    }
                }

                LaunchedEffect(selectedRelic?.id) {
                    val id = selectedRelic?.id ?: return@LaunchedEffect
                    ShmandelWidgetState.markRelicSeen(this@MainActivity, id)
                    ShmandelWidgetState.updateAllWidgets(this@MainActivity)
                }

                LaunchedEffect(activeTab, activeQuest?.id, activeQuest?.currentStep) {
                    val quest = activeQuest
                    if (activeTab == TAB_FORGE && quest != null) {
                        ShmandelWidgetState.markQuestSeen(this@MainActivity, quest.id, quest.currentStep)
                        ShmandelWidgetState.updateAllWidgets(this@MainActivity)
                    }
                }

                val hasIncomingSpicy = relics.any {
                    it.status == "DEVELOPING" && it.partnerSubmitted && !it.mySubmitted && it.isSpicy
                }
                val captureLockedSpicy = deepLinkCaptureRelicId?.let { id ->
                    relics.firstOrNull { it.id == id }?.isSpicy
                } == true
                var captureIsSpicy by remember(deepLinkCaptureRelicId, showCapture) {
                    mutableStateOf(captureLockedSpicy)
                }
                LaunchedEffect(captureLockedSpicy) {
                    if (captureLockedSpicy) captureIsSpicy = true
                }
                val requireSecureWindow = selectedRelic?.isSpicy == true ||
                    (showCapture && (captureIsSpicy || captureLockedSpicy))
                DisposableEffect(requireSecureWindow) {
                    if (requireSecureWindow) {
                        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    } else {
                        window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    }
                    onDispose {
                        window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    }
                }

                Box(modifier = Modifier.fillMaxSize()) {
                    Crossfade(targetState = hasIncomingSpicy, animationSpec = tween(420), label = "ambientBackdrop") { spicy ->
                        if (spicy) {
                            RedRoomBackdrop()
                        } else {
                            LiquidBackdrop()
                        }
                    }

                    if (showCapture) {
                        Box(
                            modifier = Modifier
                                .fillMaxSize()
                                .statusBarsPadding()
                                .navigationBarsPadding(),
                        ) {
                            CaptureScreen(
                                repository = repo,
                                relicId = deepLinkCaptureRelicId,
                                questId = captureQuestId,
                                initialSource = captureSource,
                                lockedSpicy = captureLockedSpicy,
                                onSpicyChanged = { captureIsSpicy = it },
                                onDone = {
                                    showCapture = false
                                    deepLinkCaptureRelicId = null
                                    captureQuestId = null
                                    captureSource = null
                                },
                                onCancel = {
                                    showCapture = false
                                    deepLinkCaptureRelicId = null
                                    captureQuestId = null
                                    captureSource = null
                                },
                            )
                        }
                    } else {
                        Box(
                            modifier = Modifier
                                .fillMaxSize()
                                .statusBarsPadding()
                                .navigationBarsPadding(),
                        ) {
                            // Smooth spring-scale + crossfade tab transitions
                            AnimatedContent(
                                targetState = activeTab,
                                transitionSpec = {
                                    (fadeIn(tween(220)) + scaleIn(
                                        initialScale = 0.985f,
                                        animationSpec = spring(dampingRatio = 0.85f, stiffness = 380f),
                                    )) togetherWith fadeOut(tween(150))
                                },
                                label = "tabTransition",
                            ) { tab ->
                                when (tab) {
                                    TAB_CODEX -> CodexListScreen(
                                        relics = relics,
                                        syncing = syncing,
                                        userName = userName,
                                        errorMessage = errorMessage,
                                        availableUpdate = availableUpdate?.takeIf { it.versionTag != dismissedUpdateTag },
                                        updateDownloading = updateDownloading,
                                        updateProgress = updateProgress,
                                        updateStatus = updateStatus,
                                        mediaUrl = repo::mediaUrl,
                                        fullPhotoUrl = repo::fullPhotoUrl,
                                        onSync = {
                                            scope.launch {
                                                syncing = true
                                                doSync()
                                                syncing = false
                                            }
                                        },
                                        onInstallUpdate = ::startUpdate,
                                        onDismissUpdate = { dismissedUpdateTag = availableUpdate?.versionTag },
                                        onOpenSettings = { showSettings = true },
                                        onNewCapture = {
                                            deepLinkCaptureRelicId = null
                                            captureQuestId = null
                                            captureSource = null
                                            showCapture = true
                                        },
                                        onRespondCapture = { relicId ->
                                            deepLinkCaptureRelicId = relicId
                                            captureQuestId = null
                                            captureSource = null
                                            showCapture = true
                                        },
                                        onSelectRelic = { selectedRelic = it },
                                    )

                                    TAB_FORGE -> {
                                        val quest = activeQuest
                                        if (quest != null && preselectedSpotId == null) {
                                            QuestScreen(
                                                quest = quest,
                                                repository = repo,
                                                onSnapForQuest = { qId ->
                                                    deepLinkCaptureRelicId = null
                                                    captureQuestId = qId
                                                    captureSource = null
                                                    showCapture = true
                                                },
                                            )
                                        } else {
                                            ResolverScreen(
                                                repository = repo,
                                                preselectedSpotId = preselectedSpotId,
                                                onClearPreselected = { preselectedSpotId = null },
                                                onQuestMatched = {
                                                    scope.launch { runCatching { repo.syncActiveQuest() } }
                                                },
                                            )
                                        }
                                    }

                                    TAB_MAP -> CodexMapScreen(
                                        repository = repo,
                                        relics = relics,
                                        spots = spots,
                                        incomingMapQuery = incomingMapQuery,
                                        onConsumeIncomingMapQuery = { incomingMapQuery = null },
                                        onSelectRelic = { selectedRelic = it },
                                        onAddSpotToDraft = { spot ->
                                            preselectedSpotId = spot.id
                                            activeTab = TAB_FORGE
                                        },
                                    )
                                }
                            }

                            LiquidGlassDock(
                                activeTab = activeTab,
                                onSelectTab = { activeTab = it },
                                modifier = Modifier
                                    .align(Alignment.BottomCenter)
                                    .padding(horizontal = 20.dp, vertical = 14.dp),
                            )
                        }
                    }

                    if (showSettings) {
                        SettingsDialog(
                            repository = repo,
                            onSynced = { userName = repo.currentUserName },
                            onUpdateFound = { info ->
                                dismissedUpdateTag = null
                                availableUpdate = info
                            },
                            onDismiss = {
                                showSettings = false
                                scope.launch {
                                    syncing = true
                                    doSync()
                                    syncing = false
                                }
                            },
                        )
                    }

                    selectedRelic?.let { relic ->
                        RelicDetailDialog(
                            relic = relic,
                            mediaUrl = repo::mediaUrl,
                            fullPhotoUrl = repo::fullPhotoUrl,
                            onDismiss = { selectedRelic = null },
                        )
                    }
                }
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        handleIntent(intent)
    }

    private fun handleIntent(intent: Intent?) {
        if (intent?.action == Intent.ACTION_SEND && intent.type == "text/plain") {
            val shared = intent.getStringExtra(Intent.EXTRA_TEXT)?.trim()
            if (!shared.isNullOrEmpty()) {
                showCapture = false
                activeTab = TAB_MAP
                incomingMapQuery = shared
                return
            }
        }
        val data = intent?.data
        if (data?.scheme == "shmandel") {
            when (data.host) {
                "capture" -> {
                    activeTab = TAB_CODEX
                    deepLinkCaptureRelicId = data.getQueryParameter("relic_id")?.takeIf { it.isNotBlank() }
                    captureQuestId = data.getQueryParameter("quest_id")?.takeIf { it.isNotBlank() }
                    captureSource = data.getQueryParameter("source")?.takeIf { it.isNotBlank() }
                    showCapture = true
                }
                "forge" -> {
                    showCapture = false
                    activeTab = TAB_FORGE
                }
                "codex" -> {
                    showCapture = false
                    activeTab = TAB_CODEX
                    data.getQueryParameter("relic_id")?.takeIf { it.isNotBlank() }?.let {
                        deepLinkOpenRelicId = it
                    }
                }
            }
            return
        }
        val relicId = intent?.getStringExtra(EXTRA_OPEN_CAPTURE_RELIC_ID)
        if (!relicId.isNullOrBlank()) {
            deepLinkCaptureRelicId = relicId
            captureQuestId = null
            captureSource = intent.getStringExtra(EXTRA_CAPTURE_SOURCE)
            showCapture = true
            return
        }
        if (intent?.getBooleanExtra(EXTRA_OPEN_CAPTURE, false) == true) {
            deepLinkCaptureRelicId = null
            captureQuestId = intent.getStringExtra(EXTRA_OPEN_CAPTURE_QUEST_ID)
            captureSource = intent.getStringExtra(EXTRA_CAPTURE_SOURCE)
            showCapture = true
            return
        }
        val openRelicId = intent?.getStringExtra(EXTRA_OPEN_RELIC_ID)
        if (!openRelicId.isNullOrBlank()) {
            activeTab = TAB_CODEX
            showCapture = false
            deepLinkOpenRelicId = openRelicId
            return
        }
        val tab = intent?.getStringExtra(EXTRA_OPEN_TAB)
        if (tab in listOf(TAB_CODEX, TAB_FORGE, TAB_MAP)) {
            showCapture = false
            activeTab = tab!!
        }
    }

    companion object {
        const val EXTRA_OPEN_CAPTURE_RELIC_ID = "open_capture_relic_id"
        const val EXTRA_OPEN_CAPTURE = "open_capture"
        const val EXTRA_OPEN_CAPTURE_QUEST_ID = "open_capture_quest_id"
        const val EXTRA_CAPTURE_SOURCE = "capture_source"
        const val EXTRA_OPEN_RELIC_ID = "open_relic_id"
        const val EXTRA_OPEN_TAB = "open_tab"
        const val TAB_CODEX = "codex"
        const val TAB_FORGE = "forge"
        const val TAB_MAP = "map"
    }
}

@Composable
private fun LiquidGlassDock(
    activeTab: String,
    onSelectTab: (String) -> Unit,
    modifier: Modifier = Modifier,
) {
    val tabs = remember {
        listOf(
            MainActivity.TAB_CODEX to "Codex",
            MainActivity.TAB_FORGE to "Forge",
            MainActivity.TAB_MAP to "Map",
        )
    }
    val selectedIndex = tabs.indexOfFirst { it.first == activeTab }.coerceAtLeast(0)

    LiquidGlass(
        modifier = modifier
            .fillMaxWidth()
            .height(66.dp),
        shape = RoundedCornerShape(999.dp),
        tintAlpha = 0.68f,
    ) {
        BoxWithConstraints(
            modifier = Modifier
                .fillMaxSize()
                .padding(5.dp),
        ) {
            val slotWidth = maxWidth / tabs.size
            val lensOffset by animateDpAsState(
                targetValue = slotWidth * selectedIndex,
                animationSpec = spring(
                    dampingRatio = 0.72f,
                    stiffness = Spring.StiffnessMediumLow,
                ),
                label = "liquidLensOffset",
            )

            // Sliding Liquid Glass Lens behind active tab
            Box(
                modifier = Modifier
                    .offset(x = lensOffset)
                    .width(slotWidth)
                    .fillMaxHeight()
                    .clip(RoundedCornerShape(999.dp))
                    .background(
                        Brush.verticalGradient(
                            colors = listOf(
                                Color.White.copy(alpha = 0.20f),
                                Color.White.copy(alpha = 0.08f),
                            )
                        )
                    )
                    .border(
                        BorderStroke(
                            0.8.dp,
                            Brush.verticalGradient(
                                colors = listOf(
                                    Color.White.copy(alpha = 0.36f),
                                    Color.White.copy(alpha = 0.06f),
                                )
                            ),
                        ),
                        RoundedCornerShape(999.dp),
                    ),
            )

            Row(
                modifier = Modifier.fillMaxSize(),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                tabs.forEach { (tabId, label) ->
                    val selected = activeTab == tabId
                    val color by animateColorAsState(
                        targetValue = if (selected) ShmandelColors.OnBackground else ShmandelColors.OnSurfaceMuted,
                        animationSpec = tween(180),
                        label = "tabColor",
                    )
                    Column(
                        modifier = Modifier
                            .weight(1f)
                            .fillMaxHeight()
                            .clickable(
                                interactionSource = remember { MutableInteractionSource() },
                                indication = null,
                                onClick = { onSelectTab(tabId) },
                            ),
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.Center,
                    ) {
                        when (tabId) {
                            MainActivity.TAB_CODEX -> ShmandelIcons.Codex(color = color, size = 19.dp)
                            MainActivity.TAB_FORGE -> ShmandelIcons.Forge(color = color, size = 19.dp)
                            else -> ShmandelIcons.MapPin(color = color, size = 19.dp)
                        }
                        Text(
                            text = label,
                            style = MaterialTheme.typography.labelSmall,
                            color = color,
                        )
                    }
                }
            }
        }
    }
}
