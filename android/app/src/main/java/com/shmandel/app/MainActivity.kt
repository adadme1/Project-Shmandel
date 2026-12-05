package com.shmandel.app

import android.content.Intent
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import com.shmandel.app.core.db.RelicEntity
import com.shmandel.app.core.theme.ShmandelTheme
import com.shmandel.app.feature.codex.CodexListScreen
import com.shmandel.app.feature.codex.RelicDetailDialog
import com.shmandel.app.feature.darkroom.CaptureScreen
import kotlinx.coroutines.launch

class MainActivity : ComponentActivity() {

    private var deepLinkCaptureRelicId by mutableStateOf<String?>(null)
    private var showCapture by mutableStateOf(false)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        handleIntent(intent)

        val app = application as ShmandelApp
        val repo = app.repository

        setContent {
            ShmandelTheme {
                val relics by repo.observeRelics().collectAsState(initial = emptyList())
                val scope = rememberCoroutineScope()
                var syncing by remember { mutableStateOf(false) }
                var selectedRelic by remember { mutableStateOf<RelicEntity?>(null) }

                LaunchedEffect(Unit) {
                    syncing = true
                    runCatching { repo.syncAll() }
                    syncing = false
                }

                if (showCapture) {
                    CaptureScreen(
                        repository = repo,
                        relicId = deepLinkCaptureRelicId,
                        onDone = {
                            showCapture = false
                            deepLinkCaptureRelicId = null
                        },
                        onCancel = {
                            showCapture = false
                            deepLinkCaptureRelicId = null
                        },
                    )
                } else {
                    CodexListScreen(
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
                            showCapture = true
                        },
                        onRespondCapture = { relicId ->
                            deepLinkCaptureRelicId = relicId
                            showCapture = true
                        },
                        onSelectRelic = { selectedRelic = it },
                    )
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
        }
    }

    companion object {
        const val EXTRA_OPEN_CAPTURE_RELIC_ID = "open_capture_relic_id"
    }
}
