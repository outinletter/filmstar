import CoreImage
import Observation
import Photos
import UIKit

@MainActor @Observable
final class PhotoModel {
    private(set) var data: Data?
    private(set) var thumbnails: [Film: UIImage] = [:]
    /// Sharper copies, made only once the user zooms into the film grid.
    private(set) var detailed: [Film: UIImage] = [:]
    /// Counts loaded photos, so views can tell one photo from the next.
    private(set) var photoNumber = 0
    private var detailRequested = false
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
            let input = try await FilmRenderer.shared.downsample(data, maxPixel: Runtime.isExtension ? 420 : 600)
            guard current == generation else { return }
            self.data = data
            thumbnails = [:]
            detailed = [:]
            detailRequested = false
            photoNumber = current
            aspect = input.extent.width / input.extent.height
            for film in Film.allCases {
                let image = try await FilmRenderer.shared.render(input, film: film, adjustments: Self.overview(film))
                guard current == generation else { return }
                thumbnails[film] = image
            }
        } catch {
            guard current == generation else { return }
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    /// - Parameter maxPixel: longer side of each copy; fourteen of these stay in memory.
    func loadDetail(maxPixel: Int) async {
        guard !detailRequested, let data else { return }
        detailRequested = true
        let current = generation
        // The small copies stay on screen if this fails, so there is nothing to report.
        guard let input = try? await FilmRenderer.shared.downsample(data, maxPixel: maxPixel) else { return }
        for film in Film.allCases {
            let image = try? await FilmRenderer.shared.render(input, film: film, adjustments: Self.overview(film))
            guard current == generation else { return }
            detailed[film] = image
        }
    }

    /// The overview shows only the film look, without extra edits.
    private static func overview(_ film: Film) -> Adjustments { Adjustments() }

    /// Drops the current photo and returns to the start; a load still running is ignored.
    func reset() {
        generation += 1
        data = nil
        thumbnails = [:]
        detailed = [:]
        detailRequested = false
        errorMessage = nil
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
