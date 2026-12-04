import SwiftUI
import UIKit

/// Photos-style gestures: pinch and double-tap to zoom, tap, and swipes while not zoomed.
struct ZoomableImage: UIViewRepresentable {
    let image: UIImage
    let reduceMotion: Bool
    var onTap: () -> Void = {}
    /// Set to receive the tapped point in unit coordinates of the photo.
    var onTapPhoto: ((CGPoint) -> Void)?
    /// How long a touch must rest before `onHold` starts.
    var holdDelay: TimeInterval = 0.1
    /// Set to receive swipes (downward only without onDragDown) while not zoomed.
    var onSwipe: ((UISwipeGestureRecognizer.Direction) -> Void)?
    /// Set to follow a downward drag: distance, and whether the finger lifted (with velocity).
    var onDragDown: ((_ distance: CGFloat, _ endVelocity: CGFloat?) -> Void)?
    /// Set to be told when a touch-and-hold starts and ends.
    var onHold: ((Bool) -> Void)?

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> ZoomScrollView {
        let view = ZoomScrollView()
        view.delegate = context.coordinator
        let double = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.doubleTap))
        double.numberOfTapsRequired = 2
        let single = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.singleTap))
        single.require(toFail: double)
        view.addGestureRecognizer(double)
        view.addGestureRecognizer(single)
        if onSwipe != nil {
            // A followed drag replaces the downward swipe; both at once would compete.
            var directions: [UISwipeGestureRecognizer.Direction] = [.up, .left, .right]
            if onDragDown == nil { directions.append(.down) }
            for direction in directions {
                let swipe = UISwipeGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.swipe))
                swipe.direction = direction
                view.addGestureRecognizer(swipe)
            }
        }
        if onDragDown != nil {
            let drag = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.drag))
            drag.maximumNumberOfTouches = 1
            drag.delegate = context.coordinator
            view.addGestureRecognizer(drag)
        }
        if onHold != nil {
            let hold = UILongPressGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.hold))
            // Short enough to feel instant, long enough to ignore ordinary taps.
            hold.minimumPressDuration = holdDelay
            hold.delegate = context.coordinator
            view.addGestureRecognizer(hold)
        }
        return view
    }

    func updateUIView(_ view: ZoomScrollView, context: Context) {
        context.coordinator.parent = self
        for case let hold as UILongPressGestureRecognizer in view.gestureRecognizers ?? [] where onHold != nil {
            if hold.delegate === context.coordinator { hold.minimumPressDuration = holdDelay }
        }
        // A new crop changes the shape, so the old zoom position no longer applies.
        if let old = view.imageView.image?.size, abs(old.width / old.height - image.size.width / image.size.height) > 0.01 {
            view.zoomScale = 1
        }
        view.imageView.image = image
    }

    @MainActor final class Coordinator: NSObject, UIScrollViewDelegate, UIGestureRecognizerDelegate {
        var parent: ZoomableImage
        init(_ parent: ZoomableImage) { self.parent = parent }

        func viewForZooming(in scrollView: UIScrollView) -> UIView? { (scrollView as? ZoomScrollView)?.imageView }

        // Panning is only needed while zoomed; otherwise swipes must get the touches.
        func scrollViewDidZoom(_ scrollView: UIScrollView) {
            scrollView.isScrollEnabled = scrollView.zoomScale > 1.01
        }

        @objc func singleTap(_ gesture: UITapGestureRecognizer) {
            parent.onTap()
            guard let onTapPhoto = parent.onTapPhoto, let view = gesture.view as? ZoomScrollView,
                  let size = view.imageView.image?.size else { return }
            // The photo is aspect-fitted inside the image view.
            let bounds = view.imageView.bounds
            let scale = min(bounds.width / size.width, bounds.height / size.height)
            let shown = CGSize(width: size.width * scale, height: size.height * scale)
            let location = gesture.location(in: view.imageView)
            let point = CGPoint(x: (location.x - (bounds.width - shown.width) / 2) / shown.width,
                                y: (location.y - (bounds.height - shown.height) / 2) / shown.height)
            guard (0...1).contains(point.x), (0...1).contains(point.y) else { return }
            onTapPhoto(point)
        }

        @objc func doubleTap(_ gesture: UITapGestureRecognizer) {
            guard let view = gesture.view as? ZoomScrollView else { return }
            if view.zoomScale > 1.01 {
                view.setZoomScale(1, animated: !parent.reduceMotion)
            } else {
                let point = gesture.location(in: view.imageView)
                let size = CGSize(width: view.bounds.width / 3, height: view.bounds.height / 3)
                view.zoom(to: CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2,
                                     width: size.width, height: size.height), animated: !parent.reduceMotion)
            }
        }

        @objc func swipe(_ gesture: UISwipeGestureRecognizer) {
            guard let view = gesture.view as? UIScrollView, view.zoomScale <= 1.01 else { return }
            parent.onSwipe?(gesture.direction)
        }

        // So a quick hold never blocks dragging, panning or pinching that starts after it.
        func gestureRecognizer(_ gesture: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            gesture is UILongPressGestureRecognizer || other is UILongPressGestureRecognizer
        }

        // Only a mostly downward drag on an unzoomed photo counts.
        func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
            guard let pan = gesture as? UIPanGestureRecognizer, let view = pan.view as? UIScrollView else { return true }
            let velocity = pan.velocity(in: nil)
            return view.zoomScale <= 1.01 && velocity.y > abs(velocity.x)
        }

        @objc func drag(_ gesture: UIPanGestureRecognizer) {
            // Window coordinates, because the photo itself moves while dragging.
            let distance = max(0, gesture.translation(in: nil).y)
            switch gesture.state {
            case .changed: parent.onDragDown?(distance, nil)
            case .ended: parent.onDragDown?(distance, gesture.velocity(in: nil).y)
            case .cancelled, .failed: parent.onDragDown?(0, 0)
            default: break
            }
        }

        @objc func hold(_ gesture: UILongPressGestureRecognizer) {
            switch gesture.state {
            case .began: parent.onHold?(true)
            case .ended, .cancelled, .failed: parent.onHold?(false)
            default: break
            }
        }
    }
}

final class ZoomScrollView: UIScrollView {
    let imageView = UIImageView()
    private var laidOutSize = CGSize.zero

    override init(frame: CGRect) {
        super.init(frame: frame)
        maximumZoomScale = 5
        isScrollEnabled = false
        showsVerticalScrollIndicator = false
        showsHorizontalScrollIndicator = false
        contentInsetAdjustmentBehavior = .never
        imageView.contentMode = .scaleAspectFit
        addSubview(imageView)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        // Reset only when the screen size changes, such as on rotation.
        guard bounds.size != laidOutSize else { return }
        laidOutSize = bounds.size
        zoomScale = 1
        imageView.frame = CGRect(origin: .zero, size: bounds.size)
        contentSize = bounds.size
    }
}
