package com.shmandel.app.core.db

import androidx.room.Dao
import androidx.room.Insert
import androidx.room.OnConflictStrategy
import androidx.room.Query
import androidx.room.Transaction
import kotlinx.coroutines.flow.Flow
@Dao
interface SpotDao {
    @Query("SELECT * FROM spots ORDER BY title ASC")
    fun observeAll(): Flow<List<SpotEntity>>

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsertAll(items: List<SpotEntity>)
}

@Dao
interface QuestDao {
    @Query("SELECT * FROM quests WHERE status = 'ACTIVE' LIMIT 1")
    fun observeActive(): Flow<QuestEntity?>

    @Query("SELECT * FROM quests WHERE status = 'ACTIVE' LIMIT 1")
    suspend fun getActive(): QuestEntity?

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsert(item: QuestEntity)

    @Query("DELETE FROM quests")
    suspend fun clearAll()
}

@Dao
interface RelicDao {
    @Query("SELECT * FROM relics ORDER BY COALESCE(crystallizedAtEpochMs, expiresAtEpochMs) DESC")
    fun observeAll(): Flow<List<RelicEntity>>

    @Query("SELECT * FROM relics WHERE id = :id LIMIT 1")
    suspend fun getById(id: String): RelicEntity?
    @Query("DELETE FROM relics")
    suspend fun clearAll()

    @Transaction
    suspend fun replaceAll(items: List<RelicEntity>) {
        clearAll()
        upsertAll(items)
    }
    @Query(
        "SELECT * FROM relics WHERE status = 'DEVELOPING' AND partnerSubmitted = 1 AND mySubmitted = 0 " +
            "ORDER BY expiresAtEpochMs ASC LIMIT 1"
    )
    suspend fun getPendingUnexposed(): RelicEntity?

    @Query(
        "SELECT * FROM relics WHERE status = 'CRYSTALLIZED' " +
            "ORDER BY COALESCE(crystallizedAtEpochMs, expiresAtEpochMs) DESC LIMIT 1"
    )
    suspend fun getLatestCrystallized(): RelicEntity?

    @Query(
        "SELECT * FROM relics WHERE status = 'CRYSTALLIZED' " +
            "ORDER BY COALESCE(crystallizedAtEpochMs, expiresAtEpochMs) DESC LIMIT 5"
    )
    suspend fun getRecentCrystallized(): List<RelicEntity>

    @Query("SELECT COUNT(*) FROM relics WHERE status = 'CRYSTALLIZED'")
    suspend fun countCrystallized(): Int

    @Query(
        "SELECT COUNT(*) FROM relics WHERE status = 'DEVELOPING' " +
            "AND mySubmitted = 1 AND partnerSubmitted = 0 AND expiresAtEpochMs > :nowMs"
    )
    suspend fun countWaitingPartner(nowMs: Long): Int

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsert(item: RelicEntity)

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsertAll(items: List<RelicEntity>)
}
