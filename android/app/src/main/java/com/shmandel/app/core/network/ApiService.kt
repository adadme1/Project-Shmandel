package com.shmandel.app.core.network

import okhttp3.MultipartBody
import okhttp3.RequestBody
import retrofit2.Response
import retrofit2.http.Body
import retrofit2.http.GET
import retrofit2.http.Multipart
import retrofit2.http.POST
import retrofit2.http.PUT
import retrofit2.http.Part
import retrofit2.http.Path

interface ApiService {
    @GET("api/v1/me")
    suspend fun me(): MeDto

    @POST("api/v1/fcm-token")
    suspend fun registerFcmToken(@Body body: FcmTokenRequest): Response<Unit>

    @GET("api/v1/spots")
    suspend fun getSpots(): SpotsResponse

    @POST("api/v1/spots")
    suspend fun createSpot(@Body body: CreateSpotRequest): SpotDto

    @GET("api/v1/relics")
    suspend fun getRelics(): RelicsResponse

    @Multipart
    @POST("api/v1/relics/upload")
    suspend fun uploadRelic(
        @Part("relic_id") relicId: RequestBody? = null,
        @Part("quest_id") questId: RequestBody? = null,
        @Part("caption") caption: RequestBody,
        @Part("lat") lat: RequestBody? = null,
        @Part("lng") lng: RequestBody? = null,
        @Part("is_spicy") isSpicy: RequestBody? = null,
        @Part("audio_duration_ms") audioDurationMs: RequestBody? = null,
        @Part file: MultipartBody.Part,
        @Part audio: MultipartBody.Part? = null,
    ): RelicDto

    @POST("api/v1/drafts/active")
    suspend fun startOrGetDraft(@Body body: DraftStartRequest): DraftDto

    @GET("api/v1/drafts/active")
    suspend fun getActiveDraft(): Response<DraftDto?>

    @PUT("api/v1/drafts/{id}/filters")
    suspend fun updateDraftFilters(
        @Path("id") draftId: String,
        @Body body: DraftFiltersRequest,
    ): DraftFiltersResponse

    @POST("api/v1/drafts/{id}/vote")
    suspend fun voteDraft(
        @Path("id") draftId: String,
        @Body body: VoteRequest,
    ): VoteResponse

    @POST("api/v1/drafts/{id}/lock")
    suspend fun lockDraft(@Path("id") draftId: String): LockResponse

    @GET("api/v1/quests/active")
    suspend fun getActiveQuest(): Response<QuestDto?>

    @POST("api/v1/quests/{id}/checkin")
    suspend fun checkinQuest(
        @Path("id") questId: String,
        @Body body: CheckinRequest,
    ): QuestDto
}
