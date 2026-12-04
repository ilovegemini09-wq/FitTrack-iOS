@preconcurrency import AVFoundation
import Foundation
import Observation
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

    private let persistence: LocalPersistence
    private var players: [SoundEffect: AVAudioPlayer] = [:]
    private var sessionConfigured = false

    public init(persistence: LocalPersistence) {
        self.persistence = persistence
        self.uiSoundEnabled = persistence.loadUISoundEnabled()
        configureAudioSession()
        preloadSounds()
    }

    public func configureAudioSession() {
        guard !sessionConfigured else { return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
            sessionConfigured = true
        } catch {
            // Audio session configuration may fail in simulator/restricted contexts; non-fatal.
        }
    }

    private func preloadSounds() {
        for effect in SoundEffect.allCases {
            guard let url = Bundle.main.url(forResource: effect.rawValue, withExtension: "wav") else {
                continue
            }
            if let player = try? AVAudioPlayer(contentsOf: url) {
                player.volume = 1.0
                player.prepareToPlay()
                players[effect] = player
            }
        }
    }

    public func play(_ effect: SoundEffect) {
        guard uiSoundEnabled else { return }
        configureAudioSession()

        if let player = players[effect] {
            player.currentTime = 0
            player.play()
        } else if let url = Bundle.main.url(forResource: effect.rawValue, withExtension: "wav"),
                  let player = try? AVAudioPlayer(contentsOf: url) {
            players[effect] = player
            player.play()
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
