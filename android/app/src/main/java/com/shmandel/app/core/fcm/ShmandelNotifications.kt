package com.shmandel.app.core.fcm

import android.Manifest
import android.annotation.SuppressLint
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.os.Build
import androidx.compose.ui.graphics.toArgb
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import androidx.work.ExistingWorkPolicy
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.workDataOf
import com.shmandel.app.MainActivity
import com.shmandel.app.R
import com.shmandel.app.core.db.RelicEntity
import com.shmandel.app.core.network.ShmandelConfig
import com.shmandel.app.core.theme.ShmandelColors
import java.util.concurrent.TimeUnit

object ShmandelNotifications {
    const val CHANNEL_DARKROOM = "shmandel_darkroom"
    const val CHANNEL_FORGE = "shmandel_forge"
    const val REMINDER_LEAD_MS = 2L * 60L * 60L * 1000L
    const val KEY_RELIC_ID = "relic_id"
    private const val NOTIFY_ID_DRAFT_LOCKED = 2001

    fun ensureChannels(context: Context) {
        val manager = context.getSystemService(NotificationManager::class.java) ?: return
        val channels = listOf(
            NotificationChannel(
                CHANNEL_DARKROOM,
                "Darkroom",
                NotificationManager.IMPORTANCE_HIGH,
            ).apply {
                description = "Partner photo snaps, reveals, and expiry reminders"
            },
            NotificationChannel(
                CHANNEL_FORGE,
                "Forge & Quests",
                NotificationManager.IMPORTANCE_HIGH,
            ).apply {
                description = "Draft locks and matched quests"
            },
        )
        manager.createNotificationChannels(channels)
    }

    fun canPost(context: Context): Boolean {
        if (!NotificationManagerCompat.from(context).areNotificationsEnabled()) return false
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            ContextCompat.checkSelfPermission(
                context,
                Manifest.permission.POST_NOTIFICATIONS,
            ) == PackageManager.PERMISSION_GRANTED
        } else {
            true
        }
    }

    fun showRelicUnexposed(context: Context, relicId: String, initiatorName: String?) {
        val who = initiatorName?.takeIf { it.isNotBlank() } ?: "Partner"
        post(
            context = context,
            channelId = CHANNEL_DARKROOM,
            id = notificationId("unexposed", relicId),
            title = "$who snapped a moment",
            body = "Take your photo within 24h to reveal both frames together.",
            intentConfig = { putExtra(MainActivity.EXTRA_OPEN_CAPTURE_RELIC_ID, relicId) },
            enabled = ShmandelConfig.notifDarkroom,
        )
    }

    fun showRelicCrystallized(context: Context, relicId: String, previewBitmap: Bitmap? = null) {
        cancelDarkroomNotifications(context, relicId)
        post(
            context = context,
            channelId = CHANNEL_DARKROOM,
            id = notificationId("crystallized", relicId),
            enabled = ShmandelConfig.notifCodex,
            title = "Relic crystallized",
            body = "Both frames are developed. Tap to view in Codex.",
            intentConfig = {
                putExtra(MainActivity.EXTRA_OPEN_TAB, MainActivity.TAB_CODEX)
                putExtra(MainActivity.EXTRA_OPEN_RELIC_ID, relicId)
            },
            builderConfig = {
                if (previewBitmap != null) {
                    setLargeIcon(previewBitmap)
                    setStyle(
                        NotificationCompat.BigPictureStyle()
                            .bigPicture(previewBitmap)
                            .bigLargeIcon(null as Bitmap?),
                    )
                }
            },
        )
    }

    fun showDarkroomExpiryWarning(context: Context, relicId: String, remainingMs: Long) {
        val mins = TimeUnit.MILLISECONDS.toMinutes(remainingMs).coerceAtLeast(1L)
        val remainingLabel = if (mins >= 60L) "${mins / 60}h ${mins % 60}m" else "${mins}m"
        post(
            context = context,
            channelId = CHANNEL_DARKROOM,
            id = notificationId("expiry", relicId),
            title = "Darkroom film fading soon",
            body = "$remainingLabel left to snap your photo and reveal both frames.",
            intentConfig = { putExtra(MainActivity.EXTRA_OPEN_CAPTURE_RELIC_ID, relicId) },
            enabled = ShmandelConfig.notifDarkroom,
        )
    }

    fun showDraftPartnerLocked(context: Context, draftId: String, partnerName: String?) {
        val who = partnerName?.takeIf { it.isNotBlank() } ?: "Partner"
        post(
            context = context,
            channelId = CHANNEL_FORGE,
            id = NOTIFY_ID_DRAFT_LOCKED,
            title = "$who locked in",
            body = "Finish voting and lock in to reveal your match.",
            intentConfig = { putExtra(MainActivity.EXTRA_OPEN_TAB, MainActivity.TAB_FORGE) },
            enabled = ShmandelConfig.notifForge,
        )
    }

    fun showQuestMatched(context: Context, questId: String, title: String?) {
        cancelDraftLockedNotification(context)
        val header = title?.takeIf { it.isNotBlank() }?.let { "Quest matched: $it" } ?: "Quest matched"
        post(
            context = context,
            channelId = CHANNEL_FORGE,
            id = notificationId("quest_matched", questId),
            title = header,
            body = "Tap to view your active quest and first clue.",
            intentConfig = { putExtra(MainActivity.EXTRA_OPEN_TAB, MainActivity.TAB_FORGE) },
            enabled = ShmandelConfig.notifForge,
        )
    }

    /** Returns false when the system blocks notifications. */
    fun showTest(context: Context): Boolean {
        if (!canPost(context)) return false
        post(
            context = context,
            channelId = CHANNEL_DARKROOM,
            id = 2999,
            title = "Shmandel",
            body = "Test notification. Alerts are working.",
            intentConfig = { putExtra(MainActivity.EXTRA_OPEN_TAB, MainActivity.TAB_CODEX) },
        )
        return true
    }

    fun cancelDraftLockedNotification(context: Context) {
        NotificationManagerCompat.from(context).cancel(NOTIFY_ID_DRAFT_LOCKED)
    }

    fun cancelDarkroomNotifications(context: Context, relicId: String) {
        val manager = NotificationManagerCompat.from(context)
        manager.cancel(notificationId("unexposed", relicId))
        manager.cancel(notificationId("expiry", relicId))
    }

    fun scheduleDarkroomExpiry(
        context: Context,
        relicId: String,
        expiresAtEpochMs: Long,
        replace: Boolean = false,
    ) {
        val delayMs = (expiresAtEpochMs - REMINDER_LEAD_MS) - System.currentTimeMillis()
        if (delayMs <= 0L) return

        val request = OneTimeWorkRequestBuilder<DarkroomExpiryWorker>()
            .setInitialDelay(delayMs, TimeUnit.MILLISECONDS)
            .setInputData(workDataOf(KEY_RELIC_ID to relicId))
            .build()

        WorkManager.getInstance(context).enqueueUniqueWork(
            expiryWorkName(relicId),
            if (replace) ExistingWorkPolicy.REPLACE else ExistingWorkPolicy.KEEP,
            request,
        )
    }

    fun cancelDarkroomExpiry(context: Context, relicId: String) {
        WorkManager.getInstance(context).cancelUniqueWork(expiryWorkName(relicId))
        cancelDarkroomNotifications(context, relicId)
    }

    fun reconcileDarkroomReminders(context: Context, relics: List<RelicEntity>) {
        val now = System.currentTimeMillis()
        for (relic in relics) {
            if (relic.status == "DEVELOPING" &&
                relic.partnerSubmitted &&
                !relic.mySubmitted &&
                relic.expiresAtEpochMs > now
            ) {
                scheduleDarkroomExpiry(context, relic.id, relic.expiresAtEpochMs, replace = false)
            } else {
                cancelDarkroomExpiry(context, relic.id)
            }
        }
    }

    private fun notificationId(prefix: String, id: String): Int = "$prefix:$id".hashCode()

    private fun expiryWorkName(relicId: String): String = "darkroom_expiry_$relicId"

    @SuppressLint("MissingPermission")
    private fun post(
        context: Context,
        channelId: String,
        id: Int,
        title: String,
        body: String,
        intentConfig: Intent.() -> Unit,
        builderConfig: NotificationCompat.Builder.() -> Unit = {},
        enabled: Boolean = true,
    ) {
        ensureChannels(context)
        if (!enabled || !canPost(context)) return

        val intent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            intentConfig()
        }
        val pendingIntent = PendingIntent.getActivity(
            context,
            id,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val notification = NotificationCompat.Builder(context, channelId)
            .setSmallIcon(R.drawable.ic_notification)
            .setColor(ShmandelColors.Accent.toArgb())
            .setContentTitle(title)
            .setContentText(body)
            .setAutoCancel(true)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setContentIntent(pendingIntent)
            .apply(builderConfig)
            .build()

        NotificationManagerCompat.from(context).notify(id, notification)
    }
}
