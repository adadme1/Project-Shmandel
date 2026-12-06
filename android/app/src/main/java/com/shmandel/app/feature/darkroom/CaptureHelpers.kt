package com.shmandel.app.feature.darkroom

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.media.ExifInterface
import android.net.Uri
import com.google.android.gms.location.LocationServices
import com.google.android.gms.location.Priority
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import java.io.File
import kotlin.coroutines.resume

/** Mirrors iOS prepareUploadImage: max 1440px side, JPEG quality 76, EXIF orientation baked in. */
suspend fun prepareUploadFile(context: Context, source: File, maxDimension: Int = 1440): File =
    withContext(Dispatchers.IO) {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(source.absolutePath, bounds)
        var sample = 1
        val longest = maxOf(bounds.outWidth, bounds.outHeight)
        while (longest / (sample * 2) >= maxDimension) sample *= 2
        val decoded = BitmapFactory.decodeFile(
            source.absolutePath,
            BitmapFactory.Options().apply { inSampleSize = sample },
        ) ?: return@withContext source

        val orientation = runCatching {
            ExifInterface(source.absolutePath)
                .getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL)
        }.getOrDefault(ExifInterface.ORIENTATION_NORMAL)
        val matrix = Matrix()
        when (orientation) {
            ExifInterface.ORIENTATION_ROTATE_90 -> matrix.postRotate(90f)
            ExifInterface.ORIENTATION_ROTATE_180 -> matrix.postRotate(180f)
            ExifInterface.ORIENTATION_ROTATE_270 -> matrix.postRotate(270f)
        }
        val side = maxOf(decoded.width, decoded.height)
        if (side > maxDimension) {
            val s = maxDimension.toFloat() / side
            matrix.postScale(s, s)
        }
        val out = Bitmap.createBitmap(decoded, 0, 0, decoded.width, decoded.height, matrix, true)
        val file = File.createTempFile("shmandel_up_", ".jpg", context.cacheDir)
        file.outputStream().use { out.compress(Bitmap.CompressFormat.JPEG, 76, it) }
        if (out !== decoded) decoded.recycle()
        file
    }

/** Copies a picked content Uri into a cache JPEG file. */
suspend fun copyUriToCache(context: Context, uri: Uri): File? = withContext(Dispatchers.IO) {
    runCatching {
        val file = File.createTempFile("shmandel_pick_", ".jpg", context.cacheDir)
        context.contentResolver.openInputStream(uri)?.use { input ->
            file.outputStream().use { input.copyTo(it) }
        } ?: return@runCatching null
        file
    }.getOrNull()
}

/** One-shot location with a short timeout, like iOS requestOneShotLocation(timeoutSeconds: 2.0). */
@SuppressLint("MissingPermission")
suspend fun requestOneShotLocation(context: Context, timeoutMs: Long = 2000L): Pair<Double, Double>? =
    withTimeoutOrNull(timeoutMs) {
        suspendCancellableCoroutine { cont ->
            val client = LocationServices.getFusedLocationProviderClient(context)
            client.getCurrentLocation(Priority.PRIORITY_BALANCED_POWER_ACCURACY, null)
                .addOnSuccessListener { loc ->
                    if (cont.isActive) cont.resume(loc?.let { it.latitude to it.longitude })
                }
                .addOnFailureListener { if (cont.isActive) cont.resume(null) }
        }
    }
