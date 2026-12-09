import SwiftUI
import UIKit

public struct HomeTabView: View {
    @Environment(DataStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.responsiveLayout) private var layout

    public var activationToken: Int
    public var onOpenSettings: () -> Void

    @State private var isEditingBento: Bool = false
    @State private var showAddBlockSheet: Bool = false

    public init(
        activationToken: Int = 0,
        onOpenSettings: @escaping () -> Void = {}
    ) {
        self.activationToken = activationToken
        self.onOpenSettings = onOpenSettings
    }

    private var subtitleText: String {
        if isEditingBento {
            return "Drag to reorder · Tap S/W/L or drag corner to resize"
        }
        return "Weekly goal progress & training targets"
    }

    public var body: some View {
        NavigationStack {
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(subtitleText)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)

                    HomeDashboardView(isEditingBento: $isEditingBento, activationToken: activationToken)
                }
                .responsivePageContainer(
                    layout,
                    topPadding: 12,
                    bottomPadding: layout.bottomScrollInset(
                        hasOngoingBar: store.activeDraft != nil,
                        hasRestTimer: false,
                        usesNativeTabBar: true
                    )
                )
            }
            .softTopScrollEdgeEffect()
            .floatingTabHeader {
                Text("Home")
                    .font(.system(size: layout.isCompactHeight ? 24 : 32, weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)
            } trailing: {
                utilityPillView
                    .animation(.spring(response: 0.28, dampingFraction: 0.82), value: isEditingBento)
            }
            .background(AppTheme.canvasBackground(for: colorScheme).ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showAddBlockSheet) {
                AddBentoBlockSheet()
            }
        }
    }

    @ViewBuilder
    private var utilityPillView: some View {
        if isEditingBento {
            BentoEditUtilityPill(
                onAdd: { showAddBlockSheet = true },
                onDone: {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
                        isEditingBento = false
                    }
                }
            )
            .transition(.scale(scale: 0.92).combined(with: .opacity))
        } else {
            TopRightUtilityPill(onOpenSettings: onOpenSettings)
                .transition(.scale(scale: 0.92).combined(with: .opacity))
        }
    }
}
