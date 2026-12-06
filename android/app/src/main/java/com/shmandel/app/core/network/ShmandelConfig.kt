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
        val ctx = context.applicationContext
        appContext = ctx
        val p = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val saved = p.getString(KEY_TOKEN, null)?.trim().orEmpty()
        if (saved == "dev-token-u1" || saved == "dev-token-u2") {
            p.edit().remove(KEY_TOKEN).apply()
        }
    }

    private val prefs get() = appContext?.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun normalizeBaseUrl(raw: String): String {
        val trimmed = raw.trim()
        if (trimmed.isBlank()) return "https://app.yassuo.uk/"
        val withScheme = if (trimmed.startsWith("http://", ignoreCase = true) ||
            trimmed.startsWith("https://", ignoreCase = true)
        ) {
            trimmed
        } else {
            "https://$trimmed"
        }
        return if (withScheme.endsWith("/")) withScheme else "$withScheme/"
    }

    fun normalizeToken(raw: String): String {
        val trimmed = raw.trim()
        val stripped = if (trimmed.startsWith("Bearer ", ignoreCase = true)) {
            trimmed.substring(7).trim()
        } else {
            trimmed
        }
        return stripped.filterNot { it == '\n' || it == '\r' || it == ' ' || it == '\t' }
    }

    val hasConfiguredToken: Boolean
        get() = authToken.isNotBlank() &&
            authToken != "dev-token-u1" &&
            authToken != "dev-token-u2"

    var baseUrl: String
        get() {
            val stored = prefs?.getString(KEY_BASE_URL, null)?.takeIf { it.isNotBlank() }
            return normalizeBaseUrl(stored ?: BuildConfig.BASE_URL)
        }
        set(value) {
            prefs?.edit()?.putString(KEY_BASE_URL, normalizeBaseUrl(value))?.apply()
        }

    var authToken: String
        get() {
            val stored = prefs?.getString(KEY_TOKEN, null)?.takeIf { it.isNotBlank() }
            return normalizeToken(stored ?: BuildConfig.AUTH_TOKEN)
        }
        set(value) {
            val normalized = normalizeToken(value)
            val editor = prefs?.edit() ?: return
            if (normalized.isBlank()) {
                editor.remove(KEY_TOKEN).apply()
            } else {
                editor.putString(KEY_TOKEN, normalized).apply()
            }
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
