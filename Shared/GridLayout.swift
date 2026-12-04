import CoreGraphics

/// Fits all film photos on one screen as large as possible without cropping.
enum GridLayout {
    struct Result: Equatable {
        var columns: Int
        /// Cells have the photo's aspect ratio, so there are no gaps inside them.
        var cell: CGSize
    }

    /// True when two photos look larger one above the other than side by side.
    static func stacksVertically(in size: CGSize, aspect: CGFloat, spacing: CGFloat) -> Bool {
        let stacked = min(size.width, (size.height - spacing) / 2 * aspect)
        let sideBySide = min((size.width - spacing) / 2, size.height * aspect)
        return stacked >= sideBySide
    }

    static func fit(count: Int, in size: CGSize, aspect: CGFloat, spacing: CGFloat) -> Result {
        var best = Result(columns: 1, cell: .zero)
        for columns in 1...max(1, count) {
            let rows = (count + columns - 1) / columns
            let maxWidth = (size.width - spacing * CGFloat(columns - 1)) / CGFloat(columns)
            let maxHeight = (size.height - spacing * CGFloat(rows - 1)) / CGFloat(rows)
            let width = min(maxWidth, maxHeight * aspect)
            if width > best.cell.width {
                best = Result(columns: columns, cell: CGSize(width: width, height: width / aspect))
            }
        }
        return best
    }
}
