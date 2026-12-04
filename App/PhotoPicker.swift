import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// The system picker hosted directly, so SwiftUI updates never reconfigure it while the user scrolls.
/// It needs no photo library permission.
struct PhotoPicker: UIViewControllerRepresentable {
    /// Nil means the user cancelled.
    let onFinish: (NSItemProvider?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var configuration = PHPickerConfiguration()
        configuration.filter = .images
        configuration.preferredAssetRepresentationMode = .current
        let picker = PHPickerViewController(configuration: configuration)
        picker.delegate = context.coordinator
        return picker
    }

    // Intentionally empty: changing the picker would reset its scroll position.
    func updateUIViewController(_ picker: PHPickerViewController, context: Context) {}

    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        private let onFinish: (NSItemProvider?) -> Void
        init(onFinish: @escaping (NSItemProvider?) -> Void) { self.onFinish = onFinish }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            onFinish(results.first?.itemProvider)
        }
    }
}

extension NSItemProvider {
    @MainActor func imageData() async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            _ = loadDataRepresentation(for: .image) { @Sendable data, _ in
                if let data {
                    continuation.resume(returning: data)
                } else {
                    continuation.resume(throwing: PhotoError.unreadable)
                }
            }
        }
    }
}
