import SwiftUI

public struct WorkoutTabView: View {
    @Environment(DataStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    public var onOpenSettings: () -> Void

    public init(onOpenSettings: @escaping () -> Void = {}) {
        self.onOpenSettings = onOpenSettings
    }

    public var body: some View {
        NavigationStack {
            Group {
                if store.activeDraft != nil {
                    ActiveWorkoutView()
                } else {
                    WorkoutHubView()
                }
            }
            .background(AppTheme.canvasBackground(for: colorScheme).ignoresSafeArea())
            .navigationTitle("Workout")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    TopRightUtilityPill(onOpenSettings: onOpenSettings)
                }
            }
        }
    }
}
