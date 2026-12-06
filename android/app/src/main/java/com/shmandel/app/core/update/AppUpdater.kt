package com.shmandel.app.core.update

import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import com.shmandel.app.BuildConfig
import com.shmandel.app.core.network.parseIsoEpochMs
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.OkHttpClient
import okhttp3.Request
import org.json.JSONObject
import java.io.File
import java.security.MessageDigest
import java.util.concurrent.TimeUnit

data class UpdateInfo(
    val versionTag: String,
    val downloadUrl: String,
    val sizeBytes: Long,
    val sha256: String?,
    val updatedAtMs: Long?,
    val notes: String?,
)

object AppUpdater {
    private const val LATEST_RELEASE_URL =
        "https://api.github.com/repos/adadme1/Project-Shmandel/releases/latest"
    private const val UPDATE_APK_NAME = "shmandel_update.apk"
    private const val PREFS_NAME = "shmandel_updater_prefs"
    private const val KEY_INSTALLED_TIME = "installed_last_update_time"
    private const val KEY_INSTALLED_SHA = "installed_apk_sha256"

    // Standalone client: ShmandelApp.okHttpClient rewrites hosts and attaches backend Bearer auth.
    private val httpClient: OkHttpClient by lazy {
        OkHttpClient.Builder()
            .followRedirects(true)
            .followSslRedirects(true)
            .connectTimeout(15, TimeUnit.SECONDS)
            .readTimeout(60, TimeUnit.SECONDS)
            .build()
    }

    fun compareSemver(a: String, b: String): Int {
        fun parts(raw: String): List<Int> = raw
            .trim()
            .removePrefix("v")
            .removePrefix("V")
            .split('.')
            .map { seg -> seg.takeWhile { it.isDigit() }.toIntOrNull() ?: 0 }

        val pa = parts(a)
        val pb = parts(b)
        val count = maxOf(pa.size, pb.size)
        for (i in 0 until count) {
            val va = pa.getOrElse(i) { 0 }
            val vb = pb.getOrElse(i) { 0 }
            if (va != vb) return va.compareTo(vb)
        }
        return 0
    }

    suspend fun checkForUpdate(context: Context): UpdateInfo? = withContext(Dispatchers.IO) {
        val req = Request.Builder()
            .url(LATEST_RELEASE_URL)
            .header("Accept", "application/vnd.github+json")
            .header("User-Agent", "Shmandel-Android/${BuildConfig.VERSION_NAME}")
            .build()

        val bodyStr = httpClient.newCall(req).execute().use { resp ->
            if (!resp.isSuccessful) {
                throw IllegalStateException("Update check failed (HTTP ${resp.code})")
            }
            resp.body?.string().orEmpty()
        }

        val json = JSONObject(bodyStr)
        val tagName = json.optString("tag_name").trim()
        if (tagName.isBlank()) return@withContext null

        val notes = json.optString("body").takeIf { it.isNotBlank() }
        val assets = json.optJSONArray("assets") ?: return@withContext null
        var matchedAsset: JSONObject? = null
        for (i in 0 until assets.length()) {
            val item = assets.optJSONObject(i) ?: continue
            if (item.optString("name") == "shmandel.apk") {
                matchedAsset = item
                break
            }
        }
        val asset = matchedAsset ?: return@withContext null
        val downloadUrl = asset.optString("browser_download_url").trim()
        if (downloadUrl.isBlank()) return@withContext null

        val sizeBytes = asset.optLong("size", 0L)
        val digestRaw = asset.optString("digest").trim()
        val remoteSha256 = digestRaw
            .takeIf { it.startsWith("sha256:", ignoreCase = true) }
            ?.substringAfter(":")
            ?.lowercase()
            ?.takeIf { it.isNotBlank() }
        val updatedAtMs = parseIsoEpochMs(asset.optString("updated_at"))

        val cmp = compareSemver(tagName, BuildConfig.VERSION_NAME)
        val isNewer = when {
            cmp > 0 -> true
            cmp == 0 && !BuildConfig.DEBUG && remoteSha256 != null && updatedAtMs != null ->
                updatedAtMs > installedLastUpdateTime(context) &&
                    remoteSha256 != installedApkSha256(context)
            else -> false
        }

        if (!isNewer) {
            File(context.cacheDir, UPDATE_APK_NAME).takeIf { it.exists() }?.delete()
            return@withContext null
        }

        UpdateInfo(
            versionTag = tagName,
            downloadUrl = downloadUrl,
            sizeBytes = sizeBytes,
            sha256 = remoteSha256,
            updatedAtMs = updatedAtMs,
            notes = notes,
        )
    }

    fun cachedValidApk(context: Context, info: UpdateInfo): File? {
        val file = File(context.cacheDir, UPDATE_APK_NAME)
        if (!file.isFile || file.length() <= 0L) return null
        val expectedSha = info.sha256
        return if (expectedSha != null) {
            if (sha256Hex(file) == expectedSha) file else null
        } else if (info.sizeBytes <= 0L || file.length() == info.sizeBytes) {
            file
        } else {
            null
        }
    }

    suspend fun downloadApk(
        context: Context,
        info: UpdateInfo,
        onProgress: (Float) -> Unit,
    ): File = withContext(Dispatchers.IO) {
        cachedValidApk(context, info)?.let { existing ->
            withContext(Dispatchers.Main) { onProgress(1f) }
            return@withContext existing
        }

        val partFile = File(context.cacheDir, "$UPDATE_APK_NAME.part")
        val targetFile = File(context.cacheDir, UPDATE_APK_NAME)
        if (partFile.exists()) partFile.delete()

        val req = Request.Builder()
            .url(info.downloadUrl)
            .header("User-Agent", "Shmandel-Android/${BuildConfig.VERSION_NAME}")
            .build()

        val digest = MessageDigest.getInstance("SHA-256")
        httpClient.newCall(req).execute().use { resp ->
            if (!resp.isSuccessful) {
                throw IllegalStateException("Download failed (HTTP ${resp.code})")
            }
            val body = resp.body ?: throw IllegalStateException("Empty download body")
            val total = body.contentLength().takeIf { it > 0L } ?: info.sizeBytes
            var downloaded = 0L
            var lastReportedPct = -1
            val buf = ByteArray(16 * 1024)

            body.byteStream().use { input ->
                partFile.outputStream().use { output ->
                    while (true) {
                        val read = input.read(buf)
                        if (read <= 0) break
                        output.write(buf, 0, read)
                        digest.update(buf, 0, read)
                        downloaded += read
                        if (total > 0L) {
                            val pct = ((downloaded * 100L) / total).toInt().coerceIn(0, 100)
                            if (pct != lastReportedPct && (pct - lastReportedPct >= 2 || pct == 100)) {
                                lastReportedPct = pct
                                withContext(Dispatchers.Main) { onProgress(pct / 100f) }
                            }
                        }
                    }
                }
            }
        }

        val actualSha = digest.digest().joinToString("") { "%02x".format(it) }
        if (info.sha256 != null && actualSha != info.sha256) {
            partFile.delete()
            throw IllegalStateException("Downloaded APK checksum mismatch")
        }

        if (targetFile.exists()) targetFile.delete()
        if (!partFile.renameTo(targetFile)) {
            partFile.copyTo(targetFile, overwrite = true)
            partFile.delete()
        }
        withContext(Dispatchers.Main) { onProgress(1f) }
        targetFile
    }

    fun canInstallPackages(context: Context): Boolean =
        context.packageManager.canRequestPackageInstalls()

    fun openUnknownSourcesSettings(context: Context) {
        val intent = Intent(
            Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
            Uri.parse("package:${context.packageName}"),
        ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        context.startActivity(intent)
    }

    fun launchInstall(context: Context, apkFile: File) {
        val uri = FileProvider.getUriForFile(
            context,
            "${context.packageName}.fileprovider",
            apkFile,
        )
        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, "application/vnd.android.package-archive")
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        context.startActivity(intent)
    }

    private fun installedLastUpdateTime(context: Context): Long = runCatching {
        val pm = context.packageManager
        val info = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            pm.getPackageInfo(context.packageName, PackageManager.PackageInfoFlags.of(0L))
        } else {
            @Suppress("DEPRECATION")
            pm.getPackageInfo(context.packageName, 0)
        }
        info.lastUpdateTime
    }.getOrDefault(0L)

    private fun installedApkSha256(context: Context): String? {
        val updateTime = installedLastUpdateTime(context)
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        if (updateTime > 0L && prefs.getLong(KEY_INSTALLED_TIME, -1L) == updateTime) {
            prefs.getString(KEY_INSTALLED_SHA, null)?.let { return it }
        }
        val sourcePath = context.applicationInfo.sourceDir ?: return null
        val file = File(sourcePath)
        if (!file.isFile) return null
        val sha = sha256Hex(file)
        if (updateTime > 0L) {
            prefs.edit()
                .putLong(KEY_INSTALLED_TIME, updateTime)
                .putString(KEY_INSTALLED_SHA, sha)
                .apply()
        }
        return sha
    }

    private fun sha256Hex(file: File): String {
        val digest = MessageDigest.getInstance("SHA-256")
        val buf = ByteArray(16 * 1024)
        file.inputStream().use { input ->
            while (true) {
                val read = input.read(buf)
                if (read <= 0) break
                digest.update(buf, 0, read)
            }
        }
        return digest.digest().joinToString("") { "%02x".format(it) }
    }
}
