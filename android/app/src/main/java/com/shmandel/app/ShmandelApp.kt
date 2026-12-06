package com.shmandel.app

import android.app.Application
import coil.ImageLoader
import coil.ImageLoaderFactory
import com.shmandel.app.core.db.AppDatabase
import com.shmandel.app.core.fcm.ShmandelNotifications
import com.shmandel.app.core.network.ApiService
import com.shmandel.app.core.network.AuthInterceptor
import com.shmandel.app.core.network.ShmandelRepository
import okhttp3.OkHttpClient
import retrofit2.Retrofit
import retrofit2.converter.gson.GsonConverterFactory

class ShmandelApp : Application(), ImageLoaderFactory {

    lateinit var db: AppDatabase
        private set

    lateinit var okHttpClient: OkHttpClient
        private set

    lateinit var api: ApiService
        private set

    lateinit var repository: ShmandelRepository
        private set

    lateinit var imageLoader: ImageLoader
        private set

    override fun onCreate() {
        super.onCreate()
        ShmandelNotifications.ensureChannels(this)
        db = AppDatabase.build(this)
        okHttpClient = OkHttpClient.Builder()
            .addInterceptor(AuthInterceptor { BuildConfig.AUTH_TOKEN })
            .build()
        api = Retrofit.Builder()
            .baseUrl(BuildConfig.BASE_URL)
            .client(okHttpClient)
            .addConverterFactory(GsonConverterFactory.create())
            .build()
            .create(ApiService::class.java)
        repository = ShmandelRepository(this, api, db)
        imageLoader = ImageLoader.Builder(this)
            .okHttpClient(okHttpClient)
            .build()
    }

    override fun newImageLoader(): ImageLoader = imageLoader
}
