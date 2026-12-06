package com.shmandel.app.feature.codex

import android.graphics.Color as AndroidColor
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
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLifecycleOwner
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import com.shmandel.app.core.db.RelicEntity
import com.shmandel.app.core.db.SpotEntity
import com.shmandel.app.core.theme.LiquidGlass
import com.shmandel.app.core.theme.ShmandelColors
import com.shmandel.app.core.theme.liquidClickable
import org.maplibre.android.MapLibre
import org.maplibre.android.camera.CameraPosition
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
private const val SPOTS_LAYER_ID = "spots-layer"
private const val RELICS_HALO_LAYER_ID = "relics-halo-layer"
private const val RELICS_LAYER_ID = "relics-layer"

@Composable
fun CodexMapScreen(
    relics: List<RelicEntity>,
    spots: List<SpotEntity>,
    onSelectRelic: (RelicEntity) -> Unit,
    onAddSpotToDraft: (SpotEntity) -> Unit,
) {
    val context = LocalContext.current
    val lifecycleOwner = LocalLifecycleOwner.current
    var selectedSpot by remember { mutableStateOf<SpotEntity?>(null) }
    var mapRef by remember { mutableStateOf<MapLibreMap?>(null) }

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

    val center = remember(relics, spots) {
        val firstRelic = relics.firstOrNull { it.lat != null && it.lng != null }
        val firstSpot = spots.firstOrNull()
        when {
            firstRelic != null -> LatLng(firstRelic.lat!!, firstRelic.lng!!)
            firstSpot != null -> LatLng(firstSpot.lat, firstSpot.lng)
            else -> LatLng(37.7749, -122.4194)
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
            .filter { it.lat != null && it.lng != null && it.status == "CRYSTALLIZED" }
            .map { relic ->
                Feature.fromGeometry(Point.fromLngLat(relic.lng!!, relic.lat!!)).apply {
                    addStringProperty("id", relic.id)
                    addStringProperty("kind", "relic")
                }
            }

        style.getSourceAs<GeoJsonSource>(SPOTS_SOURCE_ID)
            ?.setGeoJson(FeatureCollection.fromFeatures(spotFeatures))
        style.getSourceAs<GeoJsonSource>(RELICS_SOURCE_ID)
            ?.setGeoJson(FeatureCollection.fromFeatures(relicFeatures))
    }

    val litRelicCount = relics.count { it.status == "CRYSTALLIZED" && it.lat != null }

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
                            .target(center)
                            .zoom(12.5)
                            .build()

                        map.setStyle(Style.Builder().fromUri(DARK_STYLE_URL)) { style ->
                            if (style.getSource(SPOTS_SOURCE_ID) == null) {
                                style.addSource(GeoJsonSource(SPOTS_SOURCE_ID))
                            }
                            if (style.getSource(RELICS_SOURCE_ID) == null) {
                                style.addSource(GeoJsonSource(RELICS_SOURCE_ID))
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
                            updateSources(style)
                        }

                        map.addOnMapClickListener { point ->
                            val screenPt = map.projection.toScreenLocation(point)
                            val relicHit = map.queryRenderedFeatures(screenPt, RELICS_LAYER_ID, RELICS_HALO_LAYER_ID)
                                .firstOrNull()
                            if (relicHit != null) {
                                val id = relicHit.getStringProperty("id")
                                relics.firstOrNull { it.id == id }?.let {
                                    selectedSpot = null
                                    onSelectRelic(it)
                                    return@addOnMapClickListener true
                                }
                            }
                            val spotHit = map.queryRenderedFeatures(screenPt, SPOTS_LAYER_ID)
                                .firstOrNull()
                            if (spotHit != null) {
                                val id = spotHit.getStringProperty("id")
                                spots.firstOrNull { it.id == id }?.let {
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

        // Floating Liquid Glass Legend Capsule
        LiquidGlass(
            modifier = Modifier
                .align(Alignment.TopCenter)
                .padding(top = 18.dp),
            shape = RoundedCornerShape(999.dp),
            tintAlpha = 0.65f,
        ) {
            Row(
                modifier = Modifier.padding(horizontal = 16.dp, vertical = 9.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(14.dp),
            ) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(7.dp),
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
                    horizontalArrangement = Arrangement.spacedBy(7.dp),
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

        // Animated Liquid Glass Spot Sheet
        AnimatedVisibility(
            visible = selectedSpot != null,
            enter = slideInVertically(
                initialOffsetY = { it / 2 },
                animationSpec = spring(dampingRatio = 0.8f, stiffness = 360f),
            ) + fadeIn(),
            exit = slideOutVertically(targetOffsetY = { it / 2 }) + fadeOut(),
            modifier = Modifier
                .align(Alignment.BottomCenter)
                .padding(start = 16.dp, end = 16.dp, bottom = 96.dp),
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
                                    text = "Add to draft",
                                    style = MaterialTheme.typography.labelMedium,
                                    color = ShmandelColors.OnAccent,
                                )
                            }
                        }
                    }
                }
            }
        }
    }
}
