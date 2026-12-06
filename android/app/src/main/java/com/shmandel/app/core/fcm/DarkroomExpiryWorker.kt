package com.shmandel.app.core.fcm

import android.content.Context
import androidx.work.CoroutineWorker
import androidx.work.WorkerParameters
import com.shmandel.app.ShmandelApp
import kotlinx.coroutines.withTimeoutOrNull

class DarkroomExpiryWorker(
    appContext: Context,
    params: WorkerParameters,
) : CoroutineWorker(appContext, params) {

    override suspend fun doWork(): Result {
        val relicId = inputData.getString(ShmandelNotifications.KEY_RELIC_ID) ?: return Result.success()
        val app = applicationContext as? ShmandelApp ?: return Result.success()

        withTimeoutOrNull(5_000L) {
            runCatching { app.repository.syncRelics() }
        }

        val relic = app.db.relicDao().getById(relicId) ?: return Result.success()
        val remainingMs = relic.expiresAtEpochMs - System.currentTimeMillis()
        if (relic.status == "DEVELOPING" &&
            relic.partnerSubmitted &&
            !relic.mySubmitted &&
            remainingMs > 0L
        ) {
            ShmandelNotifications.showDarkroomExpiryWarning(
                applicationContext,
                relic.id,
                remainingMs,
                isSpicy = relic.isSpicy,
            )
        }
        return Result.success()
    }
}
