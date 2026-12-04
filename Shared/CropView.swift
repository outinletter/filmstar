import SwiftUI

/// Choose the part of the photo to keep. The frame stays put while the photo behind it is pinched
/// and dragged. "Free" also lets the corners change the frame's shape.
struct CropView: View {
    /// The uncropped photo with the current look applied.
    let image: UIImage
    let onDone: (CGRect?) -> Void

    private enum Preset: CaseIterable, Identifiable {
        case free, original, square, fourFive, threeTwo, sixteenNine
        var id: Self { self }

        var title: String {
            switch self {
            case .free: String(localized: "Free")
            case .original: String(localized: "Original")
            case .square: "1:1"
            case .fourFive: "5:4"
            case .threeTwo: "3:2"
            case .sixteenNine: "16:9"
            }
        }

        /// Long side divided by short side; nil for no constraint.
        var longRatio: CGFloat? {
            switch self {
            case .free, .original: nil
            case .square: 1
            case .fourFive: 5 / 4
            case .threeTwo: 3 / 2
            case .sixteenNine: 16 / 9
            }
        }
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var rect: CGRect
    @State private var preset = Preset.free
    @State private var portrait: Bool
    @State private var dragStart: CGRect?
    /// Finger travel already used up when the current drag baseline was taken.
    @State private var dragBase = CGSize.zero
    @State private var pinching = false
    /// A drag that began on a corner handle resizes the frame and must not also move the photo.
    @State private var panBlocked = false
    /// Where the photo sits while a corner is dragged, so it does not rescale under the finger.
    @State private var frozenPhoto: CGRect?
    /// Photo size at the start of a drag, used to turn finger travel into unit coordinates.
    @State private var dragPhoto: CGSize?
    @State private var canvasSize = CGSize.zero

    init(image: UIImage, crop: CGRect?, onDone: @escaping (CGRect?) -> Void) {
        self.image = image
        self.onDone = onDone
        _rect = State(initialValue: crop ?? CropMath.full)
        _portrait = State(initialValue: image.size.height > image.size.width)
    }

    private var imageAspect: CGFloat { image.size.width / image.size.height }

    private var ratio: CGFloat? {
        if preset == .original { return imageAspect }
        return preset.longRatio.map { portrait ? 1 / $0 : $0 }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 8) {
                GeometryReader { proxy in
                    canvas(proxy.size)
                        .onChange(of: proxy.size, initial: true) { _, size in canvasSize = size }
                }
                .contentShape(Rectangle())
                // As in Photos, one gesture can zoom and move the photo at the same time.
                .gesture(PhotoPan(onChange: pan))
                .gesture(PhotoPinch(onChange: pinch))
                .accessibilityElement()
                .accessibilityLabel("Photo to crop")
                .accessibilityHint("Pinch to zoom and drag to position")
                .accessibilityZoomAction { action in
                    rect = CropMath.zoomed(rect, by: action.direction == .zoomIn ? 1.25 : 0.8)
                }
                // Room for the corner handles at the screen edges.
                .padding(24)
                presets
            }
            .navigationTitle("Crop")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                        .keyboardShortcut(.cancelAction)
                }
                ToolbarItemGroup(placement: .primaryAction) {
                    Button("Reset", systemImage: "arrow.counterclockwise") {
                        preset = .free
                        rect = CropMath.full
                    }
                    .disabled(rect == CropMath.full)
                    Button("Done", systemImage: "checkmark") {
                        onDone(rect == CropMath.full ? nil : rect)
                        dismiss()
                    }
                    .keyboardShortcut(.defaultAction)
                }
            }
        }
        .preferredColorScheme(.dark)
        .sensoryFeedback(.selection, trigger: preset)
    }

    /// The photo's place in the canvas: scaled so the cropped part exactly fills a centered frame.
    private func photoPlacement(in available: CGSize) -> CGRect {
        let shape = rect.width * imageAspect / rect.height
        let width = min(available.width, available.height * shape)
        let frame = CGSize(width: width, height: width / shape)
        let photo = CGSize(width: frame.width / rect.width, height: frame.height / rect.height)
        return CGRect(x: (available.width - frame.width) / 2 - rect.minX * photo.width,
                      y: (available.height - frame.height) / 2 - rect.minY * photo.height,
                      width: photo.width, height: photo.height)
    }

    /// Moves the photo by the finger travel since the last call, so the crop moves the opposite way.
    private func pan(_ state: UIGestureRecognizer.State, _ start: CGPoint, _ delta: CGSize) {
        guard canvasSize != .zero else { return }
        let photo = photoPlacement(in: canvasSize)
        if state == .began { panBlocked = isOnHandle(start, photo: photo) }
        guard !panBlocked, state == .began || state == .changed, photo.width > 0, photo.height > 0 else { return }
        rect = CropMath.moved(rect, dx: -delta.width / photo.width, dy: -delta.height / photo.height)
    }

    /// Zooms by the change since the last call, keeping the point between the fingers in place.
    private func pinch(_ state: UIGestureRecognizer.State, _ location: CGPoint, _ scale: CGFloat) {
        pinching = state == .began || state == .changed
        guard pinching, canvasSize != .zero else { return }
        frozenPhoto = nil
        let photo = photoPlacement(in: canvasSize)
        rect = CropMath.zoomed(rect, by: scale, anchor: CGPoint(x: (location.x - photo.minX) / photo.width,
                                                                y: (location.y - photo.minY) / photo.height))
    }

    private func isOnHandle(_ point: CGPoint, photo: CGRect) -> Bool {
        guard preset == .free else { return false }
        let frame = CGRect(x: photo.minX + rect.minX * photo.width, y: photo.minY + rect.minY * photo.height,
                           width: rect.width * photo.width, height: rect.height * photo.height)
        return CropMath.Corner.allCases.contains {
            let corner = $0.point(of: frame)
            return abs(point.x - corner.x) <= 22 && abs(point.y - corner.y) <= 22
        }
    }

    private func canvas(_ available: CGSize) -> some View {
        let photo = frozenPhoto ?? photoPlacement(in: available)
        let frame = CGRect(x: photo.minX + rect.minX * photo.width, y: photo.minY + rect.minY * photo.height,
                           width: rect.width * photo.width, height: rect.height * photo.height)
        return ZStack(alignment: .topLeading) {
            Image(uiImage: image).resizable()
                .frame(width: photo.width, height: photo.height)
                .offset(x: photo.minX, y: photo.minY)
            // Dim what will be cut away.
            Path { path in
                path.addRect(CGRect(x: -24, y: -24, width: available.width + 48, height: available.height + 48))
                path.addRect(frame)
            }
            .fill(.black.opacity(0.6), style: FillStyle(eoFill: true))
            .allowsHitTesting(false)
            Rectangle()
                .strokeBorder(.white, lineWidth: 1)
                .frame(width: frame.width, height: frame.height)
                .offset(x: frame.minX, y: frame.minY)
                .allowsHitTesting(false)
            if preset == .free {
                ForEach(CropMath.Corner.allCases, id: \.self) { corner in
                    Circle()
                        .fill(.white)
                        .frame(width: 18, height: 18)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                        .position(corner.point(of: frame))
                        .gesture(drag(holding: photo) { start, move, photo in
                            let from = corner.point(of: start)
                            return CropMath.resized(start, corner: corner,
                                                    to: CGPoint(x: from.x + move.width / photo.width,
                                                                y: from.y + move.height / photo.height),
                                                    ratio: nil, imageAspect: imageAspect)
                        })
                }
            }
        }
        .frame(width: available.width, height: available.height, alignment: .topLeading)
        // The photo may extend past the frame into the margins, but not over the controls.
        .mask { Rectangle().padding(-24) }
    }

    /// - Parameter holding: keeps the photo where it is until the finger lifts, for corner drags.
    private func drag(holding: CGRect? = nil,
                      _ update: @escaping (CGRect, CGSize, CGSize) -> CGRect) -> some Gesture {
        DragGesture(coordinateSpace: .global)
            .onChanged { value in
                guard !pinching else { return }
                if dragStart == nil {
                    dragStart = rect
                    dragBase = value.translation
                    frozenPhoto = holding
                    dragPhoto = holding?.size
                }
                guard let start = dragStart, let size = dragPhoto ?? currentPhotoSize else { return }
                dragPhoto = size
                rect = update(start, CGSize(width: value.translation.width - dragBase.width,
                                            height: value.translation.height - dragBase.height), size)
            }
            .onEnded { _ in
                dragStart = nil
                dragPhoto = nil
                withAnimation(reduceMotion ? nil : .snappy) { frozenPhoto = nil }
            }
    }

    private var currentPhotoSize: CGSize? {
        canvasSize == .zero ? nil : photoPlacement(in: canvasSize).size
    }

    private var presets: some View {
        HStack(spacing: 8) {
            Button {
                portrait.toggle()
                apply(preset)
            } label: {
                Image(systemName: portrait ? "rectangle.portrait.rotate" : "rectangle.landscape.rotate")
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Switch portrait and landscape")
            .disabled(preset.longRatio == nil || preset == .square)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(Preset.allCases) { item in
                        Button { apply(item) } label: {
                            Text(item.title)
                                .font(.subheadline.weight(.semibold))
                                .padding(.horizontal, 12)
                                .frame(minWidth: 44, minHeight: 44)
                                .foregroundStyle(preset == item ? Color.accentColor : Color.secondary)
                        }
                        .accessibilityAddTraits(preset == item ? .isSelected : [])
                    }
                }
            }
        }
        .padding([.horizontal, .bottom], 8)
    }

    private func apply(_ item: Preset) {
        preset = item
        if let ratio { rect = CropMath.centered(ratio: ratio, imageAspect: imageAspect) }
    }
}

/// One- or two-finger drag that keeps going while the photo is pinched.
private struct PhotoPan: UIGestureRecognizerRepresentable {
    /// State, where the drag began, and the travel since the previous call.
    let onChange: (UIGestureRecognizer.State, CGPoint, CGSize) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> SimultaneousGestures { SimultaneousGestures() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.maximumNumberOfTouches = 2
        pan.delegate = context.coordinator
        return pan
    }

    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
        let travel = pan.translation(in: pan.view)
        let location = context.converter.localLocation
        onChange(pan.state, CGPoint(x: location.x - travel.x, y: location.y - travel.y),
                 CGSize(width: travel.x, height: travel.y))
        pan.setTranslation(.zero, in: pan.view)
    }
}

private struct PhotoPinch: UIGestureRecognizerRepresentable {
    /// State, the point between the fingers, and the scale since the previous call.
    let onChange: (UIGestureRecognizer.State, CGPoint, CGFloat) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> SimultaneousGestures { SimultaneousGestures() }

    func makeUIGestureRecognizer(context: Context) -> UIPinchGestureRecognizer {
        let pinch = UIPinchGestureRecognizer()
        pinch.delegate = context.coordinator
        return pinch
    }

    func handleUIGestureRecognizerAction(_ pinch: UIPinchGestureRecognizer, context: Context) {
        onChange(pinch.state, context.converter.localLocation, pinch.scale)
        pinch.scale = 1
    }
}

private final class SimultaneousGestures: NSObject, UIGestureRecognizerDelegate {
    func gestureRecognizer(_ gesture: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        // Only with each other; corner handles and system gestures keep their own turn.
        (gesture is UIPinchGestureRecognizer && other is UIPanGestureRecognizer)
            || (gesture is UIPanGestureRecognizer && other is UIPinchGestureRecognizer)
    }
}
