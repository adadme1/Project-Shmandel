package com.shmandel.app.core.network

import okhttp3.MultipartBody
import okhttp3.RequestBody
import retrofit2.Response
import retrofit2.http.Body
import retrofit2.http.GET
import retrofit2.http.Multipart
import retrofit2.http.POST
import retrofit2.http.Part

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
        @Part file: MultipartBody.Part,
    ): RelicDto
}
