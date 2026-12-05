package com.shmandel.app.core.fcm

import androidx.glance.appwidget.updateAll
import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage
import com.shmandel.app.ShmandelApp
import com.shmandel.app.core.db.QuestEntity
import com.shmandel.app.core.db.RelicEntity
import com.shmandel.app.core.network.parseIsoEpochMs
import com.shmandel.app.widget.ShmandelWidget
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch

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

        scope.launch {
            when (data["type"]) {
                "RELIC_UNEXPOSED" -> {
                    val relicId = data["relic_id"] ?: return@launch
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
                    ShmandelWidget().updateAll(applicationContext)
                }

                "RELIC_CRYSTALLIZED" -> {
                    val synced = runCatching { app.repository.syncRelics() }.isSuccess
                    if (!synced) {
                        val relicId = data["relic_id"] ?: return@launch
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
                        ShmandelWidget().updateAll(applicationContext)
                    }
                }

                "DRAFT_PARTNER_LOCKED" -> {
                    val draftId = data["draft_id"] ?: return@launch
                    app.repository.setPartnerLockedPrompt(draftId, data["partner_name"])
                    ShmandelWidget().updateAll(applicationContext)
                }

                "QUEST_MATCHED" -> {
                    app.repository.clearPartnerLockedPrompt()
                    val synced = runCatching { app.repository.syncActiveQuest() }.isSuccess
                    if (!synced) {
                        val questId = data["quest_id"] ?: return@launch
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
                        ShmandelWidget().updateAll(applicationContext)
                    }
                }
            }
        }
    }
}
