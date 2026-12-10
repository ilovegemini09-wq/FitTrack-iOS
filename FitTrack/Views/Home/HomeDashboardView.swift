import SwiftUI
import UIKit

public struct HomeDashboardView: View {
    @Environment(DataStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.responsiveLayout) private var layout

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Binding public var isEditingBento: Bool
    @Binding public var isBentoGestureActive: Bool
    public var activationToken: Int

    @State private var selectedDetailItem: HomeBentoItem?
    @State private var showAddBlockSheet = false
    @State private var appearProgress: Double = 0
    @State private var hasAppeared = false
    @State private var lastAnimatedToken: Int = -1
    @State private var replayTask: Task<Void, Never>?
    @State private var pendingContextActionTask: Task<Void, Never>?
    @Namespace private var bentoZoomNamespace

    // Drag-to-reorder state
    @State private var draggingID: UUID?
    @State private var dragTranslation: CGSize = .zero
    @State private var dragStartFrame: CGRect?
    @State private var lastSwapPoint: CGPoint?
    @State private var lastEnteredEditModeAt: Date = .distantPast

    // Corner-handle resize state (live finger-tracking)
    @State private var resizingID: UUID?
    @State private var resizeStartFrame: CGRect?
    @State private var liveResizeRect: CGRect?
    @State private var resizePreviewSize: HomeBlockSize?

    public init(
        isEditingBento: Binding<Bool> = .constant(false),
        isBentoGestureActive: Binding<Bool> = .constant(false),
        activationToken: Int = 0
    ) {
        self._isEditingBento = isEditingBento
        self._isBentoGestureActive = isBentoGestureActive
        self.activationToken = activationToken
    }

    public var body: some View {
        let items = store.homeBentoItems
        let gridWidth = max(240, layout.usableWidth)
        let gridLayout = BentoGridLayoutEngine.computeLayout(items: items, containerWidth: gridWidth)

        Group {
            if items.isEmpty {
                emptyBentoState
            } else {
                BentoGridContainerLayout(gridWidth: gridWidth, totalHeight: gridLayout.totalHeight) {
                    if let resizingID,
                       let resizePreviewSize {
                        let previewItems = items.map { item in
                            var copy = item
                            if copy.id == resizingID {
                                copy.size = resizePreviewSize
                            }
                            return copy
                        }
                        let previewLayout = BentoGridLayoutEngine.computeLayout(
                            items: previewItems,
                            containerWidth: gridWidth
                        )
                        if let targetPlacement = previewLayout.placements.first(where: { $0.id == resizingID }) {
                            RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .fill(AppTheme.adaptiveBlue(for: colorScheme).opacity(0.08))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                                        .stroke(
                                            AppTheme.adaptiveBlue(for: colorScheme).opacity(0.45),
                                            style: StrokeStyle(lineWidth: 2, dash: [6, 5])
                                        )
                                )
                                .frame(width: targetPlacement.frame.width, height: targetPlacement.frame.height)
                                .layoutValue(key: BentoRectLayoutKey.self, value: targetPlacement.frame)
                                .animation(.spring(response: 0.24, dampingFraction: 0.82), value: resizePreviewSize)
                                .zIndex(0)
                        }
                    }

                    ForEach(Array(gridLayout.placements.enumerated()), id: \.element.id) { index, placement in
                        bentoBlockSlot(
                            index: index,
                            placement: placement,
                            gridLayout: gridLayout,
                            gridWidth: gridWidth
                        )
                    }
                }
                .coordinateSpace(name: "bentoGrid")
                .frame(width: gridWidth, height: gridLayout.totalHeight, alignment: .topLeading)
                .animation(.spring(response: 0.30, dampingFraction: 0.82), value: items)
            }
        }
        .sheet(item: $selectedDetailItem) { item in
            HomeMetricDetailSheet(item: item)
                .zoomSheetTransitionIfAvailable(sourceID: item.id, in: bentoZoomNamespace)
        }
        .sheet(isPresented: $showAddBlockSheet) {
            AddBentoBlockSheet()
        }
        .onAppear {
            if !hasAppeared {
                hasAppeared = true
                lastAnimatedToken = activationToken
                replayHomeAnimations()
            } else if activationToken > 0 && activationToken != lastAnimatedToken {
                lastAnimatedToken = activationToken
                replayHomeAnimations()
            } else {
                appearProgress = 1.0
            }
        }
        .onChange(of: activationToken) { _, newToken in
            guard newToken > 0, newToken != lastAnimatedToken else { return }
            lastAnimatedToken = newToken
            replayHomeAnimations()
        }
        .onChange(of: draggingID) { _, _ in
            isBentoGestureActive = (draggingID != nil || resizingID != nil)
        }
        .onChange(of: resizingID) { _, _ in
            isBentoGestureActive = (draggingID != nil || resizingID != nil)
        }
        .onChange(of: isEditingBento) { _, editing in
            if !editing {
                draggingID = nil
                dragTranslation = .zero
                dragStartFrame = nil
                lastSwapPoint = nil
                resizingID = nil
                resizeStartFrame = nil
                liveResizeRect = nil
                resizePreviewSize = nil
                isBentoGestureActive = false
            }
        }
        .onDisappear {
            pendingContextActionTask?.cancel()
            pendingContextActionTask = nil
            if replayTask != nil {
                replayTask?.cancel()
                replayTask = nil
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    appearProgress = 1.0
                }
            }
        }
    }

    private func replayHomeAnimations() {
        replayTask?.cancel()
        replayTask = nil
        if reduceMotion {
            appearProgress = 1.0
            return
        }
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) {
            appearProgress = 0
        }
        replayTask = Task { @MainActor in
            await Task.yield()
            try? await Task.sleep(for: .milliseconds(16))
            guard !Task.isCancelled else { return }
            withAnimation(.timingCurve(0.22, 1.0, 0.36, 1.0, duration: 0.75)) {
                appearProgress = 1.0
            }
            replayTask = nil
        }
    }

    private var emptyBentoState: some View {
        VStack(spacing: 12) {
            Image(systemName: "square.grid.2x2")
                .font(.system(size: 32, weight: .semibold))
                .foregroundStyle(.secondary)
            Text("No Home Blocks")
                .font(.headline)
            Text("Add metrics from the Bento library or restore the starter layout.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            HStack(spacing: 12) {
                Button("Add Block") { showAddBlockSheet = true }
                    .buttonStyle(.borderedProminent)
                Button("Reset Default") { store.resetHomeBentoLayout() }
                    .buttonStyle(.bordered)
            }
        }
        .padding(28)
        .frame(maxWidth: .infinity)
        .fitTrackCard(padding: 20)
    }

    @ViewBuilder
    private func bentoBlockSlot(
        index: Int,
        placement: BentoPlacedRect,
        gridLayout: BentoGridLayoutResult,
        gridWidth: CGFloat
    ) -> some View {
        let item = placement.item
        let isDraggingThis = draggingID == item.id
        let isResizingThis = resizingID == item.id

        let displayRect: CGRect = {
            if isResizingThis, let liveResizeRect {
                return liveResizeRect
            }
            if isDraggingThis {
                let origin = dragStartFrame ?? placement.frame
                return CGRect(
                    x: origin.minX + dragTranslation.width,
                    y: origin.minY + dragTranslation.height,
                    width: origin.width,
                    height: origin.height
                )
            }
            return placement.frame
        }()

        let cardView = BentoBlockCardView(
            item: item,
            isEditing: isEditingBento,
            isDragging: isDraggingThis,
            isResizing: isResizingThis,
            animProgress: appearProgress,
            activationToken: activationToken,
            onRemove: {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                    store.removeHomeBentoBlock(id: item.id)
                }
            },
            onResizeDragChanged: { translation in
                handleResizeDragChanged(
                    item: item,
                    baseFrame: placement.frame,
                    translation: translation,
                    gridLayout: gridLayout,
                    gridWidth: gridWidth
                )
            },
            onResizeDragEnded: {
                handleResizeDragEnded(item: item)
            },
            onHoldDragBegan: {
                beginReorderDrag(item: item, baseFrame: placement.frame)
            },
            onHoldDragChanged: { translation in
                handleReorderDragChanged(
                    item: item,
                    baseFrame: placement.frame,
                    translation: translation,
                    gridLayout: gridLayout,
                    gridWidth: gridWidth
                )
            },
            onHoldDragEnded: {
                endReorderDrag()
            }
        )
        .bentoJiggle(isEditing: isEditingBento, isDragging: isDraggingThis || isResizingThis, index: index)
        .frame(width: displayRect.width, height: displayRect.height)
        .transaction { tx in
            if isDraggingThis || isResizingThis {
                tx.animation = nil
            }
        }

        Group {
            if isEditingBento {
                cardView
            } else {
                cardView
                    .matchedZoomSourceIfAvailable(id: item.id, in: bentoZoomNamespace)
                    .onTapGesture {
                        guard !isEditingBento,
                              Date().timeIntervalSince(lastEnteredEditModeAt) > 0.6 else { return }
                        let generator = UIImpactFeedbackGenerator(style: .light)
                        generator.impactOccurred()
                        selectedDetailItem = item
                    }
                    .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .contextMenu {
                        ControlGroup {
                            Button {
                                resizeBlock(item, to: .square)
                            } label: {
                                Label("Small", systemImage: "rectangle.inset.topleft.filled")
                            }
                            .disabled(item.size == .square)

                            Button {
                                resizeBlock(item, to: .wide)
                            } label: {
                                Label("Wide", systemImage: "rectangle.tophalf.inset.filled")
                            }
                            .disabled(item.size == .wide)

                            Button {
                                resizeBlock(item, to: .large)
                            } label: {
                                Label("Large", systemImage: "rectangle.inset.filled")
                            }
                            .disabled(item.size == .large)
                        }
                        .menuActionDismissBehavior(.enabled)

                        Button {
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            runAfterContextMenuDismiss(delayMs: 280) {
                                lastEnteredEditModeAt = Date()
                                withAnimation(.spring(response: 0.28, dampingFraction: 0.80)) {
                                    isEditingBento = true
                                }
                            }
                        } label: {
                            Label("Edit Home Layout", systemImage: "apps.iphone")
                        }

                        Button(role: .destructive) {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            runAfterContextMenuDismiss(delayMs: 340) {
                                withAnimation(.spring(response: 0.30, dampingFraction: 0.82)) {
                                    store.removeHomeBentoBlock(id: item.id)
                                }
                            }
                        } label: {
                            Label("Remove Block", systemImage: "minus.circle")
                        }
                    }
            }
        }
        .layoutValue(key: BentoRectLayoutKey.self, value: displayRect)
        .zIndex(isDraggingThis || isResizingThis ? 100 : 1)
    }

    private func beginReorderDrag(item: HomeBentoItem, baseFrame: CGRect) {
        guard resizingID == nil else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        draggingID = item.id
        dragStartFrame = baseFrame
        dragTranslation = .zero
        lastSwapPoint = nil
    }

    private func handleReorderDragChanged(
        item: HomeBentoItem,
        baseFrame: CGRect,
        translation: CGSize,
        gridLayout: BentoGridLayoutResult,
        gridWidth: CGFloat
    ) {
        guard resizingID == nil else { return }

        if draggingID != item.id {
            draggingID = item.id
            dragStartFrame = baseFrame
            lastSwapPoint = nil
        }
        dragTranslation = translation

        let originFrame = dragStartFrame ?? baseFrame
        let dragCenter = CGPoint(
            x: originFrame.midX + translation.width,
            y: originFrame.midY + translation.height
        )

        if let lastSwapPoint {
            let movedDistance = hypot(dragCenter.x - lastSwapPoint.x, dragCenter.y - lastSwapPoint.y)
            if movedDistance < 20 {
                return
            }
        }

        if let targetIdx = BentoGridLayoutEngine.targetIndex(
            forDragCenter: dragCenter,
            draggingID: item.id,
            placements: gridLayout.placements,
            containerWidth: gridWidth
        ) {
            lastSwapPoint = dragCenter
            withAnimation(.spring(response: 0.26, dampingFraction: 0.82)) {
                store.moveHomeBentoBlock(id: item.id, toIndex: targetIdx)
            }
        }
    }

    private func endReorderDrag() {
        withAnimation(.spring(response: 0.26, dampingFraction: 0.82)) {
            draggingID = nil
            dragTranslation = .zero
            dragStartFrame = nil
            lastSwapPoint = nil
        }
    }

    private func handleResizeDragChanged(
        item: HomeBentoItem,
        baseFrame: CGRect,
        translation: CGSize,
        gridLayout: BentoGridLayoutResult,
        gridWidth: CGFloat
    ) {
        if resizingID != item.id {
            resizingID = item.id
            resizeStartFrame = baseFrame
            resizePreviewSize = item.size
        }
        let startFrame = resizeStartFrame ?? baseFrame
        let liveRect = BentoGridLayoutEngine.liveResizeFrame(
            startFrame: startFrame,
            translation: translation,
            cellWidth: gridLayout.cellWidth,
            unitRowHeight: gridLayout.unitRowHeight,
            containerWidth: gridWidth
        )
        liveResizeRect = liveRect

        let snapped = BentoGridLayoutEngine.snappedSize(
            forPreviewSize: liveRect.size,
            cellWidth: gridLayout.cellWidth,
            unitRowHeight: gridLayout.unitRowHeight
        )
        if snapped != resizePreviewSize {
            resizePreviewSize = snapped
            let generator = UIImpactFeedbackGenerator(style: .light)
            generator.impactOccurred()
        }
    }

    private func runAfterContextMenuDismiss(delayMs: Int, _ action: @escaping @MainActor () -> Void) {
        pendingContextActionTask?.cancel()
        pendingContextActionTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(delayMs))
            guard !Task.isCancelled else { return }
            action()
            pendingContextActionTask = nil
        }
    }

    private func resizeBlock(_ item: HomeBentoItem, to newSize: HomeBlockSize) {
        guard newSize != item.size else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        runAfterContextMenuDismiss(delayMs: 380) {
            withAnimation(.spring(response: 0.36, dampingFraction: 0.84)) {
                store.resizeHomeBentoBlock(id: item.id, to: newSize)
            }
        }
    }

    private func handleResizeDragEnded(item: HomeBentoItem) {
        let finalSize = resizePreviewSize ?? item.size
        withAnimation(.spring(response: 0.30, dampingFraction: 0.78)) {
            store.resizeHomeBentoBlock(id: item.id, to: finalSize)
            resizingID = nil
            resizeStartFrame = nil
            liveResizeRect = nil
            resizePreviewSize = nil
        }
    }
}

private struct BentoRectLayoutKey: LayoutValueKey {
    static let defaultValue: CGRect = .zero
}

private struct BentoGridContainerLayout: Layout {
    let gridWidth: CGFloat
    let totalHeight: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        CGSize(width: gridWidth, height: totalHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for subview in subviews {
            let rect = subview[BentoRectLayoutKey.self]
            subview.place(
                at: CGPoint(x: bounds.minX + rect.minX, y: bounds.minY + rect.minY),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: rect.width, height: rect.height)
            )
        }
    }
}
