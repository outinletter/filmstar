import SwiftUI
import UIKit

/// The film photos as one surface that scrolls and zooms like a photo; a tap chooses a film.
struct ZoomableFilmGrid: UIViewRepresentable {
    struct Layout: Equatable {
        var columns: Int
        var cell: CGSize
        /// Fit to screen centers the grid; column layouts start at the top.
        var fitsScreen: Bool
        var films: [Film]
    }

    let layout: Layout
    let images: [Film: UIImage]
    /// Zoom and position return to the start when this changes, such as for another photo.
    let photoNumber: Int
    var onZoom: () -> Void
    var onSelect: (Film) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> FilmGridScrollView {
        let view = FilmGridScrollView()
        view.delegate = context.coordinator
        return view
    }

    func updateUIView(_ view: FilmGridScrollView, context: Context) {
        context.coordinator.parent = self
        view.onSelect = onSelect
        view.show(layout, images: images, photoNumber: photoNumber)
    }

    @MainActor final class Coordinator: NSObject, UIScrollViewDelegate {
        var parent: ZoomableFilmGrid
        init(_ parent: ZoomableFilmGrid) { self.parent = parent }

        func viewForZooming(in scrollView: UIScrollView) -> UIView? { (scrollView as? FilmGridScrollView)?.board }

        func scrollViewWillBeginZooming(_ scrollView: UIScrollView, with view: UIView?) { parent.onZoom() }

        // Redraw the names at the new size so they stay sharp.
        func scrollViewDidEndZooming(_ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat) {
            (scrollView as? FilmGridScrollView)?.sharpenNames(for: scale)
        }
    }
}

final class FilmGridScrollView: UIScrollView {
    let board = UIView()
    var onSelect: (Film) -> Void = { _ in }
    private var tiles: [Film: FilmTile] = [:]
    private var layout: ZoomableFilmGrid.Layout?
    private var photoNumber = 0
    private var arranged: (screen: CGSize, layout: ZoomableFilmGrid.Layout?) = (.zero, nil)

    override init(frame: CGRect) {
        super.init(frame: frame)
        maximumZoomScale = 4
        showsVerticalScrollIndicator = false
        showsHorizontalScrollIndicator = false
        contentInsetAdjustmentBehavior = .never
        delaysContentTouches = true
        // Three fingers are left for changing the column count.
        panGestureRecognizer.maximumNumberOfTouches = 2
        addSubview(board)
        // Only a brief single-finger tap chooses a film; a slide or a multi-finger move never does.
        let tap = UITapGestureRecognizer(target: self, action: #selector(tapped(_:)))
        tap.numberOfTouchesRequired = 1
        tap.cancelsTouchesInView = false
        addGestureRecognizer(tap)
    }

    @objc private func tapped(_ tap: UITapGestureRecognizer) {
        guard tap.state == .ended, !isDragging, !isDecelerating, !isZooming, !isZoomBouncing else { return }
        let point = tap.location(in: board)
        if let film = tiles.first(where: { !$0.value.isHidden && $0.value.frame.contains(point) })?.key {
            onSelect(film)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    // A scroll or pinch that starts on a photo must not count as a tap on it.
    override func touchesShouldCancel(in view: UIView) -> Bool { true }

    func show(_ layout: ZoomableFilmGrid.Layout, images: [Film: UIImage], photoNumber: Int) {
        if self.photoNumber != photoNumber {
            self.photoNumber = photoNumber
            arranged.layout = nil
        }
        self.layout = layout
        for film in layout.films {
            let tile = tiles[film] ?? makeTile(film)
            tile.image = images[film]
        }
        for (film, tile) in tiles { tile.isHidden = !layout.films.contains(film) }
        setNeedsLayout()
    }

    private func makeTile(_ film: Film) -> FilmTile {
        let tile = FilmTile(film: film)
        tile.isUserInteractionEnabled = false
        tile.onActivate = { [weak self] in self?.onSelect(film) }
        tiles[film] = tile
        board.addSubview(tile)
        return tile
    }

    func sharpenNames(for scale: CGFloat) {
        for tile in tiles.values { tile.nameScale = traitCollection.displayScale * max(1, scale) }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        // Only when the screen or the layout changes; scrolling and zooming lay out too.
        guard let layout, bounds.width > 0, bounds.size != arranged.screen || layout != arranged.layout else { return }
        arranged = (bounds.size, layout)
        zoomScale = 1

        let spacing: CGFloat = 2
        let columns = max(layout.columns, 1)
        let rows = (layout.films.count + columns - 1) / columns
        let grid = CGSize(width: CGFloat(columns) * layout.cell.width + CGFloat(columns - 1) * spacing,
                          height: CGFloat(rows) * layout.cell.height + CGFloat(rows - 1) * spacing)
        let size = CGSize(width: bounds.width, height: layout.fitsScreen ? bounds.height : max(grid.height, 1))
        let origin = CGPoint(x: (size.width - grid.width) / 2,
                             y: layout.fitsScreen ? (size.height - grid.height) / 2 : 0)
        board.frame = CGRect(origin: .zero, size: size)
        for (index, film) in layout.films.enumerated() {
            tiles[film]?.frame = CGRect(x: origin.x + CGFloat(index % columns) * (layout.cell.width + spacing),
                                        y: origin.y + CGFloat(index / columns) * (layout.cell.height + spacing),
                                        width: layout.cell.width, height: layout.cell.height)
        }
        contentSize = size
        contentOffset = .zero
        sharpenNames(for: 1)
    }
}

/// One film's photo with its name on a dark strip.
final class FilmTile: UIControl {
    private let imageView = UIImageView()
    private let name = UILabel()
    private let strip = UIView()
    private let spinner = UIActivityIndicatorView(style: .medium)
    var onActivate: () -> Void = {}

    override func accessibilityActivate() -> Bool { onActivate(); return true }

    init(film: Film) {
        super.init(frame: .zero)
        imageView.contentMode = .scaleAspectFit
        strip.backgroundColor = UIColor.black.withAlphaComponent(0.55)
        name.text = film.name
        name.textColor = .white
        name.textAlignment = .center
        name.adjustsFontSizeToFitWidth = true
        name.minimumScaleFactor = 0.6
        let base = UIFont.systemFont(ofSize: 11, weight: .semibold)
        name.font = UIFontMetrics(forTextStyle: .caption2).scaledFont(for: base, maximumPointSize: 16)
        name.adjustsFontForContentSizeCategory = true
        for view in [imageView, strip, name, spinner] {
            view.isUserInteractionEnabled = false
            addSubview(view)
        }
        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityLabel = "\(film.name). \(film.summary)"
        accessibilityIdentifier = "film-\(film.rawValue)"
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    var image: UIImage? {
        didSet {
            imageView.image = image
            if image == nil { spinner.startAnimating() } else { spinner.stopAnimating() }
        }
    }

    var nameScale: CGFloat = 1 {
        didSet { name.contentScaleFactor = nameScale }
    }

    override var isHighlighted: Bool {
        didSet { alpha = isHighlighted ? 0.6 : 1 }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        imageView.frame = bounds
        spinner.center = CGPoint(x: bounds.midX, y: bounds.midY)
        let height = min(bounds.height, ceil(name.font.lineHeight))
        strip.frame = CGRect(x: 0, y: bounds.height - height, width: bounds.width, height: height)
        name.frame = strip.frame.insetBy(dx: 4, dy: 0)
    }
}
