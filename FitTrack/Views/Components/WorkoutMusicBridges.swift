@preconcurrency import AVKit
@preconcurrency import MediaPlayer
import SwiftUI
import UIKit

public struct AudioRoutePickerView: UIViewRepresentable {
    @Environment(\.colorScheme) private var colorScheme

    public init() {}

    public func makeUIView(context: Context) -> AVRoutePickerView {
        let picker = AVRoutePickerView(frame: .zero)
        picker.prioritizesVideoDevices = false
        picker.backgroundColor = .clear
        applyColors(to: picker)
        return picker
    }

    public func updateUIView(_ uiView: AVRoutePickerView, context: Context) {
        applyColors(to: uiView)
    }

    private func applyColors(to picker: AVRoutePickerView) {
        picker.tintColor = .label
        picker.activeTintColor = UIColor(AppTheme.adaptiveBlue(for: colorScheme))
    }
}

public struct AppleMusicPickerSheet: UIViewControllerRepresentable {
    public let onPick: @MainActor (MPMediaItemCollection) -> Void
    public let onCancel: @MainActor () -> Void

    public init(
        onPick: @escaping @MainActor (MPMediaItemCollection) -> Void,
        onCancel: @escaping @MainActor () -> Void
    ) {
        self.onPick = onPick
        self.onCancel = onCancel
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(onPick: onPick, onCancel: onCancel)
    }

    public func makeUIViewController(context: Context) -> MPMediaPickerController {
        let picker = MPMediaPickerController(mediaTypes: .music)
        picker.allowsPickingMultipleItems = true
        picker.showsCloudItems = true
        picker.showsItemsWithProtectedAssets = true
        picker.prompt = L10n.string("Pick songs or a playlist for your workout")
        picker.delegate = context.coordinator
        return picker
    }

    public func updateUIViewController(_ uiViewController: MPMediaPickerController, context: Context) {}

    public final class Coordinator: NSObject, MPMediaPickerControllerDelegate {
        private let onPick: @MainActor (MPMediaItemCollection) -> Void
        private let onCancel: @MainActor () -> Void

        init(
            onPick: @escaping @MainActor (MPMediaItemCollection) -> Void,
            onCancel: @escaping @MainActor () -> Void
        ) {
            self.onPick = onPick
            self.onCancel = onCancel
        }

        public func mediaPicker(
            _ mediaPicker: MPMediaPickerController,
            didPickMediaItems mediaItemCollection: MPMediaItemCollection
        ) {
            let pick = onPick
            MainActor.assumeIsolated {
                pick(mediaItemCollection)
                mediaPicker.dismiss(animated: true)
            }
        }

        public func mediaPickerDidCancel(_ mediaPicker: MPMediaPickerController) {
            let cancel = onCancel
            MainActor.assumeIsolated {
                cancel()
                mediaPicker.dismiss(animated: true)
            }
        }
    }
}
