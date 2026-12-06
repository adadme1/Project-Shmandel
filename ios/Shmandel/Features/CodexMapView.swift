import MapKit
import SwiftUI

struct PlaceSearchResult: Identifiable, Equatable {
    let id = UUID()
    let title: String
    let subtitle: String
    let lat: Double
    let lng: Double
    var categoryHint: String? = nil
}

enum SpotLocationMode: String, CaseIterable, Identifiable {
    case manualPin = "Map Pin"
    case currentGps = "My GPS"
    case mapsLink = "Maps Link"

    var id: String { rawValue }
}

private struct CreateSpotDraft: Equatable {
    var title: String = ""
    var category: String = "Cafe"
    var environment: String = "INDOOR"
    var budget: Int = 2
    var vibe: String = "Romantic"
    var locationMode: SpotLocationMode = .manualPin
    var pinnedLat: Double
    var pinnedLng: Double
    var mapsLinkText: String = ""
}

private enum PlaceSearchHelper {
    private static let rawCoordRegex = try! NSRegularExpression(
        pattern: #"^\s*(-?\d{1,3}(?:\.\d+)?)\s*[,;\s]\s*(-?\d{1,3}(?:\.\d+)?)\s*$"#
    )
    private static let urlRegex = try! NSRegularExpression(pattern: #"https?://\S+"#)
    private static let bang3d4dRegex = try! NSRegularExpression(pattern: #"!3d(-?\d+\.\d+)!4d(-?\d+\.\d+)"#)
    private static let atLatLngRegex = try! NSRegularExpression(pattern: #"/@(-?\d+\.\d+),(-?\d+\.\d+)"#)
    private static let queryCoordRegex = try! NSRegularExpression(
        pattern: #"[?&](?:q|ll|query|destination)=(-?\d+\.\d+),(-?\d+\.\d+)"#
    )
    private static let placePathRegex = try! NSRegularExpression(pattern: #"/maps/place/([^/?#]+)"#)

    static func isGoogleMapsInput(_ raw: String) -> Bool {
        let lower = raw.lowercased()
        return lower.contains("maps.app.goo.gl")
            || lower.contains("goo.gl/maps")
            || lower.contains("google.com/maps")
            || lower.contains("maps.google.")
            || lower.contains("g.co/kgs")
    }

    static func parseRawCoordinates(_ raw: String) -> CLLocationCoordinate2D? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let ns = trimmed as NSString
        let range = NSRange(location: 0, length: ns.length)
        guard let m = rawCoordRegex.firstMatch(in: trimmed, range: range), m.numberOfRanges >= 3 else {
            return nil
        }
        guard let lat = Double(ns.substring(with: m.range(at: 1))),
              let lng = Double(ns.substring(with: m.range(at: 2))),
              (-90.0...90.0).contains(lat),
              (-180.0...180.0).contains(lng) else {
            return nil
        }
        return CLLocationCoordinate2D(latitude: lat, longitude: lng)
    }

    static func searchPlaces(query: String, region: MKCoordinateRegion) async -> [PlaceSearchResult] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        if let coord = parseRawCoordinates(trimmed) {
            return [
                PlaceSearchResult(
                    title: "Pinned coordinates",
                    subtitle: String(format: "%.5f, %.5f", coord.latitude, coord.longitude),
                    lat: coord.latitude,
                    lng: coord.longitude
                )
            ]
        }

        if isGoogleMapsInput(trimmed) {
            if let resolved = await resolveGoogleMapsLink(trimmed, region: region) {
                return [resolved]
            }
            return []
        }

        return await searchWithMapKit(query: trimmed, region: region)
    }

    static func resolveGoogleMapsLink(_ rawInput: String, region: MKCoordinateRegion) async -> PlaceSearchResult? {
        let trimmed = rawInput.trimmingCharacters(in: .whitespacesAndNewlines)
        if let coord = parseRawCoordinates(trimmed) {
            return PlaceSearchResult(
                title: "Pinned coordinates",
                subtitle: String(format: "%.5f, %.5f", coord.latitude, coord.longitude),
                lat: coord.latitude,
                lng: coord.longitude
            )
        }

        let ns = trimmed as NSString
        let range = NSRange(location: 0, length: ns.length)
        guard let urlMatch = urlRegex.firstMatch(in: trimmed, range: range) else {
            return await searchWithMapKit(query: trimmed, region: region).first
        }

        let matchedURL = ns.substring(with: urlMatch.range)
        let cleanURLString = matchedURL.trimmingCharacters(in: CharacterSet(charactersIn: ".,);]"))
        let sharedLabel = trimmed
            .replacingOccurrences(of: matchedURL, with: "")
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty }

        var (finalURL, body) = await fetchFollowingRedirects(urlString: cleanURLString)
        if finalURL.lowercased().contains("consent.google."),
           let parsed = URL(string: finalURL),
           let cont = URLComponents(url: parsed, resolvingAgainstBaseURL: false)?
                .queryItems?.first(where: { $0.name == "continue" })?.value,
           !cont.isEmpty {
            let unwrapped = await fetchFollowingRedirects(urlString: cont)
            finalURL = unwrapped.0
            body = unwrapped.1
        }

        let coords = extractCoords(from: finalURL) ?? extractCoords(from: body)
        let title = extractTitle(from: finalURL)
            ?? sharedLabel
            ?? extractTextQueryParam(from: finalURL)

        if let coords {
            return PlaceSearchResult(
                title: title ?? "Google Maps Pin",
                subtitle: String(format: "%.5f, %.5f", coords.latitude, coords.longitude),
                lat: coords.latitude,
                lng: coords.longitude
            )
        }

        if let fallback = title ?? sharedLabel, !fallback.isEmpty {
            return await searchWithMapKit(query: fallback, region: region).first
        }
        return nil
    }

    static func googleMapsSearchURL(query: String? = nil, lat: Double? = nil, lng: Double? = nil) -> URL? {
        let raw: String
        if let lat, let lng {
            raw = String(format: "%.6f,%.6f", lat, lng)
        } else if let query = query?.trimmingCharacters(in: .whitespacesAndNewlines), !query.isEmpty {
            raw = query
        } else {
            return URL(string: "https://www.google.com/maps")
        }
        var comps = URLComponents(string: "https://www.google.com/maps/search/")
        comps?.queryItems = [
            URLQueryItem(name: "api", value: "1"),
            URLQueryItem(name: "query", value: raw)
        ]
        return comps?.url
    }

    private static func fetchFollowingRedirects(urlString: String) async -> (String, String) {
        guard let url = URL(string: urlString) else { return (urlString, "") }
        var req = URLRequest(url: url)
        req.timeoutInterval = 12
        req.setValue(
            "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1",
            forHTTPHeaderField: "User-Agent"
        )
        guard let (data, resp) = try? await URLSession.shared.data(for: req) else {
            return (urlString, "")
        }
        let resolvedURL = resp.url?.absoluteString ?? urlString
        let prefixData = data.prefix(65_536)
        let body = String(data: prefixData, encoding: .utf8) ?? ""
        return (resolvedURL, body)
    }

    private static func extractCoords(from source: String) -> CLLocationCoordinate2D? {
        guard !source.isEmpty else { return nil }
        let ns = source as NSString
        let range = NSRange(location: 0, length: ns.length)

        if let m = bang3d4dRegex.matches(in: source, range: range).last, m.numberOfRanges >= 3,
           let lat = Double(ns.substring(with: m.range(at: 1))),
           let lng = Double(ns.substring(with: m.range(at: 2))),
           (-90.0...90.0).contains(lat), (-180.0...180.0).contains(lng) {
            return CLLocationCoordinate2D(latitude: lat, longitude: lng)
        }
        if let m = atLatLngRegex.firstMatch(in: source, range: range), m.numberOfRanges >= 3,
           let lat = Double(ns.substring(with: m.range(at: 1))),
           let lng = Double(ns.substring(with: m.range(at: 2))),
           (-90.0...90.0).contains(lat), (-180.0...180.0).contains(lng) {
            return CLLocationCoordinate2D(latitude: lat, longitude: lng)
        }
        if let m = queryCoordRegex.firstMatch(in: source, range: range), m.numberOfRanges >= 3,
           let lat = Double(ns.substring(with: m.range(at: 1))),
           let lng = Double(ns.substring(with: m.range(at: 2))),
           (-90.0...90.0).contains(lat), (-180.0...180.0).contains(lng) {
            return CLLocationCoordinate2D(latitude: lat, longitude: lng)
        }
        return nil
    }

    private static func extractTitle(from urlString: String) -> String? {
        let ns = urlString as NSString
        let range = NSRange(location: 0, length: ns.length)
        guard let m = placePathRegex.firstMatch(in: urlString, range: range), m.numberOfRanges >= 2 else {
            return nil
        }
        let raw = ns.substring(with: m.range(at: 1))
        let decoded = raw.replacingOccurrences(of: "+", with: " ").removingPercentEncoding?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let decoded, !decoded.isEmpty, parseRawCoordinates(decoded) == nil else { return nil }
        return decoded
    }

    private static func extractTextQueryParam(from urlString: String) -> String? {
        guard let url = URL(string: urlString),
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems else {
            return nil
        }
        let candidate = items.first(where: { $0.name == "q" || $0.name == "query" })?.value?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let candidate, !candidate.isEmpty, parseRawCoordinates(candidate) == nil else { return nil }
        return candidate
    }

    private static func searchWithMapKit(query: String, region: MKCoordinateRegion) async -> [PlaceSearchResult] {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = query
        if region.center.latitude != 0 || region.center.longitude != 0 {
            request.region = region
        }
        let search = MKLocalSearch(request: request)
        guard let response = try? await search.start() else { return [] }

        return response.mapItems.prefix(6).compactMap { item in
            let coord = item.placemark.coordinate
            let title = item.name?.trimmingCharacters(in: .whitespacesAndNewlines)
                ?? item.placemark.title?.trimmingCharacters(in: .whitespacesAndNewlines)
                ?? ""
            guard !title.isEmpty else { return nil }
            let subParts = [
                item.placemark.thoroughfare,
                item.placemark.locality,
                item.placemark.country
            ].compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty && $0 != title }
            let subtitle = subParts.isEmpty
                ? String(format: "%.5f, %.5f", coord.latitude, coord.longitude)
                : subParts.joined(separator: ", ")
            return PlaceSearchResult(
                title: title,
                subtitle: subtitle,
                lat: coord.latitude,
                lng: coord.longitude,
                categoryHint: mapCategoryHint(item.pointOfInterestCategory)
            )
        }
    }

    private static func mapCategoryHint(_ category: MKPointOfInterestCategory?) -> String? {
        guard let category else { return nil }
        switch category {
        case .cafe: return "Cafe"
        case .restaurant: return "Restaurant"
        case .bakery: return "Bakery"
        case .nightlife: return "Bar"
        case .park, .nationalPark: return "Park"
        case .museum, .theater, .movieTheater: return "Culture"
        case .hotel: return "Stay"
        default: return nil
        }
    }
}

private enum MapPinKind {
    case spot(SpotEntityPlaceholder)
    case relic(RelicDTO)
    case preview(PlaceSearchResult)
    case userLocation
}

private struct SpotEntityPlaceholder {
    let spot: SpotDTO
}

private struct MapPinItem: Identifiable {
    let id: String
    let coordinate: CLLocationCoordinate2D
    let title: String
    let kind: MapPinKind
}

struct CodexMapView: View {
    @ObservedObject var store: ShmandelStore
    let onSelectRelic: (RelicDTO) -> Void
    let onAddSpotToDraft: (SpotDTO) -> Void

    @Environment(\.openURL) private var openURL
    @State private var region = MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 37.7749, longitude: -122.4194),
        span: MKCoordinateSpan(latitudeDelta: 0.08, longitudeDelta: 0.08)
    )
    @State private var didSetInitialRegion = false
    @State private var selectedSpot: SpotDTO?
    @State private var previewPin: PlaceSearchResult?
    @State private var userLocation: CLLocationCoordinate2D?
    @State private var isPinningMode = false
    @State private var returnToCreateAfterPin = false
    @State private var showCreateSpot = false
    @State private var draft = CreateSpotDraft(pinnedLat: 37.7749, pinnedLng: -122.4194)

    @State private var searchQuery = ""
    @State private var searching = false
    @State private var searchResults: [PlaceSearchResult] = []
    @State private var searchMessage: String?
    @State private var locating = false
    @FocusState private var searchFocused: Bool

    private var litRelicCount: Int {
        store.relics.filter { $0.status == "CRYSTALLIZED" && !$0.spicy && $0.lat != nil && $0.lng != nil }.count
    }

    private var pins: [MapPinItem] {
        var result: [MapPinItem] = []
        for s in store.spots {
            result.append(MapPinItem(
                id: "spot-\(s.id)",
                coordinate: CLLocationCoordinate2D(latitude: s.lat, longitude: s.lng),
                title: s.title,
                kind: .spot(SpotEntityPlaceholder(spot: s))
            ))
        }
        for r in store.relics where r.status == "CRYSTALLIZED" && !r.spicy {
            if let lat = r.lat, let lng = r.lng {
                result.append(MapPinItem(
                    id: "relic-\(r.id)",
                    coordinate: CLLocationCoordinate2D(latitude: lat, longitude: lng),
                    title: r.u1Caption ?? "Keepsake",
                    kind: .relic(r)
                ))
            }
        }
        if let previewPin {
            result.append(MapPinItem(
                id: "preview-pin",
                coordinate: CLLocationCoordinate2D(latitude: previewPin.lat, longitude: previewPin.lng),
                title: previewPin.title,
                kind: .preview(previewPin)
            ))
        }
        if let userLocation {
            result.append(MapPinItem(
                id: "user-location",
                coordinate: userLocation,
                title: "You",
                kind: .userLocation
            ))
        }
        return result
    }

    var body: some View {
        ZStack {
            Map(coordinateRegion: $region, annotationItems: pins) { pin in
                MapAnnotation(coordinate: pin.coordinate) {
                    pinView(for: pin)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(ShmandelColors.champagneRose.opacity(0.28), lineWidth: 1)
            )
            .padding(.horizontal, 12)
            .preferredColorScheme(.dark)

            if isPinningMode {
                ZStack {
                    Circle()
                        .fill(ShmandelColors.accent.opacity(0.28))
                        .frame(width: 46, height: 46)
                        .overlay(Circle().stroke(ShmandelColors.champagneRose, lineWidth: 2))
                    Circle()
                        .fill(ShmandelColors.satinPaper)
                        .frame(width: 12, height: 12)
                        .overlay(Circle().stroke(ShmandelColors.accent, lineWidth: 2))
                }
                .allowsHitTesting(false)
            }

            // Top overlay: Legend, Pin Toggle, + Spot, Search & Locate Me
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    LiquidGlassCard(cornerRadius: 999, tintAlpha: 0.90) {
                        HStack(spacing: 10) {
                            HStack(spacing: 5) {
                                Circle()
                                    .fill(ShmandelColors.accentGlow)
                                    .frame(width: 7, height: 7)
                                Text("\(litRelicCount) lit")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(ShmandelColors.onBackground)
                            }
                            HStack(spacing: 5) {
                                Circle()
                                    .fill(ShmandelColors.surfaceElevated)
                                    .frame(width: 7, height: 7)
                                    .overlay(Circle().stroke(ShmandelColors.champagneRose, lineWidth: 1.4))
                                Text("\(store.spots.count) spots")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(ShmandelColors.champagneRose)
                            }
                        }
                        .padding(.horizontal, 13)
                        .padding(.vertical, 9)
                    }

                    Spacer()

                    Button {
                        searchFocused = false
                        selectedSpot = nil
                        searchResults = []
                        returnToCreateAfterPin = false
                        isPinningMode.toggle()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "mappin")
                                .font(.system(size: 12, weight: .semibold))
                            Text(isPinningMode ? "Pinning" : "Pin")
                                .font(.system(size: 12.5, weight: .semibold))
                        }
                        .foregroundColor(isPinningMode ? ShmandelColors.onAccent : ShmandelColors.champagneRose)
                        .padding(.horizontal, 13)
                        .frame(minHeight: 40)
                        .background(isPinningMode ? ShmandelColors.accent : ShmandelColors.surface.opacity(0.92))
                        .clipShape(Capsule())
                        .overlay(
                            Capsule().stroke(
                                ShmandelColors.champagneRose.opacity(isPinningMode ? 0.8 : 0.35),
                                lineWidth: 0.9
                            )
                        )
                    }
                    .buttonStyle(ShmandelPressStyle())

                    Button {
                        searchFocused = false
                        selectedSpot = nil
                        searchResults = []
                        isPinningMode = false
                        returnToCreateAfterPin = false
                        if let pin = previewPin {
                            let cleanTitle = (pin.title == "Manual Pin" || pin.title == "Pinned coordinates") ? "" : pin.title
                            draft = CreateSpotDraft(
                                title: cleanTitle,
                                category: pin.categoryHint ?? "Cafe",
                                locationMode: .manualPin,
                                pinnedLat: pin.lat,
                                pinnedLng: pin.lng
                            )
                        } else {
                            draft = CreateSpotDraft(
                                locationMode: .manualPin,
                                pinnedLat: region.center.latitude,
                                pinnedLng: region.center.longitude
                            )
                        }
                        showCreateSpot = true
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "plus")
                            Text("Spot")
                        }
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundColor(ShmandelColors.onAccent)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 40)
                        .background(
                            Capsule().fill(
                                LinearGradient(
                                    colors: [ShmandelColors.accent, ShmandelColors.accentDeep],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                        )
                        .overlay(Capsule().stroke(ShmandelColors.champagneRose.opacity(0.45), lineWidth: 0.9))
                    }
                    .buttonStyle(ShmandelPressStyle())
                }

                HStack(spacing: 8) {
                    LiquidGlassCard(cornerRadius: 22, tintAlpha: 0.90) {
                        HStack(spacing: 6) {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(ShmandelColors.champagneRose)
                            TextField("Search place or Maps link", text: $searchQuery)
                                .focused($searchFocused)
                                .submitLabel(.search)
                                .onSubmit { Task { await runSearch() } }
                                .font(.system(size: 14))
                                .foregroundColor(ShmandelColors.onBackground)
                            if !searchQuery.isEmpty && !searching {
                                Button {
                                    searchQuery = ""
                                    searchResults = []
                                    searchMessage = nil
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.system(size: 15))
                                        .foregroundColor(ShmandelColors.onSurfaceMuted)
                                        .frame(width: 32, height: 32)
                                }
                            }
                            Button {
                                Task { await runSearch() }
                            } label: {
                                Group {
                                    if searching {
                                        ProgressView()
                                            .tint(ShmandelColors.onAccent)
                                            .scaleEffect(0.75)
                                    } else {
                                        Text("Go")
                                            .font(.system(size: 12, weight: .bold))
                                            .foregroundColor(ShmandelColors.onAccent)
                                    }
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(ShmandelColors.accent)
                                .clipShape(Capsule())
                            }
                            .disabled(searchQuery.trimmingCharacters(in: .whitespaces).isEmpty || searching)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                    }

                    Button {
                        Task { await locateMe() }
                    } label: {
                        LiquidGlassCard(cornerRadius: 22, tintAlpha: 0.90, highlighted: userLocation != nil) {
                            Group {
                                if locating {
                                    ProgressView()
                                        .tint(ShmandelColors.champagneRose)
                                } else {
                                    Image(systemName: "location.fill")
                                        .font(.system(size: 16, weight: .semibold))
                                        .foregroundColor(ShmandelColors.champagneRose)
                                }
                            }
                            .frame(width: 44, height: 44)
                        }
                    }
                    .disabled(locating)
                    .accessibilityLabel("Locate me")
                }

                if let searchMessage {
                    LiquidGlassCard(cornerRadius: 16, tintAlpha: 0.92) {
                        HStack(spacing: 8) {
                            Text(searchMessage)
                                .font(ShmandelTypography.caption)
                                .foregroundColor(ShmandelColors.onSurfaceMuted)
                            Spacer()
                            if !searchQuery.trimmingCharacters(in: .whitespaces).isEmpty {
                                Button("Google Maps") {
                                    if let url = PlaceSearchHelper.googleMapsSearchURL(query: searchQuery) {
                                        openURL(url)
                                    }
                                }
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(ShmandelColors.champagneRose)
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                    }
                }

                if !searchResults.isEmpty {
                    LiquidGlassCard(cornerRadius: 20, tintAlpha: 0.94) {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 0) {
                                ForEach(searchResults) { res in
                                    Button {
                                        selectPreview(res)
                                    } label: {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(res.title)
                                                .font(.system(size: 14, weight: .semibold))
                                                .foregroundColor(ShmandelColors.onBackground)
                                                .lineLimit(1)
                                            Text(res.subtitle)
                                                .font(ShmandelTypography.caption)
                                                .foregroundColor(ShmandelColors.onSurfaceMuted)
                                                .lineLimit(1)
                                        }
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 10)
                                    }
                                    Divider().background(ShmandelColors.champagneRose.opacity(0.14))
                                }

                                Button {
                                    if let url = PlaceSearchHelper.googleMapsSearchURL(query: searchQuery) {
                                        openURL(url)
                                    }
                                } label: {
                                    Text("Search in Google Maps")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundColor(ShmandelColors.champagneRose)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 10)
                                }
                            }
                        }
                        .frame(maxHeight: 220)
                    }
                }

                Spacer()
            }
            .padding(.horizontal, 22)
            .padding(.top, 12)

            VStack {
                Spacer()
                if isPinningMode {
                    pinningBottomCard
                } else if let pin = previewPin, selectedSpot == nil {
                    previewPinCard(pin)
                } else if let spot = selectedSpot {
                    selectedSpotCard(spot)
                }
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 102)
        }
        .onAppear {
            if !didSetInitialRegion {
                didSetInitialRegion = true
                if let first = pins.first {
                    region.center = first.coordinate
                }
            }
        }
        .sheet(isPresented: $showCreateSpot) {
            CreateSpotSheet(
                store: store,
                draft: $draft,
                onRequestMovePin: {
                    showCreateSpot = false
                    returnToCreateAfterPin = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                        isPinningMode = true
                    }
                },
                onCreated: { created in
                    previewPin = nil
                    withAnimation {
                        region = MKCoordinateRegion(
                            center: CLLocationCoordinate2D(latitude: created.lat, longitude: created.lng),
                            span: MKCoordinateSpan(latitudeDelta: 0.015, longitudeDelta: 0.015)
                        )
                    }
                }
            )
        }
    }

    @ViewBuilder
    private func pinView(for pin: MapPinItem) -> some View {
        switch pin.kind {
        case .userLocation:
            ZStack {
                Circle()
                    .fill(ShmandelColors.champagneRose.opacity(0.28))
                    .frame(width: 28, height: 28)
                Circle()
                    .fill(ShmandelColors.champagneRose)
                    .frame(width: 12, height: 12)
                    .overlay(Circle().stroke(ShmandelColors.onAccent, lineWidth: 2))
            }

        case .preview:
            VStack(spacing: 3) {
                Image(systemName: "mappin.and.ellipse")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(ShmandelColors.onAccent)
                    .padding(9)
                    .background(ShmandelColors.accentGlow)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(ShmandelColors.satinPaper, lineWidth: 1.8))
                Text(pin.title)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(ShmandelColors.onBackground)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(ShmandelColors.background.opacity(0.88))
                    .clipShape(Capsule())
            }

        case .relic(let relic):
            Button {
                onSelectRelic(relic)
            } label: {
                VStack(spacing: 3) {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(ShmandelColors.onAccent)
                        .padding(9)
                        .background(
                            Circle().fill(
                                LinearGradient(
                                    colors: [ShmandelColors.accent, ShmandelColors.accentDeep],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                        )
                        .overlay(Circle().stroke(ShmandelColors.champagneRose.opacity(0.75), lineWidth: 1.2))
                    Text(pin.title)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(ShmandelColors.onBackground)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(ShmandelColors.background.opacity(0.86))
                        .clipShape(Capsule())
                }
            }

        case .spot(let holder):
            Button {
                selectedSpot = holder.spot
            } label: {
                VStack(spacing: 3) {
                    Image(systemName: "mappin.circle.fill")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(ShmandelColors.champagneRose)
                        .padding(8)
                        .background(ShmandelColors.surface.opacity(0.94))
                        .clipShape(Circle())
                        .overlay(Circle().stroke(ShmandelColors.champagneRose.opacity(0.55), lineWidth: 1))
                    Text(pin.title)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(ShmandelColors.onBackground)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(ShmandelColors.background.opacity(0.86))
                        .clipShape(Capsule())
                }
            }
        }
    }

    private var pinningBottomCard: some View {
        LiquidGlassCard(tintAlpha: 0.94, highlighted: true) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Position your secret pin")
                    .font(ShmandelTypography.editorialHeader(16))
                    .foregroundColor(ShmandelColors.onBackground)
                Text(String(format: "%.5f, %.5f", region.center.latitude, region.center.longitude))
                    .font(ShmandelTypography.filmDate)
                    .foregroundColor(ShmandelColors.champagneRose)
                HStack(spacing: 8) {
                    GlassPillButton(title: "Cancel") {
                        isPinningMode = false
                        if returnToCreateAfterPin {
                            returnToCreateAfterPin = false
                            showCreateSpot = true
                        }
                    }
                    AccentPillButton(title: "Pin Here", icon: "mappin") {
                        isPinningMode = false
                        if returnToCreateAfterPin {
                            returnToCreateAfterPin = false
                            draft.locationMode = .manualPin
                            draft.pinnedLat = region.center.latitude
                            draft.pinnedLng = region.center.longitude
                        } else {
                            draft = CreateSpotDraft(
                                locationMode: .manualPin,
                                pinnedLat: region.center.latitude,
                                pinnedLng: region.center.longitude
                            )
                        }
                        previewPin = PlaceSearchResult(
                            title: draft.title.isEmpty ? "Manual Pin" : draft.title,
                            subtitle: String(format: "%.5f, %.5f", region.center.latitude, region.center.longitude),
                            lat: region.center.latitude,
                            lng: region.center.longitude
                        )
                        showCreateSpot = true
                    }
                }
            }
            .padding(16)
        }
    }

    private func previewPinCard(_ pin: PlaceSearchResult) -> some View {
        LiquidGlassCard(tintAlpha: 0.94, highlighted: true) {
            VStack(alignment: .leading, spacing: 8) {
                Text(pin.title)
                    .font(ShmandelTypography.editorialHeader(17))
                    .foregroundColor(ShmandelColors.onBackground)
                    .lineLimit(1)
                Text("\(pin.subtitle) · \(String(format: "%.5f, %.5f", pin.lat, pin.lng))")
                    .font(ShmandelTypography.caption)
                    .foregroundColor(ShmandelColors.onSurfaceMuted)
                    .lineLimit(2)
                HStack(spacing: 8) {
                    GlassPillButton(title: "Clear") {
                        previewPin = nil
                    }
                    GlassPillButton(title: "Maps", icon: "arrow.up.right") {
                        if let url = PlaceSearchHelper.googleMapsSearchURL(query: pin.title, lat: pin.lat, lng: pin.lng) {
                            openURL(url)
                        }
                    }
                    AccentPillButton(title: "Save Spot", icon: "plus") {
                        let cleanTitle = (pin.title == "Manual Pin" || pin.title == "Pinned coordinates") ? "" : pin.title
                        draft = CreateSpotDraft(
                            title: cleanTitle,
                            category: pin.categoryHint ?? "Cafe",
                            locationMode: .manualPin,
                            pinnedLat: pin.lat,
                            pinnedLng: pin.lng
                        )
                        showCreateSpot = true
                    }
                }
            }
            .padding(16)
        }
    }

    private func selectedSpotCard(_ spot: SpotDTO) -> some View {
        LiquidGlassCard(tintAlpha: 0.94, highlighted: true) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(spot.title)
                        .font(ShmandelTypography.editorialHeader(17))
                        .foregroundColor(ShmandelColors.onBackground)
                    Spacer()
                    ShmandelIconButton(
                        systemName: "xmark",
                        accessibilityLabel: "Close spot preview"
                    ) {
                        selectedSpot = nil
                    }
                }
                Text("\(spot.category) · \(spot.environment) · \(spot.vibe)")
                    .font(ShmandelTypography.caption)
                    .foregroundColor(ShmandelColors.onSurfaceMuted)
                AccentPillButton(title: "Add to Tonight", icon: "sparkles") {
                    selectedSpot = nil
                    onAddSpotToDraft(spot)
                }
            }
            .padding(16)
        }
    }

    private func selectPreview(_ res: PlaceSearchResult) {
        searchFocused = false
        selectedSpot = nil
        isPinningMode = false
        previewPin = res
        searchResults = []
        searchMessage = nil
        withAnimation {
            region = MKCoordinateRegion(
                center: CLLocationCoordinate2D(latitude: res.lat, longitude: res.lng),
                span: MKCoordinateSpan(latitudeDelta: 0.012, longitudeDelta: 0.012)
            )
        }
    }

    private func runSearch() async {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        searchFocused = false
        searching = true
        searchMessage = nil
        let results = await PlaceSearchHelper.searchPlaces(query: q, region: region)
        searching = false
        if results.isEmpty {
            searchResults = []
            searchMessage = "No places found. Try Google Maps or drop a manual pin."
        } else if results.count == 1 && (PlaceSearchHelper.isGoogleMapsInput(q) || PlaceSearchHelper.parseRawCoordinates(q) != nil) {
            selectPreview(results[0])
        } else {
            searchResults = results
        }
    }

    private func locateMe() async {
        locating = true
        searchMessage = nil
        defer { locating = false }
        if let coord = try? await store.location.requestOneShotLocation(timeoutSeconds: 4.0) {
            userLocation = coord
            withAnimation {
                region = MKCoordinateRegion(
                    center: coord,
                    span: MKCoordinateSpan(latitudeDelta: 0.015, longitudeDelta: 0.015)
                )
            }
        } else {
            searchMessage = "GPS unavailable. Enable location access in Settings."
        }
    }
}

private struct CreateSpotSheet: View {
    @ObservedObject var store: ShmandelStore
    @Binding var draft: CreateSpotDraft
    let onRequestMovePin: () -> Void
    let onCreated: (SpotDTO) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @State private var gpsCoord: CLLocationCoordinate2D?
    @State private var fetchingGps = false
    @State private var importingLink = false
    @State private var saving = false
    @State private var errorText: String?

    var body: some View {
        NavigationStack {
            ZStack {
                LiquidBackdrop()
                Form {
                    Section("New Secret Place") {
                        TextField("Title", text: $draft.title)
                        TextField("Category", text: $draft.category)
                        Picker("Environment", selection: $draft.environment) {
                            Text("Indoor").tag("INDOOR")
                            Text("Outdoor").tag("OUTDOOR")
                            Text("Hybrid").tag("HYBRID")
                        }
                        Stepper("Indulgence: \(String(repeating: "$", count: draft.budget))", value: $draft.budget, in: 1...4)
                        TextField("Vibe", text: $draft.vibe)
                    }
                    .listRowBackground(ShmandelColors.surface)

                    Section("Location") {
                        Picker("Location Source", selection: $draft.locationMode) {
                            ForEach(SpotLocationMode.allCases) { mode in
                                Text(mode.rawValue).tag(mode)
                            }
                        }
                        .pickerStyle(.segmented)
                        .onChange(of: draft.locationMode) { mode in
                            errorText = nil
                            if mode == .currentGps && gpsCoord == nil {
                                Task { await fetchGps() }
                            }
                        }

                        switch draft.locationMode {
                        case .manualPin:
                            HStack {
                                Text(String(format: "%.5f, %.5f", draft.pinnedLat, draft.pinnedLng))
                                    .font(ShmandelTypography.filmDate)
                                    .foregroundColor(ShmandelColors.onSurfaceMuted)
                                Spacer()
                                Button("Move Pin on Map") {
                                    onRequestMovePin()
                                }
                                .foregroundColor(ShmandelColors.champagneRose)
                            }

                        case .currentGps:
                            HStack {
                                if fetchingGps {
                                    Text("Getting current GPS...")
                                        .font(ShmandelTypography.caption)
                                        .foregroundColor(ShmandelColors.onSurfaceMuted)
                                } else if let gpsCoord {
                                    Text(String(format: "%.5f, %.5f", gpsCoord.latitude, gpsCoord.longitude))
                                        .font(ShmandelTypography.filmDate)
                                        .foregroundColor(ShmandelColors.onBackground)
                                } else {
                                    Text("GPS not fetched yet")
                                        .font(ShmandelTypography.caption)
                                        .foregroundColor(ShmandelColors.onSurfaceMuted)
                                }
                                Spacer()
                                Button(fetchingGps ? "..." : "Refresh GPS") {
                                    Task { await fetchGps() }
                                }
                                .disabled(fetchingGps)
                                .foregroundColor(ShmandelColors.champagneRose)
                            }

                        case .mapsLink:
                            TextField("Paste Google Maps link or lat, lng", text: $draft.mapsLinkText)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                            HStack {
                                Text(String(format: "Pin: %.5f, %.5f", draft.pinnedLat, draft.pinnedLng))
                                    .font(ShmandelTypography.filmDate)
                                    .foregroundColor(ShmandelColors.onSurfaceMuted)
                                Spacer()
                                Button("Open Maps") {
                                    if let url = PlaceSearchHelper.googleMapsSearchURL(
                                        query: draft.title.isEmpty ? nil : draft.title
                                    ) {
                                        openURL(url)
                                    }
                                }
                                .foregroundColor(ShmandelColors.onSurfaceMuted)
                                Button(importingLink ? "Importing..." : "Import") {
                                    Task { await importMapsLink() }
                                }
                                .disabled(draft.mapsLinkText.trimmingCharacters(in: .whitespaces).isEmpty || importingLink)
                                .foregroundColor(ShmandelColors.champagneRose)
                            }
                        }
                    }
                    .listRowBackground(ShmandelColors.surface)

                    if let errorText {
                        Text(errorText)
                            .foregroundColor(ShmandelColors.danger)
                            .listRowBackground(ShmandelColors.surface)
                    }
                }
                .scrollContentBackground(.hidden)
            }
            .navigationTitle("Add Secret Place")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                        .foregroundColor(ShmandelColors.onSurfaceMuted)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(saving ? "Saving..." : "Save") {
                        Task { await save() }
                    }
                    .disabled(draft.title.trimmingCharacters(in: .whitespaces).isEmpty || saving || fetchingGps || importingLink)
                    .foregroundColor(ShmandelColors.champagneRose)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func fetchGps() async {
        fetchingGps = true
        errorText = nil
        defer { fetchingGps = false }
        if let coord = try? await store.location.requestOneShotLocation(timeoutSeconds: 4.0) {
            gpsCoord = coord
        } else {
            errorText = "Unable to get current GPS location."
        }
    }

    private func importMapsLink() async {
        importingLink = true
        errorText = nil
        defer { importingLink = false }
        let region = MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: draft.pinnedLat, longitude: draft.pinnedLng),
            span: MKCoordinateSpan(latitudeDelta: 0.05, longitudeDelta: 0.05)
        )
        if let resolved = await PlaceSearchHelper.resolveGoogleMapsLink(draft.mapsLinkText, region: region) {
            draft.pinnedLat = resolved.lat
            draft.pinnedLng = resolved.lng
            if draft.title.trimmingCharacters(in: .whitespaces).isEmpty
                && resolved.title != "Google Maps Pin"
                && resolved.title != "Pinned coordinates" {
                draft.title = resolved.title
            }
            if let cat = resolved.categoryHint {
                draft.category = cat
            }
        } else {
            errorText = "Could not extract coordinates from that link."
        }
    }

    private func save() async {
        saving = true
        errorText = nil
        defer { saving = false }

        let targetCoord: CLLocationCoordinate2D?
        switch draft.locationMode {
        case .manualPin:
            targetCoord = CLLocationCoordinate2D(latitude: draft.pinnedLat, longitude: draft.pinnedLng)
        case .mapsLink:
            let trimmed = draft.mapsLinkText.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                let region = MKCoordinateRegion(
                    center: CLLocationCoordinate2D(latitude: draft.pinnedLat, longitude: draft.pinnedLng),
                    span: MKCoordinateSpan(latitudeDelta: 0.05, longitudeDelta: 0.05)
                )
                if let resolved = await PlaceSearchHelper.resolveGoogleMapsLink(trimmed, region: region) {
                    draft.pinnedLat = resolved.lat
                    draft.pinnedLng = resolved.lng
                }
            }
            targetCoord = CLLocationCoordinate2D(latitude: draft.pinnedLat, longitude: draft.pinnedLng)
        case .currentGps:
            if let gpsCoord {
                targetCoord = gpsCoord
            } else {
                targetCoord = try? await store.location.requestOneShotLocation(timeoutSeconds: 4.0)
            }
        }

        guard let targetCoord else {
            errorText = "Tap Refresh GPS or switch to Map Pin."
            return
        }

        do {
            let created = try await store.api.createSpot(CreateSpotRequest(
                title: draft.title.trimmingCharacters(in: .whitespacesAndNewlines),
                category: draft.category.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Cafe" : draft.category,
                environment: draft.environment,
                budget: draft.budget,
                vibe: draft.vibe.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Romantic" : draft.vibe,
                lat: targetCoord.latitude,
                lng: targetCoord.longitude
            ))
            await store.syncAll()
            onCreated(created)
            dismiss()
        } catch {
            errorText = error.localizedDescription
        }
    }
}
