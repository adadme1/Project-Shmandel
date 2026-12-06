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
    var vibe: String = "Cozy"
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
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
                    title: r.u1Caption ?? "Relic",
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
            .ignoresSafeArea(edges: .top)
            .preferredColorScheme(.light)

            if isPinningMode {
                SurveyorCrosshairReticle()
            }

            VStack(spacing: 10) {
                searchAndLocateRow
                hudActionRow

                if let searchMessage {
                    BauhausCard(fill: ShmandelColors.ochre, shadowOffset: 3) {
                        HStack(spacing: 8) {
                            Text(searchMessage)
                                .font(.system(.caption, design: .monospaced).weight(.semibold))
                                .foregroundColor(ShmandelColors.ink)
                            Spacer()
                            if !searchQuery.trimmingCharacters(in: .whitespaces).isEmpty {
                                Button("MAPS") {
                                    if let url = PlaceSearchHelper.googleMapsSearchURL(query: searchQuery) {
                                        openURL(url)
                                    }
                                }
                                .font(ShmandelTypography.monoLabel)
                                .foregroundColor(ShmandelColors.vermilion)
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                    }
                }

                if !searchResults.isEmpty {
                    searchResultsCard
                }

                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)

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
            .padding(.horizontal, 16)
            .padding(.bottom, 100)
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
                    withAnimation(reduceMotion ? nil : ShmandelMotion.crisp) {
                        region = MKCoordinateRegion(
                            center: CLLocationCoordinate2D(latitude: created.lat, longitude: created.lng),
                            span: MKCoordinateSpan(latitudeDelta: 0.015, longitudeDelta: 0.015)
                        )
                    }
                }
            )
        }
    }

    private var searchAndLocateRow: some View {
        HStack(spacing: 8) {
            BauhausCard(cornerRadius: ShmandelRadius.stamp, shadowOffset: 3) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(ShmandelColors.ink)
                        .accessibilityHidden(true)

                    TextField("Search place or Maps link", text: $searchQuery)
                        .focused($searchFocused)
                        .submitLabel(.search)
                        .onSubmit { Task { await runSearch() } }
                        .font(ShmandelTypography.body)
                        .foregroundColor(ShmandelColors.ink)

                    if !searchQuery.isEmpty && !searching {
                        Button {
                            searchQuery = ""
                            searchResults = []
                            searchMessage = nil
                        } label: {
                            Image(systemName: "xmark.square.fill")
                                .font(.system(size: 16))
                                .foregroundColor(ShmandelColors.inkMuted)
                                .frame(width: 32, height: 32)
                        }
                        .accessibilityLabel("Clear search")
                    }

                    Button {
                        Task { await runSearch() }
                    } label: {
                        Group {
                            if searching {
                                ProgressView()
                                    .tint(ShmandelColors.paperCard)
                                    .scaleEffect(0.75)
                            } else {
                                Text("GO")
                                    .font(ShmandelTypography.monoLabel)
                                    .foregroundColor(ShmandelColors.paperCard)
                            }
                        }
                        .padding(.horizontal, 10)
                        .frame(minHeight: 30)
                        .background(ShmandelColors.ink)
                    }
                    .disabled(searchQuery.trimmingCharacters(in: .whitespaces).isEmpty || searching)
                    .accessibilityLabel("Run place search")
                }
                .padding(.horizontal, 12)
                .frame(minHeight: ShmandelSpacing.minTouchTarget)
            }

            BauhausIconKeycap(
                systemName: locating ? "location.circle.fill" : "location.fill",
                accessibilityLabel: "Center atlas on my location",
                fillColor: ShmandelColors.cobalt,
                iconColor: ShmandelColors.onCobalt,
                disabled: locating
            ) {
                Task { await locateMe() }
            }
        }
    }

    private var hudActionRow: some View {
        HStack(spacing: 8) {
            BauhausCard(cornerRadius: ShmandelRadius.stamp, shadowOffset: 3) {
                HStack(spacing: 10) {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(ShmandelColors.vermilion)
                            .frame(width: 8, height: 8)
                            .overlay(Circle().stroke(ShmandelColors.ink, lineWidth: 1))
                            .accessibilityHidden(true)
                        Text("\(litRelicCount) LIT")
                            .font(ShmandelTypography.monoLabel)
                            .foregroundColor(ShmandelColors.ink)
                    }
                    HStack(spacing: 5) {
                        Rectangle()
                            .fill(ShmandelColors.cobalt)
                            .frame(width: 8, height: 8)
                            .overlay(Rectangle().stroke(ShmandelColors.ink, lineWidth: 1))
                            .accessibilityHidden(true)
                        Text("\(store.spots.count) SPOTS")
                            .font(ShmandelTypography.monoLabel)
                            .foregroundColor(ShmandelColors.ink)
                    }
                }
                .padding(.horizontal, 11)
                .frame(minHeight: 38)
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
                        .font(.system(size: 12, weight: .bold))
                        .accessibilityHidden(true)
                    Text(isPinningMode ? "PINNING" : "PIN")
                        .font(ShmandelTypography.monoLabel)
                }
                .foregroundColor(ShmandelColors.ink)
                .padding(.horizontal, 12)
                .frame(minHeight: ShmandelSpacing.minTouchTarget)
                .background(isPinningMode ? ShmandelColors.ochre : ShmandelColors.paperCard)
                .overlay(Rectangle().stroke(ShmandelColors.ink, lineWidth: 2))
                .background(
                    Rectangle()
                        .fill(ShmandelColors.ink)
                        .offset(x: 3, y: 3)
                )
            }
            .buttonStyle(BauhausPressStyle(pressOffset: 1.5))
            .accessibilityLabel(isPinningMode ? "Exit manual pinning mode" : "Drop manual pin")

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
                HStack(spacing: 4) {
                    Image(systemName: "plus")
                        .font(.system(size: 12, weight: .bold))
                        .accessibilityHidden(true)
                    Text("SPOT")
                        .font(ShmandelTypography.monoLabel)
                }
                .foregroundColor(ShmandelColors.onVermilion)
                .padding(.horizontal, 13)
                .frame(minHeight: ShmandelSpacing.minTouchTarget)
                .background(ShmandelColors.vermilion)
                .overlay(Rectangle().stroke(ShmandelColors.ink, lineWidth: 2))
                .background(
                    Rectangle()
                        .fill(ShmandelColors.ink)
                        .offset(x: 3, y: 3)
                )
            }
            .buttonStyle(BauhausPressStyle(pressOffset: 1.5))
            .accessibilityLabel("Add new spot")
        }
    }

    private var searchResultsCard: some View {
        BauhausCard(shadowOffset: 4) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(searchResults) { res in
                        Button {
                            selectPreview(res)
                        } label: {
                            HStack(spacing: 10) {
                                Rectangle()
                                    .fill(ShmandelColors.cobalt)
                                    .frame(width: 10, height: 10)
                                    .overlay(Rectangle().stroke(ShmandelColors.ink, lineWidth: 1))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(res.title)
                                        .font(ShmandelTypography.cardTitle)
                                        .foregroundColor(ShmandelColors.ink)
                                        .lineLimit(1)
                                    Text(res.subtitle)
                                        .font(.system(.caption, design: .default))
                                        .foregroundColor(ShmandelColors.inkMuted)
                                        .lineLimit(1)
                                }
                                Spacer()
                            }
                            .frame(maxWidth: .infinity, minHeight: ShmandelSpacing.minTouchTarget, alignment: .leading)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                        }
                        BauhausRule(thickness: 1)
                    }

                    Button {
                        if let url = PlaceSearchHelper.googleMapsSearchURL(query: searchQuery) {
                            openURL(url)
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.up.right.square")
                                .font(.system(size: 13, weight: .bold))
                                .accessibilityHidden(true)
                            Text("SEARCH IN GOOGLE MAPS")
                                .font(ShmandelTypography.monoLabel)
                        }
                        .foregroundColor(ShmandelColors.vermilion)
                        .frame(maxWidth: .infinity, minHeight: ShmandelSpacing.minTouchTarget, alignment: .leading)
                        .padding(.horizontal, 14)
                    }
                }
            }
            .frame(maxHeight: 240)
        }
    }

    @ViewBuilder
    private func pinView(for pin: MapPinItem) -> some View {
        switch pin.kind {
        case .userLocation:
            ZStack {
                Circle()
                    .fill(ShmandelColors.cobalt.opacity(0.26))
                    .frame(width: 28, height: 28)
                Circle()
                    .fill(ShmandelColors.cobalt)
                    .frame(width: 13, height: 13)
                    .overlay(Circle().stroke(ShmandelColors.paperCard, lineWidth: 2))
                    .overlay(Circle().stroke(ShmandelColors.ink, lineWidth: 1))
            }

        case .preview:
            VStack(spacing: 3) {
                ZStack {
                    Rectangle()
                        .fill(ShmandelColors.ochre)
                        .frame(width: 34, height: 34)
                        .overlay(Rectangle().stroke(ShmandelColors.ink, lineWidth: 2))
                        .background(Rectangle().fill(ShmandelColors.ink).offset(x: 2, y: 2))
                    Image(systemName: "scope")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(ShmandelColors.ink)
                }
                pinTag(pin.title)
            }

        case .relic(let relic):
            Button {
                onSelectRelic(relic)
            } label: {
                VStack(spacing: 3) {
                    ZStack {
                        Circle()
                            .fill(ShmandelColors.vermilion)
                            .frame(width: 34, height: 34)
                            .overlay(Circle().stroke(ShmandelColors.ink, lineWidth: 2))
                            .background(Circle().fill(ShmandelColors.ink).offset(x: 2, y: 2))
                        Image(systemName: "camera.aperture")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(ShmandelColors.onVermilion)
                    }
                    pinTag(pin.title)
                }
            }
            .accessibilityLabel("Relic: \(pin.title)")

        case .spot(let holder):
            let isSelected = selectedSpot?.id == holder.spot.id
            Button {
                withAnimation(reduceMotion ? nil : ShmandelMotion.mechanicalSnap) {
                    selectedSpot = holder.spot
                }
            } label: {
                VStack(spacing: 3) {
                    ZStack {
                        Rectangle()
                            .fill(isSelected ? ShmandelColors.ochre : ShmandelColors.cobalt)
                            .frame(width: isSelected ? 36 : 30, height: isSelected ? 36 : 30)
                            .overlay(Rectangle().stroke(ShmandelColors.ink, lineWidth: 2))
                            .background(Rectangle().fill(ShmandelColors.ink).offset(x: 2, y: 2))
                        Image(systemName: "mappin")
                            .font(.system(size: isSelected ? 16 : 13, weight: .bold))
                            .foregroundColor(isSelected ? ShmandelColors.ink : ShmandelColors.onCobalt)
                    }
                    pinTag(pin.title)
                }
            }
            .accessibilityLabel("Spot: \(pin.title)")
        }
    }

    private func pinTag(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .bold, design: .monospaced))
            .foregroundColor(ShmandelColors.ink)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(ShmandelColors.paperCard)
            .overlay(Rectangle().stroke(ShmandelColors.ink, lineWidth: 1.5))
    }

    private var pinningBottomCard: some View {
        BauhausCard(fill: ShmandelColors.ochre) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    BauhausStampBadge(text: "SURVEYOR RETICLE", icon: "scope", foreground: ShmandelColors.paperCard, background: ShmandelColors.ink)
                    Spacer()
                    Text(String(format: "%.5f, %.5f", region.center.latitude, region.center.longitude))
                        .font(ShmandelTypography.monoLabel)
                        .foregroundColor(ShmandelColors.ink)
                }

                Text("Align center reticle over desired spot.")
                    .font(ShmandelTypography.body)
                    .foregroundColor(ShmandelColors.ink)

                HStack(spacing: 10) {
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
        BauhausCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    BauhausStampBadge(text: "PREVIEW PIN", icon: "scope", foreground: ShmandelColors.onOchre, background: ShmandelColors.ochre)
                    Spacer()
                    BauhausIconKeycap(systemName: "xmark", accessibilityLabel: "Clear preview pin") {
                        previewPin = nil
                    }
                }

                Text(pin.title)
                    .font(ShmandelTypography.headline)
                    .foregroundColor(ShmandelColors.ink)
                    .lineLimit(1)

                Text("\(pin.subtitle) · \(String(format: "%.5f, %.5f", pin.lat, pin.lng))")
                    .font(ShmandelTypography.monoLabel)
                    .foregroundColor(ShmandelColors.inkMuted)
                    .lineLimit(2)

                HStack(spacing: 8) {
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
        BauhausCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        BauhausStampBadge(text: spot.category, background: ShmandelColors.cobalt)
                        Text(spot.title)
                            .font(ShmandelTypography.headline)
                            .foregroundColor(ShmandelColors.ink)
                    }
                    Spacer()
                    BauhausIconKeycap(systemName: "xmark", accessibilityLabel: "Close spot card") {
                        selectedSpot = nil
                    }
                }

                Text("\(spot.environment) · \(spot.vibe) · \(String(repeating: "$", count: max(1, min(4, spot.budget))))")
                    .font(ShmandelTypography.monoLabel)
                    .foregroundColor(ShmandelColors.inkMuted)

                AccentPillButton(title: "Add to Draft", icon: "diamond.fill") {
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
        withAnimation(reduceMotion ? nil : ShmandelMotion.crisp) {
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
            searchMessage = "NO PLACES FOUND // TRY GOOGLE MAPS OR MANUAL PIN"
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
            withAnimation(reduceMotion ? nil : ShmandelMotion.crisp) {
                region = MKCoordinateRegion(
                    center: coord,
                    span: MKCoordinateSpan(latitudeDelta: 0.015, longitudeDelta: 0.015)
                )
            }
        } else {
            searchMessage = "GPS UNAVAILABLE // ENABLE LOCATION IN SETTINGS"
        }
    }
}

private struct SurveyorCrosshairReticle: View {
    var body: some View {
        ZStack {
            Rectangle()
                .fill(ShmandelColors.ink.opacity(0.6))
                .frame(width: 64, height: 1.5)
            Rectangle()
                .fill(ShmandelColors.ink.opacity(0.6))
                .frame(width: 1.5, height: 64)
            Circle()
                .fill(ShmandelColors.vermilion)
                .frame(width: 14, height: 14)
                .overlay(Circle().stroke(ShmandelColors.ink, lineWidth: 2))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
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

    private let categorySuggestions = ["Cafe", "Restaurant", "Bar", "Park", "Culture", "Stay"]

    var body: some View {
        NavigationStack {
            ZStack {
                BauhausPaperBackdrop()

                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        spotDetailsCard
                        locationSourceCard

                        if let errorText {
                            BauhausCard(fill: ShmandelColors.ochre) {
                                HStack(spacing: 8) {
                                    BauhausStampBadge(text: "ERR", background: ShmandelColors.vermilion)
                                    Text(errorText)
                                        .font(.system(.footnote, design: .monospaced))
                                        .foregroundColor(ShmandelColors.ink)
                                    Spacer()
                                }
                                .padding(12)
                            }
                        }

                        AccentPillButton(
                            title: saving ? "Saving Spot..." : "Save Spot",
                            icon: "checkmark.square.fill",
                            disabled: draft.title.trimmingCharacters(in: .whitespaces).isEmpty || saving || fetchingGps || importingLink
                        ) {
                            Task { await save() }
                        }
                    }
                    .padding(16)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .navigationTitle("REGISTER SPOT")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("CANCEL") { dismiss() }
                        .font(ShmandelTypography.monoLabel)
                        .foregroundColor(ShmandelColors.inkMuted)
                }
            }
        }
        .preferredColorScheme(.light)
    }

    private var spotDetailsCard: some View {
        BauhausCard {
            VStack(alignment: .leading, spacing: 14) {
                BauhausStampBadge(text: "01 // SPOT DETAILS", icon: "mappin", background: ShmandelColors.ink)

                labeledField(title: "TITLE", placeholder: "e.g. Candlelight Bistro", text: $draft.title)

                VStack(alignment: .leading, spacing: 8) {
                    Text("CATEGORY")
                        .font(ShmandelTypography.monoLabel)
                        .foregroundColor(ShmandelColors.inkMuted)
                    TextField("Category", text: $draft.category)
                        .foregroundColor(ShmandelColors.ink)
                        .padding(12)
                        .frame(minHeight: ShmandelSpacing.minTouchTarget)
                        .background(ShmandelColors.paper)
                        .overlay(Rectangle().stroke(ShmandelColors.ink, lineWidth: 2))

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(categorySuggestions, id: \.self) { cat in
                                let selected = draft.category.caseInsensitiveCompare(cat) == .orderedSame
                                Button {
                                    draft.category = cat
                                } label: {
                                    Text(cat.uppercased())
                                        .font(ShmandelTypography.monoLabel)
                                        .foregroundColor(selected ? ShmandelColors.onCobalt : ShmandelColors.ink)
                                        .padding(.horizontal, 10)
                                        .frame(minHeight: 34)
                                        .background(selected ? ShmandelColors.cobalt : ShmandelColors.paper)
                                        .overlay(Rectangle().stroke(ShmandelColors.ink, lineWidth: 1.5))
                                }
                                .buttonStyle(BauhausPressStyle(pressOffset: 1.5))
                            }
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("ENVIRONMENT")
                        .font(ShmandelTypography.monoLabel)
                        .foregroundColor(ShmandelColors.inkMuted)
                    HStack(spacing: 6) {
                        spotEnvKeycap("INDOOR", label: "INDOOR")
                        spotEnvKeycap("OUTDOOR", label: "OUTDOOR")
                        spotEnvKeycap("HYBRID", label: "HYBRID")
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("BUDGET")
                        .font(ShmandelTypography.monoLabel)
                        .foregroundColor(ShmandelColors.inkMuted)
                    HStack(spacing: 6) {
                        ForEach(1...4, id: \.self) { tier in
                            let selected = draft.budget == tier
                            Button {
                                draft.budget = tier
                            } label: {
                                Text(String(repeating: "$", count: tier))
                                    .font(ShmandelTypography.keycap)
                                    .foregroundColor(selected ? ShmandelColors.onOchre : ShmandelColors.ink)
                                    .frame(maxWidth: .infinity, minHeight: ShmandelSpacing.minTouchTarget)
                                    .background(selected ? ShmandelColors.ochre : ShmandelColors.paper)
                                    .overlay(Rectangle().stroke(ShmandelColors.ink, lineWidth: 2))
                            }
                            .buttonStyle(BauhausPressStyle(pressOffset: 1.5))
                        }
                    }
                }

                labeledField(title: "VIBE", placeholder: "e.g. Cozy, Moody", text: $draft.vibe)
            }
            .padding(16)
        }
    }

    private var locationSourceCard: some View {
        BauhausCard {
            VStack(alignment: .leading, spacing: 14) {
                BauhausStampBadge(text: "02 // COORDINATES", icon: "location.fill", background: ShmandelColors.cobalt)

                HStack(spacing: 6) {
                    ForEach(SpotLocationMode.allCases) { mode in
                        let selected = draft.locationMode == mode
                        Button {
                            draft.locationMode = mode
                            errorText = nil
                            if mode == .currentGps && gpsCoord == nil {
                                Task { await fetchGps() }
                            }
                        } label: {
                            Text(mode.rawValue.uppercased())
                                .font(ShmandelTypography.monoLabel)
                                .foregroundColor(selected ? ShmandelColors.paperCard : ShmandelColors.ink)
                                .frame(maxWidth: .infinity, minHeight: ShmandelSpacing.minTouchTarget)
                                .background(selected ? ShmandelColors.ink : ShmandelColors.paper)
                                .overlay(Rectangle().stroke(ShmandelColors.ink, lineWidth: 2))
                        }
                        .buttonStyle(BauhausPressStyle(pressOffset: 1.5))
                    }
                }

                switch draft.locationMode {
                case .manualPin:
                    HStack {
                        Text(String(format: "%.5f, %.5f", draft.pinnedLat, draft.pinnedLng))
                            .font(ShmandelTypography.monoLabel)
                            .foregroundColor(ShmandelColors.inkMuted)
                        Spacer()
                        GlassPillButton(title: "Move Pin", icon: "mappin") {
                            onRequestMovePin()
                        }
                    }

                case .currentGps:
                    HStack {
                        if fetchingGps {
                            Text("GETTING GPS...")
                                .font(ShmandelTypography.monoLabel)
                                .foregroundColor(ShmandelColors.inkMuted)
                        } else if let gpsCoord {
                            Text(String(format: "%.5f, %.5f", gpsCoord.latitude, gpsCoord.longitude))
                                .font(ShmandelTypography.monoLabel)
                                .foregroundColor(ShmandelColors.ink)
                        } else {
                            Text("GPS NOT FETCHED")
                                .font(ShmandelTypography.monoLabel)
                                .foregroundColor(ShmandelColors.inkMuted)
                        }
                        Spacer()
                        GlassPillButton(title: fetchingGps ? "..." : "Refresh", icon: "location.fill", disabled: fetchingGps) {
                            Task { await fetchGps() }
                        }
                    }

                case .mapsLink:
                    TextField("Paste Google Maps link or lat, lng", text: $draft.mapsLinkText)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .foregroundColor(ShmandelColors.ink)
                        .padding(12)
                        .frame(minHeight: ShmandelSpacing.minTouchTarget)
                        .background(ShmandelColors.paper)
                        .overlay(Rectangle().stroke(ShmandelColors.ink, lineWidth: 2))

                    HStack(spacing: 8) {
                        Text(String(format: "%.5f, %.5f", draft.pinnedLat, draft.pinnedLng))
                            .font(.system(.caption2, design: .monospaced))
                            .foregroundColor(ShmandelColors.inkMuted)
                        Spacer()
                        GlassPillButton(title: "Maps", icon: "arrow.up.right") {
                            if let url = PlaceSearchHelper.googleMapsSearchURL(
                                query: draft.title.isEmpty ? nil : draft.title
                            ) {
                                openURL(url)
                            }
                        }
                        GlassPillButton(
                            title: importingLink ? "..." : "Import",
                            icon: "square.and.arrow.down",
                            disabled: draft.mapsLinkText.trimmingCharacters(in: .whitespaces).isEmpty || importingLink
                        ) {
                            Task { await importMapsLink() }
                        }
                    }
                }
            }
            .padding(16)
        }
    }

    private func labeledField(title: String, placeholder: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(ShmandelTypography.monoLabel)
                .foregroundColor(ShmandelColors.inkMuted)
            TextField(placeholder, text: text)
                .foregroundColor(ShmandelColors.ink)
                .padding(12)
                .frame(minHeight: ShmandelSpacing.minTouchTarget)
                .background(ShmandelColors.paper)
                .overlay(Rectangle().stroke(ShmandelColors.ink, lineWidth: 2))
        }
    }

    private func spotEnvKeycap(_ value: String, label: String) -> some View {
        let selected = draft.environment == value
        return Button {
            draft.environment = value
        } label: {
            Text(label)
                .font(ShmandelTypography.monoLabel)
                .foregroundColor(selected ? ShmandelColors.paperCard : ShmandelColors.ink)
                .frame(maxWidth: .infinity, minHeight: ShmandelSpacing.minTouchTarget)
                .background(selected ? ShmandelColors.ink : ShmandelColors.paper)
                .overlay(Rectangle().stroke(ShmandelColors.ink, lineWidth: 2))
        }
        .buttonStyle(BauhausPressStyle(pressOffset: 1.5))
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
            errorText = "Tap Refresh or switch to Map Pin."
            return
        }

        do {
            let created = try await store.api.createSpot(CreateSpotRequest(
                title: draft.title.trimmingCharacters(in: .whitespacesAndNewlines),
                category: draft.category.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Cafe" : draft.category,
                environment: draft.environment,
                budget: draft.budget,
                vibe: draft.vibe.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Cozy" : draft.vibe,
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
