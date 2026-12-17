import CoreImage
import CoreImage.CIFilterBuiltins
import ImageIO
import UIKit
import UniformTypeIdentifiers

/// Share extensions are ended by the system at a much lower memory use than the app, so they work smaller.
enum Runtime {
    static let isExtension = Bundle.main.bundleURL.pathExtension == "appex"
}

enum PhotoError: LocalizedError, Equatable {
    case unreadable, renderFailed, saveDenied

    var errorDescription: String? {
        switch self {
        case .unreadable: String(localized: "This photo could not be opened. Try another photo.")
        case .renderFailed: String(localized: "The effect could not be applied. Try a smaller photo.")
        case .saveDenied: String(localized: "Allow adding photos in Settings, then try again.")
        }
    }
}

actor FilmRenderer {
    static let shared = FilmRenderer()
    private let context = CIContext(options: Runtime.isExtension
        // Eight bits per channel halves the working memory of every render.
        ? [.cacheIntermediates: false, .workingFormat: NSNumber(value: CIFormat.RGBA8.rawValue)]
        : [.cacheIntermediates: false])
    /// Building a lookup table is the slow part, so reuse them while the user scrolls through films.
    private var cubes: [String: Data] = [:]

    /// Finding subjects is slow, so keep the last results with the image they belong to.
    private var analyses: [(image: CIImage, subjects: Bokeh.Subjects?)] = []

    private func subjects(_ image: CIImage) -> Bokeh.Subjects? {
        if let hit = analyses.first(where: { $0.image === image }) { return hit.subjects }
        let found = Bokeh.subjects(in: image)
        analyses.append((image, found))
        if analyses.count > 3 { analyses.removeFirst() }
        return found
    }

    func hasSubject(_ image: CIImage) -> Bool { subjects(image) != nil }

    func isSubject(_ image: CIImage, at point: CGPoint) -> Bool { (subjects(image)?.instance(at: point) ?? 0) > 0 }

    private func cubeData(_ film: Film, _ a: Adjustments) -> Data {
        let key = "\(film.rawValue) \(a.wbRed) \(a.wbBlue) \(a.colorChrome) \(a.chromeBlue) \(a.exposure) \(a.contrast) \(a.highlights) \(a.shadows) \(a.saturation) \(a.fade) \(a.tone) \(a.monoFilter) \(a.monoToning)"
        if let data = cubes[key] { return data }
        let data = ColorMath.cube(film: film, adjustments: a)
        if cubes.count >= (Runtime.isExtension ? 6 : 32) { cubes.removeAll() }
        cubes[key] = data
        return data
    }

    /// Decodes a downsampled, upright copy without loading the full image into memory.
    func downsample(_ data: Data, maxPixel: Int) throws -> CIImage {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { throw PhotoError.unreadable }
        return CIImage(cgImage: image)
    }

    func render(_ input: CIImage, film: Film, adjustments: Adjustments = Adjustments()) throws -> UIImage {
        let output = process(input, film: film, adjustments: adjustments)
        guard let image = context.createCGImage(output, from: output.extent) else { throw PhotoError.renderFailed }
        return UIImage(cgImage: image)
    }

    /// Exports a JPEG that keeps the capture information of the source photo.
    /// - Parameter keepLocation: false removes GPS data, for photos that leave the device.
    func jpeg(from data: Data, film: Film, adjustments: Adjustments, maxPixel: Int,
              keepLocation: Bool = true) throws -> Data {
        let input = try downsample(data, maxPixel: maxPixel)
        let output = process(input, film: film, adjustments: adjustments)
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let result = NSMutableData()
        guard let image = context.createCGImage(output, from: output.extent, format: .RGBA8, colorSpace: space),
              let destination = CGImageDestinationCreateWithData(result, UTType.jpeg.identifier as CFString, 1, nil)
        else { throw PhotoError.renderFailed }
        var properties = Self.metadata(of: data, keepLocation: keepLocation)
        properties[kCGImageDestinationLossyCompressionQuality] = 0.95
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw PhotoError.renderFailed }
        return result as Data
    }

    private static func metadata(of data: Data, keepLocation: Bool) -> [CFString: Any] {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let all = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] else { return [:] }
        var kept: [CFString: Any] = [:]
        for key in [kCGImagePropertyExifDictionary, kCGImagePropertyTIFFDictionary, kCGImagePropertyIPTCDictionary] {
            kept[key] = all[key]
        }
        if keepLocation { kept[kCGImagePropertyGPSDictionary] = all[kCGImagePropertyGPSDictionary] }
        // The pixels are already upright and resized, so stale size and rotation tags must go.
        if var tiff = kept[kCGImagePropertyTIFFDictionary] as? [CFString: Any] {
            tiff[kCGImagePropertyTIFFOrientation] = 1
            kept[kCGImagePropertyTIFFDictionary] = tiff
        }
        if var exif = kept[kCGImagePropertyExifDictionary] as? [CFString: Any] {
            exif[kCGImagePropertyExifPixelXDimension] = nil
            exif[kCGImagePropertyExifPixelYDimension] = nil
            kept[kCGImagePropertyExifDictionary] = exif
        }
        kept[kCGImagePropertyOrientation] = 1
        return kept
    }

    private func process(_ source: CIImage, film: Film, adjustments a: Adjustments) -> CIImage {
        // Blur before cropping and grain: the whole photo finds the subject best, and grain stays sharp.
        var focused = source
        if let strength = a.bokeh, strength > 0, let mask = subjects(source)?.mask(focus: a.focus) {
            focused = Bokeh.apply(to: source, mask: mask, strength: strength)
        }
        let input = Self.cropped(focused, to: a.crop)
        let extent = input.extent
        let cube = CIFilter.colorCubeWithColorSpace()
        cube.inputImage = input
        cube.cubeDimension = 32
        cube.cubeData = cubeData(film, a)
        cube.colorSpace = CGColorSpace(name: CGColorSpace.sRGB)
        var image = cube.outputImage ?? input

        // Radii scale with resolution so preview and export look alike.
        let unit = max(extent.width, extent.height) / 2000
        if a.vignette > 0 {
            image = image.applyingFilter("CIVignetteEffect", parameters: [
                "inputCenter": CIVector(x: extent.midX, y: extent.midY),
                "inputRadius": hypot(extent.width, extent.height) * 0.45,
                "inputIntensity": Double(a.vignette) * 0.1,
                "inputFalloff": 0.5,
            ])
        }
        // The film's own sharpening adds to the chosen amount; fineness and threshold use the film's when unset.
        let amount = Float(a.sharpness) * 0.2 + film.look.sharpen
        let fineness = a.sharpFineness != 0 ? a.sharpFineness : film.look.fineness
        let threshold = a.sharpThreshold != 0 ? a.sharpThreshold : film.look.threshold
        if amount > 0 {
            let sharpen = CIFilter.sharpenLuminance()
            sharpen.inputImage = image
            sharpen.sharpness = amount
            sharpen.radius = Float(1.7 * unit * pow(1.3, Double(fineness)))
            if threshold > 0, let sharpened = sharpen.outputImage {
                // Only edges stronger than the threshold take the sharpened pixels.
                let level = CGFloat(threshold) * 0.02
                let mask = image.applyingFilter("CIEdges", parameters: [kCIInputIntensityKey: 6])
                    .applyingFilter("CIColorMatrix", parameters: [
                        "inputRVector": CIVector(x: 10, y: 0, z: 0, w: 0), "inputGVector": CIVector(x: 10, y: 0, z: 0, w: 0),
                        "inputBVector": CIVector(x: 10, y: 0, z: 0, w: 0), "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0),
                        "inputBiasVector": CIVector(x: -level * 10, y: -level * 10, z: -level * 10, w: 1)])
                    .applyingGaussianBlur(sigma: 1.5 * unit)
                    .cropped(to: extent)
                let blend = CIFilter.blendWithMask()
                blend.inputImage = sharpened
                blend.backgroundImage = image
                blend.maskImage = mask
                image = blend.outputImage ?? sharpened
            } else {
                image = sharpen.outputImage ?? image
            }
        } else if a.sharpness < 0 {
            image = image.clampedToExtent()
                .applyingGaussianBlur(sigma: Double(-a.sharpness) * 0.35 * unit)
                .cropped(to: extent)
        }
        // A film's own grain and the chosen strength do not add up; the stronger one shows.
        let grain = max(0.042 * CGFloat(a.grain), CGFloat(film.look.grain))
        if grain > 0 { image = addGrain(to: image, amount: grain, large: a.largeGrain, unit: unit) }
        return image.cropped(to: extent)
    }

    private static func cropped(_ image: CIImage, to crop: CGRect?) -> CIImage {
        guard let crop else { return image }
        let e = image.extent
        // Core Image counts y from the bottom; whole pixels avoid soft edges.
        let area = CGRect(x: e.minX + crop.minX * e.width, y: e.minY + (1 - crop.maxY) * e.height,
                          width: crop.width * e.width, height: crop.height * e.height)
            .integral.intersection(e)
        return image.cropped(to: area)
            .transformed(by: CGAffineTransform(translationX: -area.minX, y: -area.minY))
    }

    private func addGrain(to image: CIImage, amount: CGFloat, large: Bool, unit: CGFloat) -> CIImage {
        guard let noise = CIFilter.randomGenerator().outputImage else { return image }
        let scale = max(1, (large ? 2.6 : 1.5) * unit)
        // Gray noise centered on 0.5, so soft light keeps overall brightness.
        let row = CIVector(x: amount, y: 0, z: 0, w: 0)
        let bias = (1 - amount) / 2
        // The random alpha must go first, or the color matrix divides by it and leaves white specks.
        let gray = noise
            .premultiplyingAlpha()
            .settingAlphaOne(in: .infinite)
            .transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            .applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": row, "inputGVector": row, "inputBVector": row,
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0),
                "inputBiasVector": CIVector(x: bias, y: bias, z: bias, w: 1),
            ])
            .cropped(to: image.extent)
        let blend = CIFilter.softLightBlendMode()
        blend.inputImage = gray
        blend.backgroundImage = image
        return blend.outputImage ?? image
    }
}
