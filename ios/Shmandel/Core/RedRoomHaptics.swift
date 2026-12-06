import CoreHaptics
import Foundation
import UIKit

@MainActor
final class RedRoomHaptics {
    static let shared = RedRoomHaptics()

    private var engine: CHHapticEngine?
    private var holdPlayer: CHHapticAdvancedPatternPlayer?
    private var fallbackHoldTimer: Timer?
    private var burstFallbackTimers: [Timer] = []

    private init() {}

    private var supportsCoreHaptics: Bool {
        CHHapticEngine.capabilitiesForHardware().supportsHaptics
    }

    private func ensureEngine() -> CHHapticEngine? {
        guard supportsCoreHaptics else { return nil }
        if engine == nil {
            do {
                let created = try CHHapticEngine()
                created.playsHapticsOnly = true
                created.isAutoShutdownEnabled = true
                created.stoppedHandler = { [weak self] _ in
                    Task { @MainActor in
                        self?.holdPlayer = nil
                    }
                }
                created.resetHandler = { [weak self] in
                    Task { @MainActor in
                        self?.holdPlayer = nil
                        try? self?.engine?.start()
                    }
                }
                engine = created
            } catch {
                return nil
            }
        }
        try? engine?.start()
        return engine
    }

    func playTogglePulse() {
        if let engine = ensureEngine() {
            let events = [
                CHHapticEvent(
                    eventType: .hapticTransient,
                    parameters: [
                        CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.78),
                        CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.55)
                    ],
                    relativeTime: 0.0
                ),
                CHHapticEvent(
                    eventType: .hapticTransient,
                    parameters: [
                        CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.96),
                        CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.72)
                    ],
                    relativeTime: 0.11
                )
            ]
            if let pattern = try? CHHapticPattern(events: events, parameters: []),
               let player = try? engine.makePlayer(with: pattern) {
                try? player.start(atTime: CHHapticTimeImmediate)
                return
            }
        }

        let medium = UIImpactFeedbackGenerator(style: .medium)
        let heavy = UIImpactFeedbackGenerator(style: .heavy)
        medium.prepare()
        heavy.prepare()
        medium.impactOccurred(intensity: 0.85)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.11) {
            heavy.impactOccurred(intensity: 1.0)
        }
    }

    func playIncomingSpicyBurst() {
        cancelBurstFallbackTimers()

        if let engine = ensureEngine() {
            var events: [CHHapticEvent] = []
            let beatStarts: [TimeInterval] = [0.0, 0.85, 1.70, 2.55]
            for (idx, start) in beatStarts.enumerated() {
                let scale = Float(0.60 + Double(idx) * 0.13)
                events.append(
                    CHHapticEvent(
                        eventType: .hapticTransient,
                        parameters: [
                            CHHapticEventParameter(parameterID: .hapticIntensity, value: min(1.0, scale)),
                            CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.45)
                        ],
                        relativeTime: start
                    )
                )
                events.append(
                    CHHapticEvent(
                        eventType: .hapticContinuous,
                        parameters: [
                            CHHapticEventParameter(parameterID: .hapticIntensity, value: min(1.0, scale * 0.75)),
                            CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.35)
                        ],
                        relativeTime: start + 0.02,
                        duration: 0.10
                    )
                )
                events.append(
                    CHHapticEvent(
                        eventType: .hapticTransient,
                        parameters: [
                            CHHapticEventParameter(parameterID: .hapticIntensity, value: min(1.0, scale * 1.15)),
                            CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.70)
                        ],
                        relativeTime: start + 0.17
                    )
                )
            }
            events.append(
                CHHapticEvent(
                    eventType: .hapticContinuous,
                    parameters: [
                        CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.95),
                        CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.55)
                    ],
                    relativeTime: 3.25,
                    duration: 0.25
                )
            )
            if let pattern = try? CHHapticPattern(events: events, parameters: []),
               let player = try? engine.makePlayer(with: pattern) {
                try? player.start(atTime: CHHapticTimeImmediate)
                return
            }
        }

        let offsets: [TimeInterval] = [0.0, 0.17, 0.85, 1.02, 1.70, 1.87, 2.55, 2.72, 3.30]
        for (idx, delay) in offsets.enumerated() {
            let timer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { _ in
                let gen = UIImpactFeedbackGenerator(style: idx % 2 == 0 ? .medium : .heavy)
                gen.impactOccurred(intensity: min(1.0, 0.65 + CGFloat(idx) * 0.04))
            }
            burstFallbackTimers.append(timer)
        }
    }

    func startHoldHeartbeat() {
        stopHoldHeartbeat()

        if let engine = ensureEngine() {
            let events = [
                CHHapticEvent(
                    eventType: .hapticTransient,
                    parameters: [
                        CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.65),
                        CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.38)
                    ],
                    relativeTime: 0.0
                ),
                CHHapticEvent(
                    eventType: .hapticContinuous,
                    parameters: [
                        CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.42),
                        CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.28)
                    ],
                    relativeTime: 0.02,
                    duration: 0.10
                ),
                CHHapticEvent(
                    eventType: .hapticTransient,
                    parameters: [
                        CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.88),
                        CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.55)
                    ],
                    relativeTime: 0.18
                ),
                CHHapticEvent(
                    eventType: .hapticContinuous,
                    parameters: [
                        CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.52),
                        CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.32)
                    ],
                    relativeTime: 0.20,
                    duration: 0.12
                )
            ]
            if let pattern = try? CHHapticPattern(events: events, parameters: []),
               let player = try? engine.makeAdvancedPlayer(with: pattern) {
                player.loopEnabled = true
                player.loopEnd = 0.92
                holdPlayer = player
                try? player.start(atTime: CHHapticTimeImmediate)
                return
            }
        }

        let fireLubDub = {
            let lub = UIImpactFeedbackGenerator(style: .medium)
            lub.impactOccurred(intensity: 0.72)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
                let dub = UIImpactFeedbackGenerator(style: .heavy)
                dub.impactOccurred(intensity: 0.92)
            }
        }
        fireLubDub()
        fallbackHoldTimer = Timer.scheduledTimer(withTimeInterval: 0.92, repeats: true) { _ in
            fireLubDub()
        }
    }

    func stopHoldHeartbeat() {
        try? holdPlayer?.stop(atTime: CHHapticTimeImmediate)
        holdPlayer = nil
        fallbackHoldTimer?.invalidate()
        fallbackHoldTimer = nil
    }

    private func cancelBurstFallbackTimers() {
        for timer in burstFallbackTimers {
            timer.invalidate()
        }
        burstFallbackTimers.removeAll()
    }
}
