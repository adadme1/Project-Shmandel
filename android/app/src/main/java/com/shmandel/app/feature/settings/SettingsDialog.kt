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
import com.shmandel.app.core.theme.ShmandelColors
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

    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false),
    ) {
        LiquidGlass(
            modifier = Modifier
                .fillMaxWidth()
                .padding(16.dp),
            shape = RoundedCornerShape(28.dp),
            tintAlpha = 0.86f,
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
                    Text(
                        text = "Server Settings",
                        style = MaterialTheme.typography.titleLarge,
                        color = ShmandelColors.OnBackground,
                    )
                    Text(
                        text = "Done",
                        style = MaterialTheme.typography.labelLarge,
                        color = ShmandelColors.Accent,
                        modifier = Modifier.liquidClickable {
                            ShmandelConfig.baseUrl = baseUrl
                            ShmandelConfig.authToken = token
                            repository.syncFcmToken(scope)
                            onDismiss()
                        }.padding(8.dp),
                    )
                }

                SectionLabel("BACKEND CONNECTION")
                SettingsField(baseUrl, "Server URL (e.g. https://app.yassuo.uk)") { baseUrl = it }
                SettingsField(token, "Bearer Token (u1 or u2)") { token = it }
                ActionRow(
                    label = if (testing) "Testing..." else "Test & Sync",
                    enabled = !testing,
                ) {
                    ShmandelConfig.baseUrl = baseUrl
                    ShmandelConfig.authToken = token
                    testing = true
                    scope.launch {
                        statusText = runCatching { repository.testConnection() }
                            .getOrElse { "Failed: ${repository.formatApiError(it)}" }
                        repository.syncFcmToken(scope)
                        runCatching { repository.syncAll() }
                        onSynced()
                        testing = false
                    }
                }
                statusText?.let { Muted(it) }

                SectionLabel("NOTIFICATIONS")
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                ) {
                    Text("Permission", color = ShmandelColors.OnBackground, style = MaterialTheme.typography.bodyMedium)
                    Text(
                        notifLabel,
                        color = if (notifEnabled) ShmandelColors.Accent else ShmandelColors.OnSurfaceMuted,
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
                ToggleRow("Forge & Quest Alerts", notifForge) {
                    notifForge = it
                    ShmandelConfig.notifForge = it
                }
                ToggleRow("Crystallized Relic Alerts", notifCodex) {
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

                SectionLabel("WIDGET SYNC")
                ActionRow(if (tokenCopied) "Bearer Token Copied" else "Copy Bearer Token") {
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

                SectionLabel("APP UPDATES")
                Muted("Installed: v${BuildConfig.VERSION_NAME}")
                ActionRow(if (checkingUpdate) "Checking..." else "Check for Updates", enabled = !checkingUpdate) {
                    checkingUpdate = true
                    updateCheckText = null
                    scope.launch {
                        runCatching { AppUpdater.checkForUpdate(context) }
                            .onSuccess { info ->
                                if (info != null) {
                                    updateCheckText = "Update ${info.versionTag} available — tap Update on Codex."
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
private fun SectionLabel(text: String) {
    Text(
        text = text,
        style = MaterialTheme.typography.labelSmall,
        color = ShmandelColors.Accent,
        modifier = Modifier.padding(top = 4.dp),
    )
}

@Composable
private fun Muted(text: String) {
    Text(text = text, style = MaterialTheme.typography.bodySmall, color = ShmandelColors.OnSurfaceMuted)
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
            focusedBorderColor = ShmandelColors.Accent.copy(alpha = 0.7f),
            unfocusedBorderColor = Color.White.copy(alpha = 0.14f),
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
            .height(44.dp)
            .clip(RoundedCornerShape(14.dp))
            .background(ShmandelColors.SurfaceVariant.copy(alpha = 0.7f))
            .liquidClickable(enabled = enabled, onClick = onClick),
        contentAlignment = Alignment.CenterStart,
    ) {
        Text(
            text = label,
            style = MaterialTheme.typography.labelLarge,
            color = if (enabled) ShmandelColors.Accent else ShmandelColors.OnSurfaceMuted,
            modifier = Modifier.padding(horizontal = 14.dp),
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
        Text(label, color = ShmandelColors.OnBackground, style = MaterialTheme.typography.bodyMedium)
        Switch(
            checked = checked,
            onCheckedChange = onChange,
            colors = SwitchDefaults.colors(
                checkedTrackColor = ShmandelColors.Accent,
                checkedThumbColor = ShmandelColors.OnAccent,
            ),
        )
    }
}
