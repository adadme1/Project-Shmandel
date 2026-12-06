package com.shmandel.app.core.fcm

import androidx.core.graphics.drawable.toBitmap
import coil.request.ImageRequest
import coil.request.SuccessResult
import coil.size.Precision
import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage
import com.shmandel.app.ShmandelApp
import com.shmandel.app.core.db.QuestEntity
import com.shmandel.app.core.db.RelicEntity
import com.shmandel.app.core.network.parseIsoEpochMs
import com.shmandel.app.widget.ShmandelWidgetState
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeoutOrNull

class ShmandelFcmService : FirebaseMessagingService() {

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    override fun onNewToken(token: String) {
        val app = applicationContext as? ShmandelApp ?: return
        scope.launch {
            runCatching { app.repository.registerFcmToken(token) }
        }
    }

    override fun onMessageReceived(message: RemoteMessage) {
        val data = message.data
        if (data.isEmpty()) return
        val app = applicationContext as? ShmandelApp ?: return

        runBlocking(Dispatchers.IO) {
            when (data["type"]) {
                "RELIC_UNEXPOSED" -> {
                    val relicId = data["relic_id"] ?: return@runBlocking
                    val existing = app.db.relicDao().getById(relicId)
                    val expiresAt = parseIsoEpochMs(data["expires_at"])
                        ?: existing?.expiresAtEpochMs
                        ?: (System.currentTimeMillis() + 86_400_000L)
                    app.db.relicDao().upsert(
                        RelicEntity(
                            id = relicId,
                            questId = existing?.questId,
                            status = "DEVELOPING",
                            u1Thumb = existing?.u1Thumb,
                            u1Caption = existing?.u1Caption,
                            u2Thumb = existing?.u2Thumb,
                            u2Caption = existing?.u2Caption,
                            lat = existing?.lat,
                            lng = existing?.lng,
                            partnerSubmitted = true,
                            mySubmitted = existing?.mySubmitted ?: false,
                            expiresAtEpochMs = expiresAt,
                            crystallizedAtEpochMs = null,
                        )
                    )
                    ShmandelWidgetState.updateAllWidgets(applicationContext)
                    ShmandelNotifications.scheduleDarkroomExpiry(
                        applicationContext,
                        relicId,
                        expiresAt,
                        replace = true,
                    )
                    ShmandelNotifications.showRelicUnexposed(
                        applicationContext,
                        relicId,
                        data["initiator_name"],
                    )
                }

                "RELIC_CRYSTALLIZED" -> {
                    val relicId = data["relic_id"]
                    val synced = withTimeoutOrNull(8_000L) {
                        runCatching { app.repository.syncRelics() }.isSuccess
                    } == true
                    if (!synced && relicId != null) {
                        val existing = app.db.relicDao().getById(relicId)
                        app.db.relicDao().upsert(
                            RelicEntity(
                                id = relicId,
                                questId = existing?.questId,
                                status = "CRYSTALLIZED",
                                u1Thumb = data["thumb_u1"] ?: existing?.u1Thumb,
                                u1Caption = existing?.u1Caption,
                                u2Thumb = data["thumb_u2"] ?: existing?.u2Thumb,
                                u2Caption = existing?.u2Caption,
                                lat = existing?.lat,
                                lng = existing?.lng,
                                partnerSubmitted = true,
                                mySubmitted = true,
                                expiresAtEpochMs = existing?.expiresAtEpochMs ?: System.currentTimeMillis(),
                                crystallizedAtEpochMs = System.currentTimeMillis(),
                            )
                        )
                        ShmandelWidgetState.updateAllWidgets(applicationContext)
                    }
                    if (relicId != null) {
                        ShmandelNotifications.cancelDarkroomExpiry(applicationContext, relicId)
                        if (!app.repository.consumeSelfCrystallized(relicId)) {
                            val previewBitmap = loadPreviewBitmap(app, data["thumb_u2"] ?: data["thumb_u1"])
                            ShmandelNotifications.showRelicCrystallized(
                                applicationContext,
                                relicId,
                                previewBitmap,
                            )
                        }
                    }
                }

                "DRAFT_PARTNER_LOCKED" -> {
                    val draftId = data["draft_id"] ?: return@runBlocking
                    val partnerName = data["partner_name"]
                    app.repository.setPartnerLockedPrompt(draftId, partnerName)
                    withTimeoutOrNull(5_000L) {
                        runCatching { app.repository.getActiveDraft() }
                    }
                    ShmandelWidgetState.updateAllWidgets(applicationContext)
                    ShmandelNotifications.showDraftPartnerLocked(
                        applicationContext,
                        draftId,
                        partnerName,
                    )
                }

                "QUEST_MATCHED" -> {
                    app.repository.clearPartnerLockedPrompt()
                    ShmandelWidgetState.saveCachedDraft(applicationContext, null)
                    ShmandelNotifications.cancelDraftLockedNotification(applicationContext)
                    val synced = withTimeoutOrNull(8_000L) {
                        runCatching { app.repository.syncActiveQuest() }.isSuccess
                    } == true
                    val questId = data["quest_id"]
                    if (!synced && questId != null) {
                        val title = data["title"] ?: "New Quest"
                        app.db.questDao().clearAll()
                        app.db.questDao().upsert(
                            QuestEntity(
                                id = questId,
                                title = title,
                                status = "ACTIVE",
                                fogOfWar = false,
                                waypointsJson = "[]",
                                currentStep = 0,
                            )
                        )
                        ShmandelWidgetState.updateAllWidgets(applicationContext)
                    }
                    if (questId != null && !app.repository.consumeSelfMatchedQuest(questId)) {
                        ShmandelNotifications.showQuestMatched(
                            applicationContext,
                            questId,
                            data["title"],
                        )
                    }
                }
            }
        }
    }

    private suspend fun loadPreviewBitmap(app: ShmandelApp, thumbFilename: String?) =
        app.repository.mediaUrl(thumbFilename)?.let { url ->
            withTimeoutOrNull(3_000L) {
                runCatching {
                    val request = ImageRequest.Builder(app)
                        .data(url)
                        .size(400, 400)
                        .precision(Precision.INEXACT)
                        .allowHardware(false)
                        .build()
                    (app.imageLoader.execute(request) as? SuccessResult)?.drawable?.toBitmap()
                }.getOrNull()
            }
        }
}
