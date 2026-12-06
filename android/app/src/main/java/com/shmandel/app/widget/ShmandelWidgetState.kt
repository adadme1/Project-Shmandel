package com.shmandel.app.widget

import android.content.Context
import android.content.SharedPreferences
import android.graphics.Bitmap
import androidx.core.graphics.drawable.toBitmap
import androidx.glance.appwidget.updateAll
import coil.request.ImageRequest
import coil.request.SuccessResult
import coil.size.Precision
import com.google.gson.Gson
import com.shmandel.app.ShmandelApp
import com.shmandel.app.core.db.QuestEntity
import com.shmandel.app.core.db.RelicEntity
import com.shmandel.app.core.network.DraftDto
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.concurrent.TimeUnit

enum class WidgetPriorityState {
    UNEXPOSED_PENDING,
    UNSEEN_RELIC,
    PARTNER_LOCKED,
    UNSEEN_QUEST,
    UNSEEN_DRAFT,
    QUEST_ACTIVE,
    DRAFT_ACTIVE,
    LATEST_RELIC,
    EMPTY,
}

data class WidgetSnapshot(
    val state: WidgetPriorityState,
    val pendingUnexposed: RelicEntity?,
    val activeQuest: QuestEntity?,
    val activeDraft: DraftDto?,
    val partnerLockedName: String?,
    val recentRelics: List<RelicEntity>,
    val totalRelicCount: Int,
    val waitingPartnerRelicCount: Int,
    val hasUnseenRelic: Boolean,
    val hasUnseenQuest: Boolean,
    val hasUnseenDraft: Boolean,
    val syncError: String? = null,
    val actionFeedback: String?,
    val viewMode: String,
) {
    val hasAnythingUnseen: Boolean
        get() = state == WidgetPriorityState.UNEXPOSED_PENDING ||
            hasUnseenRelic ||
            hasUnseenQuest ||
            hasUnseenDraft ||
            (activeDraft?.partnerLocked == true && !activeDraft.myLocked) ||
            partnerLockedName != null

    fun clampedIndex(index: Int): Int {
        if (recentRelics.isEmpty()) return 0
        return ((index % recentRelics.size) + recentRelics.size) % recentRelics.size
    }

    fun selectedRelic(index: Int): RelicEntity? {
        if (recentRelics.isEmpty()) return null
        return recentRelics[clampedIndex(index)]
    }
}

object ShmandelWidgetState {
    private const val PREFS_NAME = "shmandel_widget_prefs"
    private const val KEY_PULSE_VIEW_MODE = "widget_pulse_view_mode"
    private const val KEY_PULSE_RELIC_INDEX = "widget_pulse_relic_index"
    private const val KEY_POLAROID_RELIC_INDEX = "widget_polaroid_relic_index"
    private const val KEY_POLAROID_FRAME_MODE = "widget_polaroid_frame_mode"
    private const val KEY_QUEST_CLUE_ID = "widget_quest_clue_id"
    private const val KEY_QUEST_CLUE_STEP = "widget_quest_clue_step"
    private const val KEY_VOTED_DRAFT_ID = "widget_voted_draft_id"
    private const val KEY_VOTED_SPOT_IDS = "widget_voted_spot_ids"
    private const val KEY_ACTION_FEEDBACK = "widget_action_feedback"
    private const val KEY_ACTION_FEEDBACK_TS = "widget_action_feedback_ts"
    private const val KEY_CACHED_DRAFT_JSON = "widget_cached_draft_json"
    private const val KEY_SEEN_RELICS = "widget_seen_relic_ids"
    private const val KEY_SEEN_QUESTS = "widget_seen_quest_keys"
    private const val KEY_SEEN_DRAFTS = "widget_seen_draft_keys"
    private const val KEY_SEEN_SEEDED = "widget_seen_seeded"
    private const val KEY_LAST_SYNC_ERROR = "widget_last_sync_error"

    private const val FEEDBACK_TTL_MS = 6_000L
    private const val ONE_DAY_MS = 86_400_000L
    private val gson = Gson()

    private fun prefs(context: Context): SharedPreferences =
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    fun getPulseViewMode(context: Context): String {
        val raw = prefs(context).getString(KEY_PULSE_VIEW_MODE, "auto") ?: "auto"
        return if (raw == "photos" || raw == "forge") raw else "auto"
    }

    fun setPulseViewMode(context: Context, mode: String) {
        val normalized = if (mode == "photos" || mode == "forge") mode else "auto"
        prefs(context).edit().putString(KEY_PULSE_VIEW_MODE, normalized).apply()
    }

    fun getPulseRelicIndex(context: Context): Int =
        prefs(context).getInt(KEY_PULSE_RELIC_INDEX, 0).coerceAtLeast(0)

    fun setPulseRelicIndex(context: Context, index: Int) {
        prefs(context).edit().putInt(KEY_PULSE_RELIC_INDEX, index.coerceAtLeast(0)).apply()
    }

    fun getPolaroidRelicIndex(context: Context): Int =
        prefs(context).getInt(KEY_POLAROID_RELIC_INDEX, 0).coerceAtLeast(0)

    fun setPolaroidRelicIndex(context: Context, index: Int) {
        prefs(context).edit().putInt(KEY_POLAROID_RELIC_INDEX, index.coerceAtLeast(0)).apply()
    }

    /** 0 = dual split, 1 = Frame 1, 2 = Frame 2 */
    fun getPolaroidFrameMode(context: Context): Int {
        val raw = prefs(context).getInt(KEY_POLAROID_FRAME_MODE, 0)
        return if (raw in 0..2) raw else 0
    }

    fun setPolaroidFrameMode(context: Context, mode: Int) {
        val clamped = ((mode % 3) + 3) % 3
        prefs(context).edit().putInt(KEY_POLAROID_FRAME_MODE, clamped).apply()
    }

    fun getQuestClueStep(context: Context, questId: String, maxStep: Int): Int {
        val upper = maxStep.coerceAtLeast(0)
        val p = prefs(context)
        if (p.getString(KEY_QUEST_CLUE_ID, null) != questId) {
            p.edit()
                .putString(KEY_QUEST_CLUE_ID, questId)
                .putInt(KEY_QUEST_CLUE_STEP, upper)
                .apply()
            return upper
        }
        if (!p.contains(KEY_QUEST_CLUE_STEP)) return upper
        return p.getInt(KEY_QUEST_CLUE_STEP, upper).coerceIn(0, upper)
    }

    fun setQuestClueStep(context: Context, questId: String, step: Int) {
        prefs(context).edit()
            .putString(KEY_QUEST_CLUE_ID, questId)
            .putInt(KEY_QUEST_CLUE_STEP, step.coerceAtLeast(0))
            .apply()
    }

    fun getVotedSpotIds(context: Context, draftId: String): Set<String> {
        val p = prefs(context)
        if (p.getString(KEY_VOTED_DRAFT_ID, null) != draftId) return emptySet()
        return readList(p, KEY_VOTED_SPOT_IDS).toSet()
    }

    fun recordVote(context: Context, draftId: String, spotId: String) {
        val p = prefs(context)
        val list = if (p.getString(KEY_VOTED_DRAFT_ID, null) == draftId) {
            readList(p, KEY_VOTED_SPOT_IDS).toMutableList()
        } else {
            mutableListOf()
        }
        if (spotId !in list) list.add(spotId)
        p.edit()
            .putString(KEY_VOTED_DRAFT_ID, draftId)
            .putString(KEY_VOTED_SPOT_IDS, list.joinToString("|"))
            .apply()
    }

    fun setActionFeedback(context: Context, message: String) {
        prefs(context).edit()
            .putString(KEY_ACTION_FEEDBACK, message)
            .putLong(KEY_ACTION_FEEDBACK_TS, System.currentTimeMillis())
            .apply()
    }

    fun currentActionFeedback(context: Context): String? {
        val p = prefs(context)
        val msg = p.getString(KEY_ACTION_FEEDBACK, null)?.takeIf { it.isNotBlank() } ?: return null
        val ts = p.getLong(KEY_ACTION_FEEDBACK_TS, 0L)
        return if (System.currentTimeMillis() - ts <= FEEDBACK_TTL_MS) msg else null
    }

    fun getLastSyncError(context: Context): String? =
        prefs(context).getString(KEY_LAST_SYNC_ERROR, null)?.takeIf { it.isNotBlank() }

    fun setLastSyncError(context: Context, error: String?) {
        val edit = prefs(context).edit()
        if (error.isNullOrBlank()) {
            edit.remove(KEY_LAST_SYNC_ERROR)
        } else {
            edit.putString(KEY_LAST_SYNC_ERROR, error)
        }
        edit.apply()
    }

    fun saveCachedDraft(context: Context, draft: DraftDto?) {
        val editor = prefs(context).edit()
        if (draft == null || draft.status == "MATCHED" || draft.status == "CANCELLED") {
            editor.remove(KEY_CACHED_DRAFT_JSON)
        } else {
            editor.putString(KEY_CACHED_DRAFT_JSON, gson.toJson(draft))
        }
        editor.apply()
    }

    fun loadCachedDraft(context: Context): DraftDto? {
        val json = prefs(context).getString(KEY_CACHED_DRAFT_JSON, null) ?: return null
        val draft = runCatching { gson.fromJson(json, DraftDto::class.java) }.getOrNull() ?: return null
        return if (draft.status == "MATCHED" || draft.status == "CANCELLED") null else draft
    }

    fun seedInitialSeenRelicsIfNeeded(context: Context, relics: List<RelicEntity>) {
        val p = prefs(context)
        if (p.getBoolean(KEY_SEEN_SEEDED, false)) return
        val now = System.currentTimeMillis()
        val seeded = relics
            .asSequence()
            .filter { it.status == "CRYSTALLIZED" }
            .filter {
                val crys = it.crystallizedAtEpochMs
                if (crys != null) now - crys >= ONE_DAY_MS else it.expiresAtEpochMs <= now
            }
            .map { it.id }
            .take(200)
            .toList()
        val edit = p.edit().putBoolean(KEY_SEEN_SEEDED, true)
        if (seeded.isNotEmpty()) {
            edit.putString(KEY_SEEN_RELICS, seeded.joinToString("|"))
        }
        edit.apply()
    }

    fun isRelicSeen(context: Context, id: String): Boolean =
        id in readList(prefs(context), KEY_SEEN_RELICS)

    fun markRelicSeen(context: Context, id: String) {
        if (id.isBlank()) return
        appendBounded(prefs(context), KEY_SEEN_RELICS, id, 200)
    }

    fun isQuestSeen(context: Context, id: String, step: Int): Boolean =
        "$id:$step" in readList(prefs(context), KEY_SEEN_QUESTS)

    fun markQuestSeen(context: Context, id: String, step: Int) {
        if (id.isBlank()) return
        appendBounded(prefs(context), KEY_SEEN_QUESTS, "$id:$step", 100)
    }

    fun isDraftSeen(context: Context, id: String, status: String, partnerLocked: Boolean): Boolean =
        "$id:$status:$partnerLocked" in readList(prefs(context), KEY_SEEN_DRAFTS)

    fun markDraftSeen(context: Context, id: String, status: String, partnerLocked: Boolean) {
        if (id.isBlank()) return
        appendBounded(prefs(context), KEY_SEEN_DRAFTS, "$id:$status:$partnerLocked", 100)
    }

    suspend fun buildSnapshot(app: ShmandelApp): WidgetSnapshot {
        val now = System.currentTimeMillis()
        val relicDao = app.db.relicDao()
        val pendingUnexposed = relicDao.getPendingUnexposed()?.takeIf { it.expiresAtEpochMs > now }
        val recentRelics = relicDao.getRecentCrystallized()
        val totalRelicCount = relicDao.countCrystallized()
        val waitingPartnerCount = relicDao.countWaitingPartner(now)
        val activeQuest = app.db.questDao().getActive()?.takeIf { it.status == "ACTIVE" }
        val activeDraft = loadCachedDraft(app)
        val partnerLockedName = app.repository.getPartnerLockedName()

        val hasUnseenRelic = recentRelics.any { !isRelicSeen(app, it.id) }
        val hasUnseenQuest = activeQuest != null && !isQuestSeen(app, activeQuest.id, activeQuest.currentStep)

        val openDraft = activeDraft?.takeIf { it.status != "MATCHED" && it.status != "CANCELLED" }
        val hasUnseenDraft = if (openDraft != null && !openDraft.myLocked) {
            val votedIds = getVotedSpotIds(app, openDraft.id)
            val hasUnvoted = openDraft.candidates.any { it.id !in votedIds }
            !isDraftSeen(app, openDraft.id, openDraft.status, openDraft.partnerLocked) || hasUnvoted
        } else {
            false
        }
        val partnerLockedActive = (openDraft?.partnerLocked == true && !openDraft.myLocked) || partnerLockedName != null

        val state = when {
            pendingUnexposed != null -> WidgetPriorityState.UNEXPOSED_PENDING
            hasUnseenRelic -> WidgetPriorityState.UNSEEN_RELIC
            partnerLockedActive -> WidgetPriorityState.PARTNER_LOCKED
            activeQuest != null && hasUnseenQuest -> WidgetPriorityState.UNSEEN_QUEST
            openDraft != null && !openDraft.myLocked && hasUnseenDraft -> WidgetPriorityState.UNSEEN_DRAFT
            activeQuest != null -> WidgetPriorityState.QUEST_ACTIVE
            openDraft != null && !openDraft.myLocked -> WidgetPriorityState.DRAFT_ACTIVE
            recentRelics.isNotEmpty() -> WidgetPriorityState.LATEST_RELIC
            else -> WidgetPriorityState.EMPTY
        }

        return WidgetSnapshot(
            state = state,
            pendingUnexposed = pendingUnexposed,
            activeQuest = activeQuest,
            activeDraft = openDraft,
            partnerLockedName = partnerLockedName,
            recentRelics = recentRelics,
            totalRelicCount = totalRelicCount,
            waitingPartnerRelicCount = waitingPartnerCount,
            hasUnseenRelic = hasUnseenRelic,
            hasUnseenQuest = hasUnseenQuest,
            hasUnseenDraft = hasUnseenDraft,
            syncError = getLastSyncError(app),
            actionFeedback = currentActionFeedback(app),
            viewMode = getPulseViewMode(app),
        )
    }

    suspend fun loadWidgetBitmap(app: ShmandelApp, thumbFilename: String?): Bitmap? {
        val url = app.repository.mediaUrl(thumbFilename) ?: return null
        return runCatching {
            val request = ImageRequest.Builder(app)
                .data(url)
                .size(400, 400)
                .precision(Precision.INEXACT)
                .allowHardware(false)
                .build()
            (app.imageLoader.execute(request) as? SuccessResult)?.drawable?.toBitmap()
        }.getOrNull()
    }

    fun formatFilmDate(epochMs: Long?): String {
        val ms = epochMs ?: System.currentTimeMillis()
        return SimpleDateFormat("MMM dd", Locale.US).format(Date(ms)).uppercase(Locale.US)
    }

    fun formatCountdown(expiresAtEpochMs: Long): String {
        val remainingMs = (expiresAtEpochMs - System.currentTimeMillis()).coerceAtLeast(0L)
        val hours = TimeUnit.MILLISECONDS.toHours(remainingMs)
        val mins = TimeUnit.MILLISECONDS.toMinutes(remainingMs) % 60
        return "${hours}h ${mins}m"
    }

    suspend fun updateAllWidgets(context: Context) {
        runCatching { ShmandelWidget().updateAll(context) }
        runCatching { ShmandelPolaroidWidget().updateAll(context) }
        runCatching { ShmandelLockWidget().updateAll(context) }
    }

    private fun readList(p: SharedPreferences, key: String): List<String> =
        p.getString(key, null)
            ?.split('|')
            ?.filter { it.isNotBlank() }
            ?: emptyList()

    private fun appendBounded(p: SharedPreferences, key: String, value: String, maxItems: Int) {
        val list = readList(p, key).toMutableList()
        if (value !in list) {
            list.add(value)
            val trimmed = if (list.size > maxItems) list.takeLast(maxItems) else list
            p.edit().putString(key, trimmed.joinToString("|")).apply()
        }
    }
}
