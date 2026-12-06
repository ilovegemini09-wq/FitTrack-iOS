import SwiftUI
import UIKit

public struct HomeDashboardView: View {
    @Environment(DataStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.responsiveLayout) private var layout

    @Binding public var isEditingBento: Bool

    @State private var selectedDetailItem: HomeBentoItem?
    @State private var showAddBlockSheet = false

    // Drag-to-reorder state
    @State private var draggingID: UUID?
    @State private var dragTranslation: CGSize = .zero
    @State private var dragStartFrame: CGRect?

    // Corner-handle resize state
    @State private var resizingID: UUID?
    @State private var resizePreviewSize: HomeBlockSize?

    public init(isEditingBento: Binding<Bool> = .constant(false)) {
        self._isEditingBento = isEditingBento
    }

    public var body: some View {
        let items = store.homeBentoItems
        let gridWidth = max(240, layout.usableWidth)
        let gridLayout = BentoGridLayoutEngine.computeLayout(items: items, containerWidth: gridWidth)

        Group {
            if items.isEmpty {
                emptyBentoState
            } else {
                ZStack(alignment: .topLeading) {
                    ForEach(Array(gridLayout.placements.enumerated()), id: \.element.id) { index, placement in
                        bentoBlockSlot(
                            index: index,
                            placement: placement,
                            gridLayout: gridLayout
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
        }
        .sheet(isPresented: $showAddBlockSheet) {
            AddBentoBlockSheet()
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
        gridLayout: BentoGridLayoutResult
    ) -> some View {
        let item = placement.item
        let isDraggingThis = draggingID == item.id
        let isResizingThis = resizingID == item.id
        let activeOffset = isDraggingThis ? dragTranslation : .zero

        let cardView = BentoBlockCardView(
            item: item,
            isEditing: isEditingBento,
            isDragging: isDraggingThis,
            isResizing: isResizingThis,
            previewSizeLabel: isResizingThis ? resizePreviewSize?.shortCode : nil,
            onRemove: {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                    store.removeHomeBentoBlock(id: item.id)
                }
            },
            onCycleSize: {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                    store.resizeHomeBentoBlock(id: item.id, to: item.size.nextCycledSize)
                }
            },
            onResizeDragChanged: { translation in
                handleResizeDragChanged(
                    item: item,
                    baseFrame: placement.frame,
                    translation: translation,
                    gridLayout: gridLayout
                )
            },
            onResizeDragEnded: {
                handleResizeDragEnded(item: item)
            }
        )
        .bentoJiggle(isEditing: isEditingBento, isDragging: isDraggingThis, index: index)
        .frame(width: placement.frame.width, height: placement.frame.height)
        .offset(
            x: placement.frame.minX + activeOffset.width,
            y: placement.frame.minY + activeOffset.height
        )
        .zIndex(isDraggingThis || isResizingThis ? 100 : 1)

        if isEditingBento {
            cardView
                .gesture(
                    DragGesture(minimumDistance: 4, coordinateSpace: .named("bentoGrid"))
                        .onChanged { value in
                            handleReorderDragChanged(
                                item: item,
                                baseFrame: placement.frame,
                                translation: value.translation,
                                gridLayout: gridLayout
                            )
                        }
                        .onEnded { _ in
                            endReorderDrag()
                        }
                )
        } else {
            cardView
                .onTapGesture {
                    let generator = UIImpactFeedbackGenerator(style: .light)
                    generator.impactOccurred()
                    selectedDetailItem = item
                }
                .gesture(
                    LongPressGesture(minimumDuration: 0.38)
                        .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .named("bentoGrid")))
                        .onChanged { value in
                            switch value {
                            case .first(true):
                                break
                            case .second(true, let drag):
                                if !isEditingBento {
                                    let generator = UIImpactFeedbackGenerator(style: .medium)
                                    generator.impactOccurred()
                                    withAnimation(.spring(response: 0.26, dampingFraction: 0.80)) {
                                        isEditingBento = true
                                    }
                                }
                                if let drag {
                                    handleReorderDragChanged(
                                        item: item,
                                        baseFrame: placement.frame,
                                        translation: drag.translation,
                                        gridLayout: gridLayout
                                    )
                                }
                            default:
                                break
                            }
                        }
                        .onEnded { _ in
                            endReorderDrag()
                        }
                )
        }
    }

    private func handleReorderDragChanged(
        item: HomeBentoItem,
        baseFrame: CGRect,
        translation: CGSize,
        gridLayout: BentoGridLayoutResult
    ) {
        if draggingID != item.id {
            draggingID = item.id
            dragStartFrame = baseFrame
        }
        dragTranslation = translation

        let originFrame = dragStartFrame ?? baseFrame
        let dragCenter = CGPoint(
            x: originFrame.midX + translation.width,
            y: originFrame.midY + translation.height
        )

        if let targetIdx = BentoGridLayoutEngine.targetIndex(
            forDragCenter: dragCenter,
            draggingID: item.id,
            placements: gridLayout.placements
        ) {
            let generator = UIImpactFeedbackGenerator(style: .light)
            generator.impactOccurred()
            withAnimation(.spring(response: 0.26, dampingFraction: 0.80)) {
                store.moveHomeBentoBlock(id: item.id, toIndex: targetIdx)
            }
        }
    }

    private func endReorderDrag() {
        withAnimation(.spring(response: 0.26, dampingFraction: 0.82)) {
            draggingID = nil
            dragTranslation = .zero
            dragStartFrame = nil
        }
    }

    private func handleResizeDragChanged(
        item: HomeBentoItem,
        baseFrame: CGRect,
        translation: CGSize,
        gridLayout: BentoGridLayoutResult
    ) {
        if resizingID != item.id {
            resizingID = item.id
            resizePreviewSize = item.size
        }
        let candidateSize = CGSize(
            width: max(80, baseFrame.width + translation.width),
            height: max(80, baseFrame.height + translation.height)
        )
        let snapped = BentoGridLayoutEngine.snappedSize(
            forPreviewSize: candidateSize,
            cellWidth: gridLayout.cellWidth,
            unitRowHeight: gridLayout.unitRowHeight
        )
        if snapped != resizePreviewSize {
            resizePreviewSize = snapped
            let generator = UIImpactFeedbackGenerator(style: .light)
            generator.impactOccurred()
            withAnimation(.spring(response: 0.26, dampingFraction: 0.82)) {
                store.resizeHomeBentoBlock(id: item.id, to: snapped)
            }
        }
    }

    private func handleResizeDragEnded(item: HomeBentoItem) {
        if let finalSize = resizePreviewSize {
            store.resizeHomeBentoBlock(id: item.id, to: finalSize)
        }
        resizingID = nil
        resizePreviewSize = nil
    }
}
