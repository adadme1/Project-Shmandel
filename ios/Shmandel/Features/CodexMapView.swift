import MapKit
import SwiftUI

private struct MapPinItem: Identifiable {
    let id: String
    let coordinate: CLLocationCoordinate2D
    let isRelic: Bool
    let title: String
    let relic: RelicDTO?
    let spot: SpotDTO?
}

struct CodexMapView: View {
    @ObservedObject var store: ShmandelStore
    let onSelectRelic: (RelicDTO) -> Void
    let onAddSpotToDraft: (SpotDTO) -> Void

    @State private var region = MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 37.7749, longitude: -122.4194),
        span: MKCoordinateSpan(latitudeDelta: 0.08, longitudeDelta: 0.08)
    )
    @State private var selectedSpot: SpotDTO?
    @State private var showCreateSpot = false

    private var pins: [MapPinItem] {
        var result: [MapPinItem] = []
        for s in store.spots {
            result.append(MapPinItem(
                id: "spot-\(s.id)",
                coordinate: CLLocationCoordinate2D(latitude: s.lat, longitude: s.lng),
                isRelic: false,
                title: s.title,
                relic: nil,
                spot: s
            ))
        }
        for r in store.relics where r.status == "CRYSTALLIZED" {
            if let lat = r.lat, let lng = r.lng {
                result.append(MapPinItem(
                    id: "relic-\(r.id)",
                    coordinate: CLLocationCoordinate2D(latitude: lat, longitude: lng),
                    isRelic: true,
                    title: r.u1Caption ?? "Relic",
                    relic: r,
                    spot: nil
                ))
            }
        }
        return result
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Map(coordinateRegion: $region, annotationItems: pins) { pin in
                MapAnnotation(coordinate: pin.coordinate) {
                    Button {
                        if let relic = pin.relic {
                            onSelectRelic(relic)
                        } else if let spot = pin.spot {
                            selectedSpot = spot
                        }
                    } label: {
                        VStack(spacing: 2) {
                            Image(systemName: pin.isRelic ? "sparkles" : "mappin.circle.fill")
                                .font(.system(size: pin.isRelic ? 18 : 16, weight: .bold))
                                .foregroundColor(pin.isRelic ? ShmandelColors.onAccent : ShmandelColors.onSurfaceMuted)
                                .padding(8)
                                .background(pin.isRelic ? ShmandelColors.accent : ShmandelColors.surface.opacity(0.92))
                                .clipShape(Circle())
                                .overlay(Circle().stroke(Color.white.opacity(0.35), lineWidth: 1))
                            Text(pin.title)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundColor(ShmandelColors.onBackground)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(ShmandelColors.background.opacity(0.8))
                                .clipShape(Capsule())
                        }
                    }
                }
            }
            .ignoresSafeArea(edges: .top)
            .preferredColorScheme(.dark)

            Button {
                showCreateSpot = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "plus")
                    Text("Spot")
                }
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(ShmandelColors.onAccent)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(ShmandelColors.accent)
                .clipShape(Capsule())
            }
            .padding(16)

            if let spot = selectedSpot {
                VStack {
                    Spacer()
                    LiquidGlassCard(highlighted: true) {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text(spot.title)
                                    .font(.system(size: 17, weight: .bold))
                                    .foregroundColor(ShmandelColors.onBackground)
                                Spacer()
                                Button { selectedSpot = nil } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundColor(ShmandelColors.onSurfaceMuted)
                                }
                            }
                            Text("\(spot.category) • \(spot.environment) • \(spot.vibe)")
                                .font(.system(size: 13))
                                .foregroundColor(ShmandelColors.onSurfaceMuted)
                            AccentPillButton(title: "Add to Draft", icon: "wand.and.stars") {
                                selectedSpot = nil
                                onAddSpotToDraft(spot)
                            }
                        }
                        .padding(16)
                    }
                    .padding(.horizontal, 18)
                    .padding(.bottom, 96)
                }
            }
        }
        .onAppear {
            if let first = pins.first {
                region.center = first.coordinate
            }
        }
        .sheet(isPresented: $showCreateSpot) {
            CreateSpotSheet(store: store, defaultCenter: region.center)
        }
    }
}

private struct CreateSpotSheet: View {
    @ObservedObject var store: ShmandelStore
    let defaultCenter: CLLocationCoordinate2D
    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var category = "Cafe"
    @State private var environment = "INDOOR"
    @State private var budget = 2
    @State private var vibe = "Cozy"
    @State private var saving = false
    @State private var errorText: String?

    var body: some View {
        NavigationStack {
            ZStack {
                LiquidBackdrop()
                Form {
                    Section("New Spot") {
                        TextField("Title", text: $title)
                        TextField("Category", text: $category)
                        Picker("Environment", selection: $environment) {
                            Text("Indoor").tag("INDOOR")
                            Text("Outdoor").tag("OUTDOOR")
                            Text("Hybrid").tag("HYBRID")
                        }
                        Stepper("Budget: \(String(repeating: "$", count: budget))", value: $budget, in: 1...4)
                        TextField("Vibe", text: $vibe)
                    }
                    .listRowBackground(ShmandelColors.surface)

                    if let errorText {
                        Text(errorText).foregroundColor(.red)
                    }
                }
                .scrollContentBackground(.hidden)
            }
            .navigationTitle("Add Spot")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(saving ? "Saving..." : "Save") {
                        Task { await save() }
                    }
                    .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty || saving)
                    .foregroundColor(ShmandelColors.accent)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func save() async {
        saving = true
        defer { saving = false }
        let coord = (try? await store.location.requestOneShotLocation()) ?? defaultCenter
        do {
            _ = try await store.api.createSpot(CreateSpotRequest(
                title: title,
                category: category,
                environment: environment,
                budget: budget,
                vibe: vibe,
                lat: coord.latitude,
                lng: coord.longitude
            ))
            await store.syncAll()
            dismiss()
        } catch {
            errorText = error.localizedDescription
        }
    }
}
