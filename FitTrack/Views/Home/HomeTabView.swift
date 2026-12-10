import SwiftUI
import UIKit

public struct HomeTabView: View {
    @Environment(DataStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.responsiveLayout) private var layout

    public var activationToken: Int
    public var onOpenSettings: () -> Void

    @State private var isEditingBento: Bool = false
    @State private var isBentoGestureActive: Bool = false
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
            return L10n.string("Hold a block to move · Drag corner to resize")
        }
        return L10n.string("Weekly goal progress & training targets")
    }

    public var body: some View {
        NavigationStack {
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(subtitleText)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)

                    HomeDashboardView(
                        isEditingBento: $isEditingBento,
                        isBentoGestureActive: $isBentoGestureActive,
                        activationToken: activationToken
                    )
                }
                .responsivePageContainer(
                    layout,
                    topPadding: layout.isCompactHeight ? 6 : 10,
                    bottomPadding: layout.bottomScrollInset(
                        hasOngoingBar: store.activeDraft != nil,
                        hasRestTimer: false,
                        usesNativeTabBar: true
                    )
                )
            }
            .scrollDisabled(isBentoGestureActive)
            .softTopScrollEdgeEffect()
            .progressiveTopBarBlur()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Text("Home")
                        .font(.system(size: layout.isCompactHeight ? 22 : 28, weight: .bold, design: .rounded))
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .hideSharedBackgroundIfAvailable()

                if #available(iOS 26.0, *) {
                    ToolbarItemGroup(placement: .topBarTrailing) {
                        if isEditingBento {
                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                showAddBlockSheet = true
                            } label: {
                                Label("Add", systemImage: "plus")
                            }
                            .accessibilityLabel("Add Bento block")

                            Button(role: .confirm) {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
                                    isEditingBento = false
                                }
                            }
                            .accessibilityLabel("Done editing Home layout")
                        } else {
                            TopRightUtilityToolbarButtons(onOpenSettings: onOpenSettings)
                        }
                    }
                } else {
                    ToolbarItem(placement: .topBarTrailing) {
                        utilityPillView
                            .animation(.spring(response: 0.28, dampingFraction: 0.82), value: isEditingBento)
                    }
                }
            }
            .background(AppTheme.canvasBackground(for: colorScheme).ignoresSafeArea())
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
