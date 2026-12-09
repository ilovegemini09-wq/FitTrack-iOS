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
            .progressiveTopBarBlur()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Text("Workout")
                        .font(.system(size: layout.isCompactHeight ? 22 : 28, weight: .bold, design: .rounded))
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .hideSharedBackgroundIfAvailable()

                if #available(iOS 26.0, *) {
                    ToolbarItemGroup(placement: .topBarTrailing) {
                        TopRightUtilityToolbarButtons(onOpenSettings: onOpenSettings)
                    }
                } else {
                    ToolbarItem(placement: .topBarTrailing) {
                        TopRightUtilityPill(onOpenSettings: onOpenSettings)
                    }
                }
            }
            .background(AppTheme.canvasBackground(for: colorScheme).ignoresSafeArea())
        }
    }
}
