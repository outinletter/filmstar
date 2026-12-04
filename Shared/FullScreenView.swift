import CoreImage
import SwiftUI

/// One photo on the whole screen. Touch and hold to see the original, swipe up to edit (info for the original), down to close, sideways to change film.
struct FullScreenView: View {
    let data: Data
    @Binding var film: Film
    @Binding var adjustments: Adjustments
    let allowsRecipes: Bool
    let exportMaxPixel: Int

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var input: CIImage?
    @State private var shown: (film: Film, image: UIImage)?
    /// Rendered ahead of time so holding the photo switches without a wait.
    @State private var original: UIImage?
    @State private var showsOriginal = false
    @State private var showsControls = true
    @State private var showsDetail = false
    @State private var showsInfo = false
    @State private var dragDown: CGFloat = 0
    @State private var message: String?

    /// The original keeps only the framing.
    private var effective: Adjustments { film == .original ? adjustments.framingOnly : adjustments }

    private struct Request: Equatable {
        var film: Film
        var adjustments: Adjustments
        var ready: Bool
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let shown {
                ZoomableImage(image: showsOriginal ? original ?? shown.image : shown.image, reduceMotion: reduceMotion,
                              onTap: { showsControls.toggle() }, onSwipe: handle, onDragDown: dragged,
                              onHold: { showsOriginal = $0 })
                    .offset(y: reduceMotion ? 0 : dragDown)
                    .ignoresSafeArea()
                    .accessibilityElement()
                    .accessibilityLabel(shown.film.name)
                    .accessibilityAddTraits(.isImage)
                    .accessibilityAction(named: film == .original ? "Show info" : "Edit") { showDetails() }
                    .accessibilityAction(named: "Next film") { step(1) }
                    .accessibilityAction(named: "Previous film") { step(-1) }
            } else {
                ProgressView()
            }
        }
        .overlay(alignment: .top) { if showsControls { topBar } }
        .overlay(alignment: .bottom) { if showsControls { bottomBar } }
        .statusBarHidden(!showsControls)
        .preferredColorScheme(.dark)
        .accessibilityAction(.escape) { dismiss() }
        .task {
            do { input = try await FilmRenderer.shared.downsample(data, maxPixel: 2400) }
            catch { message = error.localizedDescription }
        }
        .task(id: Request(film: .original, adjustments: adjustments.framingOnly, ready: input != nil)) {
            guard let input else { return }
            original = try? await FilmRenderer.shared.render(input, film: .original,
                                                             adjustments: adjustments.framingOnly)
        }
        .task(id: Request(film: film, adjustments: effective, ready: input != nil)) {
            guard let input else { return }
            let current = film
            do {
                let image = try await FilmRenderer.shared.render(input, film: current, adjustments: effective)
                if !Task.isCancelled { shown = (current, image) }
            } catch {
                message = error.localizedDescription
            }
        }
        .fullScreenCover(isPresented: $showsDetail) {
            DetailView(data: data, film: film, adjustments: adjustments,
                       allowsRecipes: allowsRecipes, exportMaxPixel: exportMaxPixel) { result in
                film = result.film
                adjustments = result.adjustments
            }
        }
        .sheet(isPresented: $showsInfo) { PhotoInfoView(info: PhotoInfo(data: data)) }
        .sensoryFeedback(.selection, trigger: film)
        .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK", role: .cancel) { dismiss() }
        }
    }

    private var topBar: some View {
        HStack {
            Button { dismiss() } label: { icon("xmark") }
                .accessibilityLabel("Close")
                .keyboardShortcut(.cancelAction)
            Spacer()
            Text(showsOriginal ? Film.original.name : film.name)
                .font(.headline)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(.ultraThinMaterial, in: Capsule())
            Spacer()
            ShareLink(item: FilteredPhoto(data: data, film: film, adjustments: effective, maxPixel: exportMaxPixel),
                      preview: SharePreview(film.name)) { icon("square.and.arrow.up") }
                .accessibilityLabel("Share")
        }
        .padding(.horizontal)
    }

    // Visible alternatives to the swipes, which are off while the photo is zoomed.
    private var bottomBar: some View {
        HStack {
            Button { step(-1) } label: { icon("chevron.left") }
                .accessibilityLabel("Previous film")
                .keyboardShortcut(.leftArrow, modifiers: [])
                .disabled(film == Film.allCases.first)
                .opacity(film == Film.allCases.first ? 0.35 : 1)
            Spacer()
            detailButton
            Spacer()
            Button { step(1) } label: { icon("chevron.right") }
                .accessibilityLabel("Next film")
                .keyboardShortcut(.rightArrow, modifiers: [])
                .disabled(film == Film.allCases.last)
                .opacity(film == Film.allCases.last ? 0.35 : 1)
        }
        .foregroundStyle(.primary)
        .padding(.horizontal)
        .padding(.bottom, 8)
    }

    private var detailButton: some View {
        Button { showDetails() } label: {
            VStack(spacing: 2) {
                Image(systemName: "chevron.up")
                Text(film == .original ? "Swipe up for info" : "Swipe up to edit").font(.footnote)
            }
            .frame(minWidth: 44, minHeight: 44)
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
            .background(.ultraThinMaterial, in: Capsule())
        }
        .keyboardShortcut(.upArrow, modifiers: [])
    }

    private func icon(_ name: String) -> some View {
        Image(systemName: name)
            .font(.body.weight(.semibold))
            .frame(width: 44, height: 44)
            .background(.ultraThinMaterial, in: Circle())
    }

    private func handle(_ direction: UISwipeGestureRecognizer.Direction) {
        switch direction {
        case .up: showDetails()
        case .left: step(1)
        default: step(-1)
        }
    }

    private func dragged(_ distance: CGFloat, _ endVelocity: CGFloat?) {
        guard let endVelocity else { dragDown = distance; return }
        if distance > 80 || (distance > 20 && endVelocity > 800) {
            dismiss()
        } else {
            withAnimation(reduceMotion ? nil : .snappy) { dragDown = 0 }
        }
    }

    private func showDetails() {
        if film == .original { showsInfo = true } else { showsDetail = true }
    }

    private func step(_ offset: Int) {
        let all = Film.allCases
        let index = all.firstIndex(of: film)!
        // The list has two ends; it does not wrap around.
        film = all[min(max(index + offset, 0), all.count - 1)]
    }
}
