import Foundation
import Observation
@preconcurrency import UserNotifications

public enum RestNotificationAction: Equatable, Sendable {
    case extend(seconds: Int, exerciseName: String?)
    case skip
    case dismiss
}

public final class RestNotificationDelegate: NSObject, UNUserNotificationCenterDelegate, Sendable {
    private let onForegroundRestDelivered: @MainActor @Sendable () -> Void
    private let onNotificationAction: @MainActor @Sendable (RestNotificationAction) -> Void

    public init(
        onForegroundRestDelivered: @escaping @MainActor @Sendable () -> Void,
        onNotificationAction: @escaping @MainActor @Sendable (RestNotificationAction) -> Void = { _ in }
    ) {
        self.onForegroundRestDelivered = onForegroundRestDelivered
        self.onNotificationAction = onNotificationAction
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

    public nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let actionIdentifier = response.actionIdentifier
        let requestIdentifier = response.notification.request.identifier
        let exerciseName = response.notification.request.content.userInfo[RestTimerManager.userInfoExerciseNameKey] as? String

        guard let action = RestTimerManager.parseNotificationAction(
            actionIdentifier: actionIdentifier,
            requestIdentifier: requestIdentifier,
            exerciseName: exerciseName
        ) else {
            return
        }

        await onNotificationAction(action)
    }
}

@MainActor
@Observable
public final class RestTimerManager {
    public nonisolated static let notificationIdentifier = "fittrack.rest.timer.v1"
    public nonisolated static let categoryIdentifier = "fittrack.rest.category.v1"
    public nonisolated static let actionExtend30Identifier = "fittrack.rest.action.extend30"
    public nonisolated static let actionSkipIdentifier = "fittrack.rest.action.skip"
    public nonisolated static let actionDismissIdentifier = "fittrack.rest.action.dismiss"
    public nonisolated static let userInfoExerciseNameKey = "exerciseName"

    public private(set) var endDate: Date?
    public private(set) var totalSeconds: Int = 90
    public private(set) var exerciseName: String?
    public private(set) var foregroundAlertCount: Int = 0
    public var onStateChanged: (@MainActor () -> Void)?

    private let audioManager: AudioManager
    private var notificationDelegate: RestNotificationDelegate?
    private var completionFiredForCurrentEndDate = false
    private var isAppInBackground = false
    private var notificationScheduleTask: Task<Void, Never>?

    public var isActive: Bool {
        guard let endDate else { return false }
        return endDate.timeIntervalSinceNow > 0
    }

    public init(audioManager: AudioManager) {
        self.audioManager = audioManager
        let delegate = RestNotificationDelegate(
            onForegroundRestDelivered: { [weak self] in
                self?.handleForegroundTimerCompleted()
            },
            onNotificationAction: { [weak self] action in
                self?.handleNotificationAction(action)
            }
        )
        self.notificationDelegate = delegate
        UNUserNotificationCenter.current().delegate = delegate
        registerNotificationCategories()
    }

    public nonisolated static func parseNotificationAction(
        actionIdentifier: String,
        requestIdentifier: String,
        exerciseName: String?
    ) -> RestNotificationAction? {
        guard requestIdentifier == notificationIdentifier else {
            return nil
        }
        let trimmedName = exerciseName?.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedName = (trimmedName?.isEmpty == false) ? trimmedName : nil

        switch actionIdentifier {
        case actionExtend30Identifier:
            return .extend(seconds: 30, exerciseName: normalizedName)
        case actionSkipIdentifier:
            return .skip
        case actionDismissIdentifier, UNNotificationDismissActionIdentifier:
            return .dismiss
        default:
            return nil
        }
    }

    public func registerNotificationCategories(locale: Locale = AppLocalization.currentLocale) {
        let extendTitle = L10n.string("+30s Rest", locale: locale)
        let skipTitle = L10n.string("Skip Rest", locale: locale)
        let dismissTitle = L10n.string("Dismiss", locale: locale)
        Self.applyNotificationCategories(
            extendTitle: extendTitle,
            skipTitle: skipTitle,
            dismissTitle: dismissTitle
        )
    }

    private nonisolated static func applyNotificationCategories(
        extendTitle: String,
        skipTitle: String,
        dismissTitle: String
    ) {
        let extendAction = UNNotificationAction(
            identifier: actionExtend30Identifier,
            title: extendTitle,
            options: []
        )
        let skipAction = UNNotificationAction(
            identifier: actionSkipIdentifier,
            title: skipTitle,
            options: [.destructive]
        )
        let dismissAction = UNNotificationAction(
            identifier: actionDismissIdentifier,
            title: dismissTitle,
            options: []
        )
        let category = UNNotificationCategory(
            identifier: categoryIdentifier,
            actions: [extendAction, skipAction, dismissAction],
            intentIdentifiers: [],
            options: [.customDismissAction]
        )
        UNUserNotificationCenter.current().setNotificationCategories([category])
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
        onStateChanged?()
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
        onStateChanged?()
    }

    public func extendFromNotification(by seconds: Int, exerciseName: String? = nil, now: Date = Date()) {
        let clampedSeconds = max(1, seconds)
        let hasActiveRemaining = (endDate.map { $0 > now } ?? false)
        let anchor = hasActiveRemaining ? (endDate ?? now) : now
        let nextEnd = anchor.addingTimeInterval(TimeInterval(clampedSeconds))
        let remaining = max(1, Int(ceil(nextEnd.timeIntervalSince(now))))

        if hasActiveRemaining {
            totalSeconds = max(totalSeconds, remaining)
        } else {
            totalSeconds = remaining
        }
        endDate = nextEnd
        if let exerciseName, !exerciseName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            self.exerciseName = exerciseName
        }
        completionFiredForCurrentEndDate = false
        scheduleNotification(at: nextEnd, exerciseName: self.exerciseName, now: now)
        onStateChanged?()
    }

    public func handleNotificationAction(_ action: RestNotificationAction, now: Date = Date()) {
        let center = UNUserNotificationCenter.current()
        center.removeDeliveredNotifications(withIdentifiers: [Self.notificationIdentifier])

        switch action {
        case .extend(let seconds, let exerciseName):
            extendFromNotification(by: seconds, exerciseName: exerciseName, now: now)
        case .skip, .dismiss:
            clear()
        }
    }

    public func clear() {
        notificationScheduleTask?.cancel()
        notificationScheduleTask = nil
        endDate = nil
        exerciseName = nil
        completionFiredForCurrentEndDate = false
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Self.notificationIdentifier])
        center.removeDeliveredNotifications(withIdentifiers: [Self.notificationIdentifier])
        onStateChanged?()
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
            onStateChanged?()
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
            onStateChanged?()
        }
    }

    private func handleForegroundTimerCompleted() {
        guard !isAppInBackground, !completionFiredForCurrentEndDate else { return }
        completionFiredForCurrentEndDate = true
        endDate = nil
        exerciseName = nil
        foregroundAlertCount += 1
        audioManager.playRestCompleteAlert()
        onStateChanged?()
    }

    private func scheduleNotification(at targetEnd: Date, exerciseName: String?, now: Date = Date()) {
        let interval = targetEnd.timeIntervalSince(now)
        guard interval > 0 else { return }

        let titleText = L10n.string("Rest Complete — Next Set!")
        let bodyText = if let exerciseName, !exerciseName.isEmpty {
            L10n.format("Time for your next set of %@.", exerciseName)
        } else {
            L10n.string("Rest period is over. Ready for your next set!")
        }
        let identifier = Self.notificationIdentifier
        let userInfoExercise = exerciseName ?? ""

        notificationScheduleTask?.cancel()
        notificationScheduleTask = Task {
            await Self.scheduleLocalNotification(
                identifier: identifier,
                titleText: titleText,
                bodyText: bodyText,
                exerciseName: userInfoExercise,
                interval: interval
            )
        }
    }

    public func awaitPendingNotificationScheduling() async {
        await notificationScheduleTask?.value
    }

    private nonisolated static func scheduleLocalNotification(
        identifier: String,
        titleText: String,
        bodyText: String,
        exerciseName: String,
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
        content.categoryIdentifier = categoryIdentifier
        if !exerciseName.isEmpty {
            content.userInfo = [userInfoExerciseNameKey: exerciseName]
        }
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
