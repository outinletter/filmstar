import SwiftUI
import UIKit

/// A horizontal slide with three fingers. Vertical movement is left to scrolling.
struct ColumnSwipeGesture: UIGestureRecognizerRepresentable {
    /// +1 for a slide to the left (next option), -1 for a slide to the right.
    let onSwipe: (Int) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.minimumNumberOfTouches = 3
        pan.maximumNumberOfTouches = 3
        pan.delegate = context.coordinator
        return pan
    }

    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
        guard pan.state == .ended else { return }
        let move = pan.translation(in: pan.view)
        guard abs(move.x) > 60, abs(move.x) > abs(move.y) * 1.5 else { return }
        onSwipe(move.x < 0 ? 1 : -1)
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        // Pinch and scroll keep working alongside the slide.
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
    }
}
