import CoreImage
import SwiftUI

/// Original and one film shown together, stacked or side by side.
struct CompareView: View {
    let data: Data
    let allowsRecipes: Bool
    let exportMaxPixel: Int

    @Environment(\.dismiss) private var dismiss
    @State private var film: Film
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @GestureState private var dragDown: CGFloat = 0
    @State private var input: CIImage?
    @State private var original: UIImage?
    @State private var filtered: (film: Film, image: UIImage)?
    @State private var adjusting = false
    @State private var showsFullScreen = false
    @State private var fullScreenFilm = Film.provia
    @State private var isSaving = false
    /// Set by the editor's Done button; applied to every film, never to the original.
    @State private var adjustments = Adjustments()
    @State private var feedback = SaveFeedback()

    init(data: Data, film: Film, allowsRecipes: Bool, exportMaxPixel: Int) {
        self.data = data
        self.allowsRecipes = allowsRecipes
        self.exportMaxPixel = exportMaxPixel
        // The original compared with itself is useless, so start at the first film.
        _film = State(initialValue: film == .original ? .provia : film)
    }

    private static let films = Film.allCases.filter { $0 != .original }

    private struct Request: Equatable {
        var film: Film
        var adjustments: Adjustments
        var ready: Bool
    }

    var body: some View {
        NavigationStack {
            GeometryReader { proxy in
                let aspect = original.map { $0.size.width / $0.size.height } ?? 1
                let stack = GridLayout.stacksVertically(in: proxy.size, aspect: aspect, spacing: 2)
                    ? AnyLayout(VStackLayout(spacing: 2)) : AnyLayout(HStackLayout(spacing: 2))
                stack {
                    pane(original, film: .original, id: "compare-original")
                    pane(filtered?.film == film ? filtered?.image : nil, film: film, id: "compare-film")
                }
                .frame(width: proxy.size.width, height: proxy.size.height)
                .contentShape(Rectangle())
                // The photos follow the finger so the dismissal is visible before release.
                .offset(y: reduceMotion ? 0 : dragDown)
                .highPriorityGesture(DragGesture(minimumDistance: 20, coordinateSpace: .global)
                    .updating($dragDown) { drag, offset, _ in
                        let move = drag.translation
                        offset = move.height > abs(move.width) ? move.height : 0
                    }
                    .onEnded { drag in
                        let move = drag.translation
                        if abs(move.width) > abs(move.height) {
                            step(move.width < 0 ? 1 : -1)
                        } else if move.height > 80 || drag.predictedEndTranslation.height > 200 {
                            dismiss()
                        }
                    })
                .accessibilityAction(.escape) { dismiss() }
            }
            .navigationTitle(film.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
            .saveFeedback($feedback)
        }
        .task {
            do {
                let image = try await FilmRenderer.shared.downsample(data, maxPixel: 1400)
                input = image
            } catch {
                feedback.fail(error)
            }
        }
        .task(id: Request(film: .original, adjustments: adjustments.framingOnly, ready: input != nil)) {
            guard let input else { return }
            do {
                original = try await FilmRenderer.shared.render(input, film: .original,
                                                                adjustments: adjustments.framingOnly)
            } catch {
                feedback.fail(error)
            }
        }
        .task(id: Request(film: film, adjustments: adjustments, ready: input != nil)) {
            guard let input else { return }
            let current = film
            do {
                let image = try await FilmRenderer.shared.render(input, film: current, adjustments: adjustments)
                if !Task.isCancelled { filtered = (current, image) }
            } catch {
                feedback.fail(error)
            }
        }
        .fullScreenCover(isPresented: $showsFullScreen, onDismiss: {
            // Keep the film the user swiped to.
            if fullScreenFilm != .original { film = fullScreenFilm }
        }) {
            FullScreenView(data: data, film: $fullScreenFilm, adjustments: $adjustments,
                           allowsRecipes: allowsRecipes, exportMaxPixel: exportMaxPixel)
        }
        .fullScreenCover(isPresented: $adjusting) {
            DetailView(data: data, film: film, adjustments: adjustments,
                       allowsRecipes: allowsRecipes, exportMaxPixel: exportMaxPixel) { result in
                film = result.film
                adjustments = result.adjustments
            }
        }
        .sensoryFeedback(.selection, trigger: film)
    }

    private func pane(_ image: UIImage?, film: Film, id: String) -> some View {
        ZStack {
            if let image {
                Button {
                    fullScreenFilm = film
                    showsFullScreen = true
                } label: {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .overlay(alignment: .bottomLeading) {
                            Text(film.name)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(.black.opacity(0.55))
                        }
                }
                .buttonStyle(PressStyle())
                .accessibilityLabel(film.name)
                .accessibilityHint("Shows full screen")
                .accessibilityIdentifier(id)
            } else {
                ProgressView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button("Close", systemImage: "xmark") { dismiss() }
                .keyboardShortcut(.cancelAction)
        }
        ToolbarItem(placement: .primaryAction) {
            if isSaving {
                ProgressView()
            } else {
                Button("Save to Photos", systemImage: "square.and.arrow.down") { save() }
                    .keyboardShortcut("s")
            }
        }
        ToolbarItemGroup(placement: .bottomBar) {
            Button("Previous film", systemImage: "chevron.left") { step(-1) }
                .keyboardShortcut(.leftArrow, modifiers: [])
                .disabled(film == Self.films.first)
            Spacer()
            Button("Edit", systemImage: "slider.horizontal.3") { adjusting = true }
            Spacer()
            Button("Next film", systemImage: "chevron.right") { step(1) }
                .keyboardShortcut(.rightArrow, modifiers: [])
                .disabled(film == Self.films.last)
        }
    }

    private func step(_ offset: Int) {
        let all = Self.films
        let index = all.firstIndex(of: film)!
        // The list has two ends; it does not wrap around.
        film = all[min(max(index + offset, 0), all.count - 1)]
    }

    private func save() {
        isSaving = true
        let current = film
        let settings = adjustments
        Task {
            defer { isSaving = false }
            do {
                let jpeg = try await FilmRenderer.shared.jpeg(from: data, film: current, adjustments: settings,
                                                              maxPixel: exportMaxPixel)
                try await PhotoModel.save(jpeg)
                feedback.succeed(String(localized: "Saved to Photos."))
            } catch {
                feedback.fail(error)
            }
        }
    }
}
