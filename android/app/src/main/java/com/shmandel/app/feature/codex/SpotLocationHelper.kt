package com.shmandel.app.feature.codex

import android.content.Context
import android.content.Intent
import android.net.Uri
import com.shmandel.app.BuildConfig
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.OkHttpClient
import okhttp3.Request
import org.json.JSONArray
import org.json.JSONObject
import java.net.URLDecoder
import java.net.URLEncoder
import java.util.concurrent.TimeUnit

data class PlaceSearchResult(
    val title: String,
    val subtitle: String,
    val lat: Double,
    val lng: Double,
    val categoryHint: String? = null,
)

enum class SpotLocationMode(val label: String) {
    MANUAL_PIN("Map Pin"),
    CURRENT_GPS("My GPS"),
    MAPS_LINK("Maps Link"),
}

object SpotLocationHelper {
    private val httpClient: OkHttpClient by lazy {
        OkHttpClient.Builder()
            .followRedirects(true)
            .followSslRedirects(true)
            .connectTimeout(12, TimeUnit.SECONDS)
            .readTimeout(15, TimeUnit.SECONDS)
            .build()
    }

    private val rawCoordRegex = Regex("""^\s*(-?\d{1,3}(?:\.\d+)?)\s*[,;\s]\s*(-?\d{1,3}(?:\.\d+)?)\s*$""")
    private val urlRegex = Regex("""https?://\S+""")
    private val bang3d4dRegex = Regex("""!3d(-?\d+\.\d+)!4d(-?\d+\.\d+)""")
    private val atLatLngRegex = Regex("""/@(-?\d+\.\d+),(-?\d+\.\d+)""")
    private val queryCoordRegex = Regex("""[?&](?:q|ll|query|destination)=(-?\d+\.\d+),(-?\d+\.\d+)""")
    private val placePathRegex = Regex("""/maps/place/([^/?#]+)""")

    fun isGoogleMapsInput(raw: String): Boolean {
        val lower = raw.lowercase()
        return lower.contains("maps.app.goo.gl") ||
            lower.contains("goo.gl/maps") ||
            lower.contains("google.com/maps") ||
            lower.contains("maps.google.") ||
            lower.contains("g.co/kgs")
    }

    fun parseRawCoordinates(raw: String): Pair<Double, Double>? {
        val m = rawCoordRegex.matchEntire(raw.trim()) ?: return null
        val lat = m.groupValues[1].toDoubleOrNull() ?: return null
        val lng = m.groupValues[2].toDoubleOrNull() ?: return null
        return if (lat in -90.0..90.0 && lng in -180.0..180.0) lat to lng else null
    }

    suspend fun searchPlaces(
        query: String,
        biasLat: Double? = null,
        biasLng: Double? = null,
    ): List<PlaceSearchResult> = withContext(Dispatchers.IO) {
        val trimmed = query.trim()
        if (trimmed.isEmpty()) return@withContext emptyList()

        parseRawCoordinates(trimmed)?.let { (lat, lng) ->
            return@withContext listOf(
                PlaceSearchResult(
                    title = "Pinned coordinates",
                    subtitle = "%.5f, %.5f".format(lat, lng),
                    lat = lat,
                    lng = lng,
                )
            )
        }

        if (isGoogleMapsInput(trimmed)) {
            val resolved = resolveGoogleMapsLink(trimmed)
            return@withContext listOfNotNull(resolved)
        }

        searchPlacesByText(trimmed, biasLat, biasLng)
    }

    suspend fun resolveGoogleMapsLink(rawInput: String): PlaceSearchResult? = withContext(Dispatchers.IO) {
        val trimmed = rawInput.trim()
        parseRawCoordinates(trimmed)?.let { (lat, lng) ->
            return@withContext PlaceSearchResult(
                title = "Pinned coordinates",
                subtitle = "%.5f, %.5f".format(lat, lng),
                lat = lat,
                lng = lng,
            )
        }

        val urlMatch = urlRegex.find(trimmed) ?: return@withContext searchPlacesByText(trimmed, null, null).firstOrNull()
        val rawUrl = urlMatch.value.trimEnd('.', ',', ')', ';', ']')
        val sharedLabel = trimmed
            .replace(urlMatch.value, "")
            .lines()
            .map { it.trim() }
            .firstOrNull { it.isNotEmpty() }

        var (finalUrl, body) = fetchUrlFollowingRedirects(rawUrl)
        if (finalUrl.contains("consent.google.", ignoreCase = true)) {
            val cont = runCatching { Uri.parse(finalUrl).getQueryParameter("continue") }.getOrNull()
            if (!cont.isNullOrBlank()) {
                val unwrapped = fetchUrlFollowingRedirects(cont)
                finalUrl = unwrapped.first
                body = unwrapped.second
            }
        }

        val coords = extractCoords(finalUrl) ?: extractCoords(body)
        val title = extractTitleFromUrl(finalUrl)
            ?: sharedLabel
            ?: extractTextQueryParam(finalUrl)

        if (coords != null) {
            val (lat, lng) = coords
            return@withContext PlaceSearchResult(
                title = title ?: "Google Maps Pin",
                subtitle = "%.5f, %.5f".format(lat, lng),
                lat = lat,
                lng = lng,
            )
        }

        val fallbackQuery = title ?: sharedLabel
        if (!fallbackQuery.isNullOrBlank()) {
            return@withContext searchPlacesByText(fallbackQuery, null, null).firstOrNull()
        }
        null
    }

    fun openInGoogleMaps(
        context: Context,
        query: String? = null,
        lat: Double? = null,
        lng: Double? = null,
    ) {
        val target = when {
            lat != null && lng != null -> "%.6f,%.6f".format(lat, lng)
            !query.isNullOrBlank() -> query.trim()
            else -> ""
        }
        val encoded = URLEncoder.encode(target, "UTF-8")
        val url = if (target.isEmpty()) {
            "https://www.google.com/maps"
        } else {
            "https://www.google.com/maps/search/?api=1&query=$encoded"
        }
        val intent = Intent(Intent.ACTION_VIEW, Uri.parse(url)).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        runCatching { context.startActivity(intent) }
    }

    private fun fetchUrlFollowingRedirects(url: String): Pair<String, String> {
        val req = Request.Builder()
            .url(url)
            .header(
                "User-Agent",
                "Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0 Mobile Safari/537.36",
            )
            .build()
        return runCatching {
            httpClient.newCall(req).execute().use { resp ->
                val resolvedUrl = resp.request.url.toString()
                val snippet = resp.body?.charStream()?.use { reader ->
                    val buf = CharArray(65_536)
                    val read = reader.read(buf)
                    if (read > 0) String(buf, 0, read) else ""
                }.orEmpty()
                resolvedUrl to snippet
            }
        }.getOrElse { url to "" }
    }

    private fun extractCoords(source: String): Pair<Double, Double>? {
        if (source.isBlank()) return null
        bang3d4dRegex.findAll(source).lastOrNull()?.let { m ->
            val lat = m.groupValues[1].toDoubleOrNull()
            val lng = m.groupValues[2].toDoubleOrNull()
            if (lat != null && lng != null && lat in -90.0..90.0 && lng in -180.0..180.0) {
                return lat to lng
            }
        }
        atLatLngRegex.find(source)?.let { m ->
            val lat = m.groupValues[1].toDoubleOrNull()
            val lng = m.groupValues[2].toDoubleOrNull()
            if (lat != null && lng != null && lat in -90.0..90.0 && lng in -180.0..180.0) {
                return lat to lng
            }
        }
        queryCoordRegex.find(source)?.let { m ->
            val lat = m.groupValues[1].toDoubleOrNull()
            val lng = m.groupValues[2].toDoubleOrNull()
            if (lat != null && lng != null && lat in -90.0..90.0 && lng in -180.0..180.0) {
                return lat to lng
            }
        }
        return null
    }

    private fun extractTitleFromUrl(url: String): String? {
        val match = placePathRegex.find(url) ?: return null
        val encoded = match.groupValues[1]
        return runCatching {
            URLDecoder.decode(encoded, "UTF-8").replace('+', ' ').trim()
        }.getOrNull()?.takeIf { it.isNotEmpty() && parseRawCoordinates(it) == null }
    }

    private fun extractTextQueryParam(url: String): String? = runCatching {
        val uri = Uri.parse(url)
        val candidate = uri.getQueryParameter("q") ?: uri.getQueryParameter("query")
        candidate?.trim()?.takeIf { it.isNotEmpty() && parseRawCoordinates(it) == null }
    }.getOrNull()

    private fun searchPlacesByText(
        query: String,
        biasLat: Double?,
        biasLng: Double?,
    ): List<PlaceSearchResult> {
        val photon = runCatching { queryPhoton(query, biasLat, biasLng) }.getOrDefault(emptyList())
        if (photon.isNotEmpty()) return photon
        return runCatching { queryNominatim(query) }.getOrDefault(emptyList())
    }

    private fun queryPhoton(query: String, biasLat: Double?, biasLng: Double?): List<PlaceSearchResult> {
        val enc = URLEncoder.encode(query, "UTF-8")
        val bias = if (biasLat != null && biasLng != null && (biasLat != 0.0 || biasLng != 0.0)) {
            "&lat=$biasLat&lon=$biasLng"
        } else {
            ""
        }
        val req = Request.Builder()
            .url("https://photon.komoot.io/api/?q=$enc&limit=6$bias")
            .header("User-Agent", "Shmandel-Android/${BuildConfig.VERSION_NAME}")
            .build()
        val body = httpClient.newCall(req).execute().use { resp ->
            if (!resp.isSuccessful) return emptyList()
            resp.body?.string().orEmpty()
        }
        val features = JSONObject(body).optJSONArray("features") ?: return emptyList()
        val out = mutableListOf<PlaceSearchResult>()
        for (i in 0 until features.length()) {
            val feat = features.optJSONObject(i) ?: continue
            val coords = feat.optJSONObject("geometry")?.optJSONArray("coordinates") ?: continue
            if (coords.length() < 2) continue
            val lng = coords.optDouble(0)
            val lat = coords.optDouble(1)
            val props = feat.optJSONObject("properties") ?: continue
            val name = props.optString("name").trim()
                .ifEmpty { props.optString("street").trim() }
                .ifEmpty { props.optString("city").trim() }
                .takeIf { it.isNotEmpty() } ?: continue
            val subParts = listOfNotNull(
                props.optString("street").trim().takeIf { it.isNotEmpty() && it != name },
                props.optString("city").trim().takeIf { it.isNotEmpty() && it != name },
                props.optString("country").trim().takeIf { it.isNotEmpty() },
            )
            out.add(
                PlaceSearchResult(
                    title = name,
                    subtitle = subParts.joinToString(", ").ifEmpty { "%.5f, %.5f".format(lat, lng) },
                    lat = lat,
                    lng = lng,
                    categoryHint = mapCategoryHint(props.optString("osm_value").ifEmpty { props.optString("osm_key") }),
                )
            )
        }
        return out
    }

    private fun queryNominatim(query: String): List<PlaceSearchResult> {
        val enc = URLEncoder.encode(query, "UTF-8")
        val req = Request.Builder()
            .url("https://nominatim.openstreetmap.org/search?format=json&limit=6&addressdetails=1&q=$enc")
            .header("User-Agent", "Shmandel-Android/${BuildConfig.VERSION_NAME}")
            .build()
        val body = httpClient.newCall(req).execute().use { resp ->
            if (!resp.isSuccessful) return emptyList()
            resp.body?.string().orEmpty()
        }
        val arr = JSONArray(body)
        val out = mutableListOf<PlaceSearchResult>()
        for (i in 0 until arr.length()) {
            val item = arr.optJSONObject(i) ?: continue
            val lat = item.optString("lat").toDoubleOrNull() ?: continue
            val lng = item.optString("lon").toDoubleOrNull() ?: continue
            val display = item.optString("display_name").trim()
            val title = item.optString("name").trim()
                .ifEmpty { display.substringBefore(',').trim() }
                .takeIf { it.isNotEmpty() } ?: continue
            val subtitle = display.substringAfter(',', "").trim()
                .ifEmpty { "%.5f, %.5f".format(lat, lng) }
            out.add(
                PlaceSearchResult(
                    title = title,
                    subtitle = subtitle,
                    lat = lat,
                    lng = lng,
                    categoryHint = mapCategoryHint(item.optString("type").ifEmpty { item.optString("class") }),
                )
            )
        }
        return out
    }

    private fun mapCategoryHint(raw: String?): String? = when (raw?.lowercase()?.trim()) {
        "cafe", "coffee_shop" -> "Cafe"
        "restaurant", "fast_food", "food", "bistro" -> "Restaurant"
        "bar", "pub", "nightclub", "biergarten" -> "Bar"
        "park", "garden", "nature_reserve", "viewpoint" -> "Park"
        "museum", "gallery", "theatre", "cinema", "arts_centre" -> "Culture"
        "bakery", "pastry" -> "Bakery"
        "hotel", "hostel", "guest_house" -> "Stay"
        else -> null
    }
}
