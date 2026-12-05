package com.shmandel.app

import android.content.Intent
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.unit.dp
import com.shmandel.app.core.db.RelicEntity
import com.shmandel.app.core.theme.ShmandelColors
import com.shmandel.app.core.theme.ShmandelIcons
import com.shmandel.app.core.theme.ShmandelTheme
import com.shmandel.app.feature.codex.CodexListScreen
import com.shmandel.app.feature.codex.CodexMapScreen
import com.shmandel.app.feature.codex.RelicDetailDialog
import com.shmandel.app.feature.darkroom.CaptureScreen
import com.shmandel.app.feature.forge.QuestScreen
import com.shmandel.app.feature.forge.ResolverScreen
import kotlinx.coroutines.launch

class MainActivity : ComponentActivity() {

    private var deepLinkCaptureRelicId by mutableStateOf<String?>(null)
    private var captureQuestId by mutableStateOf<String?>(null)
    private var showCapture by mutableStateOf(false)
    private var activeTab by mutableStateOf(TAB_CODEX)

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
                var selectedRelic by remember { mutableStateOf<RelicEntity?>(null) }
                var preselectedSpotId by remember { mutableStateOf<String?>(null) }

                LaunchedEffect(Unit) {
                    syncing = true
                    runCatching { repo.syncAll() }
                    syncing = false
                }

                if (showCapture) {
                    Box(
                        modifier = Modifier
                            .fillMaxSize()
                            .background(ShmandelColors.Background)
                            .statusBarsPadding()
                            .navigationBarsPadding(),
                    ) {
                        CaptureScreen(
                            repository = repo,
                            relicId = deepLinkCaptureRelicId,
                            questId = captureQuestId,
                            onDone = {
                                showCapture = false
                                deepLinkCaptureRelicId = null
                                captureQuestId = null
                            },
                            onCancel = {
                                showCapture = false
                                deepLinkCaptureRelicId = null
                                captureQuestId = null
                            },
                        )
                    }
                } else {
                    Box(
                        modifier = Modifier
                            .fillMaxSize()
                            .background(ShmandelColors.Background)
                            .statusBarsPadding()
                            .navigationBarsPadding(),
                    ) {
                        when (activeTab) {
                            TAB_CODEX -> CodexListScreen(
                                relics = relics,
                                syncing = syncing,
                                mediaUrl = repo::mediaUrl,
                                onSync = {
                                    scope.launch {
                                        syncing = true
                                        runCatching { repo.syncAll() }
                                        syncing = false
                                    }
                                },
                                onNewCapture = {
                                    deepLinkCaptureRelicId = null
                                    captureQuestId = null
                                    showCapture = true
                                },
                                onRespondCapture = { relicId ->
                                    deepLinkCaptureRelicId = relicId
                                    captureQuestId = null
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
                                relics = relics,
                                spots = spots,
                                onSelectRelic = { selectedRelic = it },
                                onAddSpotToDraft = { spot ->
                                    preselectedSpotId = spot.id
                                    activeTab = TAB_FORGE
                                },
                            )
                        }

                        FloatingNavDock(
                            activeTab = activeTab,
                            onSelectTab = { activeTab = it },
                            modifier = Modifier
                                .align(Alignment.BottomCenter)
                                .padding(horizontal = 20.dp, vertical = 14.dp),
                        )
                    }
                }

                selectedRelic?.let { relic ->
                    RelicDetailDialog(
                        relic = relic,
                        mediaUrl = repo::mediaUrl,
                        onDismiss = { selectedRelic = null },
                    )
                }
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        handleIntent(intent)
    }

    private fun handleIntent(intent: Intent?) {
        val relicId = intent?.getStringExtra(EXTRA_OPEN_CAPTURE_RELIC_ID)
        if (!relicId.isNullOrBlank()) {
            deepLinkCaptureRelicId = relicId
            showCapture = true
            return
        }
        val tab = intent?.getStringExtra(EXTRA_OPEN_TAB)
        if (tab in listOf(TAB_CODEX, TAB_FORGE, TAB_MAP)) {
            activeTab = tab!!
        }
    }

    companion object {
        const val EXTRA_OPEN_CAPTURE_RELIC_ID = "open_capture_relic_id"
        const val EXTRA_OPEN_TAB = "open_tab"
        const val TAB_CODEX = "codex"
        const val TAB_FORGE = "forge"
        const val TAB_MAP = "map"
    }
}

@Composable
private fun FloatingNavDock(
    activeTab: String,
    onSelectTab: (String) -> Unit,
    modifier: Modifier = Modifier,
) {
    Surface(
        modifier = modifier.fillMaxWidth(),
        shape = RoundedCornerShape(24.dp),
        color = ShmandelColors.Surface.copy(alpha = 0.95f),
        border = BorderStroke(1.dp, ShmandelColors.Outline),
        shadowElevation = 12.dp,
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 8.dp, vertical = 8.dp),
            horizontalArrangement = Arrangement.SpaceEvenly,
            verticalAlignment = Alignment.CenterVertically,
        ) {
            listOf(
                MainActivity.TAB_CODEX to "Codex",
                MainActivity.TAB_FORGE to "Forge",
                MainActivity.TAB_MAP to "Map",
            ).forEach { (tabId, label) ->
                val selected = activeTab == tabId
                val contentColor = if (selected) ShmandelColors.Accent else ShmandelColors.OnSurfaceMuted
                Column(
                    modifier = Modifier
                        .weight(1f)
                        .clip(RoundedCornerShape(16.dp))
                        .background(
                            if (selected) ShmandelColors.SurfaceElevated else ShmandelColors.Surface.copy(alpha = 0f)
                        )
                        .clickable(
                            interactionSource = remember { MutableInteractionSource() },
                            indication = null,
                            onClick = { onSelectTab(tabId) },
                        )
                        .padding(vertical = 8.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(4.dp),
                ) {
                    when (tabId) {
                        MainActivity.TAB_CODEX -> ShmandelIcons.Codex(color = contentColor, size = 19.dp)
                        MainActivity.TAB_FORGE -> ShmandelIcons.Forge(color = contentColor, size = 19.dp)
                        else -> ShmandelIcons.MapPin(color = contentColor, size = 19.dp)
                    }
                    Text(
                        text = label,
                        style = MaterialTheme.typography.labelMedium,
                        color = contentColor,
                    )
                    Box(
                        modifier = Modifier
                            .width(18.dp)
                            .height(2.dp)
                            .clip(RoundedCornerShape(999.dp))
                            .background(if (selected) ShmandelColors.Accent else ShmandelColors.Surface.copy(alpha = 0f)),
                    )
                }
            }
        }
    }
}
