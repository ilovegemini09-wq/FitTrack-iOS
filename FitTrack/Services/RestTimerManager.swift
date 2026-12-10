import Foundation
import Observation
@preconcurrency import UserNotifications

public final class RestNotificationDelegate: NSObject, UNUserNotificationCenterDelegate, Sendable {
    private let onForegroundRestDelivered: @MainActor @Sendable () -> Void

    public init(onForegroundRestDelivered: @escaping @MainActor @Sendable () -> Void) {
        self.onForegroundRestDelivered = onForegroundRestDelivered
        super.init()
    }

    public nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        if notification.request.identifier == RestTimerManager.notificationIdentifier {
            Task { @MainActor in
                onForegroundRestDelivered()
            }
            completionHandler([])
            return
        }
        completionHandler([.banner, .sound])
    }
}

@MainActor
@Observable
public final class RestTimerManager {
    public nonisolated static let notificationIdentifier = "fittrack.rest.timer.v1"

    public private(set) var endDate: Date?
    public private(set) var totalSeconds: Int = 90
    public private(set) var exerciseName: String?
    public private(set) var foregroundAlertCount: Int = 0

    private let audioManager: AudioManager
    private var notificationDelegate: RestNotificationDelegate?
    private var completionFiredForCurrentEndDate = false
    private var isAppInBackground = false

    public var isActive: Bool {
        guard let endDate else { return false }
        return endDate.timeIntervalSinceNow > 0
    }

    public init(audioManager: AudioManager) {
        self.audioManager = audioManager
        let delegate = RestNotificationDelegate { [weak self] in
            self?.handleForegroundTimerCompleted()
        }
        self.notificationDelegate = delegate
        UNUserNotificationCenter.current().delegate = delegate
    }

    public func restore(endDate: Date?, totalSeconds: Int?, exerciseName: String?) {
        guard let endDate, endDate.timeIntervalSinceNow > 0 else {
            self.endDate = nil
            return
        }
        self.endDate = endDate
        self.totalSeconds = max(1, totalSeconds ?? 90)
        self.exerciseName = exerciseName
        self.completionFiredForCurrentEndDate = false
    }

    public func remainingSeconds(at date: Date = Date()) -> Int {
        guard let endDate else { return 0 }
        let diff = endDate.timeIntervalSince(date)
        return diff > 0 ? Int(ceil(diff)) : 0
    }

    public func progressFraction(at date: Date = Date()) -> Double {
        let rem = Double(remainingSeconds(at: date))
        let total = Double(max(1, totalSeconds))
        return max(0, min(1, rem / total))
    }

    public func start(seconds: Int, exerciseName: String? = nil) {
        guard seconds > 0 else {
            clear()
            return
        }
        let targetEnd = Date().addingTimeInterval(TimeInterval(seconds))
        self.totalSeconds = seconds
        self.endDate = targetEnd
        self.exerciseName = exerciseName
        self.completionFiredForCurrentEndDate = false
        scheduleNotification(at: targetEnd, exerciseName: exerciseName)
    }

    public func adjust(by deltaSeconds: Int) {
        guard let currentEnd = endDate else { return }
        let nextEnd = currentEnd.addingTimeInterval(TimeInterval(deltaSeconds))
        let remaining = Int(ceil(nextEnd.timeIntervalSinceNow))
        guard remaining > 0 else {
            clear()
            return
        }
        totalSeconds = max(totalSeconds, remaining)
        endDate = nextEnd
        completionFiredForCurrentEndDate = false
        scheduleNotification(at: nextEnd, exerciseName: exerciseName)
    }

    public func clear() {
        endDate = nil
        exerciseName = nil
        completionFiredForCurrentEndDate = false
        UNUserNotificationCenter.current().removePendingNotificationRequests(
            withIdentifiers: [Self.notificationIdentifier]
        )
    }

    public func markEnteredBackground() {
        isAppInBackground = true
    }

    public func markBecameActive(at now: Date = Date()) {
        if let endDate, endDate.timeIntervalSince(now) <= 0 {
            self.endDate = nil
            self.exerciseName = nil
            self.completionFiredForCurrentEndDate = true
            UNUserNotificationCenter.current().removeDeliveredNotifications(
                withIdentifiers: [Self.notificationIdentifier]
            )
        }
        isAppInBackground = false
    }

    public func checkExpiration(at now: Date = Date(), playAlertIfExpired: Bool) {
        guard let endDate else { return }
        if endDate.timeIntervalSince(now) <= 0 {
            self.endDate = nil
            self.exerciseName = nil
            let shouldPlay = playAlertIfExpired && !isAppInBackground && !completionFiredForCurrentEndDate
            completionFiredForCurrentEndDate = true
            if shouldPlay {
                foregroundAlertCount += 1
                audioManager.playRestCompleteAlert()
            }
        }
    }

    private func handleForegroundTimerCompleted() {
        guard !isAppInBackground, !completionFiredForCurrentEndDate else { return }
        completionFiredForCurrentEndDate = true
        endDate = nil
        exerciseName = nil
        foregroundAlertCount += 1
        audioManager.playRestCompleteAlert()
    }

    private func scheduleNotification(at targetEnd: Date, exerciseName: String?) {
        let interval = targetEnd.timeIntervalSinceNow
        guard interval > 0 else { return }

        let titleText = L10n.string("Rest Complete — Next Set!")
        let bodyText = if let exerciseName, !exerciseName.isEmpty {
            L10n.format("Time for your next set of %@.", exerciseName)
        } else {
            L10n.string("Rest period is over. Ready for your next set!")
        }
        let identifier = Self.notificationIdentifier

        Task {
            await Self.scheduleLocalNotification(
                identifier: identifier,
                titleText: titleText,
                bodyText: bodyText,
                interval: interval
            )
        }
    }

    private nonisolated static func scheduleLocalNotification(
        identifier: String,
        titleText: String,
        bodyText: String,
        interval: TimeInterval
    ) async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [identifier])

        let settings = await center.notificationSettings()
        let authorized: Bool
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            authorized = true
        case .notDetermined:
            authorized = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        case .denied:
            authorized = false
        @unknown default:
            authorized = false
        }
        guard authorized else { return }

        let content = UNMutableNotificationContent()
        content.title = titleText
        content.body = bodyText
        if Bundle.main.url(forResource: "rest_complete", withExtension: "wav") != nil {
            content.sound = UNNotificationSound(named: UNNotificationSoundName("rest_complete.wav"))
        } else {
            content.sound = .default
        }

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, interval), repeats: false)
        let request = UNNotificationRequest(
            identifier: identifier,
            content: content,
            trigger: trigger
        )
        try? await center.add(request)
    }
}
