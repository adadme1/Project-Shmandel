package com.shmandel.app.core.db

import androidx.room.Entity
import androidx.room.PrimaryKey

@Entity(tableName = "quests")
data class QuestEntity(
    @PrimaryKey val id: String,
    val title: String,
    val status: String,
    val fogOfWar: Boolean,
    val waypointsJson: String,
    val currentStep: Int,
)
