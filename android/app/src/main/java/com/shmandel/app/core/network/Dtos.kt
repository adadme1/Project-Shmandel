package com.shmandel.app.core.network

import com.google.gson.annotations.SerializedName
import com.shmandel.app.core.db.RelicEntity
import com.shmandel.app.core.db.SpotEntity
import java.time.Instant
import java.time.LocalDateTime
import java.time.OffsetDateTime
import java.time.ZoneOffset

data class MeDto(
    val id: String,
    val name: String,
)

data class FcmTokenRequest(
    @SerializedName("fcm_token") val fcmToken: String,
)

data class SpotDto(
    val id: String,
    val title: String,
    val category: String,
    val environment: String,
    val budget: Int,
    val vibe: String,
    val lat: Double,
    val lng: Double,
    @SerializedName("created_by") val createdBy: String? = null,
    @SerializedName("created_at") val createdAt: String? = null,
)

data class SpotsResponse(
    val items: List<SpotDto>,
)

data class CreateSpotRequest(
    val title: String,
    val category: String,
    val environment: String,
    val budget: Int,
    val vibe: String,
    val lat: Double,
    val lng: Double,
)

data class RelicDto(
    val id: String,
    @SerializedName("quest_id") val questId: String? = null,
    @SerializedName("spot_id") val spotId: String? = null,
    val status: String,
    @SerializedName("initiator_id") val initiatorId: String? = null,
    @SerializedName("u1_photo") val u1Photo: String? = null,
    @SerializedName("u1_thumb") val u1Thumb: String? = null,
    @SerializedName("u1_caption") val u1Caption: String? = null,
    @SerializedName("u2_photo") val u2Photo: String? = null,
    @SerializedName("u2_thumb") val u2Thumb: String? = null,
    @SerializedName("u2_caption") val u2Caption: String? = null,
    val lat: Double? = null,
    val lng: Double? = null,
    @SerializedName("partner_submitted") val partnerSubmitted: Boolean? = null,
    @SerializedName("expires_at") val expiresAt: String? = null,
    @SerializedName("crystallized_at") val crystallizedAt: String? = null,
    @SerializedName("created_at") val createdAt: String? = null,
)

data class RelicsResponse(
    val items: List<RelicDto>,
)

fun SpotDto.toEntity(): SpotEntity = SpotEntity(
    id = id,
    title = title,
    category = category,
    environment = environment,
    budget = budget,
    vibe = vibe,
    lat = lat,
    lng = lng,
)

fun RelicDto.toEntity(currentUserId: String?): RelicEntity {
    val isCrystallized = status == "CRYSTALLIZED"
    val mySubmitted = when {
        isCrystallized -> true
        currentUserId == "u1" -> u1Thumb != null || u1Photo != null
        currentUserId == "u2" -> u2Thumb != null || u2Photo != null
        else -> (u1Thumb != null || u1Photo != null || u2Thumb != null || u2Photo != null) && partnerSubmitted != true
    }
    val partnerDone = partnerSubmitted ?: when {
        isCrystallized -> true
        currentUserId == "u1" -> u2Thumb != null || u2Photo != null
        currentUserId == "u2" -> u1Thumb != null || u1Photo != null
        else -> false
    }
    return RelicEntity(
        id = id,
        questId = questId,
        status = status,
        u1Thumb = u1Thumb,
        u1Caption = u1Caption,
        u2Thumb = u2Thumb,
        u2Caption = u2Caption,
        lat = lat,
        lng = lng,
        partnerSubmitted = partnerDone,
        mySubmitted = mySubmitted,
        expiresAtEpochMs = parseIsoEpochMs(expiresAt) ?: (System.currentTimeMillis() + 86_400_000L),
        crystallizedAtEpochMs = parseIsoEpochMs(crystallizedAt),
    )
}

fun parseIsoEpochMs(raw: String?): Long? {
    if (raw.isNullOrBlank()) return null
    return runCatching { Instant.parse(raw).toEpochMilli() }
        .recoverCatching { OffsetDateTime.parse(raw).toInstant().toEpochMilli() }
        .recoverCatching { LocalDateTime.parse(raw).toInstant(ZoneOffset.UTC).toEpochMilli() }
        .getOrNull()
}
