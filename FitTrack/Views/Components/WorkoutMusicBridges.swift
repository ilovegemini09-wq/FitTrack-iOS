@preconcurrency import AVKit
@preconcurrency import MediaPlayer
import SwiftUI
import UIKit

#if !targetEnvironment(simulator)
private final class CenteredVolumeContainerView: UIView {
    private let volumeView: MPVolumeView

    init(tintColor: UIColor) {
        self.volumeView = MPVolumeView(frame: .zero)
        super.init(frame: .zero)
        volumeView.showsVolumeSlider = true
        volumeView.tintColor = tintColor
        volumeView.backgroundColor = .clear
        backgroundColor = .clear
        addSubview(volumeView)
        applyTint(tintColor)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func applyTint(_ color: UIColor) {
        volumeView.tintColor = color
        if let slider = volumeView.subviews.first(where: { $0 is UISlider }) as? UISlider {
            slider.minimumTrackTintColor = color
            slider.maximumTrackTintColor = UIColor.label.withAlphaComponent(0.16)
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        volumeView.frame = bounds
        if let slider = volumeView.subviews.first(where: { $0 is UISlider }) as? UISlider {
            slider.frame.size.width = bounds.width
            slider.center = CGPoint(x: bounds.midX, y: bounds.midY)
        }
    }
}

private struct DeviceVolumeSliderRepresentable: UIViewRepresentable {
    let tintColor: UIColor

    func makeUIView(context: Context) -> CenteredVolumeContainerView {
        CenteredVolumeContainerView(tintColor: tintColor)
    }

    func updateUIView(_ uiView: CenteredVolumeContainerView, context: Context) {
        uiView.applyTint(tintColor)
    }
}
#endif

public struct SystemVolumeSliderView: View {
    @Environment(\.colorScheme) private var colorScheme
    @State private var simulatedVolume: Float

    public init(currentVolume: Float) {
        self._simulatedVolume = State(initialValue: currentVolume)
    }

    public var body: some View {
        #if targetEnvironment(simulator)
        Slider(value: $simulatedVolume, in: 0...1)
            .tint(AppTheme.adaptiveBlue(for: colorScheme))
            .frame(height: 30)
            .accessibilityLabel(L10n.string("Volume"))
        #else
        DeviceVolumeSliderRepresentable(
            tintColor: UIColor(AppTheme.adaptiveBlue(for: colorScheme))
        )
        .frame(height: 30)
        .accessibilityLabel(L10n.string("Volume"))
        #endif
    }
}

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
