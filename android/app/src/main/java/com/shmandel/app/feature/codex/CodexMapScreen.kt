package com.shmandel.app.feature.codex

import android.Manifest
import android.graphics.Color as AndroidColor
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.spring
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.FilterChip
import androidx.compose.material3.FilterChipDefaults
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalLifecycleOwner
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import com.shmandel.app.core.db.RelicEntity
import com.shmandel.app.core.db.SpotEntity
import com.shmandel.app.core.network.CreateSpotRequest
import com.shmandel.app.core.network.ShmandelRepository
import com.shmandel.app.core.theme.LiquidGlass
import com.shmandel.app.core.theme.ShmandelColors
import com.shmandel.app.core.theme.liquidClickable
import com.shmandel.app.feature.darkroom.hasLocationPermission
import com.shmandel.app.feature.darkroom.requestOneShotLocation
import kotlinx.coroutines.launch
import org.maplibre.android.MapLibre
import org.maplibre.android.camera.CameraPosition
import org.maplibre.android.camera.CameraUpdateFactory
import org.maplibre.android.geometry.LatLng
import org.maplibre.android.maps.MapLibreMap
import org.maplibre.android.maps.MapView
import org.maplibre.android.maps.Style
import org.maplibre.android.style.layers.CircleLayer
import org.maplibre.android.style.layers.PropertyFactory
import org.maplibre.android.style.sources.GeoJsonSource
import org.maplibre.geojson.Feature
import org.maplibre.geojson.FeatureCollection
import org.maplibre.geojson.Point

private const val DARK_STYLE_URL = "https://tiles.openfreemap.org/styles/dark"
private const val SPOTS_SOURCE_ID = "spots-source"
private const val RELICS_SOURCE_ID = "relics-source"
private const val DRAFT_PIN_SOURCE_ID = "draft-pin-source"
private const val USER_LOC_SOURCE_ID = "user-loc-source"
private const val SPOTS_LAYER_ID = "spots-layer"
private const val RELICS_HALO_LAYER_ID = "relics-halo-layer"
private const val RELICS_LAYER_ID = "relics-layer"
private const val DRAFT_PIN_HALO_LAYER_ID = "draft-pin-halo-layer"
private const val DRAFT_PIN_LAYER_ID = "draft-pin-layer"
private const val USER_LOC_HALO_LAYER_ID = "user-loc-halo-layer"
private const val USER_LOC_LAYER_ID = "user-loc-layer"

private data class CreateSpotDraft(
    val title: String = "",
    val category: String = "Cafe",
    val environment: String = "INDOOR",
    val budget: Int = 2,
    val vibe: String = "Romantic",
    val locationMode: SpotLocationMode = SpotLocationMode.MANUAL_PIN,
    val pinnedLat: Double,
    val pinnedLng: Double,
    val mapsLinkText: String = "",
)

@Composable
fun CodexMapScreen(
    repository: ShmandelRepository,
    relics: List<RelicEntity>,
    spots: List<SpotEntity>,
    incomingMapQuery: String? = null,
    onConsumeIncomingMapQuery: () -> Unit = {},
    onSelectRelic: (RelicEntity) -> Unit,
    onAddSpotToDraft: (SpotEntity) -> Unit,
) {
    val context = LocalContext.current
    val focusManager = LocalFocusManager.current
    val lifecycleOwner = LocalLifecycleOwner.current
    val scope = rememberCoroutineScope()

    val currentRelics by rememberUpdatedState(relics)
    val currentSpots by rememberUpdatedState(spots)

    val initialCenter = remember(relics, spots) {
        val firstRelic = relics.firstOrNull { !it.isSpicy && it.lat != null && it.lng != null }
        val firstSpot = spots.firstOrNull()
        when {
            firstRelic != null -> LatLng(firstRelic.lat!!, firstRelic.lng!!)
            firstSpot != null -> LatLng(firstSpot.lat, firstSpot.lng)
            else -> LatLng(37.7749, -122.4194)
        }
    }

    var mapRef by remember { mutableStateOf<MapLibreMap?>(null) }
    var cameraCenter by remember { mutableStateOf(initialCenter) }
    var selectedSpot by remember { mutableStateOf<SpotEntity?>(null) }
    var previewPin by remember { mutableStateOf<PlaceSearchResult?>(null) }
    var userLocation by remember { mutableStateOf<LatLng?>(null) }
    var isPinningMode by remember { mutableStateOf(false) }
    var returnToCreateAfterPin by remember { mutableStateOf(false) }
    var showCreateSpot by remember { mutableStateOf(false) }
    var pendingDraft by remember { mutableStateOf<CreateSpotDraft?>(null) }

    var searchQuery by remember { mutableStateOf("") }
    var searching by remember { mutableStateOf(false) }
    var searchResults by remember { mutableStateOf<List<PlaceSearchResult>>(emptyList()) }
    var searchMessage by remember { mutableStateOf<String?>(null) }
    var locating by remember { mutableStateOf(false) }

    val currentIsPinningMode by rememberUpdatedState(isPinningMode)

    remember {
        MapLibre.getInstance(context)
        true
    }

    val mapView = remember {
        MapView(context).apply { onCreate(null) }
    }

    DisposableEffect(lifecycleOwner, mapView) {
        val observer = LifecycleEventObserver { _, event ->
            when (event) {
                Lifecycle.Event.ON_START -> mapView.onStart()
                Lifecycle.Event.ON_RESUME -> mapView.onResume()
                Lifecycle.Event.ON_PAUSE -> mapView.onPause()
                Lifecycle.Event.ON_STOP -> mapView.onStop()
                Lifecycle.Event.ON_DESTROY -> mapView.onDestroy()
                else -> Unit
            }
        }
        lifecycleOwner.lifecycle.addObserver(observer)
        onDispose {
            lifecycleOwner.lifecycle.removeObserver(observer)
            mapView.onStop()
            mapView.onDestroy()
        }
    }

    fun updateSources(style: Style) {
        val spotFeatures = spots.map { spot ->
            Feature.fromGeometry(Point.fromLngLat(spot.lng, spot.lat)).apply {
                addStringProperty("id", spot.id)
                addStringProperty("kind", "spot")
            }
        }
        val relicFeatures = relics
            .filter { !it.isSpicy && it.lat != null && it.lng != null && it.status == "CRYSTALLIZED" }
            .map { relic ->
                Feature.fromGeometry(Point.fromLngLat(relic.lng!!, relic.lat!!)).apply {
                    addStringProperty("id", relic.id)
                    addStringProperty("kind", "relic")
                }
            }
        val draftFeatures = previewPin?.let { pin ->
            listOf(Feature.fromGeometry(Point.fromLngLat(pin.lng, pin.lat)))
        }.orEmpty()
        val userLocFeatures = userLocation?.let { loc ->
            listOf(Feature.fromGeometry(Point.fromLngLat(loc.longitude, loc.latitude)))
        }.orEmpty()

        style.getSourceAs<GeoJsonSource>(SPOTS_SOURCE_ID)
            ?.setGeoJson(FeatureCollection.fromFeatures(spotFeatures))
        style.getSourceAs<GeoJsonSource>(RELICS_SOURCE_ID)
            ?.setGeoJson(FeatureCollection.fromFeatures(relicFeatures))
        style.getSourceAs<GeoJsonSource>(DRAFT_PIN_SOURCE_ID)
            ?.setGeoJson(FeatureCollection.fromFeatures(draftFeatures))
        style.getSourceAs<GeoJsonSource>(USER_LOC_SOURCE_ID)
            ?.setGeoJson(FeatureCollection.fromFeatures(userLocFeatures))
    }

    fun selectPreviewResult(res: PlaceSearchResult) {
        selectedSpot = null
        isPinningMode = false
        previewPin = res
        searchResults = emptyList()
        searchMessage = null
        focusManager.clearFocus()
        val target = LatLng(res.lat, res.lng)
        cameraCenter = target
        mapRef?.animateCamera(CameraUpdateFactory.newLatLngZoom(target, 15.5))
    }

    fun runSearch(overrideQuery: String? = null) {
        val q = (overrideQuery ?: searchQuery).trim()
        if (q.isEmpty()) return
        focusManager.clearFocus()
        searching = true
        searchMessage = null
        scope.launch {
            runCatching {
                SpotLocationHelper.searchPlaces(q, cameraCenter.latitude, cameraCenter.longitude)
            }.onSuccess { results ->
                searching = false
                if (results.isEmpty()) {
                    searchResults = emptyList()
                    searchMessage = "No places found. Try Google Maps or drop a manual pin."
                } else if (results.size == 1 && (SpotLocationHelper.isGoogleMapsInput(q) || SpotLocationHelper.parseRawCoordinates(q) != null)) {
                    selectPreviewResult(results.first())
                } else {
                    searchResults = results
                }
            }.onFailure { err ->
                searching = false
                searchMessage = err.message ?: "Search failed"
            }
        }
    }

    fun fetchAndCenterMyLocation() {
        locating = true
        searchMessage = null
        scope.launch {
            val coord = requestOneShotLocation(context, timeoutMs = 4_000L)
            locating = false
            if (coord != null) {
                val target = LatLng(coord.first, coord.second)
                userLocation = target
                cameraCenter = target
                mapRef?.animateCamera(CameraUpdateFactory.newLatLngZoom(target, 15.0))
            } else {
                searchMessage = "GPS unavailable right now. Check device location."
            }
        }
    }

    val locatePermissionLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestMultiplePermissions(),
    ) { grants ->
        if (grants.values.any { it }) {
            fetchAndCenterMyLocation()
        } else {
            searchMessage = "Location permission denied."
        }
    }

    LaunchedEffect(incomingMapQuery) {
        val shared = incomingMapQuery?.trim()?.takeIf { it.isNotEmpty() } ?: return@LaunchedEffect
        onConsumeIncomingMapQuery()
        searchQuery = shared
        runSearch(shared)
    }

    val litRelicCount = relics.count { !it.isSpicy && it.status == "CRYSTALLIZED" && it.lat != null }

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(ShmandelColors.Background),
    ) {
        AndroidView(
            factory = {
                mapView.apply {
                    getMapAsync { map ->
                        mapRef = map
                        map.cameraPosition = CameraPosition.Builder()
                            .target(initialCenter)
                            .zoom(12.5)
                            .build()

                        map.setStyle(Style.Builder().fromUri(DARK_STYLE_URL)) { style ->
                            listOf(SPOTS_SOURCE_ID, RELICS_SOURCE_ID, DRAFT_PIN_SOURCE_ID, USER_LOC_SOURCE_ID).forEach { id ->
                                if (style.getSource(id) == null) style.addSource(GeoJsonSource(id))
                            }
                            if (style.getLayer(SPOTS_LAYER_ID) == null) {
                                style.addLayer(
                                    CircleLayer(SPOTS_LAYER_ID, SPOTS_SOURCE_ID).withProperties(
                                        PropertyFactory.circleRadius(6.5f),
                                        PropertyFactory.circleColor(AndroidColor.parseColor(ShmandelColors.SURFACE_HEX)),
                                        PropertyFactory.circleStrokeWidth(2f),
                                        PropertyFactory.circleStrokeColor(AndroidColor.parseColor(ShmandelColors.MUTED_HEX)),
                                    )
                                )
                            }
                            if (style.getLayer(RELICS_HALO_LAYER_ID) == null) {
                                style.addLayer(
                                    CircleLayer(RELICS_HALO_LAYER_ID, RELICS_SOURCE_ID).withProperties(
                                        PropertyFactory.circleRadius(16f),
                                        PropertyFactory.circleColor(AndroidColor.parseColor(ShmandelColors.ACCENT_HEX)),
                                        PropertyFactory.circleOpacity(0.28f),
                                    )
                                )
                            }
                            if (style.getLayer(RELICS_LAYER_ID) == null) {
                                style.addLayer(
                                    CircleLayer(RELICS_LAYER_ID, RELICS_SOURCE_ID).withProperties(
                                        PropertyFactory.circleRadius(8.5f),
                                        PropertyFactory.circleColor(AndroidColor.parseColor(ShmandelColors.ACCENT_HEX)),
                                        PropertyFactory.circleStrokeWidth(2f),
                                        PropertyFactory.circleStrokeColor(AndroidColor.parseColor(ShmandelColors.INK_HEX)),
                                    )
                                )
                            }
                            if (style.getLayer(USER_LOC_HALO_LAYER_ID) == null) {
                                style.addLayer(
                                    CircleLayer(USER_LOC_HALO_LAYER_ID, USER_LOC_SOURCE_ID).withProperties(
                                        PropertyFactory.circleRadius(14f),
                                        PropertyFactory.circleColor(AndroidColor.parseColor("#4FC3F7")),
                                        PropertyFactory.circleOpacity(0.28f),
                                    )
                                )
                            }
                            if (style.getLayer(USER_LOC_LAYER_ID) == null) {
                                style.addLayer(
                                    CircleLayer(USER_LOC_LAYER_ID, USER_LOC_SOURCE_ID).withProperties(
                                        PropertyFactory.circleRadius(6f),
                                        PropertyFactory.circleColor(AndroidColor.parseColor("#4FC3F7")),
                                        PropertyFactory.circleStrokeWidth(2f),
                                        PropertyFactory.circleStrokeColor(AndroidColor.WHITE),
                                    )
                                )
                            }
                            if (style.getLayer(DRAFT_PIN_HALO_LAYER_ID) == null) {
                                style.addLayer(
                                    CircleLayer(DRAFT_PIN_HALO_LAYER_ID, DRAFT_PIN_SOURCE_ID).withProperties(
                                        PropertyFactory.circleRadius(18f),
                                        PropertyFactory.circleColor(AndroidColor.parseColor("#FF7A59")),
                                        PropertyFactory.circleOpacity(0.32f),
                                    )
                                )
                            }
                            if (style.getLayer(DRAFT_PIN_LAYER_ID) == null) {
                                style.addLayer(
                                    CircleLayer(DRAFT_PIN_LAYER_ID, DRAFT_PIN_SOURCE_ID).withProperties(
                                        PropertyFactory.circleRadius(9f),
                                        PropertyFactory.circleColor(AndroidColor.parseColor("#FF7A59")),
                                        PropertyFactory.circleStrokeWidth(2.5f),
                                        PropertyFactory.circleStrokeColor(AndroidColor.WHITE),
                                    )
                                )
                            }
                            updateSources(style)
                        }

                        map.addOnCameraMoveListener {
                            map.cameraPosition.target?.let { cameraCenter = it }
                        }

                        map.addOnMapLongClickListener { point ->
                            if (currentIsPinningMode) return@addOnMapLongClickListener false
                            selectedSpot = null
                            searchResults = emptyList()
                            previewPin = PlaceSearchResult(
                                title = "Manual Pin",
                                subtitle = "%.5f, %.5f".format(point.latitude, point.longitude),
                                lat = point.latitude,
                                lng = point.longitude,
                            )
                            true
                        }

                        map.addOnMapClickListener { point ->
                            focusManager.clearFocus()
                            searchResults = emptyList()
                            val screenPt = map.projection.toScreenLocation(point)
                            val relicHit = map.queryRenderedFeatures(screenPt, RELICS_LAYER_ID, RELICS_HALO_LAYER_ID)
                                .firstOrNull()
                            if (relicHit != null) {
                                val id = relicHit.getStringProperty("id")
                                currentRelics.firstOrNull { it.id == id }?.let {
                                    selectedSpot = null
                                    onSelectRelic(it)
                                    return@addOnMapClickListener true
                                }
                            }
                            val spotHit = map.queryRenderedFeatures(screenPt, SPOTS_LAYER_ID)
                                .firstOrNull()
                            if (spotHit != null) {
                                val id = spotHit.getStringProperty("id")
                                currentSpots.firstOrNull { it.id == id }?.let {
                                    selectedSpot = it
                                    return@addOnMapClickListener true
                                }
                            }
                            selectedSpot = null
                            false
                        }
                    }
                }
            },
            update = {
                mapRef?.style?.let { updateSources(it) }
            },
            modifier = Modifier.fillMaxSize(),
        )

        // Centered crosshair overlay when dropping a manual pin
        if (isPinningMode) {
            Box(
                modifier = Modifier.align(Alignment.Center),
                contentAlignment = Alignment.Center,
            ) {
                Box(
                    modifier = Modifier
                        .size(44.dp)
                        .clip(CircleShape)
                        .background(ShmandelColors.Accent.copy(alpha = 0.24f))
                        .border(2.dp, ShmandelColors.Accent, CircleShape),
                )
                Box(
                    modifier = Modifier
                        .size(12.dp)
                        .clip(CircleShape)
                        .background(Color.White)
                        .border(2.dp, ShmandelColors.OnAccent, CircleShape),
                )
            }
        }

        // Top Bar: Legend + Pin Toggle + "+ Spot" + Search Bar + Locate Me + Results
        Column(
            modifier = Modifier
                .align(Alignment.TopCenter)
                .fillMaxWidth()
                .padding(horizontal = 16.dp, vertical = 14.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                LiquidGlass(
                    shape = RoundedCornerShape(999.dp),
                    tintAlpha = 0.72f,
                ) {
                    Row(
                        modifier = Modifier.padding(horizontal = 14.dp, vertical = 8.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(12.dp),
                    ) {
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(6.dp),
                        ) {
                            Box(
                                modifier = Modifier
                                    .size(8.dp)
                                    .clip(CircleShape)
                                    .background(ShmandelColors.Accent),
                            )
                            Text(
                                text = "$litRelicCount lit",
                                style = MaterialTheme.typography.labelMedium,
                                color = ShmandelColors.OnBackground,
                            )
                        }
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(6.dp),
                        ) {
                            Box(
                                modifier = Modifier
                                    .size(8.dp)
                                    .clip(CircleShape)
                                    .background(ShmandelColors.SurfaceVariant)
                                    .border(1.5.dp, ShmandelColors.OnSurfaceMuted, CircleShape),
                            )
                            Text(
                                text = "${spots.size} spots",
                                style = MaterialTheme.typography.labelMedium,
                                color = ShmandelColors.OnSurfaceMuted,
                            )
                        }
                    }
                }

                Row(
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    LiquidGlass(
                        modifier = Modifier.liquidClickable {
                            selectedSpot = null
                            searchResults = emptyList()
                            returnToCreateAfterPin = false
                            isPinningMode = !isPinningMode
                        },
                        shape = RoundedCornerShape(999.dp),
                        tintAlpha = 0.72f,
                        highlighted = isPinningMode,
                    ) {
                        Text(
                            text = if (isPinningMode) "Pinning" else "Pin",
                            style = MaterialTheme.typography.labelMedium,
                            color = if (isPinningMode) ShmandelColors.Accent else ShmandelColors.OnBackground,
                            modifier = Modifier.padding(horizontal = 14.dp, vertical = 8.dp),
                        )
                    }

                    Box(
                        modifier = Modifier
                            .clip(RoundedCornerShape(999.dp))
                            .background(ShmandelColors.Accent)
                            .liquidClickable {
                                selectedSpot = null
                                searchResults = emptyList()
                                isPinningMode = false
                                returnToCreateAfterPin = false
                                val pin = previewPin
                                pendingDraft = CreateSpotDraft(
                                    title = pin?.title?.takeUnless { it == "Manual Pin" || it == "Pinned coordinates" }.orEmpty(),
                                    category = pin?.categoryHint ?: "Cafe",
                                    locationMode = if (pin != null) SpotLocationMode.MANUAL_PIN else SpotLocationMode.MANUAL_PIN,
                                    pinnedLat = pin?.lat ?: cameraCenter.latitude,
                                    pinnedLng = pin?.lng ?: cameraCenter.longitude,
                                )
                                showCreateSpot = true
                            }
                            .padding(horizontal = 15.dp, vertical = 8.dp),
                    ) {
                        Text(
                            text = "+ Spot",
                            style = MaterialTheme.typography.labelMedium,
                            color = ShmandelColors.OnAccent,
                        )
                    }
                }
            }

            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                LiquidGlass(
                    modifier = Modifier.weight(1f),
                    shape = RoundedCornerShape(22.dp),
                    tintAlpha = 0.76f,
                ) {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(start = 14.dp, end = 6.dp, top = 2.dp, bottom = 2.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        OutlinedTextField(
                            value = searchQuery,
                            onValueChange = { searchQuery = it },
                            placeholder = {
                                Text(
                                    "Search place or Google Maps link",
                                    color = ShmandelColors.OnSurfaceMuted,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                    style = MaterialTheme.typography.bodySmall,
                                )
                            },
                            singleLine = true,
                            keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
                            keyboardActions = KeyboardActions(onSearch = { runSearch() }),
                            colors = OutlinedTextFieldDefaults.colors(
                                focusedBorderColor = Color.Transparent,
                                unfocusedBorderColor = Color.Transparent,
                                focusedContainerColor = Color.Transparent,
                                unfocusedContainerColor = Color.Transparent,
                                focusedTextColor = ShmandelColors.OnBackground,
                                unfocusedTextColor = ShmandelColors.OnBackground,
                            ),
                            modifier = Modifier.weight(1f),
                        )
                        if (searchQuery.isNotEmpty() && !searching) {
                            Text(
                                text = "✕",
                                color = ShmandelColors.OnSurfaceMuted,
                                style = MaterialTheme.typography.labelLarge,
                                modifier = Modifier
                                    .liquidClickable {
                                        searchQuery = ""
                                        searchResults = emptyList()
                                        searchMessage = null
                                    }
                                    .padding(horizontal = 8.dp, vertical = 8.dp),
                            )
                        }
                        Box(
                            modifier = Modifier
                                .clip(RoundedCornerShape(999.dp))
                                .background(ShmandelColors.Accent)
                                .liquidClickable(enabled = searchQuery.isNotBlank() && !searching) {
                                    runSearch()
                                }
                                .padding(horizontal = 12.dp, vertical = 7.dp),
                            contentAlignment = Alignment.Center,
                        ) {
                            if (searching) {
                                CircularProgressIndicator(
                                    color = ShmandelColors.OnAccent,
                                    strokeWidth = 2.dp,
                                    modifier = Modifier.size(14.dp),
                                )
                            } else {
                                Text(
                                    text = "Go",
                                    style = MaterialTheme.typography.labelMedium,
                                    color = ShmandelColors.OnAccent,
                                )
                            }
                        }
                    }
                }

                LiquidGlass(
                    modifier = Modifier
                        .size(48.dp)
                        .liquidClickable(enabled = !locating) {
                            if (hasLocationPermission(context)) {
                                fetchAndCenterMyLocation()
                            } else {
                                locatePermissionLauncher.launch(
                                    arrayOf(
                                        Manifest.permission.ACCESS_FINE_LOCATION,
                                        Manifest.permission.ACCESS_COARSE_LOCATION,
                                    )
                                )
                            }
                        },
                    shape = CircleShape,
                    tintAlpha = 0.78f,
                    highlighted = userLocation != null,
                ) {
                    Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                        if (locating) {
                            CircularProgressIndicator(
                                color = ShmandelColors.Accent,
                                strokeWidth = 2.dp,
                                modifier = Modifier.size(18.dp),
                            )
                        } else {
                            Text(
                                text = "◎",
                                color = ShmandelColors.Accent,
                                fontSize = 18.sp,
                            )
                        }
                    }
                }
            }

            if (searchMessage != null) {
                LiquidGlass(
                    modifier = Modifier.fillMaxWidth(),
                    shape = RoundedCornerShape(16.dp),
                    tintAlpha = 0.82f,
                ) {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(horizontal = 14.dp, vertical = 10.dp),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Text(
                            text = searchMessage!!,
                            style = MaterialTheme.typography.bodySmall,
                            color = ShmandelColors.OnSurfaceMuted,
                            modifier = Modifier.weight(1f),
                        )
                        if (searchQuery.isNotBlank()) {
                            Spacer(modifier = Modifier.width(8.dp))
                            Text(
                                text = "Google Maps ↗",
                                style = MaterialTheme.typography.labelMedium,
                                color = ShmandelColors.Accent,
                                modifier = Modifier.liquidClickable {
                                    SpotLocationHelper.openInGoogleMaps(context, query = searchQuery)
                                },
                            )
                        }
                    }
                }
            }

            if (searchResults.isNotEmpty()) {
                LiquidGlass(
                    modifier = Modifier
                        .fillMaxWidth()
                        .heightIn(max = 260.dp),
                    shape = RoundedCornerShape(20.dp),
                    tintAlpha = 0.88f,
                ) {
                    LazyColumn(modifier = Modifier.padding(vertical = 6.dp)) {
                        items(searchResults) { res ->
                            Column(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .liquidClickable { selectPreviewResult(res) }
                                    .padding(horizontal = 14.dp, vertical = 10.dp),
                            ) {
                                Text(
                                    text = res.title,
                                    style = MaterialTheme.typography.titleSmall,
                                    color = ShmandelColors.OnBackground,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                )
                                Text(
                                    text = res.subtitle,
                                    style = MaterialTheme.typography.bodySmall,
                                    color = ShmandelColors.OnSurfaceMuted,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                )
                            }
                            HorizontalDivider(thickness = 0.5.dp, color = Color.White.copy(alpha = 0.08f))
                        }
                        item {
                            Text(
                                text = "Search in Google Maps app ↗",
                                style = MaterialTheme.typography.labelMedium,
                                color = ShmandelColors.Accent,
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .liquidClickable {
                                        SpotLocationHelper.openInGoogleMaps(context, query = searchQuery)
                                    }
                                    .padding(horizontal = 14.dp, vertical = 10.dp),
                            )
                        }
                    }
                }
            }
        }

        // Crosshair Pin Drop Bottom Card
        AnimatedVisibility(
            visible = isPinningMode,
            enter = slideInVertically(initialOffsetY = { it / 2 }) + fadeIn(),
            exit = slideOutVertically(targetOffsetY = { it / 2 }) + fadeOut(),
            modifier = Modifier
                .align(Alignment.BottomCenter)
                .padding(start = 16.dp, end = 16.dp, bottom = 18.dp),
        ) {
            LiquidGlass(
                modifier = Modifier.fillMaxWidth(),
                shape = RoundedCornerShape(24.dp),
                tintAlpha = 0.86f,
                highlighted = true,
            ) {
                Column(
                    modifier = Modifier.padding(16.dp),
                    verticalArrangement = Arrangement.spacedBy(10.dp),
                ) {
                    Text(
                        text = "Move map to position pin",
                        style = MaterialTheme.typography.titleMedium,
                        color = ShmandelColors.OnBackground,
                    )
                    Text(
                        text = "%.5f, %.5f".format(cameraCenter.latitude, cameraCenter.longitude),
                        style = MaterialTheme.typography.bodySmall,
                        color = ShmandelColors.Accent,
                    )
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.End,
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        LiquidGlass(
                            modifier = Modifier.liquidClickable {
                                isPinningMode = false
                                if (returnToCreateAfterPin) {
                                    returnToCreateAfterPin = false
                                    showCreateSpot = true
                                }
                            },
                            shape = RoundedCornerShape(999.dp),
                            tintAlpha = 0.45f,
                        ) {
                            Text(
                                text = "Cancel",
                                style = MaterialTheme.typography.labelMedium,
                                color = ShmandelColors.OnSurfaceMuted,
                                modifier = Modifier.padding(horizontal = 16.dp, vertical = 9.dp),
                            )
                        }
                        Spacer(modifier = Modifier.width(8.dp))
                        Box(
                            modifier = Modifier
                                .clip(RoundedCornerShape(999.dp))
                                .background(ShmandelColors.Accent)
                                .liquidClickable {
                                    isPinningMode = false
                                    val base = pendingDraft
                                    pendingDraft = if (returnToCreateAfterPin && base != null) {
                                        returnToCreateAfterPin = false
                                        base.copy(
                                            locationMode = SpotLocationMode.MANUAL_PIN,
                                            pinnedLat = cameraCenter.latitude,
                                            pinnedLng = cameraCenter.longitude,
                                        )
                                    } else {
                                        CreateSpotDraft(
                                            locationMode = SpotLocationMode.MANUAL_PIN,
                                            pinnedLat = cameraCenter.latitude,
                                            pinnedLng = cameraCenter.longitude,
                                        )
                                    }
                                    previewPin = PlaceSearchResult(
                                        title = pendingDraft?.title?.takeIf { it.isNotBlank() } ?: "Manual Pin",
                                        subtitle = "%.5f, %.5f".format(cameraCenter.latitude, cameraCenter.longitude),
                                        lat = cameraCenter.latitude,
                                        lng = cameraCenter.longitude,
                                    )
                                    showCreateSpot = true
                                }
                                .padding(horizontal = 18.dp, vertical = 9.dp),
                        ) {
                            Text(
                                text = "Pin here",
                                style = MaterialTheme.typography.labelMedium,
                                color = ShmandelColors.OnAccent,
                            )
                        }
                    }
                }
            }
        }

        // Preview Pin Card (from search, Google Maps link, or long-press)
        AnimatedVisibility(
            visible = previewPin != null && !isPinningMode && selectedSpot == null,
            enter = slideInVertically(initialOffsetY = { it / 2 }) + fadeIn(),
            exit = slideOutVertically(targetOffsetY = { it / 2 }) + fadeOut(),
            modifier = Modifier
                .align(Alignment.BottomCenter)
                .padding(start = 16.dp, end = 16.dp, bottom = 18.dp),
        ) {
            previewPin?.let { pin ->
                LiquidGlass(
                    modifier = Modifier.fillMaxWidth(),
                    shape = RoundedCornerShape(24.dp),
                    tintAlpha = 0.84f,
                    highlighted = true,
                ) {
                    Column(
                        modifier = Modifier.padding(16.dp),
                        verticalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        Text(
                            text = pin.title,
                            style = MaterialTheme.typography.titleLarge,
                            color = ShmandelColors.OnBackground,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                        Text(
                            text = "${pin.subtitle} · ${"%.5f, %.5f".format(pin.lat, pin.lng)}",
                            style = MaterialTheme.typography.bodySmall,
                            color = ShmandelColors.OnSurfaceMuted,
                            maxLines = 2,
                            overflow = TextOverflow.Ellipsis,
                        )
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.End,
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            LiquidGlass(
                                modifier = Modifier.liquidClickable { previewPin = null },
                                shape = RoundedCornerShape(999.dp),
                                tintAlpha = 0.4f,
                            ) {
                                Text(
                                    text = "Clear",
                                    style = MaterialTheme.typography.labelMedium,
                                    color = ShmandelColors.OnSurfaceMuted,
                                    modifier = Modifier.padding(horizontal = 12.dp, vertical = 9.dp),
                                )
                            }
                            Spacer(modifier = Modifier.width(6.dp))
                            LiquidGlass(
                                modifier = Modifier.liquidClickable {
                                    SpotLocationHelper.openInGoogleMaps(
                                        context,
                                        query = pin.title,
                                        lat = pin.lat,
                                        lng = pin.lng,
                                    )
                                },
                                shape = RoundedCornerShape(999.dp),
                                tintAlpha = 0.45f,
                            ) {
                                Text(
                                    text = "Maps ↗",
                                    style = MaterialTheme.typography.labelMedium,
                                    color = ShmandelColors.Accent,
                                    modifier = Modifier.padding(horizontal = 12.dp, vertical = 9.dp),
                                )
                            }
                            Spacer(modifier = Modifier.width(6.dp))
                            Box(
                                modifier = Modifier
                                    .clip(RoundedCornerShape(999.dp))
                                    .background(ShmandelColors.Accent)
                                    .liquidClickable {
                                        pendingDraft = CreateSpotDraft(
                                            title = pin.title.takeUnless { it == "Manual Pin" || it == "Pinned coordinates" }.orEmpty(),
                                            category = pin.categoryHint ?: "Cafe",
                                            locationMode = SpotLocationMode.MANUAL_PIN,
                                            pinnedLat = pin.lat,
                                            pinnedLng = pin.lng,
                                        )
                                        showCreateSpot = true
                                    }
                                    .padding(horizontal = 16.dp, vertical = 9.dp),
                            ) {
                                Text(
                                    text = "Save as Spot",
                                    style = MaterialTheme.typography.labelMedium,
                                    color = ShmandelColors.OnAccent,
                                )
                            }
                        }
                    }
                }
            }
        }

        // Animated Liquid Glass Existing Spot Sheet
        AnimatedVisibility(
            visible = selectedSpot != null && !isPinningMode,
            enter = slideInVertically(
                initialOffsetY = { it / 2 },
                animationSpec = spring(dampingRatio = 0.8f, stiffness = 360f),
            ) + fadeIn(),
            exit = slideOutVertically(targetOffsetY = { it / 2 }) + fadeOut(),
            modifier = Modifier
                .align(Alignment.BottomCenter)
                .padding(start = 16.dp, end = 16.dp, bottom = 18.dp),
        ) {
            selectedSpot?.let { spot ->
                LiquidGlass(
                    modifier = Modifier.fillMaxWidth(),
                    shape = RoundedCornerShape(24.dp),
                    tintAlpha = 0.78f,
                ) {
                    Column(
                        modifier = Modifier.padding(18.dp),
                        verticalArrangement = Arrangement.spacedBy(10.dp),
                    ) {
                        Text(
                            text = spot.title,
                            style = MaterialTheme.typography.titleLarge,
                            color = ShmandelColors.OnBackground,
                        )
                        Text(
                            text = "${spot.category.replaceFirstChar { it.uppercase() }}, ${spot.environment.lowercase()}, ${"$".repeat(spot.budget)}, ${spot.vibe}",
                            style = MaterialTheme.typography.bodySmall,
                            color = ShmandelColors.OnSurfaceMuted,
                        )
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.End,
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            LiquidGlass(
                                modifier = Modifier.liquidClickable { selectedSpot = null },
                                shape = RoundedCornerShape(999.dp),
                                tintAlpha = 0.4f,
                            ) {
                                Text(
                                    text = "Close",
                                    style = MaterialTheme.typography.labelMedium,
                                    color = ShmandelColors.OnSurfaceMuted,
                                    modifier = Modifier.padding(horizontal = 14.dp, vertical = 9.dp),
                                )
                            }
                            Spacer(modifier = Modifier.width(8.dp))
                            Box(
                                modifier = Modifier
                                    .clip(RoundedCornerShape(999.dp))
                                    .background(ShmandelColors.Accent)
                                    .liquidClickable {
                                        selectedSpot = null
                                        onAddSpotToDraft(spot)
                                    }
                                    .padding(horizontal = 18.dp, vertical = 9.dp),
                            ) {
                                Text(
                                    text = "Add to Tonight",
                                    style = MaterialTheme.typography.labelMedium,
                                    color = ShmandelColors.OnAccent,
                                )
                            }
                        }
                    }
                }
            }
        }

        if (showCreateSpot) {
            val draft = pendingDraft ?: CreateSpotDraft(
                pinnedLat = cameraCenter.latitude,
                pinnedLng = cameraCenter.longitude,
            )
            CreateSpotDialog(
                repository = repository,
                initialDraft = draft,
                onRequestMovePin = { currentDraft ->
                    pendingDraft = currentDraft
                    showCreateSpot = false
                    returnToCreateAfterPin = true
                    isPinningMode = true
                },
                onCreated = { created ->
                    showCreateSpot = false
                    pendingDraft = null
                    previewPin = null
                    mapRef?.animateCamera(
                        CameraUpdateFactory.newLatLngZoom(LatLng(created.lat, created.lng), 15.0),
                    )
                },
                onDismiss = {
                    showCreateSpot = false
                    pendingDraft = null
                },
            )
        }
    }
}

@Composable
private fun CreateSpotDialog(
    repository: ShmandelRepository,
    initialDraft: CreateSpotDraft,
    onRequestMovePin: (CreateSpotDraft) -> Unit,
    onCreated: (SpotEntity) -> Unit,
    onDismiss: () -> Unit,
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()

    var title by remember(initialDraft) { mutableStateOf(initialDraft.title) }
    var category by remember(initialDraft) { mutableStateOf(initialDraft.category) }
    var environment by remember(initialDraft) { mutableStateOf(initialDraft.environment) }
    var budget by remember(initialDraft) { mutableIntStateOf(initialDraft.budget) }
    var vibe by remember(initialDraft) { mutableStateOf(initialDraft.vibe) }
    var locationMode by remember(initialDraft) { mutableStateOf(initialDraft.locationMode) }
    var pinnedLat by remember(initialDraft) { mutableDoubleStateOf(initialDraft.pinnedLat) }
    var pinnedLng by remember(initialDraft) { mutableDoubleStateOf(initialDraft.pinnedLng) }
    var mapsLinkText by remember(initialDraft) { mutableStateOf(initialDraft.mapsLinkText) }
    var gpsLat by remember { mutableStateOf<Double?>(null) }
    var gpsLng by remember { mutableStateOf<Double?>(null) }
    var fetchingGps by remember { mutableStateOf(false) }
    var importingLink by remember { mutableStateOf(false) }
    var saving by remember { mutableStateOf(false) }
    var errorText by remember { mutableStateOf<String?>(null) }

    fun fetchGps() {
        fetchingGps = true
        errorText = null
        scope.launch {
            val coord = requestOneShotLocation(context, timeoutMs = 4_000L)
            fetchingGps = false
            if (coord != null) {
                gpsLat = coord.first
                gpsLng = coord.second
            } else {
                errorText = "Unable to get current GPS location."
            }
        }
    }

    val gpsPermissionLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestMultiplePermissions(),
    ) { grants ->
        if (grants.values.any { it }) {
            fetchGps()
        } else {
            errorText = "Location permission required for My GPS."
        }
    }

    Dialog(
        onDismissRequest = { if (!saving) onDismiss() },
        properties = DialogProperties(usePlatformDefaultWidth = false),
    ) {
        LiquidGlass(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 16.dp, vertical = 20.dp),
            shape = RoundedCornerShape(28.dp),
            tintAlpha = 0.88f,
        ) {
            Column(
                modifier = Modifier
                    .verticalScroll(rememberScrollState())
                    .padding(20.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                Text(
                    text = "Add Spot",
                    style = MaterialTheme.typography.titleLarge,
                    color = ShmandelColors.OnBackground,
                )

                val fieldColors = OutlinedTextFieldDefaults.colors(
                    focusedBorderColor = ShmandelColors.Accent.copy(alpha = 0.7f),
                    unfocusedBorderColor = Color.White.copy(alpha = 0.14f),
                    focusedTextColor = ShmandelColors.OnBackground,
                    unfocusedTextColor = ShmandelColors.OnBackground,
                )

                OutlinedTextField(
                    value = title,
                    onValueChange = { title = it },
                    placeholder = { Text("Title", color = ShmandelColors.OnSurfaceMuted) },
                    singleLine = true,
                    enabled = !saving,
                    shape = RoundedCornerShape(16.dp),
                    colors = fieldColors,
                    modifier = Modifier.fillMaxWidth(),
                )
                OutlinedTextField(
                    value = category,
                    onValueChange = { category = it },
                    placeholder = { Text("Category", color = ShmandelColors.OnSurfaceMuted) },
                    singleLine = true,
                    enabled = !saving,
                    shape = RoundedCornerShape(16.dp),
                    colors = fieldColors,
                    modifier = Modifier.fillMaxWidth(),
                )

                Text("Location", style = MaterialTheme.typography.labelMedium, color = ShmandelColors.OnSurfaceMuted)
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    SpotLocationMode.entries.forEach { mode ->
                        FilterChip(
                            selected = locationMode == mode,
                            onClick = {
                                if (!saving) {
                                    locationMode = mode
                                    errorText = null
                                    if (mode == SpotLocationMode.CURRENT_GPS && gpsLat == null) {
                                        if (hasLocationPermission(context)) {
                                            fetchGps()
                                        } else {
                                            gpsPermissionLauncher.launch(
                                                arrayOf(
                                                    Manifest.permission.ACCESS_FINE_LOCATION,
                                                    Manifest.permission.ACCESS_COARSE_LOCATION,
                                                )
                                            )
                                        }
                                    }
                                }
                            },
                            label = { Text(mode.label) },
                            colors = FilterChipDefaults.filterChipColors(
                                selectedContainerColor = ShmandelColors.Accent,
                                selectedLabelColor = ShmandelColors.OnAccent,
                            ),
                        )
                    }
                }

                when (locationMode) {
                    SpotLocationMode.MANUAL_PIN -> {
                        LiquidGlass(shape = RoundedCornerShape(16.dp), tintAlpha = 0.45f) {
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(horizontal = 12.dp, vertical = 10.dp),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                Text(
                                    text = "%.5f, %.5f".format(pinnedLat, pinnedLng),
                                    style = MaterialTheme.typography.bodySmall,
                                    color = ShmandelColors.OnBackground,
                                )
                                Text(
                                    text = "Move pin on map",
                                    style = MaterialTheme.typography.labelMedium,
                                    color = ShmandelColors.Accent,
                                    modifier = Modifier.liquidClickable(enabled = !saving) {
                                        onRequestMovePin(
                                            CreateSpotDraft(
                                                title = title,
                                                category = category,
                                                environment = environment,
                                                budget = budget,
                                                vibe = vibe,
                                                locationMode = locationMode,
                                                pinnedLat = pinnedLat,
                                                pinnedLng = pinnedLng,
                                                mapsLinkText = mapsLinkText,
                                            )
                                        )
                                    },
                                )
                            }
                        }
                    }

                    SpotLocationMode.CURRENT_GPS -> {
                        LiquidGlass(shape = RoundedCornerShape(16.dp), tintAlpha = 0.45f) {
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(horizontal = 12.dp, vertical = 10.dp),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                val text = when {
                                    fetchingGps -> "Getting current GPS..."
                                    gpsLat != null && gpsLng != null -> "%.5f, %.5f".format(gpsLat, gpsLng)
                                    else -> "GPS not fetched yet"
                                }
                                Text(
                                    text = text,
                                    style = MaterialTheme.typography.bodySmall,
                                    color = ShmandelColors.OnBackground,
                                )
                                Text(
                                    text = if (fetchingGps) "..." else "Refresh GPS",
                                    style = MaterialTheme.typography.labelMedium,
                                    color = ShmandelColors.Accent,
                                    modifier = Modifier.liquidClickable(enabled = !saving && !fetchingGps) {
                                        if (hasLocationPermission(context)) {
                                            fetchGps()
                                        } else {
                                            gpsPermissionLauncher.launch(
                                                arrayOf(
                                                    Manifest.permission.ACCESS_FINE_LOCATION,
                                                    Manifest.permission.ACCESS_COARSE_LOCATION,
                                                )
                                            )
                                        }
                                    },
                                )
                            }
                        }
                    }

                    SpotLocationMode.MAPS_LINK -> {
                        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                            OutlinedTextField(
                                value = mapsLinkText,
                                onValueChange = { mapsLinkText = it },
                                placeholder = { Text("Paste Google Maps link or lat, lng", color = ShmandelColors.OnSurfaceMuted) },
                                singleLine = true,
                                enabled = !saving && !importingLink,
                                shape = RoundedCornerShape(16.dp),
                                colors = fieldColors,
                                modifier = Modifier.fillMaxWidth(),
                            )
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                Text(
                                    text = "Pin: %.5f, %.5f".format(pinnedLat, pinnedLng),
                                    style = MaterialTheme.typography.bodySmall,
                                    color = ShmandelColors.OnSurfaceMuted,
                                )
                                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                                    Text(
                                        text = "Open Maps ↗",
                                        style = MaterialTheme.typography.labelMedium,
                                        color = ShmandelColors.OnSurfaceMuted,
                                        modifier = Modifier.liquidClickable {
                                            SpotLocationHelper.openInGoogleMaps(context, query = title.takeIf { it.isNotBlank() })
                                        },
                                    )
                                    Text(
                                        text = if (importingLink) "Importing..." else "Import",
                                        style = MaterialTheme.typography.labelMedium,
                                        color = ShmandelColors.Accent,
                                        modifier = Modifier.liquidClickable(enabled = mapsLinkText.isNotBlank() && !importingLink) {
                                            importingLink = true
                                            errorText = null
                                            scope.launch {
                                                val resolved = runCatching {
                                                    SpotLocationHelper.resolveGoogleMapsLink(mapsLinkText)
                                                }.getOrNull()
                                                importingLink = false
                                                if (resolved != null) {
                                                    pinnedLat = resolved.lat
                                                    pinnedLng = resolved.lng
                                                    if (title.isBlank() && resolved.title != "Google Maps Pin" && resolved.title != "Pinned coordinates") {
                                                        title = resolved.title
                                                    }
                                                    if (resolved.categoryHint != null) {
                                                        category = resolved.categoryHint
                                                    }
                                                } else {
                                                    errorText = "Could not extract coordinates from that link."
                                                }
                                            }
                                        },
                                    )
                                }
                            }
                        }
                    }
                }

                Text("Environment", style = MaterialTheme.typography.labelMedium, color = ShmandelColors.OnSurfaceMuted)
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    listOf("INDOOR" to "Indoor", "OUTDOOR" to "Outdoor", "HYBRID" to "Hybrid").forEach { (envVal, label) ->
                        FilterChip(
                            selected = environment == envVal,
                            onClick = { if (!saving) environment = envVal },
                            label = { Text(label) },
                            colors = FilterChipDefaults.filterChipColors(
                                selectedContainerColor = ShmandelColors.Accent,
                                selectedLabelColor = ShmandelColors.OnAccent,
                            ),
                        )
                    }
                }

                Text("Budget", style = MaterialTheme.typography.labelMedium, color = ShmandelColors.OnSurfaceMuted)
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    (1..4).forEach { b ->
                        FilterChip(
                            selected = budget == b,
                            onClick = { if (!saving) budget = b },
                            label = { Text("$".repeat(b)) },
                            colors = FilterChipDefaults.filterChipColors(
                                selectedContainerColor = ShmandelColors.Accent,
                                selectedLabelColor = ShmandelColors.OnAccent,
                            ),
                        )
                    }
                }

                OutlinedTextField(
                    value = vibe,
                    onValueChange = { vibe = it },
                    placeholder = { Text("Vibe", color = ShmandelColors.OnSurfaceMuted) },
                    singleLine = true,
                    enabled = !saving,
                    shape = RoundedCornerShape(16.dp),
                    colors = fieldColors,
                    modifier = Modifier.fillMaxWidth(),
                )

                errorText?.let {
                    Text(it, style = MaterialTheme.typography.bodySmall, color = ShmandelColors.Accent)
                }

                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.End,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    LiquidGlass(
                        modifier = Modifier.liquidClickable(enabled = !saving) { onDismiss() },
                        shape = RoundedCornerShape(999.dp),
                        tintAlpha = 0.45f,
                    ) {
                        Text(
                            text = "Cancel",
                            style = MaterialTheme.typography.labelMedium,
                            color = ShmandelColors.OnSurfaceMuted,
                            modifier = Modifier.padding(horizontal = 16.dp, vertical = 10.dp),
                        )
                    }
                    Spacer(modifier = Modifier.width(8.dp))
                    val canSave = title.trim().isNotEmpty() && !saving && !fetchingGps && !importingLink
                    Box(
                        modifier = Modifier
                            .clip(RoundedCornerShape(999.dp))
                            .background(if (canSave) ShmandelColors.Accent else ShmandelColors.SurfaceVariant)
                            .liquidClickable(enabled = canSave) {
                                saving = true
                                errorText = null
                                scope.launch {
                                    val resolvedCoords: Pair<Double, Double>? = when (locationMode) {
                                        SpotLocationMode.MANUAL_PIN -> pinnedLat to pinnedLng
                                        SpotLocationMode.MAPS_LINK -> {
                                            if (mapsLinkText.isNotBlank()) {
                                                SpotLocationHelper.resolveGoogleMapsLink(mapsLinkText)?.let {
                                                    pinnedLat = it.lat
                                                    pinnedLng = it.lng
                                                    it.lat to it.lng
                                                } ?: (pinnedLat to pinnedLng)
                                            } else {
                                                pinnedLat to pinnedLng
                                            }
                                        }
                                        SpotLocationMode.CURRENT_GPS -> {
                                            if (gpsLat != null && gpsLng != null) {
                                                gpsLat!! to gpsLng!!
                                            } else if (hasLocationPermission(context)) {
                                                requestOneShotLocation(context, timeoutMs = 4_000L)
                                            } else {
                                                null
                                            }
                                        }
                                    }
                                    if (resolvedCoords == null) {
                                        saving = false
                                        errorText = "Tap Refresh GPS or switch to Map Pin."
                                        return@launch
                                    }
                                    runCatching {
                                        repository.createSpot(
                                            CreateSpotRequest(
                                                title = title.trim(),
                                                category = category.trim().ifEmpty { "Cafe" },
                                                environment = environment,
                                                budget = budget,
                                                vibe = vibe.trim().ifEmpty { "Cozy" },
                                                lat = resolvedCoords.first,
                                                lng = resolvedCoords.second,
                                            )
                                        )
                                    }.onSuccess { created ->
                                        saving = false
                                        onCreated(created)
                                    }.onFailure { err ->
                                        saving = false
                                        errorText = repository.formatApiError(err)
                                    }
                                }
                            }
                            .padding(horizontal = 20.dp, vertical = 10.dp),
                    ) {
                        Text(
                            text = if (saving) "Saving..." else "Save",
                            style = MaterialTheme.typography.labelMedium,
                            color = if (canSave) ShmandelColors.OnAccent else ShmandelColors.OnSurfaceMuted,
                        )
                    }
                }
            }
        }
    }
}
