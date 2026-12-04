import ImageIO
import SwiftUI

/// Details of the original photo. The original is a reference, so it has no editing controls.
struct PhotoInfo: Equatable {
    var width: Int?
    var height: Int?
    var date: String?
    var camera: String?
    var lens: String?
    var exposure: String?
    var bytes: Int

    init(data: Data) {
        bytes = data.count
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let all = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] else { return }
        let tiff = all[kCGImagePropertyTIFFDictionary] as? [CFString: Any] ?? [:]
        let exif = all[kCGImagePropertyExifDictionary] as? [CFString: Any] ?? [:]
        width = all[kCGImagePropertyPixelWidth] as? Int
        height = all[kCGImagePropertyPixelHeight] as? Int
        // Orientations 5...8 are rotated by 90 degrees.
        if let orientation = all[kCGImagePropertyOrientation] as? Int, orientation >= 5 {
            (width, height) = (height, width)
        }
        camera = tiff[kCGImagePropertyTIFFModel] as? String
        lens = exif[kCGImagePropertyExifLensModel] as? String
        if let raw = exif[kCGImagePropertyExifDateTimeOriginal] as? String {
            let parser = DateFormatter()
            parser.locale = Locale(identifier: "en_US_POSIX")
            parser.dateFormat = "yyyy:MM:dd HH:mm:ss"
            date = parser.date(from: raw)?.formatted(date: .long, time: .shortened)
        }
        var parts: [String] = []
        if let time = exif[kCGImagePropertyExifExposureTime] as? Double, time > 0 {
            parts.append(time < 1 ? "1/\(Int((1 / time).rounded()))s" : "\(time.formatted())s")
        }
        if let f = exif[kCGImagePropertyExifFNumber] as? Double { parts.append("ƒ\(f.formatted())") }
        if let iso = (exif[kCGImagePropertyExifISOSpeedRatings] as? [Int])?.first { parts.append("ISO \(iso)") }
        exposure = parts.isEmpty ? nil : parts.joined(separator: "  ")
    }
}

struct PhotoInfoView: View {
    let info: PhotoInfo
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if let date = info.date { LabeledContent("Date taken", value: date) }
                if let width = info.width, let height = info.height {
                    LabeledContent("Dimensions", value: "\(width) × \(height)")
                }
                LabeledContent("File size", value: Int64(info.bytes).formatted(.byteCount(style: .file)))
                if let camera = info.camera { LabeledContent("Camera", value: camera) }
                if let lens = info.lens { LabeledContent("Lens", value: lens) }
                if let exposure = info.exposure { LabeledContent("Exposure", value: exposure) }
            }
            .navigationTitle("Photo Info")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}
