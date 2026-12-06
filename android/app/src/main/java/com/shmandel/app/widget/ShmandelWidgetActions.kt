package com.shmandel.app.widget

import android.content.Context
import androidx.glance.GlanceId
import androidx.glance.action.ActionParameters
import androidx.glance.appwidget.action.ActionCallback
import com.shmandel.app.ShmandelApp
import kotlinx.coroutines.withTimeout
import retrofit2.HttpException

object WidgetActionParams {
    val MODE = ActionParameters.Key<String>("mode")
    val STEP = ActionParameters.Key<Int>("step")
    val TARGET = ActionParameters.Key<String>("target")
    val KIND = ActionParameters.Key<String>("kind")
    val ITEM_ID = ActionParameters.Key<String>("item_id")
    val STEP_VALUE = ActionParameters.Key<Int>("step_value")
    val STATUS = ActionParameters.Key<String>("status")
    val PARTNER_LOCKED = ActionParameters.Key<Boolean>("partner_locked")
    val DRAFT_ID = ActionParameters.Key<String>("draft_id")
    val SPOT_ID = ActionParameters.Key<String>("spot_id")
    val VOTE = ActionParameters.Key<String>("vote")
}

class RefreshWidgetAction : ActionCallback {
    override suspend fun onAction(context: Context, glanceId: GlanceId, parameters: ActionParameters) {
        val app = context.applicationContext as? ShmandelApp ?: return
        val res = runCatching { withTimeout(8_000L) { app.repository.syncAll() } }
        val err = res.exceptionOrNull()
        if (err == null) {
            ShmandelWidgetState.setLastSyncError(context, null)
            ShmandelWidgetState.setActionFeedback(context, "Synced")
        } else if (err is HttpException && err.code() in listOf(401, 403)) {
            ShmandelWidgetState.setLastSyncError(context, "401 · Check Settings token")
            ShmandelWidgetState.setActionFeedback(context, "401")
        } else {
            ShmandelWidgetState.setLastSyncError(context, "Offline")
            ShmandelWidgetState.setActionFeedback(context, "Offline")
        }
        ShmandelWidgetState.updateAllWidgets(context)
    }
}

class SwitchWidgetModeAction : ActionCallback {
    override suspend fun onAction(context: Context, glanceId: GlanceId, parameters: ActionParameters) {
        val mode = parameters[WidgetActionParams.MODE] ?: "auto"
        ShmandelWidgetState.setPulseViewMode(context, mode)
        ShmandelWidgetState.updateAllWidgets(context)
    }
}

class CycleRelicAction : ActionCallback {
    override suspend fun onAction(context: Context, glanceId: GlanceId, parameters: ActionParameters) {
        val app = context.applicationContext as? ShmandelApp ?: return
        val step = parameters[WidgetActionParams.STEP] ?: 1
        val target = parameters[WidgetActionParams.TARGET] ?: "pulse"
        val count = app.db.relicDao().getRecentCrystallized().size.coerceAtLeast(1)

        if (target == "polaroid") {
            val current = ShmandelWidgetState.getPolaroidRelicIndex(context)
            val next = ((current + step) % count + count) % count
            ShmandelWidgetState.setPolaroidRelicIndex(context, next)
        } else {
            val current = ShmandelWidgetState.getPulseRelicIndex(context)
            val next = ((current + step) % count + count) % count
            ShmandelWidgetState.setPulseRelicIndex(context, next)
        }
        ShmandelWidgetState.updateAllWidgets(context)
    }
}

class TogglePolaroidFrameAction : ActionCallback {
    override suspend fun onAction(context: Context, glanceId: GlanceId, parameters: ActionParameters) {
        val current = ShmandelWidgetState.getPolaroidFrameMode(context)
        ShmandelWidgetState.setPolaroidFrameMode(context, (current + 1) % 3)
        ShmandelWidgetState.updateAllWidgets(context)
    }
}

class MarkItemSeenAction : ActionCallback {
    override suspend fun onAction(context: Context, glanceId: GlanceId, parameters: ActionParameters) {
        val kind = parameters[WidgetActionParams.KIND] ?: return
        val itemId = parameters[WidgetActionParams.ITEM_ID]?.takeIf { it.isNotBlank() } ?: return
        when (kind) {
            "relic" -> ShmandelWidgetState.markRelicSeen(context, itemId)
            "quest" -> {
                val step = parameters[WidgetActionParams.STEP_VALUE] ?: 0
                ShmandelWidgetState.markQuestSeen(context, itemId, step)
            }
            "draft" -> {
                val status = parameters[WidgetActionParams.STATUS] ?: ""
                val partnerLocked = parameters[WidgetActionParams.PARTNER_LOCKED] ?: false
                ShmandelWidgetState.markDraftSeen(context, itemId, status, partnerLocked)
            }
        }
        ShmandelWidgetState.setActionFeedback(context, "Marked seen")
        ShmandelWidgetState.updateAllWidgets(context)
    }
}

class CycleQuestClueAction : ActionCallback {
    override suspend fun onAction(context: Context, glanceId: GlanceId, parameters: ActionParameters) {
        val app = context.applicationContext as? ShmandelApp ?: return
        val quest = app.db.questDao().getActive() ?: return
        val step = parameters[WidgetActionParams.STEP] ?: 1
        val maxStep = quest.currentStep.coerceAtLeast(0)
        val current = ShmandelWidgetState.getQuestClueStep(context, quest.id, maxStep)
        val count = maxStep + 1
        val next = ((current + step) % count + count) % count
        ShmandelWidgetState.setQuestClueStep(context, quest.id, next)
        ShmandelWidgetState.updateAllWidgets(context)
    }
}

class VoteDraftAction : ActionCallback {
    override suspend fun onAction(context: Context, glanceId: GlanceId, parameters: ActionParameters) {
        val draftId = parameters[WidgetActionParams.DRAFT_ID]?.takeIf { it.isNotBlank() } ?: return
        val spotId = parameters[WidgetActionParams.SPOT_ID]?.takeIf { it.isNotBlank() } ?: return
        val vote = parameters[WidgetActionParams.VOTE] ?: "YES"
        val app = context.applicationContext as? ShmandelApp ?: return

        val ok = runCatching {
            withTimeout(6_000L) { app.repository.voteSpot(draftId, spotId, vote) }
        }.isSuccess
        if (ok) {
            ShmandelWidgetState.recordVote(context, draftId, spotId)
            val msg = when (vote) {
                "SUPER" -> "Voted Super ★"
                "YES" -> "Voted Yes ✓"
                else -> "Passed"
            }
            ShmandelWidgetState.setActionFeedback(context, msg)
        } else {
            ShmandelWidgetState.setActionFeedback(context, "Vote failed")
        }
        ShmandelWidgetState.updateAllWidgets(context)
    }
}

class LockDraftAction : ActionCallback {
    override suspend fun onAction(context: Context, glanceId: GlanceId, parameters: ActionParameters) {
        val draftId = parameters[WidgetActionParams.DRAFT_ID]?.takeIf { it.isNotBlank() } ?: return
        val app = context.applicationContext as? ShmandelApp ?: return

        val res = runCatching {
            withTimeout(8_000L) { app.repository.lockDraft(draftId) }
        }.getOrNull()
        if (res != null) {
            val msg = if (res.quest != null) "Matched! Quest ready" else "Votes locked in"
            ShmandelWidgetState.setActionFeedback(context, msg)
            runCatching { withTimeout(5_000L) { app.repository.syncAll() } }
        } else {
            ShmandelWidgetState.setActionFeedback(context, "Lock failed")
        }
        ShmandelWidgetState.updateAllWidgets(context)
    }
}
