package com.shmandel.app.feature.settings

import android.Manifest
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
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
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.shmandel.app.BuildConfig
import com.shmandel.app.core.fcm.ShmandelNotifications
import com.shmandel.app.core.network.ShmandelConfig
import com.shmandel.app.core.network.ShmandelRepository
import com.shmandel.app.core.theme.LiquidGlass
import com.shmandel.app.core.theme.SectionEyebrow
import com.shmandel.app.core.theme.ShmandelColors
import com.shmandel.app.core.theme.VelvetAccentButton
import com.shmandel.app.core.theme.WaxSealBadge
import com.shmandel.app.core.theme.liquidClickable
import com.shmandel.app.core.update.AppUpdater
import com.shmandel.app.core.update.UpdateInfo
import com.shmandel.app.widget.ShmandelWidgetState
import kotlinx.coroutines.launch

@Composable
fun SettingsDialog(
    repository: ShmandelRepository,
    onSynced: () -> Unit,
    onUpdateFound: (UpdateInfo) -> Unit = {},
    onDismiss: () -> Unit,
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()

    var baseUrl by remember { mutableStateOf(ShmandelConfig.baseUrl) }
    var token by remember { mutableStateOf(ShmandelConfig.authToken) }
    var testing by remember { mutableStateOf(false) }
    var statusText by remember { mutableStateOf<String?>(null) }
    var statusIsError by remember { mutableStateOf(false) }
    var notifDarkroom by remember { mutableStateOf(ShmandelConfig.notifDarkroom) }
    var notifForge by remember { mutableStateOf(ShmandelConfig.notifForge) }
    var notifCodex by remember { mutableStateOf(ShmandelConfig.notifCodex) }
    var notifFeedback by remember { mutableStateOf<String?>(null) }
    var tokenCopied by remember { mutableStateOf(false) }
    var widgetReloading by remember { mutableStateOf(false) }
    var checkingUpdate by remember { mutableStateOf(false) }
    var updateCheckText by remember { mutableStateOf<String?>(null) }
    var permissionTick by remember { mutableStateOf(0) }

    val permissionLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestPermission(),
    ) { permissionTick++ }

    val notifEnabled = remember(permissionTick) {
        ShmandelNotifications.canPost(context)
    }
    val notifLabel = if (notifEnabled) "Enabled" else "Blocked in Android Settings"

    fun saveAndTestConnection(rawUrl: String, rawToken: String) {
        val cleanUrl = ShmandelConfig.normalizeBaseUrl(rawUrl)
        val cleanToken = ShmandelConfig.normalizeToken(rawToken)
        baseUrl = cleanUrl
        token = cleanToken
        ShmandelConfig.baseUrl = cleanUrl
        ShmandelConfig.authToken = cleanToken

        if (cleanToken.isBlank()) {
            statusIsError = true
            statusText = "Paste your access token first."
            return
        }

        testing = true
        statusText = null
        statusIsError = false
        scope.launch {
            runCatching { repository.testConnection() }
                .onSuccess { msg ->
                    statusIsError = false
                    statusText = msg
                    repository.syncFcmToken(scope)
                    runCatching { repository.syncAll() }
                    ShmandelWidgetState.updateAllWidgets(context)
                    onSynced()
                }
                .onFailure { err ->
                    statusIsError = true
                    statusText = "Failed: ${repository.formatApiError(err)}"
                }
            testing = false
        }
    }

    Dialog(
        onDismissRequest = {
            ShmandelConfig.baseUrl = baseUrl
            ShmandelConfig.authToken = token
            onDismiss()
        },
        properties = DialogProperties(usePlatformDefaultWidth = false),
    ) {
        LiquidGlass(
            modifier = Modifier
                .fillMaxWidth()
                .padding(16.dp),
            shape = RoundedCornerShape(28.dp),
            tintAlpha = 0.94f,
            highlighted = true,
        ) {
            Column(
                modifier = Modifier
                    .verticalScroll(rememberScrollState())
                    .padding(20.dp),
                verticalArrangement = Arrangement.spacedBy(14.dp),
            ) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        SectionEyebrow("Private Access")
                        Text(
                            text = "Boudoir Settings",
                            style = MaterialTheme.typography.headlineMedium,
                            color = ShmandelColors.OnBackground,
                        )
                    }
                    Text(
                        text = "Done",
                        style = MaterialTheme.typography.labelLarge,
                        color = ShmandelColors.ChampagneRose,
                        modifier = Modifier
                            .liquidClickable {
                                ShmandelConfig.baseUrl = baseUrl
                                ShmandelConfig.authToken = token
                                if (ShmandelConfig.hasConfiguredToken) {
                                    repository.syncFcmToken(scope)
                                }
                                onDismiss()
                            }
                            .padding(horizontal = 10.dp, vertical = 8.dp),
                    )
                }

                SectionEyebrow("Vault Connection")
                SettingsField(baseUrl, "Server URL (https://app.yassuo.uk/)") { baseUrl = it }
                SettingsField(token, "Paste your Bearer token here") { token = it }

                VelvetAccentButton(
                    text = if (testing) "Connecting..." else "Paste Token & Connect",
                    enabled = !testing,
                    onClick = {
                        val cm = context.getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager
                        val clipText = cm?.primaryClip?.getItemAt(0)?.coerceToText(context)?.toString().orEmpty()
                        val candidate = ShmandelConfig.normalizeToken(clipText).ifBlank { token }
                        saveAndTestConnection(baseUrl, candidate)
                    },
                )

                ActionRow(
                    label = if (testing) "Testing..." else "Test & Sync With Entered Token",
                    enabled = !testing,
                ) {
                    saveAndTestConnection(baseUrl, token)
                }

                statusText?.let { msg ->
                    Text(
                        text = msg,
                        style = MaterialTheme.typography.bodySmall,
                        color = if (statusIsError) ShmandelColors.Danger else ShmandelColors.Success,
                    )
                }

                SectionEyebrow("Intimate Alerts")
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text("Permission", color = ShmandelColors.OnBackground, style = MaterialTheme.typography.bodyMedium)
                    Text(
                        notifLabel,
                        color = if (notifEnabled) ShmandelColors.ChampagneRose else ShmandelColors.OnSurfaceMuted,
                        style = MaterialTheme.typography.bodySmall,
                    )
                }
                if (!notifEnabled) {
                    ActionRow("Enable Notifications") {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                            permissionLauncher.launch(Manifest.permission.POST_NOTIFICATIONS)
                        } else {
                            openAppNotificationSettings(context)
                        }
                    }
                    ActionRow("Open Android Settings") { openAppNotificationSettings(context) }
                }
                ToggleRow("Darkroom & Expiry Alerts", notifDarkroom) {
                    notifDarkroom = it
                    ShmandelConfig.notifDarkroom = it
                    scope.launch { runCatching { repository.reconcileNotifications() } }
                }
                ToggleRow("Tonight & Rendezvous Alerts", notifForge) {
                    notifForge = it
                    ShmandelConfig.notifForge = it
                }
                ToggleRow("Unveiled Keepsake Alerts", notifCodex) {
                    notifCodex = it
                    ShmandelConfig.notifCodex = it
                }
                ActionRow("Send Test Notification") {
                    val sent = ShmandelNotifications.showTest(context)
                    permissionTick++
                    notifFeedback = if (sent) "Sent. Check the banner." else "Enable notification permission first."
                }
                ActionRow("Test Red Room Buzz (5s)") {
                    val sent = ShmandelNotifications.showSpicyTest(context)
                    permissionTick++
                    notifFeedback = if (sent) "Red Room pulse sent (5s alarm vibration)." else "Enable notification permission first."
                }
                notifFeedback?.let { Muted(it) }

                SectionEyebrow("Widget Sync")
                ActionRow(if (tokenCopied) "Bearer Token Copied" else "Copy Bearer Token", enabled = token.isNotBlank()) {
                    val cm = context.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
                    cm.setPrimaryClip(ClipData.newPlainText("Shmandel token", token))
                    tokenCopied = true
                }
                ActionRow(if (widgetReloading) "Reloading Widgets..." else "Reload Widgets", enabled = !widgetReloading) {
                    widgetReloading = true
                    scope.launch {
                        runCatching { repository.syncAll() }
                        ShmandelWidgetState.updateAllWidgets(context)
                        onSynced()
                        widgetReloading = false
                    }
                }

                SectionEyebrow("App Updates")
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Muted("Installed: v${BuildConfig.VERSION_NAME}")
                    WaxSealBadge("Velvet Rouge")
                }
                ActionRow(if (checkingUpdate) "Checking..." else "Check for Updates", enabled = !checkingUpdate) {
                    checkingUpdate = true
                    updateCheckText = null
                    scope.launch {
                        runCatching { AppUpdater.checkForUpdate(context) }
                            .onSuccess { info ->
                                if (info != null) {
                                    updateCheckText = "Update ${info.versionTag} available — tap Update on Vault."
                                    onUpdateFound(info)
                                } else {
                                    updateCheckText = "Up to date (v${BuildConfig.VERSION_NAME})."
                                }
                            }
                            .onFailure { err ->
                                updateCheckText = "Update check failed: ${err.message ?: err.javaClass.simpleName}"
                            }
                        checkingUpdate = false
                    }
                }
                updateCheckText?.let { Muted(it) }
            }
        }
    }
}

private fun openAppNotificationSettings(context: Context) {
    val intent = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
        putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    }
    runCatching { context.startActivity(intent) }.onFailure {
        context.startActivity(
            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:${context.packageName}"))
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
        )
    }
}

@Composable
private fun Muted(text: String) {
    Text(text, style = MaterialTheme.typography.bodySmall, color = ShmandelColors.OnSurfaceMuted)
}

@Composable
private fun SettingsField(value: String, placeholder: String, onChange: (String) -> Unit) {
    OutlinedTextField(
        value = value,
        onValueChange = onChange,
        placeholder = { Text(placeholder, color = ShmandelColors.OnSurfaceMuted) },
        singleLine = true,
        shape = RoundedCornerShape(16.dp),
        colors = OutlinedTextFieldDefaults.colors(
            focusedBorderColor = ShmandelColors.ChampagneRose.copy(alpha = 0.72f),
            unfocusedBorderColor = ShmandelColors.Outline.copy(alpha = 0.72f),
            focusedContainerColor = ShmandelColors.SurfaceVariant.copy(alpha = 0.85f),
            unfocusedContainerColor = ShmandelColors.SurfaceVariant.copy(alpha = 0.65f),
            focusedTextColor = ShmandelColors.OnBackground,
            unfocusedTextColor = ShmandelColors.OnBackground,
        ),
        modifier = Modifier.fillMaxWidth(),
    )
}

@Composable
private fun ActionRow(label: String, enabled: Boolean = true, onClick: () -> Unit) {
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .height(46.dp)
            .clip(RoundedCornerShape(999.dp))
            .background(ShmandelColors.SurfaceElevated.copy(alpha = if (enabled) 0.90f else 0.48f))
            .border(1.dp, ShmandelColors.ChampagneRose.copy(alpha = 0.30f), RoundedCornerShape(999.dp))
            .liquidClickable(enabled = enabled, onClick = onClick)
            .padding(horizontal = 16.dp),
        contentAlignment = Alignment.CenterStart,
    ) {
        Text(
            text = label,
            style = MaterialTheme.typography.labelLarge,
            color = if (enabled) ShmandelColors.ChampagneRose else ShmandelColors.OnSurfaceMuted,
        )
    }
}

@Composable
private fun ToggleRow(label: String, checked: Boolean, onChange: (Boolean) -> Unit) {
    Row(
        modifier = Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(label, style = MaterialTheme.typography.bodyMedium, color = ShmandelColors.OnBackground)
        Switch(
            checked = checked,
            onCheckedChange = onChange,
            colors = SwitchDefaults.colors(
                checkedThumbColor = ShmandelColors.OnAccent,
                checkedTrackColor = ShmandelColors.Accent,
                uncheckedThumbColor = ShmandelColors.OnSurfaceMuted,
                uncheckedTrackColor = ShmandelColors.SurfaceVariant,
            ),
        )
    }
}
