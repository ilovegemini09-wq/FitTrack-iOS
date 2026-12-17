import Foundation

public struct PlaybackTimelineSnapshot: Equatable, Sendable {
    public let trackKey: String
    public let basePositionSec: TimeInterval
    public let durationSec: TimeInterval
    public let playbackRate: Double
    public let referenceDate: Date
    public let isPlaying: Bool

    public init(
        trackKey: String,
        basePositionSec: TimeInterval,
        durationSec: TimeInterval,
        playbackRate: Double,
        referenceDate: Date,
        isPlaying: Bool
    ) {
        self.trackKey = trackKey
        self.basePositionSec = basePositionSec
        self.durationSec = durationSec
        self.playbackRate = playbackRate
        self.referenceDate = referenceDate
        self.isPlaying = isPlaying
    }

    public static func idle(trackKey: String = "") -> PlaybackTimelineSnapshot {
        PlaybackTimelineSnapshot(
            trackKey: trackKey,
            basePositionSec: 0,
            durationSec: 0,
            playbackRate: 0,
            referenceDate: Date(),
            isPlaying: false
        )
    }

    public func interpolatedPosition(at date: Date) -> TimeInterval {
        let clampedBase = basePositionSec.isFinite ? max(0, basePositionSec) : 0
        guard isPlaying, playbackRate.isFinite, playbackRate > 0 else {
            return durationSec > 0 ? min(durationSec, clampedBase) : clampedBase
        }
        let delta = max(0, date.timeIntervalSince(referenceDate))
        let raw = clampedBase + delta * playbackRate
        if durationSec.isFinite, durationSec > 0 {
            return min(durationSec, max(0, raw))
        }
        return max(0, raw)
    }

    public func progressFraction(at date: Date) -> Double {
        guard durationSec.isFinite, durationSec > 0 else { return 0.5 }
        return min(1.0, max(0.0, interpolatedPosition(at: date) / durationSec))
    }
}

public struct TrackBeatProfile: Equatable, Sendable {
    public enum Source: String, Equatable, Sendable {
        case deezer
        case fallback
    }

    public let bpm: Double
    public let energy: Double
    public let trackSeed: UInt64
    public let source: Source

    public init(
        bpm: Double,
        energy: Double,
        trackSeed: UInt64,
        source: Source
    ) {
        self.bpm = bpm
        self.energy = energy
        self.trackSeed = trackSeed
        self.source = source
    }

    public static let defaultFallback = TrackBeatProfile(
        bpm: 84.0,
        energy: 0.72,
        trackSeed: 0x9E37_79B9_7F4A_7C15,
        source: .fallback
    )
}

public struct DeezerTrackMetrics: Equatable, Sendable {
    public let id: Int64
    public let bpm: Double?
    public let gain: Double?

    public init(id: Int64, bpm: Double?, gain: Double?) {
        self.id = id
        self.bpm = bpm
        self.gain = gain
    }
}

private struct DeezerSearchResponse: Decodable {
    struct Item: Decodable {
        let id: Int64
    }
    let data: [Item]
}

private struct DeezerTrackDetailResponse: Decodable {
    let id: Int64
    let bpm: Double?
    let gain: Double?
}

public enum DeezerSearchOutcome: Equatable, Sendable {
    case found(Int64)
    case empty
    case errorOrMalformed
}

public actor TrackBeatAnalysisService {
    private static let maxCacheEntries = 200
    private var cache: [String: TrackBeatProfile] = [:]
    private let session: URLSession
    private let ownsSession: Bool

    public init(session: URLSession? = nil) {
        if let session {
            self.session = session
            self.ownsSession = false
        } else {
            let config = URLSessionConfiguration.default
            config.timeoutIntervalForRequest = 6
            config.timeoutIntervalForResource = 10
            config.waitsForConnectivity = false
            self.session = URLSession(configuration: config)
            self.ownsSession = true
        }
    }

    deinit {
        if ownsSession {
            session.finishTasksAndInvalidate()
        }
    }

    public nonisolated static func deterministicSeed(for trackKey: String) -> UInt64 {
        let trimmed = trackKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return TrackBeatProfile.defaultFallback.trackSeed
        }
        var hash: UInt64 = 14_695_981_039_346_656_037
        for byte in trimmed.utf8 {
            hash ^= UInt64(byte)
            hash &*= 1_099_511_628_211
        }
        return hash == 0 ? TrackBeatProfile.defaultFallback.trackSeed : hash
    }

    public nonisolated static func cleanedSearchQuery(artist: String, title: String) -> String {
        func stripDecorators(_ raw: String) -> String {
            var cleaned = raw.replacingOccurrences(
                of: #"\s*[\(\[].*?[\)\]]"#,
                with: "",
                options: .regularExpression
            )
            cleaned = cleaned.replacingOccurrences(
                of: #"\s+-\s+.*$"#,
                with: "",
                options: .regularExpression
            )
            return cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        let cleanArtist = stripDecorators(artist)
        let cleanTitle = stripDecorators(title)
        return [cleanArtist, cleanTitle]
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    public nonisolated static func energy(fromGain gain: Double?) -> Double {
        guard let gain, gain.isFinite else { return 0.72 }
        let normalized = 0.38 + ((-gain - 1.0) / 11.0) * 0.62
        return min(1.0, max(0.35, normalized))
    }

    public nonisolated static func fallbackProfile(trackKey: String, gain: Double? = nil) -> TrackBeatProfile {
        let seed = deterministicSeed(for: trackKey)
        let energyVal = energy(fromGain: gain)
        let jitter = Double(seed % 13) - 6.0

        let bpm: Double
        if energyVal <= 0.80 {
            let t = max(0.0, min(1.0, (energyVal - 0.35) / 0.45))
            let baseBPM = 72.0 + t * 18.0
            bpm = min(96.0, max(68.0, baseBPM + jitter))
        } else {
            let t = max(0.0, min(1.0, (energyVal - 0.80) / 0.20))
            let baseBPM = 94.0 + t * 22.0
            bpm = min(122.0, max(88.0, baseBPM + jitter))
        }

        return TrackBeatProfile(
            bpm: bpm,
            energy: energyVal,
            trackSeed: seed,
            source: .fallback
        )
    }

    public nonisolated static func makeSearchURL(query: String) -> URL? {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        var components = URLComponents()
        components.scheme = "https"
        components.host = "api.deezer.com"
        components.path = "/search/track"
        components.queryItems = [
            URLQueryItem(name: "q", value: trimmed),
            URLQueryItem(name: "limit", value: "2"),
        ]
        return components.url
    }

    public nonisolated static func decodeSearchResult(from data: Data) -> DeezerSearchOutcome {
        if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           obj["error"] != nil {
            return .errorOrMalformed
        }
        guard let decoded = try? JSONDecoder().decode(DeezerSearchResponse.self, from: data) else {
            return .errorOrMalformed
        }
        if let firstID = decoded.data.first?.id {
            return .found(firstID)
        }
        return .empty
    }

    public nonisolated static func decodeSearchTrackID(from data: Data) -> Int64? {
        if case .found(let id) = decodeSearchResult(from: data) {
            return id
        }
        return nil
    }

    public nonisolated static func decodeTrackMetrics(from data: Data) -> DeezerTrackMetrics? {
        guard let decoded = try? JSONDecoder().decode(DeezerTrackDetailResponse.self, from: data) else {
            return nil
        }
        return DeezerTrackMetrics(id: decoded.id, bpm: decoded.bpm, gain: decoded.gain)
    }

    public nonisolated static func profile(from metrics: DeezerTrackMetrics, trackKey: String) -> TrackBeatProfile {
        let seed = deterministicSeed(for: trackKey)
        let energyVal = energy(fromGain: metrics.gain)
        if let bpm = metrics.bpm, bpm.isFinite, bpm >= 45.0, bpm <= 220.0 {
            return TrackBeatProfile(
                bpm: bpm,
                energy: energyVal,
                trackSeed: seed,
                source: .deezer
            )
        }
        return fallbackProfile(trackKey: trackKey, gain: metrics.gain)
    }

    public func cachedProfile(for trackKey: String) -> TrackBeatProfile? {
        cache[trackKey]
    }

    private func storeInCache(_ profile: TrackBeatProfile, for trackKey: String) {
        if cache.count >= Self.maxCacheEntries && cache[trackKey] == nil {
            cache.removeAll()
        }
        cache[trackKey] = profile
    }

    public func fetchProfile(trackKey: String, artist: String, title: String) async -> TrackBeatProfile {
        guard !trackKey.isEmpty else {
            return .defaultFallback
        }
        if let existing = cache[trackKey] {
            return existing
        }

        let query = Self.cleanedSearchQuery(artist: artist, title: title)
        guard let searchURL = Self.makeSearchURL(query: query) else {
            let fallback = Self.fallbackProfile(trackKey: trackKey)
            storeInCache(fallback, for: trackKey)
            return fallback
        }

        do {
            let (searchData, searchResp) = try await session.data(from: searchURL)
            guard (searchResp as? HTTPURLResponse)?.statusCode == 200 else {
                return Self.fallbackProfile(trackKey: trackKey)
            }

            let trackID: Int64
            switch Self.decodeSearchResult(from: searchData) {
            case .found(let id):
                trackID = id
            case .empty:
                let fallback = Self.fallbackProfile(trackKey: trackKey)
                storeInCache(fallback, for: trackKey)
                return fallback
            case .errorOrMalformed:
                return Self.fallbackProfile(trackKey: trackKey)
            }

            guard let detailURL = URL(string: "https://api.deezer.com/track/\(trackID)") else {
                return Self.fallbackProfile(trackKey: trackKey)
            }

            let (detailData, detailResp) = try await session.data(from: detailURL)
            guard (detailResp as? HTTPURLResponse)?.statusCode == 200,
                  let metrics = Self.decodeTrackMetrics(from: detailData) else {
                return Self.fallbackProfile(trackKey: trackKey)
            }

            let resolved = Self.profile(from: metrics, trackKey: trackKey)
            storeInCache(resolved, for: trackKey)
            return resolved
        } catch {
            return Self.fallbackProfile(trackKey: trackKey)
        }
    }
}
