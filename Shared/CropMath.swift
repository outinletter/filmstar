import CoreGraphics

/// Crop rectangles in unit coordinates: (0, 0) is the top-left of the photo, (1, 1) the bottom-right.
enum CropMath {
    static let full = CGRect(x: 0, y: 0, width: 1, height: 1)
    static let minSide: CGFloat = 0.1

    enum Corner: CaseIterable {
        case topLeft, topRight, bottomLeft, bottomRight

        var isLeft: Bool { self == .topLeft || self == .bottomLeft }
        var isTop: Bool { self == .topLeft || self == .topRight }

        func point(of rect: CGRect) -> CGPoint {
            CGPoint(x: isLeft ? rect.minX : rect.maxX, y: isTop ? rect.minY : rect.maxY)
        }
    }

    /// The largest centered rectangle with the given pixel aspect ratio.
    static func centered(ratio: CGFloat, imageAspect: CGFloat) -> CGRect {
        let unit = ratio / imageAspect
        let width = min(1, unit)
        let height = min(1, 1 / unit)
        return CGRect(x: (1 - width) / 2, y: (1 - height) / 2, width: width, height: height)
    }

    static func moved(_ rect: CGRect, dx: CGFloat, dy: CGFloat) -> CGRect {
        CGRect(x: min(max(rect.minX + dx, 0), 1 - rect.width),
               y: min(max(rect.minY + dy, 0), 1 - rect.height),
               width: rect.width, height: rect.height)
    }

    /// Zooming into the photo shrinks the crop; the shape does not change.
    /// - Parameter anchor: the photo point that stays in place, such as between two fingers; nil is the center.
    static func zoomed(_ rect: CGRect, by scale: CGFloat, anchor: CGPoint? = nil) -> CGRect {
        guard scale > 0 else { return rect }
        // The largest and smallest factors that keep the crop inside the photo and not too small.
        let grow = min(1 / rect.width, 1 / rect.height)
        let shrink = min(1, minSide / min(rect.width, rect.height))
        let factor = min(max(1 / scale, shrink), grow)
        let size = CGSize(width: rect.width * factor, height: rect.height * factor)
        let fixed = anchor ?? CGPoint(x: rect.midX, y: rect.midY)
        let zoomed = CGRect(x: fixed.x - (fixed.x - rect.minX) * factor, y: fixed.y - (fixed.y - rect.minY) * factor,
                            width: size.width, height: size.height)
        return moved(zoomed, dx: 0, dy: 0)
    }

    /// Drags one corner while the opposite corner stays put. A non-nil ratio keeps the pixel aspect.
    static func resized(_ rect: CGRect, corner: Corner, to point: CGPoint, ratio: CGFloat?,
                        imageAspect: CGFloat) -> CGRect {
        let anchor = CGPoint(x: corner.isLeft ? rect.maxX : rect.minX, y: corner.isTop ? rect.maxY : rect.minY)
        let roomX = corner.isLeft ? anchor.x : 1 - anchor.x
        let roomY = corner.isTop ? anchor.y : 1 - anchor.y
        var width = corner.isLeft ? anchor.x - point.x : point.x - anchor.x
        var height = corner.isTop ? anchor.y - point.y : point.y - anchor.y
        width = min(max(width, minSide), roomX)
        height = min(max(height, minSide), roomY)
        if let ratio {
            let unit = ratio / imageAspect
            width = min(max(width, height * unit), roomX, roomY * unit)
            height = width / unit
        }
        return CGRect(x: corner.isLeft ? anchor.x - width : anchor.x,
                      y: corner.isTop ? anchor.y - height : anchor.y,
                      width: width, height: height)
    }
}
