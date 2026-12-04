import SwiftUI

public struct WorkoutTabView: View {
    @Environment(DataStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme

    public init() {}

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
        }
    }
}
