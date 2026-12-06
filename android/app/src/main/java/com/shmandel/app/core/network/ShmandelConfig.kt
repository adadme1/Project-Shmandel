package com.shmandel.app.core.network

import android.content.Context
import com.shmandel.app.BuildConfig

/** Runtime-editable backend settings and notification toggles (mirrors iOS Settings sheet). */
object ShmandelConfig {
    private const val PREFS = "shmandel_config"
    private const val KEY_BASE_URL = "base_url"
    private const val KEY_TOKEN = "auth_token"
    private const val KEY_NOTIF_DARKROOM = "notif_darkroom"
    private const val KEY_NOTIF_FORGE = "notif_forge"
    private const val KEY_NOTIF_CODEX = "notif_codex"

    @Volatile
    private var appContext: Context? = null

    fun init(context: Context) {
        appContext = context.applicationContext
    }

    private val prefs get() = appContext?.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    var baseUrl: String
        get() = prefs?.getString(KEY_BASE_URL, null)?.takeIf { it.isNotBlank() } ?: BuildConfig.BASE_URL
        set(value) {
            prefs?.edit()?.putString(KEY_BASE_URL, value.trim())?.apply()
        }

    var authToken: String
        get() = prefs?.getString(KEY_TOKEN, null)?.takeIf { it.isNotBlank() } ?: BuildConfig.AUTH_TOKEN
        set(value) {
            prefs?.edit()?.putString(KEY_TOKEN, value.trim())?.apply()
        }

    var notifDarkroom: Boolean
        get() = prefs?.getBoolean(KEY_NOTIF_DARKROOM, true) ?: true
        set(value) {
            prefs?.edit()?.putBoolean(KEY_NOTIF_DARKROOM, value)?.apply()
        }

    var notifForge: Boolean
        get() = prefs?.getBoolean(KEY_NOTIF_FORGE, true) ?: true
        set(value) {
            prefs?.edit()?.putBoolean(KEY_NOTIF_FORGE, value)?.apply()
        }

    var notifCodex: Boolean
        get() = prefs?.getBoolean(KEY_NOTIF_CODEX, true) ?: true
        set(value) {
            prefs?.edit()?.putBoolean(KEY_NOTIF_CODEX, value)?.apply()
        }
}
