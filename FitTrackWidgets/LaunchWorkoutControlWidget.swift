import AppIntents
import SwiftUI
import WidgetKit

@available(iOS 18.0, *)
struct SmartStartWorkoutControlWidget: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.minh.fittrack.native.control.smartStart") {
            ControlWidgetButton(action: SmartStartWorkoutControlIntent()) {
                Label("Start Workout", systemImage: "dumbbell.fill")
            }
        }
        .displayName("Start Workout")
        .description("Resume your active workout or start your next program day.")
    }
}

@available(iOS 18.0, *)
struct QuickWorkoutControlWidget: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.minh.fittrack.native.control.quickWorkout") {
            ControlWidgetButton(action: QuickWorkoutControlIntent()) {
                Label("Quick Workout", systemImage: "bolt.fill")
            }
        }
        .displayName("Quick Workout")
        .description("Launch an empty quick workout immediately.")
    }
}
