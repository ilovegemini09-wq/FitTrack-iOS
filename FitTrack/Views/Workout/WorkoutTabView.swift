import SwiftUI

public struct WorkoutTabView: View {
    @Environment(DataStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.responsiveLayout) private var layout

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
            .floatingTabHeader {
                Text("Workout")
                    .font(.system(size: layout.isCompactHeight ? 24 : 32, weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)
            } trailing: {
                TopRightUtilityPill(onOpenSettings: onOpenSettings)
            }
            .background(AppTheme.canvasBackground(for: colorScheme).ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
        }
    }
}
