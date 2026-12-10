package com.shmandel.app.core.network

import android.content.Context
import com.google.firebase.FirebaseApp
import com.google.firebase.messaging.FirebaseMessaging
import com.shmandel.app.BuildConfig
import com.shmandel.app.ShmandelApp
import com.shmandel.app.core.db.AppDatabase
import com.shmandel.app.core.db.QuestEntity
import com.shmandel.app.core.db.RelicEntity
import com.shmandel.app.core.db.SpotEntity
import com.shmandel.app.core.fcm.ShmandelNotifications
import com.shmandel.app.widget.ShmandelWidgetState
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.MultipartBody
import okhttp3.Request
import okhttp3.RequestBody.Companion.asRequestBody
import okhttp3.RequestBody.Companion.toRequestBody
import retrofit2.HttpException
import retrofit2.Response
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

    private val _activeDraft = MutableStateFlow<DraftDto?>(ShmandelWidgetState.loadCachedDraft(context))
    val activeDraft: StateFlow<DraftDto?> = _activeDraft.asStateFlow()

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
        val trimmed = filename.trim()
        if (trimmed.startsWith("http://") || trimmed.startsWith("https://")) {
            return trimmed
        }
        val base = ShmandelConfig.baseUrl.trim().trimEnd('/')
        val clean = trimmed.trimStart('/')
        return if (clean.startsWith("api/v1/media/")) {
            "$base/$clean"
        } else {
            "$base/api/v1/media/$clean"
        }
    }

    fun fullPhotoUrl(thumbFilename: String?): String? {
        if (thumbFilename.isNullOrBlank()) return null
        val trimmed = thumbFilename.trim()
        val full = if (trimmed.endsWith("_thumb.jpg")) {
            trimmed.removeSuffix("_thumb.jpg") + ".jpg"
        } else {
            trimmed
        }
        return mediaUrl(full)
    }

    fun formatApiError(err: Throwable): String {
        if (err is HttpException) {
            val code = err.code()
            val raw = runCatching { err.response()?.errorBody()?.string() }.getOrNull().orEmpty()
            return if (raw.contains("<html", ignoreCase = true) || raw.contains("<!DOCTYPE", ignoreCase = true)) {
                "Server error ($code): Backend unreachable"
            } else {
                val msg = raw.ifBlank { err.message() }.take(160)
                "Server error ($code): $msg"
            }
        }
        return err.message ?: err.javaClass.simpleName
    }

    suspend fun testConnection(): String {
        val user = api.me()
        currentUserId = user.id
        currentUserName = user.name
        return "Connected as ${user.name} (${user.id})"
    }

    suspend fun syncAll() {
        try {
            val me = api.me()
            currentUserId = me.id
            currentUserName = me.name

            syncSpots()
            val syncedRelics = syncRelicsInternal()
            val activeQuest = syncActiveQuestInternal()
            val draft = unwrapNullable(api.getActiveDraft())
            _activeDraft.value = draft
            ShmandelWidgetState.saveCachedDraft(context, draft)
            if (draft != null && draft.partnerLocked && !draft.myLocked) {
                setPartnerLockedPrompt(draft.id, "Partner")
            } else {
                clearPartnerLockedPrompt()
            }
            ShmandelWidgetState.setLastSyncError(context, null)
            ShmandelNotifications.processSyncUpdate(context, syncedRelics, activeQuest, draft)
            ShmandelWidgetState.updateAllWidgets(context)
        } catch (err: Throwable) {
            val widgetErr = if (err is HttpException && err.code() in listOf(401, 403)) {
                "401 · Check Settings token"
            } else {
                "Offline"
            }
            ShmandelWidgetState.setLastSyncError(context, widgetErr)
            ShmandelWidgetState.updateAllWidgets(context)
            throw err
        }
    }

    suspend fun syncActiveQuest(): QuestEntity? {
        val entity = syncActiveQuestInternal()
        ShmandelWidgetState.updateAllWidgets(context)
        return entity
    }

    private fun <T> unwrapNullable(res: Response<T?>): T? {
        if (!res.isSuccessful) throw HttpException(res)
        return res.body()
    }

    private suspend fun syncActiveQuestInternal(): QuestEntity? {
        val dto = unwrapNullable(api.getActiveQuest())
        db.questDao().clearAll()
        val entity = dto?.toEntity()
        if (entity != null) {
            db.questDao().upsert(entity)
            clearPartnerLockedPrompt()
        }
        return entity
    }

    suspend fun startDraft(fogOfWar: Boolean): DraftDto {
        val draft = api.startOrGetDraft(DraftStartRequest(fogOfWar = fogOfWar))
        _activeDraft.value = draft
        ShmandelWidgetState.saveCachedDraft(context, draft)
        ShmandelWidgetState.updateAllWidgets(context)
        return draft
    }

    suspend fun getActiveDraft(): DraftDto? {
        val draft = unwrapNullable(api.getActiveDraft())
        _activeDraft.value = draft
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
        val base = _activeDraft.value?.takeIf { it.id == draftId }
            ?: ShmandelWidgetState.loadCachedDraft(context)?.takeIf { it.id == draftId }
        base?.let { cached ->
            val updated = cached.copy(candidates = candidates)
            _activeDraft.value = updated
            ShmandelWidgetState.saveCachedDraft(context, updated)
            ShmandelWidgetState.updateAllWidgets(context)
        }
        return candidates
    }

    suspend fun voteSpot(draftId: String, spotId: String, vote: String) {
        api.voteDraft(draftId, VoteRequest(spotId = spotId, vote = vote))
        ShmandelWidgetState.recordVote(context, draftId, spotId)
        ShmandelWidgetState.updateAllWidgets(context)
    }

    suspend fun lockDraft(draftId: String): LockResponse {
        val res = api.lockDraft(draftId)
        val quest = res.quest?.toEntity()
        if (quest != null) {
            lastSelfMatchedQuestId = quest.id
            ShmandelNotifications.markQuestMatchedNotified(context, quest.id)
            db.questDao().clearAll()
            db.questDao().upsert(quest)
            clearPartnerLockedPrompt()
            _activeDraft.value = null
            ShmandelWidgetState.saveCachedDraft(context, null)
            ShmandelNotifications.cancelDraftLockedNotification(context)
        } else if (res.status == "CANCELLED") {
            _activeDraft.value = null
            ShmandelWidgetState.saveCachedDraft(context, null)
        } else {
            val base = _activeDraft.value?.takeIf { it.id == draftId }
                ?: ShmandelWidgetState.loadCachedDraft(context)?.takeIf { it.id == draftId }
            base?.let { cached ->
                val updated = cached.copy(status = res.status, myLocked = true)
                _activeDraft.value = updated
                ShmandelWidgetState.saveCachedDraft(context, updated)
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

    suspend fun createSpot(req: CreateSpotRequest): SpotEntity {
        val entity = api.createSpot(req).toEntity()
        db.spotDao().upsertAll(listOf(entity))
        return entity
    }

    suspend fun syncRelics() {
        syncRelicsInternal()
        ShmandelWidgetState.updateAllWidgets(context)
    }

    private suspend fun syncRelicsInternal(): List<RelicEntity> {
        if (currentUserId == null) {
            runCatching { currentUserId = api.me().id }
        }
        val uid = currentUserId
        val relics = api.getRelics().items.map { it.toEntity(uid) }
        db.relicDao().replaceAll(relics)
        ShmandelWidgetState.seedInitialSeenRelicsIfNeeded(context, relics)
        ShmandelNotifications.reconcileDarkroomReminders(context, relics)
        return relics
    }

    suspend fun reconcileNotifications() {
        val relics = db.relicDao().observeAll().first()
        ShmandelNotifications.reconcileDarkroomReminders(context, relics)
    }

    suspend fun fetchAudioToCache(filename: String): File? = withContext(Dispatchers.IO) {
        val safeName = File(filename).name
        if (safeName.isBlank()) return@withContext null
        val cacheDir = File(context.cacheDir, "voice_cache").apply { mkdirs() }
        val target = File(cacheDir, safeName)
        if (target.isFile && target.length() > 0L) return@withContext target
        val url = mediaUrl(safeName) ?: return@withContext null
        val client = (context.applicationContext as? ShmandelApp)?.okHttpClient ?: return@withContext null
        val req = Request.Builder().url(url).get().build()
        runCatching {
            client.newCall(req).execute().use { resp ->
                if (!resp.isSuccessful) return@runCatching null
                val bytes = resp.body?.bytes() ?: return@runCatching null
                if (bytes.isEmpty()) return@runCatching null
                target.writeBytes(bytes)
                target
            }
        }.getOrNull()
    }

    suspend fun uploadRelic(
        jpegFile: File,
        caption: String,
        relicId: String? = null,
        questId: String? = null,
        lat: Double? = null,
        lng: Double? = null,
        isSpicy: Boolean = false,
        audioFile: File? = null,
        audioDurationMs: Int? = null,
    ): RelicEntity {
        val textPlain = "text/plain".toMediaType()
        val imageJpeg = "image/jpeg".toMediaType()
        val filePart = MultipartBody.Part.createFormData(
            name = "file",
            filename = jpegFile.name,
            body = jpegFile.asRequestBody(imageJpeg),
        )
        val audioPart = audioFile?.takeIf { it.isFile && it.length() > 0L }?.let { f ->
            MultipartBody.Part.createFormData(
                name = "audio",
                filename = f.name,
                body = f.asRequestBody("audio/mp4".toMediaType()),
            )
        }
        val dto = api.uploadRelic(
            relicId = relicId?.takeIf { it.isNotBlank() }?.toRequestBody(textPlain),
            questId = questId?.takeIf { it.isNotBlank() }?.toRequestBody(textPlain),
            caption = caption.toRequestBody(textPlain),
            lat = lat?.toString()?.toRequestBody(textPlain),
            lng = lng?.toString()?.toRequestBody(textPlain),
            isSpicy = (if (isSpicy) "true" else "false").toRequestBody(textPlain),
            audioDurationMs = audioDurationMs?.toString()?.toRequestBody(textPlain),
            file = filePart,
            audio = audioPart,
        )
        val entity = dto.toEntity(currentUserId)
        if (entity.status == "CRYSTALLIZED") {
            lastSelfCrystallizedRelicId = entity.id
            ShmandelNotifications.markCrystallizedNotified(context, entity.id)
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
