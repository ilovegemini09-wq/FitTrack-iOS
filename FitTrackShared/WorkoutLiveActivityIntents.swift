import AppIntents
import Foundation

public enum ControlWorkoutLaunchMode: String, Sendable {
    case smartStart
    case quickWorkout
}

public enum LiveActivityAction: Equatable, Sendable {
    case adjustRest(deltaSeconds: Int)
    case skipRest
    case logNextSet
    case launchFromControl(ControlWorkoutLaunchMode)
}

@MainActor
public enum LiveActivityActionBridge {
    public static var handler: (@MainActor @Sendable (LiveActivityAction) async -> Void)?
    public static var fallbackBootstrap: (@MainActor @Sendable () -> Void)?

    public static func dispatch(_ action: LiveActivityAction) async {
        if handler == nil {
            fallbackBootstrap?()
        }
        #if !WIDGET_EXTENSION
        if handler == nil {
            _ = FitTrackAppContainer.shared
        }
        #endif
        if let handler {
            await handler(action)
        }
    }
}

public struct AdjustRestTimerIntent: LiveActivityIntent {
    public static let title: LocalizedStringResource = "Adjust Rest Timer"
    public static let openAppWhenRun: Bool = false
    public static let isDiscoverable: Bool = false

    @Parameter(title: "Delta Seconds")
    public var deltaSeconds: Int

    public init() {
        self.deltaSeconds = 15
    }

    public init(deltaSeconds: Int) {
        self.deltaSeconds = deltaSeconds
    }

    public func perform() async throws -> some IntentResult {
        await LiveActivityActionBridge.dispatch(.adjustRest(deltaSeconds: deltaSeconds))
        return .result()
    }
}

public struct SkipRestTimerIntent: LiveActivityIntent {
    public static let title: LocalizedStringResource = "Skip Rest"
    public static let openAppWhenRun: Bool = false
    public static let isDiscoverable: Bool = false

    public init() {}

    public func perform() async throws -> some IntentResult {
        await LiveActivityActionBridge.dispatch(.skipRest)
        return .result()
    }
}

public struct LogNextSetIntent: LiveActivityIntent {
    public static let title: LocalizedStringResource = "Log Set"
    public static let openAppWhenRun: Bool = false
    public static let isDiscoverable: Bool = false

    public init() {}

    public func perform() async throws -> some IntentResult {
        await LiveActivityActionBridge.dispatch(.logNextSet)
        return .result()
    }
}

@available(iOS 18.0, *)
public struct SmartStartWorkoutControlIntent: AppIntent {
    public static let title: LocalizedStringResource = "Start Workout"
    public static let description = IntentDescription("Resume your active workout or start your next scheduled program day.")
    public static let openAppWhenRun: Bool = true
    public static let isDiscoverable: Bool = true

    public init() {}

    public func perform() async throws -> some IntentResult {
        await LiveActivityActionBridge.dispatch(.launchFromControl(.smartStart))
        return .result()
    }
}

@available(iOS 18.0, *)
public struct QuickWorkoutControlIntent: AppIntent {
    public static let title: LocalizedStringResource = "Quick Workout"
    public static let description = IntentDescription("Start an empty quick workout or resume your active workout.")
    public static let openAppWhenRun: Bool = true
    public static let isDiscoverable: Bool = true

    public init() {}

    public func perform() async throws -> some IntentResult {
        await LiveActivityActionBridge.dispatch(.launchFromControl(.quickWorkout))
        return .result()
    }
}
