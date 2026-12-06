package com.shmandel.app.core.network

import android.content.Context
import com.google.firebase.FirebaseApp
import com.google.firebase.messaging.FirebaseMessaging
import com.shmandel.app.BuildConfig
import com.shmandel.app.core.db.AppDatabase
import com.shmandel.app.core.db.QuestEntity
import com.shmandel.app.core.db.RelicEntity
import com.shmandel.app.core.db.SpotEntity
import com.shmandel.app.core.fcm.ShmandelNotifications
import com.shmandel.app.widget.ShmandelWidgetState
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.launch
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.MultipartBody
import okhttp3.RequestBody.Companion.asRequestBody
import okhttp3.RequestBody.Companion.toRequestBody
import java.io.File

class ShmandelRepository(
    private val context: Context,
    private val api: ApiService,
    private val db: AppDatabase,
) {
    @Volatile
    var currentUserId: String? = null
        private set

    @Volatile
    var currentUserName: String? = null
        private set

    @Volatile
    private var lastSelfCrystallizedRelicId: String? = null

    @Volatile
    private var lastSelfMatchedQuestId: String? = null

    fun consumeSelfCrystallized(relicId: String): Boolean {
        if (lastSelfCrystallizedRelicId == relicId) {
            lastSelfCrystallizedRelicId = null
            return true
        }
        return false
    }

    fun consumeSelfMatchedQuest(questId: String): Boolean {
        if (lastSelfMatchedQuestId == questId) {
            lastSelfMatchedQuestId = null
            return true
        }
        return false
    }

    fun observeRelics(): Flow<List<RelicEntity>> = db.relicDao().observeAll()

    fun observeSpots(): Flow<List<SpotEntity>> = db.spotDao().observeAll()

    fun observeActiveQuest(): Flow<QuestEntity?> = db.questDao().observeActive()

    private val prefs by lazy {
        context.getSharedPreferences("shmandel_widget_prefs", Context.MODE_PRIVATE)
    }

    fun setPartnerLockedPrompt(draftId: String, partnerName: String?) {
        prefs.edit()
            .putString("partner_locked_draft_id", draftId)
            .putString("partner_locked_name", partnerName ?: "Partner")
            .apply()
    }

    fun clearPartnerLockedPrompt() {
        prefs.edit()
            .remove("partner_locked_draft_id")
            .remove("partner_locked_name")
            .apply()
    }

    fun getPartnerLockedName(): String? =
        if (prefs.getString("partner_locked_draft_id", null) != null) {
            prefs.getString("partner_locked_name", "Partner")
        } else {
            null
        }

    fun mediaUrl(filename: String?): String? {
        if (filename.isNullOrBlank()) return null
        val base = ShmandelConfig.baseUrl.trim().trimEnd('/')
        return if (filename.startsWith("http://") || filename.startsWith("https://")) {
            filename
        } else {
            "$base/api/v1/media/${filename.trimStart('/')}"
        }
    }

    suspend fun testConnection(): String {
        val user = api.me()
        currentUserId = user.id
        currentUserName = user.name
        return "Connected as ${user.name} (${user.id})"
    }

    suspend fun syncAll() {
        runCatching {
            val me = api.me()
            currentUserId = me.id
            currentUserName = me.name
        }
        syncSpots()
        syncRelics()
        runCatching { syncActiveQuest() }
        runCatching {
            val draft = api.getActiveDraft()
            ShmandelWidgetState.saveCachedDraft(context, draft)
            if (draft != null && draft.partnerLocked && !draft.myLocked) {
                setPartnerLockedPrompt(draft.id, "Partner")
            } else {
                clearPartnerLockedPrompt()
            }
        }
        ShmandelWidgetState.updateAllWidgets(context)
    }

    suspend fun syncActiveQuest(): QuestEntity? {
        val dto = api.getActiveQuest()
        db.questDao().clearAll()
        val entity = dto?.toEntity()
        if (entity != null) {
            db.questDao().upsert(entity)
            clearPartnerLockedPrompt()
        }
        ShmandelWidgetState.updateAllWidgets(context)
        return entity
    }

    suspend fun startDraft(fogOfWar: Boolean): DraftDto {
        val draft = api.startOrGetDraft(DraftStartRequest(fogOfWar = fogOfWar))
        ShmandelWidgetState.saveCachedDraft(context, draft)
        ShmandelWidgetState.updateAllWidgets(context)
        return draft
    }

    suspend fun getActiveDraft(): DraftDto? {
        val draft = api.getActiveDraft()
        ShmandelWidgetState.saveCachedDraft(context, draft)
        return draft
    }

    suspend fun updateDraftFilters(
        draftId: String,
        maxBudget: Int,
        maxRadiusKm: Double,
        originLat: Double,
        originLng: Double,
        environment: String?,
        vibe: String?,
    ): List<SpotDto> {
        val candidates = api.updateDraftFilters(
            draftId = draftId,
            body = DraftFiltersRequest(
                maxBudget = maxBudget,
                maxRadiusKm = maxRadiusKm,
                originLat = originLat,
                originLng = originLng,
                environment = environment,
                vibe = vibe?.takeIf { it.isNotBlank() },
            ),
        ).candidates
        ShmandelWidgetState.loadCachedDraft(context)?.takeIf { it.id == draftId }?.let { cached ->
            ShmandelWidgetState.saveCachedDraft(context, cached.copy(candidates = candidates))
            ShmandelWidgetState.updateAllWidgets(context)
        }
        return candidates
    }

    suspend fun voteSpot(draftId: String, spotId: String, vote: String) {
        api.voteDraft(draftId, VoteRequest(spotId = spotId, vote = vote))
    }

    suspend fun lockDraft(draftId: String): LockResponse {
        val res = api.lockDraft(draftId)
        val quest = res.quest?.toEntity()
        if (quest != null) {
            lastSelfMatchedQuestId = quest.id
            db.questDao().clearAll()
            db.questDao().upsert(quest)
            clearPartnerLockedPrompt()
            ShmandelWidgetState.saveCachedDraft(context, null)
            ShmandelNotifications.cancelDraftLockedNotification(context)
        } else if (res.status == "CANCELLED") {
            ShmandelWidgetState.saveCachedDraft(context, null)
        } else {
            ShmandelWidgetState.loadCachedDraft(context)?.takeIf { it.id == draftId }?.let { cached ->
                ShmandelWidgetState.saveCachedDraft(
                    context,
                    cached.copy(status = res.status, myLocked = true),
                )
            }
        }
        ShmandelWidgetState.updateAllWidgets(context)
        return res
    }

    suspend fun checkinQuest(questId: String, lat: Double, lng: Double): QuestEntity {
        val dto = api.checkinQuest(questId, CheckinRequest(lat = lat, lng = lng))
        val entity = dto.toEntity()
        db.questDao().clearAll()
        if (entity.status == "ACTIVE") {
            db.questDao().upsert(entity)
        }
        ShmandelWidgetState.updateAllWidgets(context)
        return entity
    }

    suspend fun syncSpots() {
        val spots = api.getSpots().items.map { it.toEntity() }
        db.spotDao().upsertAll(spots)
    }

    suspend fun syncRelics() {
        if (currentUserId == null) {
            runCatching { currentUserId = api.me().id }
        }
        val uid = currentUserId
        val relics = api.getRelics().items.map { it.toEntity(uid) }
        db.relicDao().upsertAll(relics)
        ShmandelWidgetState.seedInitialSeenRelicsIfNeeded(context, relics)
        ShmandelNotifications.reconcileDarkroomReminders(context, relics)
        ShmandelWidgetState.updateAllWidgets(context)
    }

    suspend fun uploadRelic(
        jpegFile: File,
        caption: String,
        relicId: String? = null,
        questId: String? = null,
        lat: Double? = null,
        lng: Double? = null,
    ): RelicEntity {
        val textPlain = "text/plain".toMediaType()
        val imageJpeg = "image/jpeg".toMediaType()
        val filePart = MultipartBody.Part.createFormData(
            name = "file",
            filename = jpegFile.name,
            body = jpegFile.asRequestBody(imageJpeg),
        )
        val dto = api.uploadRelic(
            relicId = relicId?.toRequestBody(textPlain),
            questId = questId?.toRequestBody(textPlain),
            caption = caption.toRequestBody(textPlain),
            lat = lat?.toString()?.toRequestBody(textPlain),
            lng = lng?.toString()?.toRequestBody(textPlain),
            file = filePart,
        )
        val entity = dto.toEntity(currentUserId)
        if (entity.status == "CRYSTALLIZED") {
            lastSelfCrystallizedRelicId = entity.id
        }
        if (entity.mySubmitted || entity.status != "DEVELOPING") {
            ShmandelNotifications.cancelDarkroomExpiry(context, entity.id)
        }
        db.relicDao().upsert(entity)
        ShmandelWidgetState.updateAllWidgets(context)
        return entity
    }

    suspend fun registerFcmToken(token: String) {
        api.registerFcmToken(FcmTokenRequest(fcmToken = token))
    }

    fun syncFcmToken(scope: CoroutineScope) {
        runCatching {
            if (FirebaseApp.getApps(context).isEmpty()) return
            FirebaseMessaging.getInstance().token.addOnSuccessListener { token ->
                if (!token.isNullOrBlank()) {
                    scope.launch { runCatching { registerFcmToken(token) } }
                }
            }
        }
    }
}
