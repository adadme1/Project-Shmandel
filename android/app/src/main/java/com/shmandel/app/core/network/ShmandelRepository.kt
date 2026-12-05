package com.shmandel.app.core.network

import android.content.Context
import androidx.glance.appwidget.updateAll
import com.shmandel.app.BuildConfig
import com.shmandel.app.core.db.AppDatabase
import com.shmandel.app.core.db.RelicEntity
import com.shmandel.app.core.db.SpotEntity
import com.shmandel.app.widget.ShmandelWidget
import kotlinx.coroutines.flow.Flow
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

    fun observeRelics(): Flow<List<RelicEntity>> = db.relicDao().observeAll()

    fun observeSpots(): Flow<List<SpotEntity>> = db.spotDao().observeAll()

    fun mediaUrl(filename: String?): String? {
        if (filename.isNullOrBlank()) return null
        val base = BuildConfig.BASE_URL.trimEnd('/')
        return if (filename.startsWith("http://") || filename.startsWith("https://")) {
            filename
        } else {
            "$base/api/v1/media/${filename.trimStart('/')}"
        }
    }

    suspend fun syncAll() {
        runCatching { currentUserId = api.me().id }
        syncSpots()
        syncRelics()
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
        ShmandelWidget().updateAll(context)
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
        db.relicDao().upsert(entity)
        ShmandelWidget().updateAll(context)
        return entity
    }

    suspend fun registerFcmToken(token: String) {
        api.registerFcmToken(FcmTokenRequest(fcmToken = token))
    }
}
