import SwiftUI
import WidgetKit

@main
struct FitTrackWidgetsBundle: WidgetBundle {
    var body: some Widget {
        WorkoutLiveActivityWidget()
        WeeklyGoalLockScreenWidget()
        UpNextProgramLockScreenWidget()
        TodayBurnStepsLockScreenWidget()
        if #available(iOS 18.0, *) {
            SmartStartWorkoutControlWidget()
            QuickWorkoutControlWidget()
        }
    }
}
