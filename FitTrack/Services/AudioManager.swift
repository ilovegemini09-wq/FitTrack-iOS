@preconcurrency import AVFoundation
import Foundation
import Observation
import os
import UIKit

public enum SoundEffect: String, CaseIterable, Sendable {
    case setComplete = "set_complete"
    case restComplete = "rest_complete"
    case workoutComplete = "workout_complete"
}

@MainActor
@Observable
public final class AudioManager {
    public var uiSoundEnabled: Bool {
        didSet {
            persistence.saveUISoundEnabled(uiSoundEnabled)
        }
    }
    public var onDiagnostic: (@MainActor @Sendable (DiagnosticSeverity, String, String, String, Int) -> Void)?

    private let persistence: LocalPersistence
    private let logger = Logger(subsystem: "com.minh.fittrack.native", category: "AudioManager")
    private var players: [SoundEffect: AVAudioPlayer] = [:]
    private var sessionConfigured = false
    nonisolated(unsafe) private var observerTokens: [NSObjectProtocol] = []

    public init(persistence: LocalPersistence) {
        self.persistence = persistence
        self.uiSoundEnabled = persistence.loadUISoundEnabled()
        if uiSoundEnabled {
            configureAudioSession()
        }
        preloadSounds()
        registerSessionObservers()
    }

    deinit {
        for token in observerTokens {
            NotificationCenter.default.removeObserver(token)
        }
    }

    private func registerSessionObservers() {
        let center = NotificationCenter.default
        let interruptionToken = center.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let typeRaw = (notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? NSNumber)?.uintValue
            Task { @MainActor [weak self] in
                guard let self, let typeRaw,
                      let type = AVAudioSession.InterruptionType(rawValue: typeRaw) else { return }
                switch type {
                case .began:
                    self.sessionConfigured = false
                case .ended:
                    self.sessionConfigured = false
                    if self.uiSoundEnabled {
                        self.configureAudioSession(force: true)
                    }
                @unknown default:
                    break
                }
            }
        }
        let resetToken = center.addObserver(
            forName: AVAudioSession.mediaServicesWereResetNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.sessionConfigured = false
                self.players.removeAll()
                self.preloadSounds()
                if self.uiSoundEnabled {
                    self.configureAudioSession(force: true)
                }
            }
        }
        observerTokens = [interruptionToken, resetToken]
    }

    public func configureAudioSession(force: Bool = false) {
        guard uiSoundEnabled || force else { return }
        guard force || !sessionConfigured else { return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
            sessionConfigured = true
        } catch {
            sessionConfigured = false
            onDiagnostic?(.error, "audio.error", "Audio session configuration failed: \(error.localizedDescription)", #fileID, #line)
        }
    }

    private func preloadSounds() {
        for effect in SoundEffect.allCases {
            guard let url = Bundle.main.url(forResource: effect.rawValue, withExtension: "wav") else {
                continue
            }
            do {
                let player = try AVAudioPlayer(contentsOf: url)
                player.volume = 1.0
                player.prepareToPlay()
                players[effect] = player
            } catch {
                logger.error("Failed to preload sound \(effect.rawValue, privacy: .public): \(error.localizedDescription, privacy: .public)")
                onDiagnostic?(.error, "audio.error", "Failed to preload sound \(effect.rawValue): \(error.localizedDescription)", #fileID, #line)
            }
        }
    }

    public func play(_ effect: SoundEffect) {
        guard uiSoundEnabled else { return }
        configureAudioSession()

        if let player = players[effect] {
            player.currentTime = 0
            if !player.play() {
                configureAudioSession(force: true)
                _ = player.play()
            }
        } else if let url = Bundle.main.url(forResource: effect.rawValue, withExtension: "wav") {
            do {
                let player = try AVAudioPlayer(contentsOf: url)
                players[effect] = player
                if !player.play() {
                    configureAudioSession(force: true)
                    _ = player.play()
                }
            } catch {
                logger.error("Failed to play sound \(effect.rawValue, privacy: .public): \(error.localizedDescription, privacy: .public)")
                onDiagnostic?(.error, "audio.error", "Failed to play sound \(effect.rawValue): \(error.localizedDescription)", #fileID, #line)
            }
        }
    }

    public func playRestCompleteAlert() {
        notifySuccess()
        play(.restComplete)
    }

    // MARK: - Haptics

    public func impactLight() {
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.impactOccurred()
    }

    public func impactMedium() {
        let generator = UIImpactFeedbackGenerator(style: .medium)
        generator.impactOccurred()
    }

    public func notifySuccess() {
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.success)
    }
}
