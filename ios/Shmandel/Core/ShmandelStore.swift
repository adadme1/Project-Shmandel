import CoreLocation
import Foundation
import SwiftUI
import WidgetKit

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
            ShmandelShared.saveCredentials(baseURL: baseURL, token: authToken)
            api.baseURL = baseURL
            WidgetCenter.shared.reloadAllTimelines()
        }
    }
    @Published var authToken: String {
        didSet {
            ShmandelShared.saveCredentials(baseURL: baseURL, token: authToken)
            api.token = authToken
            WidgetCenter.shared.reloadAllTimelines()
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
        let creds = ShmandelShared.loadCredentials()
        self.baseURL = creds.baseURL
        self.authToken = creds.token
        ShmandelShared.saveCredentials(baseURL: creds.baseURL, token: creds.token)
        self.api = ApiClient(baseURL: creds.baseURL, token: creds.token)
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
            let relicsVal = try await relicsReq
            self.relics = relicsVal
            self.activeQuest = try await questReq
            self.activeDraft = try await draftReq
            ShmandelShared.lastSyncError = nil
            ShmandelShared.seedInitialSeenRelicsIfNeeded(relicsVal)
            saveCache()
            await syncWidgetSnapshot()
            await NotificationManager.shared.processUpdate(
                me: me,
                relics: relics,
                activeQuest: activeQuest,
                activeDraft: activeDraft
            )
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func syncSilently() async {
        do {
            async let meReq = api.me()
            async let spotsReq = api.getSpots()
            async let relicsReq = api.getRelics()
            async let questReq = api.getActiveQuest()
            async let draftReq = api.getActiveDraft()

            let meVal = try await meReq
            let spotsVal = try await spotsReq
            let relicsVal = try await relicsReq
            let questVal = try await questReq
            let draftVal = try await draftReq

            self.me = meVal
            self.spots = spotsVal
            self.relics = relicsVal
            self.activeQuest = questVal
            self.activeDraft = draftVal
            ShmandelShared.lastSyncError = nil
            ShmandelShared.seedInitialSeenRelicsIfNeeded(relicsVal)
            saveCache()
            await syncWidgetSnapshot()
            await NotificationManager.shared.processUpdate(
                me: meVal,
                relics: relicsVal,
                activeQuest: questVal,
                activeDraft: draftVal
            )
        } catch {
            // Silent foreground poll ignores transient errors
        }
    }

    func syncActiveQuest() async {
        if let quest = try? await api.getActiveQuest() {
            self.activeQuest = quest
            saveCache()
            await syncWidgetSnapshot()
            await NotificationManager.shared.processUpdate(
                me: me,
                relics: relics,
                activeQuest: activeQuest,
                activeDraft: activeDraft
            )
        }
    }

    func syncWidgetSnapshot() async {
        let snapshot = WidgetSnapshot.build(
            me: me,
            relics: relics,
            activeQuest: activeQuest,
            activeDraft: activeDraft
        )
        WidgetSnapshotStore.saveSnapshot(snapshot)
        let priorityRelicId = snapshot.selectedRelic(index: ShmandelShared.pulseRelicIndex)?.id
            ?? snapshot.recentRelics.first?.id
        await WidgetSnapshotStore.syncRelicThumbs(
            relics: snapshot.recentRelics,
            priorityRelicId: priorityRelicId,
            api: api
        )
        WidgetCenter.shared.reloadAllTimelines()
    }

    static func performBackgroundRefresh() async -> Bool {
        await WidgetSyncRunner.syncFromBackend()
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

@MainActor
enum RelicImageCache {
    private static let images: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 40
        return cache
    }()
    private static var ratios: [String: CGFloat] = [:]

    static func clampedRatio(for image: UIImage) -> CGFloat {
        let w = image.size.width
        let h = image.size.height
        guard w > 0, h > 0 else { return 0.85 }
        return max(0.38, min(2.60, w / h))
    }

    static func image(for filename: String) -> UIImage? {
        images.object(forKey: filename as NSString)
    }

    @discardableResult
    static func store(_ image: UIImage, for filename: String) -> CGFloat {
        let ratio = clampedRatio(for: image)
        if !filename.isEmpty {
            images.setObject(image, forKey: filename as NSString)
            ratios[filename] = ratio
        }
        return ratio
    }

    static func aspectRatio(for filename: String?) -> CGFloat? {
        guard let filename, !filename.isEmpty else { return nil }
        return ratios[filename]
    }

    static func storeAspectRatio(_ ratio: CGFloat, for filename: String?) {
        guard let filename, !filename.isEmpty, ratio.isFinite, ratio > 0 else { return }
        ratios[filename] = max(0.38, min(2.60, ratio))
    }
}

struct AuthenticatedImage: View {
    let filename: String?
    let api: ApiClient
    var onAspectRatio: ((CGFloat) -> Void)? = nil
    @State private var uiImage: UIImage?
    @State private var loaded = false

    var body: some View {
        ZStack {
            ShmandelColors.surfaceVariant
            if let uiImage {
                GeometryReader { geo in
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                }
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
            guard let filename, !filename.isEmpty else {
                uiImage = nil
                loaded = true
                return
            }
            if let cached = RelicImageCache.image(for: filename) {
                uiImage = cached
                loaded = true
                onAspectRatio?(RelicImageCache.aspectRatio(for: filename) ?? RelicImageCache.clampedRatio(for: cached))
                return
            }
            uiImage = nil
            loaded = false
            if let fetched = await api.loadImage(filename: filename) {
                let ratio = RelicImageCache.store(fetched, for: filename)
                uiImage = fetched
                loaded = true
                onAspectRatio?(ratio)
            } else {
                uiImage = nil
                loaded = true
            }
        }
    }
}
