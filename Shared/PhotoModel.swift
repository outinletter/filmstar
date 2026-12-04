import CoreImage
import Observation
import Photos
import UIKit

@MainActor @Observable
final class PhotoModel {
    private(set) var data: Data?
    private(set) var thumbnails: [Film: UIImage] = [:]
    private(set) var aspect: CGFloat = 1
    private(set) var isLoading = false
    var errorMessage: String?
    private var generation = 0

    func load(_ data: Data) async {
        generation += 1
        let current = generation
        isLoading = true
        errorMessage = nil
        do {
            let input = try await FilmRenderer.shared.downsample(data, maxPixel: 600)
            guard current == generation else { return }
            self.data = data
            thumbnails = [:]
            aspect = input.extent.width / input.extent.height
            for film in Film.allCases {
                let image = try await FilmRenderer.shared.render(input, film: film)
                guard current == generation else { return }
                thumbnails[film] = image
            }
        } catch {
            guard current == generation else { return }
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    func fail(_ error: Error) {
        isLoading = false
        errorMessage = error.localizedDescription
    }

    static func save(_ jpeg: Data) async throws {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else { throw PhotoError.saveDenied }
        try await PHPhotoLibrary.shared().performChanges { @Sendable in
            PHAssetCreationRequest.forAsset().addResource(with: .photo, data: jpeg, options: nil)
        }
    }
}
