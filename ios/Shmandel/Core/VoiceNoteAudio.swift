import AVFoundation
import Foundation
import SwiftUI

let maxVoiceNoteMs = 60_000

func formatVoiceDuration(_ ms: Int) -> String {
    let totalSec = max(0, (ms + 500) / 1000)
    let m = totalSec / 60
    let s = totalSec % 60
    return String(format: "%d:%02d", m, s)
}

@MainActor
final class VoiceNoteRecorder: NSObject, ObservableObject, AVAudioRecorderDelegate {
    @Published private(set) var isRecording = false
    @Published private(set) var elapsedMs = 0
    @Published private(set) var recordedURL: URL?
    @Published private(set) var recordedDurationMs = 0
    @Published private(set) var errorMessage: String?

    private var recorder: AVAudioRecorder?
    private var startDate: Date?
    private var timerTask: Task<Void, Never>?

    func start() {
        guard !isRecording else { return }
        VoiceNotePlayer.shared.stop()
        errorMessage = nil

        let session = AVAudioSession.sharedInstance()
        session.requestRecordPermission { [weak self] granted in
            Task { @MainActor in
                guard let self else { return }
                if !granted {
                    self.errorMessage = "Microphone access is disabled in iOS Settings."
                    return
                }
                self.beginRecording()
            }
        }
    }

    private func beginRecording() {
        clearFilesOnly()
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
            try session.setActive(true)
        } catch {
            errorMessage = error.localizedDescription
            return
        }

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("shmandel_voice_\(UUID().uuidString).m4a")
        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: 44_100,
            AVNumberOfChannelsKey: 1,
            AVEncoderAudioQualityKey: AVAudioQuality.medium.rawValue,
        ]

        do {
            let rec = try AVAudioRecorder(url: url, settings: settings)
            rec.delegate = self
            rec.record(forDuration: TimeInterval(maxVoiceNoteMs) / 1000.0)
            recorder = rec
            recordedURL = nil
            recordedDurationMs = 0
            startDate = Date()
            elapsedMs = 0
            isRecording = true

            timerTask?.cancel()
            timerTask = Task { @MainActor [weak self] in
                while !Task.isCancelled {
                    guard let self, self.isRecording, let start = self.startDate else { break }
                    let ms = min(maxVoiceNoteMs, max(0, Int(Date().timeIntervalSince(start) * 1000)))
                    self.elapsedMs = ms
                    if ms >= maxVoiceNoteMs {
                        self.stop()
                        break
                    }
                    try? await Task.sleep(nanoseconds: 100_000_000)
                }
            }
        } catch {
            try? FileManager.default.removeItem(at: url)
            errorMessage = error.localizedDescription
        }
    }

    func stop() {
        timerTask?.cancel()
        timerTask = nil
        guard let rec = recorder else {
            isRecording = false
            return
        }
        let url = rec.url
        let duration = startDate.map { min(maxVoiceNoteMs, max(0, Int(Date().timeIntervalSince($0) * 1000))) } ?? 0
        rec.stop()
        recorder = nil
        isRecording = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)

        let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.intValue ?? 0
        if size > 0 && duration >= 350 {
            recordedURL = url
            recordedDurationMs = duration
            elapsedMs = duration
        } else {
            try? FileManager.default.removeItem(at: url)
            recordedURL = nil
            recordedDurationMs = 0
            if duration < 350 {
                errorMessage = "Record a little longer."
            }
        }
    }

    func clear() {
        stop()
        VoiceNotePlayer.shared.stop()
        clearFilesOnly()
        elapsedMs = 0
        errorMessage = nil
    }

    func recordedData() -> Data? {
        guard let url = recordedURL else { return nil }
        return try? Data(contentsOf: url)
    }

    private func clearFilesOnly() {
        if let url = recordedURL {
            try? FileManager.default.removeItem(at: url)
        }
        recordedURL = nil
        recordedDurationMs = 0
    }
}

@MainActor
final class VoiceNotePlayer: NSObject, ObservableObject, AVAudioPlayerDelegate {
    static let shared = VoiceNotePlayer()

    @Published private(set) var activeKey: String?
    @Published private(set) var isPlaying = false
    @Published private(set) var isLoading = false
    @Published private(set) var currentTimeMs = 0
    @Published private(set) var durationMs = 0

    private var player: AVAudioPlayer?
    private var progressTask: Task<Void, Never>?

    private override init() {
        super.init()
    }

    func stop() {
        progressTask?.cancel()
        progressTask = nil
        player?.stop()
        player = nil
        isPlaying = false
        isLoading = false
        currentTimeMs = 0
        durationMs = 0
        activeKey = nil
    }

    func toggleLocal(key: String, url: URL) {
        if activeKey == key, player != nil {
            togglePauseResume()
            return
        }
        playURL(key: key, url: url)
    }

    func toggleRemote(key: String, filename: String, api: ApiClient) {
        if activeKey == key, player != nil {
            togglePauseResume()
            return
        }
        stop()
        activeKey = key
        isLoading = true

        Task {
            let localURL = await cachedOrFetchAudio(filename: filename, api: api)
            guard self.activeKey == key else { return }
            self.isLoading = false
            if let localURL {
                self.playURL(key: key, url: localURL)
            } else {
                self.activeKey = nil
            }
        }
    }

    private func togglePauseResume() {
        guard let player else { return }
        if player.isPlaying {
            player.pause()
            isPlaying = false
            progressTask?.cancel()
        } else {
            player.play()
            isPlaying = true
            startProgressLoop()
        }
    }

    private func playURL(key: String, url: URL) {
        stop()
        activeKey = key
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default)
            try session.setActive(true)
            let p = try AVAudioPlayer(contentsOf: url)
            p.delegate = self
            p.prepareToPlay()
            player = p
            durationMs = max(0, Int(p.duration * 1000))
            currentTimeMs = 0
            p.play()
            isPlaying = true
            startProgressLoop()
        } catch {
            stop()
        }
    }

    private func startProgressLoop() {
        progressTask?.cancel()
        progressTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard let self, let p = self.player, self.isPlaying else { break }
                self.currentTimeMs = max(0, Int(p.currentTime * 1000))
                try? await Task.sleep(nanoseconds: 120_000_000)
            }
        }
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            self.stop()
        }
    }

    private func cachedOrFetchAudio(filename: String, api: ApiClient) async -> URL? {
        let safeName = (filename as NSString).lastPathComponent
        guard !safeName.isEmpty else { return nil }
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        let dir = caches.appendingPathComponent("voice_cache", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let target = dir.appendingPathComponent(safeName)
        if FileManager.default.fileExists(atPath: target.path) {
            let size = (try? FileManager.default.attributesOfItem(atPath: target.path)[.size] as? NSNumber)?.intValue ?? 0
            if size > 0 { return target }
        }
        guard let data = await api.loadAudioData(filename: safeName), !data.isEmpty else { return nil }
        try? data.write(to: target, options: .atomic)
        return target
    }
}

struct VoiceNoteRecorderCard: View {
    @ObservedObject var recorder: VoiceNoteRecorder
    let isSpicy: Bool
    let disabled: Bool

    @ObservedObject private var player = VoiceNotePlayer.shared
    private let previewKey = "capture-preview"

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                SectionEyebrow(
                    text: "Voice Note (Optional)",
                    icon: "waveform",
                    tint: isSpicy ? ShmandelColors.spicyAccentGlow : ShmandelColors.champagneRose
                )
                Spacer()
                Text(
                    recorder.isRecording
                        ? "\(formatVoiceDuration(recorder.elapsedMs)) / 1:00"
                        : (recorder.recordedURL != nil ? formatVoiceDuration(recorder.recordedDurationMs) : "Up to 1:00")
                )
                .font(ShmandelTypography.filmDate)
                .foregroundColor(
                    recorder.isRecording
                        ? (isSpicy ? ShmandelColors.spicyAccentGlow : ShmandelColors.accentGlow)
                        : ShmandelColors.onSurfaceMuted
                )
            }

            if let url = recorder.recordedURL, !recorder.isRecording {
                let isActive = player.activeKey == previewKey
                let playing = isActive && player.isPlaying
                let progress = (isActive && player.durationMs > 0)
                    ? min(1.0, max(0.03, Double(player.currentTimeMs) / Double(player.durationMs)))
                    : 0.03

                HStack(spacing: 10) {
                    Button {
                        player.toggleLocal(key: previewKey, url: url)
                    } label: {
                        Image(systemName: playing ? "pause.fill" : "play.fill")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(isSpicy ? ShmandelColors.spicyOnAccent : ShmandelColors.onAccent)
                            .frame(width: 40, height: 40)
                            .background(Circle().fill(isSpicy ? ShmandelColors.spicyAccent : ShmandelColors.accent))
                    }
                    .disabled(disabled)
                    .buttonStyle(ShmandelPressStyle())

                    VStack(alignment: .leading, spacing: 5) {
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule()
                                    .fill(ShmandelColors.surfaceVariant)
                                    .frame(height: 5)
                                Capsule()
                                    .fill(isSpicy ? ShmandelColors.spicyAccentGlow : ShmandelColors.accentGlow)
                                    .frame(width: geo.size.width * progress, height: 5)
                            }
                        }
                        .frame(height: 5)

                        Text(playing ? "Playing preview..." : "Voice note attached")
                            .font(ShmandelTypography.caption)
                            .foregroundColor(ShmandelColors.onSurfaceMuted)
                    }

                    Button {
                        recorder.clear()
                    } label: {
                        Text("Remove")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(ShmandelColors.champagneRose)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Capsule().fill(ShmandelColors.surfaceElevated))
                            .overlay(Capsule().stroke(ShmandelColors.champagneRose.opacity(0.35), lineWidth: 0.8))
                    }
                    .disabled(disabled)
                    .buttonStyle(ShmandelPressStyle())
                }
            } else {
                Button {
                    if recorder.isRecording {
                        recorder.stop()
                    } else {
                        recorder.start()
                    }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: recorder.isRecording ? "stop.fill" : "mic.fill")
                            .font(.system(size: 13, weight: .semibold))
                        Text(recorder.isRecording ? "Stop Recording" : "Record Voice Note")
                            .font(.system(size: 13, weight: .semibold))
                    }
                    .foregroundColor(recorder.isRecording ? ShmandelColors.spicyOnAccent : ShmandelColors.champagneRose)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(
                        Capsule().fill(
                            recorder.isRecording
                                ? ShmandelColors.spicyAccent
                                : (isSpicy ? ShmandelColors.spicySurfaceElevated : ShmandelColors.surfaceElevated)
                        )
                    )
                    .overlay(
                        Capsule().stroke(
                            (isSpicy || recorder.isRecording ? ShmandelColors.spicyAccentGlow : ShmandelColors.champagneRose)
                                .opacity(0.45),
                            lineWidth: 0.9
                        )
                    )
                }
                .disabled(disabled)
                .buttonStyle(ShmandelPressStyle())
            }

            if let err = recorder.errorMessage {
                Text(err)
                    .font(ShmandelTypography.caption)
                    .foregroundColor(ShmandelColors.danger)
            }
        }
    }
}

struct VoiceNotePlayerPill: View {
    let playbackKey: String
    let audioFilename: String?
    let durationMs: Int?
    let isSpicy: Bool
    let revealed: Bool
    let api: ApiClient

    @ObservedObject private var player = VoiceNotePlayer.shared

    var body: some View {
        if let audioFilename, !audioFilename.isEmpty {
            let locked = isSpicy && !revealed
            let isActive = player.activeKey == playbackKey
            let isPlaying = isActive && player.isPlaying
            let isLoading = isActive && player.isLoading
            let totalMs = (isActive && player.durationMs > 0) ? player.durationMs : (durationMs ?? 0)
            let progress: Double = (isActive && totalMs > 0)
                ? min(1.0, max(0.02, Double(player.currentTimeMs) / Double(totalMs)))
                : 0.02

            Button {
                guard !locked else { return }
                player.toggleRemote(key: playbackKey, filename: audioFilename, api: api)
            } label: {
                HStack(spacing: 10) {
                    ZStack {
                        Circle()
                            .fill(
                                locked
                                    ? ShmandelColors.spicySurface
                                    : (isSpicy ? ShmandelColors.spicyAccent : ShmandelColors.accent)
                            )
                            .frame(width: 34, height: 34)
                        if isLoading {
                            ProgressView()
                                .tint(ShmandelColors.onAccent)
                                .scaleEffect(0.75)
                        } else {
                            Image(systemName: locked ? "lock.fill" : (isPlaying ? "pause.fill" : "play.fill"))
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(isSpicy ? ShmandelColors.spicyOnAccent : ShmandelColors.onAccent)
                        }
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text(locked ? "Sealed voice note · Hold to hear" : (isPlaying ? "Playing voice note..." : "Voice note"))
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(locked ? ShmandelColors.spicyTextMuted : ShmandelColors.onBackground)
                            .lineLimit(1)

                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule()
                                    .fill(ShmandelColors.surfaceVariant)
                                    .frame(height: 4)
                                if !locked {
                                    Capsule()
                                        .fill(isSpicy ? ShmandelColors.spicyAccentGlow : ShmandelColors.accentGlow)
                                        .frame(width: geo.size.width * progress, height: 4)
                                }
                            }
                        }
                        .frame(height: 4)
                    }

                    Text(
                        locked
                            ? "••:••"
                            : (isActive && player.currentTimeMs > 0
                                ? "\(formatVoiceDuration(player.currentTimeMs)) / \(formatVoiceDuration(totalMs))"
                                : formatVoiceDuration(totalMs))
                    )
                    .font(ShmandelTypography.filmDate)
                    .foregroundColor(ShmandelColors.champagneRose)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(
                    Capsule().fill((isSpicy ? ShmandelColors.spicySurfaceElevated : ShmandelColors.surfaceElevated).opacity(0.92))
                )
                .overlay(
                    Capsule().stroke((isSpicy ? ShmandelColors.spicyOutline : ShmandelColors.champagneRose).opacity(0.42), lineWidth: 0.9)
                )
            }
            .disabled(locked)
            .buttonStyle(ShmandelPressStyle())
            .onChange(of: locked) { isNowLocked in
                if isNowLocked && player.activeKey == playbackKey {
                    player.stop()
                }
            }
            .onDisappear {
                if player.activeKey == playbackKey {
                    player.stop()
                }
            }
        }
    }
}
