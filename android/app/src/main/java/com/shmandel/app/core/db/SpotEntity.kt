package com.shmandel.app.core.db

import androidx.room.Entity
import androidx.room.PrimaryKey

@Entity(tableName = "spots")
data class SpotEntity(
    @PrimaryKey val id: String,
    val title: String,
    val category: String,
    val environment: String,
    val budget: Int,
    val vibe: String,
    val lat: Double,
    val lng: Double,
)
