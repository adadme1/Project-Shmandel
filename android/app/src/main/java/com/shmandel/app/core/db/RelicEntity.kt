package com.shmandel.app.core.db

import androidx.room.Entity
import androidx.room.PrimaryKey

@Entity(tableName = "relics")
data class RelicEntity(
    @PrimaryKey val id: String,
    val questId: String?,
    val status: String,
    val u1Thumb: String?,
    val u1Caption: String?,
    val u2Thumb: String?,
    val u2Caption: String?,
    val lat: Double?,
    val lng: Double?,
    val partnerSubmitted: Boolean,
    val mySubmitted: Boolean,
    val expiresAtEpochMs: Long,
    val crystallizedAtEpochMs: Long?,
    val isSpicy: Boolean = false,
    val u1BlurThumb: String? = null,
    val u2BlurThumb: String? = null,
    val u1Audio: String? = null,
    val u1AudioDurationMs: Int? = null,
    val u2Audio: String? = null,
    val u2AudioDurationMs: Int? = null,
)
