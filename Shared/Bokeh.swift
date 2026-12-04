import CoreImage
import CoreImage.CIFilterBuiltins
import Vision

/// Synthetic background blur: the subject is separated on the device and only the rest is blurred.
enum Bokeh {
    /// The subjects found in one photo.
    struct Subjects {
        fileprivate let result: VNInstanceMaskObservation
        fileprivate let handler: VNImageRequestHandler

        /// 0 is background; 1... are the subjects. The point is in unit coordinates from the top-left.
        func instance(at point: CGPoint) -> Int {
            let buffer = result.instanceMask
            CVPixelBufferLockBaseAddress(buffer, .readOnly)
            defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
            guard let base = CVPixelBufferGetBaseAddress(buffer) else { return 0 }
            let x = min(max(Int(point.x * CGFloat(CVPixelBufferGetWidth(buffer))), 0), CVPixelBufferGetWidth(buffer) - 1)
            let y = min(max(Int(point.y * CGFloat(CVPixelBufferGetHeight(buffer))), 0), CVPixelBufferGetHeight(buffer) - 1)
            return Int(base.load(fromByteOffset: y * CVPixelBufferGetBytesPerRow(buffer) + x, as: UInt8.self))
        }

        /// White where the chosen subject is. Without a point on a subject, every subject stays sharp.
        func mask(focus: CGPoint?) -> CIImage? {
            let chosen = focus.map { instance(at: $0) } ?? 0
            let instances = result.allInstances.contains(chosen) ? IndexSet(integer: chosen) : result.allInstances
            guard let buffer = try? result.generateScaledMaskForImage(forInstances: instances, from: handler)
            else { return nil }
            return CIImage(cvPixelBuffer: buffer)
        }
    }

    /// Nil when no subject is found.
    static func subjects(in image: CIImage) -> Subjects? {
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(ciImage: image)
        guard (try? handler.perform([request])) != nil, let result = request.results?.first,
              !result.allInstances.isEmpty else { return nil }
        return Subjects(result: result, handler: handler)
    }

    /// - Parameter strength: 1...10. The radius follows the image size, so preview and export match.
    static func apply(to image: CIImage, mask: CIImage, strength: Int) -> CIImage {
        let extent = image.extent
        let radius = Float(max(extent.width, extent.height)) * 0.0022 * Float(strength)

        // Cut the subject out before blurring, otherwise its colors bleed into a halo around it.
        let cut = CIFilter.blendWithMask()
        cut.inputImage = CIImage(color: .clear).cropped(to: extent)
        cut.backgroundImage = image
        cut.maskImage = mask
        guard let background = cut.outputImage else { return image }

        let blur = CIFilter.bokehBlur()
        blur.inputImage = background.clampedToExtent()
        blur.radius = radius
        blur.ringAmount = 0.2
        blur.softness = 1
        // Dividing by alpha fills the hole from the surrounding background only.
        // Deep inside a large subject nothing remains, so the photo itself backs it up.
        guard let blurred = blur.outputImage?.cropped(to: extent)
            .unpremultiplyingAlpha().settingAlphaOne(in: extent) else { return image }

        let compose = CIFilter.blendWithMask()
        compose.inputImage = image
        compose.backgroundImage = blurred
        compose.maskImage = mask
        return compose.outputImage?.cropped(to: extent) ?? image
    }
}
