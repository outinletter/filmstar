import CoreImage
import SwiftUI
import UniformTypeIdentifiers

/// Full-screen film editor: the photo gets the space, one tool is adjusted at a time.
struct DetailView: View {
    let data: Data
    let allowsRecipes: Bool
    let exportMaxPixel: Int
    /// The values the editor opened with, and where Done sends the result.
    private let initial: Recipe
    private let onDone: (Recipe) -> Void
    @ScaledMetric(relativeTo: .caption) private var panelHeight: CGFloat = 140

    private enum Tool: String, CaseIterable, Identifiable {
        case film, crop, bokeh, exposure, contrast, highlights, shadows, saturation, fade, vignette, grain, chrome, chromeBlue, sharpness, tone, monoFilter, whiteBalance, recipes
        var id: Self { self }

        var title: String {
            switch self {
            case .film: String(localized: "Film")
            case .crop: String(localized: "Crop")
            case .bokeh: String(localized: "Bokeh")
            case .exposure: String(localized: "Brightness")
            case .contrast: String(localized: "Contrast")
            case .highlights: String(localized: "Highlights")
            case .shadows: String(localized: "Shadows")
            case .saturation: String(localized: "Saturation")
            case .fade: String(localized: "Fade")
            case .vignette: String(localized: "Vignette")
            case .grain: String(localized: "Grain")
            case .chrome: String(localized: "Deep Color")
            case .chromeBlue: String(localized: "Deep Blue")
            case .sharpness: String(localized: "Sharpness")
            case .tone: String(localized: "Color Tone")
            case .monoFilter: String(localized: "B&W Filter")
            case .whiteBalance: String(localized: "WB Shift")
            case .recipes: String(localized: "My recipes")
            }
        }

        var icon: String {
            switch self {
            case .film: "film"
            case .crop: "crop"
            case .bokeh: "camera.aperture"
            case .exposure: "sun.max"
            case .contrast: "circle.lefthalf.filled"
            case .highlights: "sun.max.trianglebadge.exclamationmark"
            case .shadows: "moon"
            case .saturation: "paintpalette"
            case .fade: "cloud.fog"
            case .vignette: "circle.dashed"
            case .grain: "circle.dotted"
            case .chrome: "drop.fill"
            case .chromeBlue: "drop"
            case .sharpness: "triangle"
            case .tone: "face.smiling"
            case .monoFilter: "circle.lefthalf.striped.horizontal"
            case .whiteBalance: "thermometer.medium"
            case .recipes: "bookmark"
            }
        }
    }

    private struct CropSource: Identifiable {
        let id = UUID()
        let image: UIImage
    }

    private struct Request: Equatable {
        var film: Film
        var adjustments: Adjustments
        var ready: Bool
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var film: Film
    /// True only while the user's finger or momentum moves the film strip.
    @State private var isScrollingStrip = false
    @State private var stripIndex = 0
    @State private var adjustments: Adjustments
    @State private var tool = Tool.film
    /// The uncropped photo handed to the crop screen.
    @State private var cropSource: CropSource?
    /// Nil until the photo has been searched for a subject.
    @State private var hasSubject: Bool?
    @State private var input: CIImage?
    @State private var original: UIImage?
    @State private var preview: UIImage?
    @State private var thumbnails: [Film: UIImage] = [:]
    @State private var showsOriginal = false
    @State private var dragDown: CGFloat = 0
    @State private var savedState: Recipe
    @State private var confirmsDiscard = false
    @State private var isSaving = false
    @State private var feedback = SaveFeedback()
    @State private var recipes = RecipeStore()

    private static let films = Film.allCases.filter { $0 != .original }

    init(data: Data, film: Film, adjustments: Adjustments, allowsRecipes: Bool, exportMaxPixel: Int,
         onDone: @escaping (Recipe) -> Void) {
        self.data = data
        self.allowsRecipes = allowsRecipes
        self.exportMaxPixel = exportMaxPixel
        self.onDone = onDone
        initial = Recipe(film: film, adjustments: adjustments)
        _film = State(initialValue: film)
        _adjustments = State(initialValue: adjustments)
        _savedState = State(initialValue: initial)
    }

    private var hasUnsavedChanges: Bool {
        adjustments != initial.adjustments && Recipe(film: film, adjustments: adjustments) != savedState
    }

    var body: some View {
        NavigationStack {
            GeometryReader { proxy in
                // Landscape puts the controls beside the photo so the photo keeps its height.
                let wide = proxy.size.width > proxy.size.height
                let layout = wide ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
                layout {
                    photo
                    controls.frame(width: wide ? min(360, proxy.size.width * 0.45) : nil)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
            .saveFeedback($feedback)
        }
        .preferredColorScheme(.dark)
        .task { await prepare() }
        .task(id: Request(film: .original, adjustments: adjustments.framingOnly, ready: input != nil)) {
            guard let input else { return }
            do {
                original = try await FilmRenderer.shared.render(input, film: .original,
                                                                adjustments: adjustments.framingOnly)
            } catch {
                feedback.fail(error)
            }
        }
        .task(id: tool == .bokeh && input != nil) {
            guard tool == .bokeh, hasSubject == nil, let input else { return }
            hasSubject = await FilmRenderer.shared.hasSubject(input)
        }
        .fullScreenCover(item: $cropSource) { source in
            CropView(image: source.image, crop: adjustments.crop) { adjustments.crop = $0 }
        }
        .task(id: Request(film: film, adjustments: adjustments, ready: input != nil)) {
            // Skip films that only pass by during a fast scroll.
            guard let input, (try? await Task.sleep(for: .milliseconds(30))) != nil else { return }
            do {
                let image = try await FilmRenderer.shared.render(input, film: film, adjustments: adjustments)
                if !Task.isCancelled { preview = image }
            } catch {
                feedback.fail(error)
            }
        }
        .sensoryFeedback(.selection, trigger: film)
        .sensoryFeedback(.selection, trigger: tool)
        .sensoryFeedback(.selection, trigger: adjustments)
    }

    private func prepare() async {
        do {
            let large = try await FilmRenderer.shared.downsample(data, maxPixel: Runtime.isExtension ? 1280 : 2000)
            input = large
            let small = try await FilmRenderer.shared.downsample(data, maxPixel: 160)
            for film in Self.films {
                thumbnails[film] = try await FilmRenderer.shared.render(small, film: film)
            }
        } catch {
            feedback.fail(error)
        }
    }

    private var shownName: String { showsOriginal ? Film.original.name : film.name }

    /// Taps pick a subject only while the bokeh tool is open.
    private var tapAction: ((CGPoint) -> Void)? {
        guard tool == .bokeh, hasSubject == true else { return nil }
        return { pickSubject($0) }
    }

    private var photo: some View {
        ZStack {
            if let image = showsOriginal ? original : preview {
                // The same view stays while editing, so zoom and position are kept.
                ZoomableImage(image: image, reduceMotion: reduceMotion,
                              onTapPhoto: tapAction,
                              // A longer wait while picking, so a tap does not flash the original.
                              holdDelay: tool == .bokeh ? 0.35 : 0.1,
                              onDragDown: dragged, onHold: { showsOriginal = $0 })
            } else {
                ProgressView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .top) {
            Text(showsOriginal ? Film.original.name : film.name)
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(.ultraThinMaterial, in: Capsule())
                .padding(8)
        }
        // The photo follows the finger so the dismissal is visible before release.
        .offset(y: reduceMotion ? 0 : dragDown)
        .clipped()
        .accessibilityElement()
        .accessibilityAction(.escape) { close() }
        .accessibilityLabel(Text(verbatim: shownName))
        .accessibilityAddTraits(.isImage)
        .accessibilityHint("Touch and hold to see the original")
        .accessibilityAction(named: "Show original or edited") { showsOriginal.toggle() }
    }

    private var controls: some View {
        VStack(spacing: 8) {
            ZStack {
                panel.id(tool)
                    .transition(reduceMotion ? .opacity : .asymmetric(
                        insertion: .offset(x: 28).combined(with: .opacity), removal: .opacity))
            }
            .frame(height: panelHeight)
            .clipped()
            .animation(.easeOut(duration: 0.22), value: tool)
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        // Subject detection needs more memory than a share extension is given.
                        ForEach(Tool.allCases.filter { (allowsRecipes || $0 != .recipes) && !(Runtime.isExtension && $0 == .bokeh) }) { toolButton($0).id($0) }
                    }
                    .padding(.horizontal, 8)
                }
                // A tool at either screen edge slides inward to the middle when chosen.
                .onChange(of: tool) { _, new in
                    withAnimation(.easeOut(duration: 0.25)) { proxy.scrollTo(new, anchor: .center) }
                }
            }
        }
        .padding(.vertical, 8)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

    private func toolButton(_ item: Tool) -> some View {
        Button {
            if item == .crop { openCrop() } else { tool = item }
        } label: {
            VStack(spacing: 4) {
                Image(systemName: item.icon).font(.title3).frame(height: 24)
                Text(item.title).font(.caption2).lineLimit(1)
            }
            .frame(minWidth: 64, minHeight: 52)
            .foregroundStyle(tool == item ? Color.accentColor : Color.secondary)
        }
        .buttonStyle(PressStyle())
        .accessibilityAddTraits(tool == item ? .isSelected : [])
    }

    @ViewBuilder private var panel: some View {
        switch tool {
        // Crop has its own screen, so it never stays selected here.
        case .film, .crop:
            filmStrip
        case .bokeh:
            bokehPanel.padding(.horizontal)
        case .exposure:
            slider(String(localized: "Brightness"), $adjustments.exposure, in: -10...10).padding(.horizontal)
        case .contrast:
            slider(String(localized: "Contrast"), $adjustments.contrast, in: -10...10).padding(.horizontal)
        case .highlights:
            slider(String(localized: "Highlights"), $adjustments.highlights, in: -10...10).padding(.horizontal)
        case .shadows:
            slider(String(localized: "Shadows"), $adjustments.shadows, in: -10...10).padding(.horizontal)
        case .saturation:
            slider(String(localized: "Saturation"), $adjustments.saturation, in: -10...10).padding(.horizontal)
        case .fade:
            strengthSlider(String(localized: "Fade"), $adjustments.fade).padding(.horizontal)
        case .vignette:
            strengthSlider(String(localized: "Vignette"), $adjustments.vignette).padding(.horizontal)
        case .grain:
            VStack(spacing: 4) {
                strengthSlider(String(localized: "Grain"), $adjustments.grain)
                Picker("Grain size", selection: $adjustments.largeGrain) {
                    Text("Small grain").tag(false)
                    Text("Large grain").tag(true)
                }
                .pickerStyle(.segmented)
                .disabled(adjustments.grain == 0)
            }
            .padding(.horizontal)
        case .chrome:
            strengthSlider(String(localized: "Deep Color"), $adjustments.colorChrome).padding(.horizontal)
        case .chromeBlue:
            strengthSlider(String(localized: "Deep Blue"), $adjustments.chromeBlue).padding(.horizontal)
        case .sharpness:
            VStack(spacing: 0) {
                slider(String(localized: "Strength"), $adjustments.sharpness, in: -5...5)
                slider(String(localized: "Fineness"), $adjustments.sharpFineness, in: -5...5)
                slider(String(localized: "Threshold"), $adjustments.sharpThreshold, in: 0...10)
            }
            .padding(.horizontal)
        case .tone:
            slider(String(localized: "Color Tone"), $adjustments.tone, in: -4...4).padding(.horizontal)
        case .monoFilter:
            monoPanel.padding(.horizontal)
        case .whiteBalance:
            VStack(spacing: 8) {
                slider("R", $adjustments.wbRed, in: -9...9)
                slider("B", $adjustments.wbBlue, in: -9...9)
            }
            .padding(.horizontal)
        case .recipes:
            recipeButtons.padding(.horizontal)
        }
    }

    /// Colored filter and toning belong to black-and-white films only.
    private var monoPanel: some View {
        let isMono = film.look.mono != nil
        return VStack(spacing: 6) {
            Picker("B&W Filter", selection: $adjustments.monoFilter) {
                Text("Film").tag(0)
                Text("Yellow").tag(1)
                Text("Orange").tag(2)
                Text("Red").tag(3)
                Text("Green").tag(4)
            }
            Picker("Toning", selection: $adjustments.monoToning) {
                Text("Film").tag(0)
                Text("Sepia").tag(1)
                Text("Blue").tag(2)
                Text("Purple").tag(3)
                Text("Green").tag(4)
            }
            if !isMono {
                Text("Choose a black-and-white film to use these.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .pickerStyle(.segmented)
        .disabled(!isMono)
    }

    private static let thumbnailSide: CGFloat = 76
    private static let thumbnailStep: CGFloat = thumbnailSide + 8

    // The film that scrolls to the middle is applied immediately.
    @ViewBuilder private var bokehPanel: some View {
        switch hasSubject {
        case nil:
            ProgressView("Finding the subject…")
        case false?:
            Text("No subject was found, so the background cannot be blurred.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        case true?:
            VStack(spacing: 4) {
                slider(String(localized: "Bokeh"), Binding(get: { adjustments.bokeh ?? 0 },
                                                           set: { adjustments.bokeh = $0 == 0 ? nil : $0 }), in: 0...10)
                if adjustments.focus == nil {
                    Text("Tap a subject to keep only that one sharp.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(minHeight: 44)
                } else {
                    Button("Keep all subjects sharp") { adjustments.focus = nil }
                        .font(.footnote)
                        .frame(minHeight: 44)
                }
            }
        }
    }

    /// The tap is on the cropped photo; the stored point refers to the whole photo.
    private func pickSubject(_ point: CGPoint) {
        guard let input else { return }
        let crop = adjustments.crop ?? CropMath.full
        let focus = CGPoint(x: crop.minX + point.x * crop.width, y: crop.minY + point.y * crop.height)
        Task {
            // Tapping the background goes back to every subject.
            adjustments.focus = await FilmRenderer.shared.isSubject(input, at: focus) ? focus : nil
            if adjustments.focus != nil, adjustments.bokeh == nil { adjustments.bokeh = 5 }
        }
    }

    private var filmStrip: some View {
        GeometryReader { proxy in
            ScrollViewReader { reader in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Self.thumbnailStep - Self.thumbnailSide) {
                        ForEach(Self.films, id: \.self) { item in
                            thumbnail(item) {
                                film = item
                                withAnimation(reduceMotion ? nil : .snappy) { reader.scrollTo(item, anchor: .center) }
                            }
                            .id(item)
                        }
                    }
                    // Side padding lets the first and last films reach the middle,
                    // so scroll offset 0 means the first film is centered.
                    .padding(.horizontal, max(0, (proxy.size.width - Self.thumbnailSide) / 2))
                }
                .scrollTargetBehavior(CenterSnap(step: Self.thumbnailStep))
                .onScrollGeometryChange(for: Int.self) { geometry in
                    let offset = geometry.contentOffset.x + geometry.contentInsets.leading
                    return min(max(Int((offset / Self.thumbnailStep).rounded()), 0), Self.films.count - 1)
                } action: { _, index in
                    stripIndex = index
                    if isScrollingStrip { film = Self.films[index] }
                }
                .onScrollPhaseChange { old, new in
                    // Programmatic scrolls (.animating) must not change the film.
                    let byUser = new == .interacting || new == .decelerating
                    if new == .idle, old == .interacting || old == .decelerating { film = Self.films[stripIndex] }
                    isScrollingStrip = byUser
                }
                .onAppear { reader.scrollTo(film, anchor: .center) }
            }
        }
    }

    private func thumbnail(_ item: Film, select: @escaping () -> Void) -> some View {
        Button(action: select) {
            VStack(spacing: 4) {
                ZStack {
                    if let image = thumbnails[item] {
                        Image(uiImage: image).resizable().scaledToFill()
                    } else {
                        ProgressView()
                    }
                }
                .frame(width: Self.thumbnailSide, height: Self.thumbnailSide)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay {
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(Color.accentColor, lineWidth: film == item ? 3 : 0)
                }
                Text(item.name).font(.caption2).lineLimit(1).minimumScaleFactor(0.6)
                    .frame(width: Self.thumbnailSide)
            }
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel("\(item.name). \(item.summary)")
        .accessibilityAddTraits(film == item ? .isSelected : [])
    }

    /// Off and ten steps of strength as a bar.
    private func strengthSlider(_ title: String, _ value: Binding<Int>) -> some View {
        let label = value.wrappedValue == 0 ? String(localized: "Off") : "\(value.wrappedValue)"
        return VStack(spacing: 0) {
            HStack {
                Text(title)
                Spacer()
                Text(label).monospacedDigit().foregroundStyle(.secondary)
            }
            .font(.subheadline)
            .accessibilityHidden(true)
            Slider(value: Binding(get: { Double(value.wrappedValue) }, set: { value.wrappedValue = Int($0.rounded()) }),
                   in: 0...Double(Adjustments.maxStrength), step: 1)
                .frame(minHeight: 44)
                .accessibilityLabel(title)
                .accessibilityValue(label)
        }
    }

    private func slider(_ title: String, _ value: Binding<Int>, in range: ClosedRange<Int>) -> some View {
        HStack(spacing: 12) {
            Text(verbatim: "\(title) \(value.wrappedValue > 0 ? "+" : "")\(value.wrappedValue)")
                .font(.subheadline.monospacedDigit())
                .frame(minWidth: 84, alignment: .leading)
                .accessibilityHidden(true)
            Slider(value: Binding(get: { Double(value.wrappedValue) }, set: { value.wrappedValue = Int($0.rounded()) }),
                   in: Double(range.lowerBound)...Double(range.upperBound), step: 1)
                .frame(minHeight: 44)
                .accessibilityLabel(title)
                .accessibilityValue("\(value.wrappedValue)")
        }
    }

    private var recipeButtons: some View {
        HStack(spacing: 12) {
            ForEach(0..<RecipeStore.slots, id: \.self) { slot in
                Menu {
                    Button("Load", systemImage: "tray.and.arrow.up") {
                        if let recipe = recipes.items[slot] {
                            film = recipe.film
                            // A recipe is a look, so the current framing stays.
                            var loaded = recipe.adjustments
                            loaded.crop = adjustments.crop
                            loaded.focus = adjustments.focus
                            adjustments = loaded
                        }
                    }
                    .disabled(recipes.items[slot] == nil)
                    Button("Save here", systemImage: "tray.and.arrow.down") {
                        var look = adjustments
                        look.crop = nil
                        look.focus = nil
                        recipes.save(Recipe(film: film, adjustments: look), in: slot)
                        feedback.succeed(String(localized: "Recipe saved."))
                    }
                } label: {
                    VStack(spacing: 4) {
                        Text(verbatim: "R\(slot + 1)").font(.headline)
                        Text(recipes.items[slot]?.film.name ?? String(localized: "Empty"))
                            .font(.caption2).lineLimit(1).minimumScaleFactor(0.6)
                    }
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
                }
            }
        }
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button("Close", systemImage: "xmark") { close() }
            .keyboardShortcut(.cancelAction)
            .confirmationDialog("Discard your adjustments?", isPresented: $confirmsDiscard, titleVisibility: .visible) {
                Button("Discard changes", role: .destructive) { dismiss() }
                Button("Keep editing", role: .cancel) {}
            }
        }
        ToolbarItemGroup(placement: .primaryAction) {
            Button("Reset", systemImage: "arrow.counterclockwise") { adjustments = Adjustments() }
                .disabled(adjustments == Adjustments())
                .keyboardShortcut("z")
            ShareLink(item: FilteredPhoto(data: data, film: film, adjustments: adjustments, maxPixel: exportMaxPixel),
                      preview: SharePreview(film.name))
            if isSaving {
                ProgressView()
            } else {
                Button("Save to Photos", systemImage: "square.and.arrow.down") { save() }
                    .keyboardShortcut("s")
            }
            // Keeps the adjustments for the comparison and full-screen views.
            Button("Done", systemImage: "checkmark") {
                onDone(Recipe(film: film, adjustments: adjustments))
                dismiss()
            }
            .keyboardShortcut(.defaultAction)
        }
    }

    private func openCrop() {
        guard let input else { return }
        var uncropped = adjustments
        uncropped.crop = nil
        let current = film
        Task {
            do {
                let image = try await FilmRenderer.shared.render(input, film: current, adjustments: uncropped)
                cropSource = CropSource(image: image)
            } catch {
                feedback.fail(error)
            }
        }
    }

    private func dragged(_ distance: CGFloat, _ endVelocity: CGFloat?) {
        guard let endVelocity else { dragDown = distance; return }
        withAnimation(reduceMotion ? nil : .snappy) { dragDown = 0 }
        if distance > 80 || (distance > 20 && endVelocity > 800) { close() }
    }

    private func close() {
        if hasUnsavedChanges { confirmsDiscard = true } else { dismiss() }
    }

    private func save() {
        isSaving = true
        let current = Recipe(film: film, adjustments: adjustments)
        Task {
            defer { isSaving = false }
            do {
                let jpeg = try await FilmRenderer.shared.jpeg(from: data, film: current.film,
                                                              adjustments: current.adjustments,
                                                              maxPixel: exportMaxPixel)
                try await PhotoModel.save(jpeg)
                savedState = current
                feedback.succeed(String(localized: "Saved to Photos."))
            } catch {
                feedback.fail(error)
            }
        }
    }
}

/// Stops the strip with one thumbnail exactly in the middle.
private struct CenterSnap: ScrollTargetBehavior {
    let step: CGFloat

    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        target.rect.origin.x = (target.rect.origin.x / step).rounded() * step
    }
}

/// Renders at export size only when the user actually shares.
struct FilteredPhoto: Transferable {
    let data: Data
    let film: Film
    let adjustments: Adjustments
    let maxPixel: Int

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .jpeg) { photo in
            try await FilmRenderer.shared.jpeg(from: photo.data, film: photo.film,
                                               adjustments: photo.adjustments, maxPixel: photo.maxPixel,
                                               keepLocation: false)
        }
    }
}
