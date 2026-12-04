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
    @State private var pinchStart: CGRect?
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
                // Dragging anywhere moves the photo, so the crop moves the opposite way.
                .gesture(drag { start, move, photo in
                    CropMath.moved(start, dx: -move.width / photo.width, dy: -move.height / photo.height)
                })
                .simultaneousGesture(pinch)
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

    private var pinch: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                let start = pinchStart ?? rect
                pinchStart = start
                // A finger that was dragging starts over after the pinch.
                dragStart = nil
                dragPhoto = nil
                frozenPhoto = nil
                rect = CropMath.zoomed(start, by: value.magnification)
            }
            .onEnded { _ in pinchStart = nil }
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
                guard pinchStart == nil else { return }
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
