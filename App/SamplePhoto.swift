#if DEBUG
import UIKit

/// A drawn scene used by UI tests and screenshots, so no real photo is needed.
enum SamplePhoto {
    static func data(portrait: Bool = false) -> Data {
        let size = portrait ? CGSize(width: 2400, height: 3600) : CGSize(width: 1200, height: 800)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: 0.9) { context in
            let cg = context.cgContext
            // The scene is drawn for 1200×800 and stretched to other shapes.
            cg.scaleBy(x: size.width / 1200, y: size.height / 800)
            let colors = [UIColor(red: 0.2, green: 0.4, blue: 0.75, alpha: 1).cgColor,
                          UIColor(red: 0.98, green: 0.72, blue: 0.4, alpha: 1).cgColor]
            let sky = CGGradient(colorsSpace: nil, colors: colors as CFArray, locations: nil)!
            cg.drawLinearGradient(sky, start: .zero, end: CGPoint(x: 0, y: 520), options: .drawsAfterEndLocation)
            UIColor(red: 1, green: 0.92, blue: 0.65, alpha: 1).setFill()
            cg.fillEllipse(in: CGRect(x: 760, y: 250, width: 180, height: 180))
            UIColor(red: 0.18, green: 0.42, blue: 0.22, alpha: 1).setFill()
            cg.fillEllipse(in: CGRect(x: -300, y: 430, width: 1200, height: 700))
            UIColor(red: 0.35, green: 0.55, blue: 0.2, alpha: 1).setFill()
            cg.fillEllipse(in: CGRect(x: 500, y: 520, width: 1100, height: 600))
            UIColor(red: 0.8, green: 0.1, blue: 0.1, alpha: 1).setFill()
            UIBezierPath(roundedRect: CGRect(x: 330, y: 560, width: 360, height: 120), cornerRadius: 50).fill()
            UIColor(white: 0.08, alpha: 1).setFill()
            cg.fillEllipse(in: CGRect(x: 370, y: 640, width: 90, height: 90))
            cg.fillEllipse(in: CGRect(x: 560, y: 640, width: 90, height: 90))
        }
    }
}
#endif
