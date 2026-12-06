import CoreLocation
import Foundation
import SwiftUI

final class LocationHelper: NSObject, ObservableObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var continuation: CheckedContinuation<CLLocationCoordinate2D, Error>?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    func requestOneShotLocation(timeoutSeconds: Double = 2.5) async throws -> CLLocationCoordinate2D {
        if let cached = manager.location, abs(cached.timestamp.timeIntervalSinceNow) < 60 {
            return cached.coordinate
        }
        if manager.authorizationStatus == .notDetermined {
            manager.requestWhenInUseAuthorization()
        }
        return try await withThrowingTaskGroup(of: CLLocationCoordinate2D.self) { group in
            group.addTask { @MainActor in
                try await withCheckedThrowingContinuation { cont in
                    self.continuation = cont
                    self.manager.requestLocation()
                }
            }
            group.addTask {
                try await Task.sleep(nanoseconds: UInt64(timeoutSeconds * 1_000_000_000))
                throw URLError(.timedOut)
            }
            let result = try await group.next()!
            group.cancelAll()
            self.continuation = nil
            return result
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        if let coord = locations.last?.coordinate {
            continuation?.resume(returning: coord)
            continuation = nil
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        continuation?.resume(throwing: error)
        continuation = nil
    }
}

private struct OfflineCache: Codable {
    var me: MeDTO?
    var spots: [SpotDTO] = []
    var relics: [RelicDTO] = []
    var activeQuest: QuestDTO?
}

@MainActor
final class ShmandelStore: ObservableObject {
    @Published var baseURL: String {
        didSet {
            UserDefaults.standard.set(baseURL, forKey: "shmandel_base_url")
            api.baseURL = baseURL
        }
    }
    @Published var authToken: String {
        didSet {
            UserDefaults.standard.set(authToken, forKey: "shmandel_auth_token")
            api.token = authToken
        }
    }

    @Published var me: MeDTO?
    @Published var spots: [SpotDTO] = []
    @Published var relics: [RelicDTO] = []
    @Published var activeQuest: QuestDTO?
    @Published var activeDraft: DraftDTO?

    @Published var syncing = false
    @Published var errorMessage: String?

    let api: ApiClient
    let location = LocationHelper()

    private var cacheURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("shmandel_cache.json")
    }

    init() {
        let defaultURL = "https://app.yassuo.uk"
        let rawSaved = UserDefaults.standard.string(forKey: "shmandel_base_url")
        let savedURL = (rawSaved == nil || rawSaved == "http://192.168.1.100:8088") ? defaultURL : rawSaved!
        let savedToken = UserDefaults.standard.string(forKey: "shmandel_auth_token") ?? "dev-token-u1"
        self.baseURL = savedURL
        self.authToken = savedToken
        self.api = ApiClient(baseURL: savedURL, token: savedToken)
        loadCache()
    }

    private func loadCache() {
        guard let data = try? Data(contentsOf: cacheURL),
              let cache = try? JSONDecoder().decode(OfflineCache.self, from: data) else { return }
        self.me = cache.me
        self.spots = cache.spots
        self.relics = cache.relics
        self.activeQuest = cache.activeQuest
    }

    private func saveCache() {
        let cache = OfflineCache(me: me, spots: spots, relics: relics, activeQuest: activeQuest)
        if let data = try? JSONEncoder().encode(cache) {
            try? data.write(to: cacheURL, options: .atomic)
        }
    }

    func syncAll() async {
        syncing = true
        errorMessage = nil
        defer { syncing = false }

        do {
            async let meReq = api.me()
            async let spotsReq = api.getSpots()
            async let relicsReq = api.getRelics()
            async let questReq = api.getActiveQuest()
            async let draftReq = api.getActiveDraft()

            self.me = try await meReq
            self.spots = try await spotsReq
            self.relics = try await relicsReq
            self.activeQuest = try await questReq
            self.activeDraft = try await draftReq
            saveCache()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func syncActiveQuest() async {
        if let quest = try? await api.getActiveQuest() {
            self.activeQuest = quest
            saveCache()
        }
    }

    func testConnection() async -> String {
        do {
            let user = try await api.me()
            self.me = user
            saveCache()
            return "Connected as \(user.name) (\(user.id))"
        } catch {
            return "Failed: \(error.localizedDescription)"
        }
    }
}

struct AuthenticatedImage: View {
    let filename: String?
    let api: ApiClient
    @State private var uiImage: UIImage?
    @State private var loaded = false

    var body: some View {
        ZStack {
            ShmandelColors.surfaceVariant
            if let uiImage {
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFill()
            } else if !loaded {
                ProgressView()
                    .tint(ShmandelColors.accent)
            } else {
                Image(systemName: "photo")
                    .foregroundColor(ShmandelColors.onSurfaceMuted)
            }
        }
        .clipped()
        .task(id: filename) {
            loaded = false
            uiImage = await api.loadImage(filename: filename)
            loaded = true
        }
    }
}
