package com.shmandel.app.feature.darkroom

import android.Manifest
import android.annotation.SuppressLint
import android.content.Context
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.media.ExifInterface
import android.net.Uri
import androidx.core.content.ContextCompat
import com.google.android.gms.location.LocationServices
import com.google.android.gms.location.Priority
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import java.io.File
import kotlin.coroutines.resume

fun hasLocationPermission(context: Context): Boolean =
    ContextCompat.checkSelfPermission(context, Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED ||
        ContextCompat.checkSelfPermission(context, Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED

private fun exifMatrix(orientation: Int): Matrix = Matrix().apply {
    when (orientation) {
        ExifInterface.ORIENTATION_ROTATE_90 -> postRotate(90f)
        ExifInterface.ORIENTATION_ROTATE_180 -> postRotate(180f)
        ExifInterface.ORIENTATION_ROTATE_270 -> postRotate(270f)
        ExifInterface.ORIENTATION_FLIP_HORIZONTAL -> postScale(-1f, 1f)
        ExifInterface.ORIENTATION_FLIP_VERTICAL -> postScale(1f, -1f)
        ExifInterface.ORIENTATION_TRANSPOSE -> {
            postRotate(90f)
            postScale(-1f, 1f)
        }
        ExifInterface.ORIENTATION_TRANSVERSE -> {
            postRotate(270f)
            postScale(-1f, 1f)
        }
    }
}

private suspend fun transformAndSaveFile(
    context: Context,
    source: File,
    maxDimension: Int,
    mirrorHorizontally: Boolean,
    prefix: String,
    quality: Int,
): File = withContext(Dispatchers.IO) {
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

    val matrix = exifMatrix(orientation)
    val side = maxOf(decoded.width, decoded.height)
    if (side > maxDimension) {
        val s = maxDimension.toFloat() / side
        matrix.postScale(s, s)
    }
    if (mirrorHorizontally) {
        matrix.postScale(-1f, 1f)
    }
    val out = Bitmap.createBitmap(decoded, 0, 0, decoded.width, decoded.height, matrix, true)
    val file = File.createTempFile(prefix, ".jpg", context.cacheDir)
    file.outputStream().use { out.compress(Bitmap.CompressFormat.JPEG, quality, it) }
    if (out !== decoded) decoded.recycle()
    file
}

/** Mirrors iOS prepareUploadImage: max 1440px side, JPEG quality 76, EXIF orientation baked in. */
suspend fun prepareUploadFile(context: Context, source: File, maxDimension: Int = 1440): File =
    transformAndSaveFile(
        context = context,
        source = source,
        maxDimension = maxDimension,
        mirrorHorizontally = false,
        prefix = "shmandel_up_",
        quality = 76,
    )

/** Horizontally flips a captured or picked image file for selfie correction (mirrors iOS mirror toggle). */
suspend fun flipFileHorizontally(context: Context, source: File, maxDimension: Int = 1440): File =
    transformAndSaveFile(
        context = context,
        source = source,
        maxDimension = maxDimension,
        mirrorHorizontally = true,
        prefix = "shmandel_flip_",
        quality = 90,
    )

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

/** Reads EXIF-aware natural aspect ratio (width / height) clamped to [0.38, 2.60]. */
suspend fun readImageAspectRatio(file: File): Float? = withContext(Dispatchers.IO) {
    runCatching {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(file.absolutePath, bounds)
        if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return@runCatching null
        val orientation = runCatching {
            ExifInterface(file.absolutePath)
                .getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL)
        }.getOrDefault(ExifInterface.ORIENTATION_NORMAL)
        val rotated = orientation == ExifInterface.ORIENTATION_ROTATE_90 ||
            orientation == ExifInterface.ORIENTATION_ROTATE_270 ||
            orientation == ExifInterface.ORIENTATION_TRANSPOSE ||
            orientation == ExifInterface.ORIENTATION_TRANSVERSE
        val w = if (rotated) bounds.outHeight else bounds.outWidth
        val h = if (rotated) bounds.outWidth else bounds.outHeight
        (w.toFloat() / h.toFloat()).coerceIn(0.38f, 2.60f)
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
