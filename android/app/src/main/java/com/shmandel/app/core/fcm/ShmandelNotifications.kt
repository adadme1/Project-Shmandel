package com.shmandel.app.core.fcm

import android.Manifest
import android.annotation.SuppressLint
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.media.AudioAttributes
import android.net.Uri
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
import com.shmandel.app.core.db.QuestEntity
import com.shmandel.app.core.db.RelicEntity
import com.shmandel.app.core.network.DraftDto
import com.shmandel.app.core.network.ShmandelConfig
import com.shmandel.app.core.network.parseWaypoints
import com.shmandel.app.core.theme.ShmandelColors
import java.util.concurrent.TimeUnit

object ShmandelNotifications {
    const val CHANNEL_DARKROOM = "shmandel_darkroom"
    const val CHANNEL_FORGE = "shmandel_forge"
    const val CHANNEL_REDROOM = "shmandel_spicy"
    const val REMINDER_LEAD_MS = 2L * 60L * 60L * 1000L
    const val KEY_RELIC_ID = "relic_id"
    private const val NOTIFY_ID_DRAFT_LOCKED = 2001

    private const val NOTIF_PREFS = "shmandel_notif_prefs"
    private const val KEY_BASELINE_SEEDED = "notif_baseline_seeded"
    private const val KEY_SEEN_UNEXPOSED = "notif_seen_unexposed_ids"
    private const val KEY_SEEN_CRYSTALLIZED = "notif_seen_crystallized_ids"
    private const val KEY_LAST_PARTNER_LOCKED_DRAFT = "notif_last_partner_locked_draft_id"
    private const val KEY_LAST_QUEST_ID = "notif_last_quest_id"

    private fun notifPrefs(context: Context): SharedPreferences =
        context.getSharedPreferences(NOTIF_PREFS, Context.MODE_PRIVATE)

    private fun readList(p: SharedPreferences, key: String): List<String> =
        p.getString(key, null)
            ?.split('|')
            ?.filter { it.isNotBlank() }
            ?: emptyList()

    fun markUnexposedNotified(context: Context, relicId: String) {
        if (relicId.isBlank()) return
        val p = notifPrefs(context)
        val list = readList(p, KEY_SEEN_UNEXPOSED).toMutableList()
        if (relicId !in list) {
            list.add(relicId)
            p.edit().putString(KEY_SEEN_UNEXPOSED, list.takeLast(100).joinToString("|")).apply()
        }
    }

    fun markCrystallizedNotified(context: Context, relicId: String) {
        if (relicId.isBlank()) return
        val p = notifPrefs(context)
        val list = readList(p, KEY_SEEN_CRYSTALLIZED).toMutableList()
        if (relicId !in list) {
            list.add(relicId)
            p.edit().putString(KEY_SEEN_CRYSTALLIZED, list.takeLast(120).joinToString("|")).apply()
        }
    }

    fun markPartnerLockedNotified(context: Context, draftId: String) {
        if (draftId.isBlank()) return
        notifPrefs(context).edit().putString(KEY_LAST_PARTNER_LOCKED_DRAFT, draftId).apply()
    }

    fun markQuestMatchedNotified(context: Context, questId: String) {
        if (questId.isBlank()) return
        notifPrefs(context).edit().putString(KEY_LAST_QUEST_ID, questId).apply()
    }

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
            NotificationChannel(
                CHANNEL_REDROOM,
                "Red Room Alerts",
                NotificationManager.IMPORTANCE_HIGH,
            ).apply {
                description = "Private Red Room alerts"
                val pulseUri = Uri.parse("android.resource://${context.packageName}/${R.raw.redroom_pulse}")
                val audioAttrs = AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_NOTIFICATION_RINGTONE)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build()
                setSound(pulseUri, audioAttrs)
                enableVibration(true)
                vibrationPattern = longArrayOf(0L, 120L, 80L, 150L, 450L, 160L, 75L, 210L, 350L, 200L, 70L, 255L)
                enableLights(true)
                lightColor = 0xFFE62E52.toInt()
                lockscreenVisibility = Notification.VISIBILITY_PRIVATE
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

    fun showRelicUnexposed(
        context: Context,
        relicId: String,
        initiatorName: String?,
        expiresAtEpochMs: Long? = null,
        isSpicy: Boolean = false,
    ) {
        markUnexposedNotified(context, relicId)
        val remaining = expiresAtEpochMs?.let { exp ->
            val secs = ((exp - System.currentTimeMillis()) / 1000L).coerceAtLeast(0L)
            if (secs > 0L) "${secs / 3600}h ${(secs % 3600) / 60}m" else null
        }
        if (isSpicy) {
            if (ShmandelConfig.notifDarkroom && canPost(context)) {
                RedRoomHaptics.playIncomingSpicyAlarm(context)
            }
            val body = remaining?.let { "$it left to expose your half." }
                ?: "Expose your half · 24h seal"
            post(
                context = context,
                channelId = CHANNEL_REDROOM,
                id = notificationId("unexposed", relicId),
                title = "Red Room · Velvet film waiting",
                body = body,
                accentColor = ShmandelColors.SpicyAccent.toArgb(),
                isPrivate = true,
                intentConfig = { putExtra(MainActivity.EXTRA_OPEN_CAPTURE_RELIC_ID, relicId) },
                builderConfig = { pi -> addAction(0, "Enter Red Room", pi) },
                enabled = ShmandelConfig.notifDarkroom,
            )
            return
        }
        val who = initiatorName?.takeIf { it.isNotBlank() } ?: "Partner"
        val body = remaining?.let { "$it left to expose your half together." }
            ?: "Take your photo within 24h to reveal both frames together."
        post(
            context = context,
            channelId = CHANNEL_DARKROOM,
            id = notificationId("unexposed", relicId),
            title = "Darkroom · $who snapped a moment",
            body = body,
            intentConfig = { putExtra(MainActivity.EXTRA_OPEN_CAPTURE_RELIC_ID, relicId) },
            builderConfig = { pi -> addAction(0, "Expose Now", pi) },
            enabled = ShmandelConfig.notifDarkroom,
        )
    }

    fun showRelicCrystallized(
        context: Context,
        relicId: String,
        previewBitmap: Bitmap? = null,
        captionText: String? = null,
        isSpicy: Boolean = false,
    ) {
        markCrystallizedNotified(context, relicId)
        cancelDarkroomNotifications(context, relicId)
        if (isSpicy) {
            post(
                context = context,
                channelId = CHANNEL_REDROOM,
                id = notificationId("crystallized", relicId),
                enabled = ShmandelConfig.notifCodex,
                title = "Red Room · Velvet film developed",
                body = "Hold inside app to reveal.",
                accentColor = ShmandelColors.SpicyAccent.toArgb(),
                isPrivate = true,
                intentConfig = {
                    putExtra(MainActivity.EXTRA_OPEN_TAB, MainActivity.TAB_CODEX)
                    putExtra(MainActivity.EXTRA_OPEN_RELIC_ID, relicId)
                },
                builderConfig = { pi ->
                    addAction(0, "Enter Red Room", pi)
                },
            )
            return
        }
        val body = captionText?.takeIf { it.isNotBlank() }
            ?: "Both frames are developed. Tap to view in Codex."
        post(
            context = context,
            channelId = CHANNEL_DARKROOM,
            id = notificationId("crystallized", relicId),
            enabled = ShmandelConfig.notifCodex,
            title = "Relic crystallized",
            body = body,
            intentConfig = {
                putExtra(MainActivity.EXTRA_OPEN_TAB, MainActivity.TAB_CODEX)
                putExtra(MainActivity.EXTRA_OPEN_RELIC_ID, relicId)
            },
            builderConfig = { pi ->
                addAction(0, "View Relic", pi)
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

    fun showDarkroomExpiryWarning(
        context: Context,
        relicId: String,
        remainingMs: Long,
        isSpicy: Boolean = false,
    ) {
        val mins = TimeUnit.MILLISECONDS.toMinutes(remainingMs).coerceAtLeast(1L)
        val remainingLabel = if (mins >= 60L) "${mins / 60}h ${mins % 60}m" else "${mins}m"
        if (isSpicy) {
            post(
                context = context,
                channelId = CHANNEL_REDROOM,
                id = notificationId("expiry", relicId),
                title = "Red Room · Film fading soon",
                body = "$remainingLabel left before this velvet roll expires.",
                accentColor = ShmandelColors.SpicyAccent.toArgb(),
                isPrivate = true,
                intentConfig = { putExtra(MainActivity.EXTRA_OPEN_CAPTURE_RELIC_ID, relicId) },
                builderConfig = { pi -> addAction(0, "Enter Red Room", pi) },
                enabled = ShmandelConfig.notifDarkroom,
            )
            return
        }
        post(
            context = context,
            channelId = CHANNEL_DARKROOM,
            id = notificationId("expiry", relicId),
            title = "Darkroom film fading soon",
            body = "$remainingLabel left to snap your photo and reveal both frames.",
            intentConfig = { putExtra(MainActivity.EXTRA_OPEN_CAPTURE_RELIC_ID, relicId) },
            builderConfig = { pi -> addAction(0, "Expose Now", pi) },
            enabled = ShmandelConfig.notifDarkroom,
        )
    }

    fun showDraftPartnerLocked(context: Context, draftId: String, partnerName: String?) {
        markPartnerLockedNotified(context, draftId)
        val who = partnerName?.takeIf { it.isNotBlank() } ?: "Partner"
        post(
            context = context,
            channelId = CHANNEL_FORGE,
            id = NOTIFY_ID_DRAFT_LOCKED,
            title = "Forge · $who locked in",
            body = "Finish voting and lock in to reveal your match.",
            intentConfig = { putExtra(MainActivity.EXTRA_OPEN_TAB, MainActivity.TAB_FORGE) },
            builderConfig = { pi -> addAction(0, "Open Forge", pi) },
            enabled = ShmandelConfig.notifForge,
        )
    }

    fun showQuestMatched(
        context: Context,
        questId: String,
        title: String?,
        clue: String? = null,
        fogOfWar: Boolean = false,
    ) {
        markQuestMatchedNotified(context, questId)
        cancelDraftLockedNotification(context)
        val header = title?.takeIf { it.isNotBlank() }?.let { "Quest Matched · $it" } ?: "Quest Matched"
        val body = clue?.trim()?.takeIf { it.isNotEmpty() }
            ?: if (fogOfWar) {
                "Fog of War is active — follow the first clue in Forge."
            } else {
                "Your matched spot is ready for GPS check-in."
            }
        post(
            context = context,
            channelId = CHANNEL_FORGE,
            id = notificationId("quest_matched", questId),
            title = header,
            body = body,
            intentConfig = { putExtra(MainActivity.EXTRA_OPEN_TAB, MainActivity.TAB_FORGE) },
            builderConfig = { pi -> addAction(0, "Open Forge", pi) },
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

    /** Triggers the Red Room channel alert + 5s escalating heartbeat vibration. */
    fun showSpicyTest(context: Context): Boolean {
        if (!canPost(context)) return false
        RedRoomHaptics.playIncomingSpicyAlarm(context)
        post(
            context = context,
            channelId = CHANNEL_REDROOM,
            id = 2998,
            title = "Red Room · Velvet film waiting",
            body = "Test alert · 5s heartbeat pulse active.",
            accentColor = ShmandelColors.SpicyAccent.toArgb(),
            isPrivate = true,
            intentConfig = { putExtra(MainActivity.EXTRA_OPEN_TAB, MainActivity.TAB_CODEX) },
            builderConfig = { pi -> addAction(0, "Enter Red Room", pi) },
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
        if (!ShmandelConfig.notifDarkroom) {
            for (relic in relics) {
                cancelDarkroomExpiry(context, relic.id)
            }
            return
        }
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

    /** Sync-driven deduplicated notifications matching iOS NotificationManager.processUpdate. */
    fun processSyncUpdate(
        context: Context,
        relics: List<RelicEntity>,
        activeQuest: QuestEntity?,
        activeDraft: DraftDto?,
    ) {
        val p = notifPrefs(context)
        val now = System.currentTimeMillis()
        val pendingUnexposed = relics.filter {
            it.status == "DEVELOPING" &&
                it.partnerSubmitted &&
                !it.mySubmitted &&
                it.expiresAtEpochMs > now
        }
        val crystallized = relics.filter { it.status == "CRYSTALLIZED" }
        val partnerLockedWaiting = activeDraft != null &&
            activeDraft.partnerLocked &&
            !activeDraft.myLocked &&
            activeDraft.status != "MATCHED" &&
            activeDraft.status != "CANCELLED"

        if (!p.getBoolean(KEY_BASELINE_SEEDED, false)) {
            val edit = p.edit()
                .putBoolean(KEY_BASELINE_SEEDED, true)
                .putString(KEY_SEEN_CRYSTALLIZED, crystallized.map { it.id }.take(100).joinToString("|"))
            if (activeQuest != null && activeQuest.status == "ACTIVE") {
                edit.putString(KEY_LAST_QUEST_ID, activeQuest.id)
            }
            edit.apply()
        }

        // 1. RELIC_UNEXPOSED + Darkroom 2h expiry reminders
        val seenUnexposed = readList(p, KEY_SEEN_UNEXPOSED).toMutableSet()
        for (relic in pendingUnexposed) {
            if (relic.id !in seenUnexposed) {
                seenUnexposed.add(relic.id)
                showRelicUnexposed(context, relic.id, null, relic.expiresAtEpochMs, isSpicy = relic.isSpicy)
            }
        }
        val activePendingIds = pendingUnexposed.map { it.id }.toSet()
        p.edit().putString(
            KEY_SEEN_UNEXPOSED,
            seenUnexposed.intersect(activePendingIds).joinToString("|"),
        ).apply()
        reconcileDarkroomReminders(context, relics)

        // 2. RELIC_CRYSTALLIZED
        val seenCrystallized = readList(p, KEY_SEEN_CRYSTALLIZED).toMutableList()
        val seenCrystallizedSet = seenCrystallized.toMutableSet()
        for (relic in crystallized) {
            if (relic.id !in seenCrystallizedSet) {
                seenCrystallizedSet.add(relic.id)
                seenCrystallized.add(relic.id)
                val captionText = if (relic.isSpicy) {
                    null
                } else {
                    listOfNotNull(
                        relic.u1Caption?.trim()?.takeIf { it.isNotEmpty() },
                        relic.u2Caption?.trim()?.takeIf { it.isNotEmpty() },
                    ).joinToString(" / ").takeIf { it.isNotEmpty() }
                }
                showRelicCrystallized(
                    context = context,
                    relicId = relic.id,
                    previewBitmap = null,
                    captionText = captionText,
                    isSpicy = relic.isSpicy,
                )
            }
        }
        p.edit().putString(KEY_SEEN_CRYSTALLIZED, seenCrystallized.takeLast(120).joinToString("|")).apply()

        // 3. DRAFT_PARTNER_LOCKED
        if (partnerLockedWaiting && activeDraft != null) {
            if (p.getString(KEY_LAST_PARTNER_LOCKED_DRAFT, null) != activeDraft.id) {
                showDraftPartnerLocked(context, activeDraft.id, null)
            }
        } else {
            p.edit().remove(KEY_LAST_PARTNER_LOCKED_DRAFT).apply()
        }

        // 4. QUEST_MATCHED
        if (activeQuest != null && activeQuest.status == "ACTIVE") {
            if (p.getString(KEY_LAST_QUEST_ID, null) != activeQuest.id) {
                val clue = parseWaypoints(activeQuest.waypointsJson)
                    .firstOrNull { it.seq == activeQuest.currentStep }
                    ?.clue
                showQuestMatched(
                    context = context,
                    questId = activeQuest.id,
                    title = activeQuest.title,
                    clue = clue,
                    fogOfWar = activeQuest.fogOfWar,
                )
            }
        } else {
            p.edit().remove(KEY_LAST_QUEST_ID).apply()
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
        accentColor: Int = ShmandelColors.Accent.toArgb(),
        isPrivate: Boolean = false,
        intentConfig: Intent.() -> Unit,
        builderConfig: NotificationCompat.Builder.(PendingIntent) -> Unit = {},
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

        val builder = NotificationCompat.Builder(context, channelId)
            .setSmallIcon(R.drawable.ic_notification)
            .setColor(accentColor)
            .setContentTitle(title)
            .setContentText(body)
            .setAutoCancel(true)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setContentIntent(pendingIntent)

        if (isPrivate) {
            val publicVersion = NotificationCompat.Builder(context, channelId)
                .setSmallIcon(R.drawable.ic_notification)
                .setColor(accentColor)
                .setContentTitle("Shmandel")
                .setContentText("New activity waiting")
                .build()
            builder.setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
                .setPublicVersion(publicVersion)
        }

        val notification = builder
            .apply { builderConfig(pendingIntent) }
            .build()

        NotificationManagerCompat.from(context).notify(id, notification)
    }
}
