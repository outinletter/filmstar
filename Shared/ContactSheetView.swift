import SwiftUI

/// Every film applied to one photo.
struct ContactSheetView: View {
    let model: PhotoModel
    var allowsRecipes = true
    var exportMaxPixel = 8000
    /// Shows a close button beside the grid button when set.
    var onClose: (() -> Void)?
    @State private var selected: Film?
    /// 0 fits all film photos on one screen; 1...3 is a column count chosen by the user.
    @AppStorage("gridColumns") private var columns = 0
    @State private var autoColumns = 3
    /// Shows the chosen option briefly after a slide.
    @State private var showsOption = false
    @State private var slideCount = 0

    private static let columnRange = 1...3

    var body: some View {
        GeometryReader { proxy in
            let films = Film.allCases.filter { $0 != .original }
            let fitted = GridLayout.fit(count: films.count, in: proxy.size, aspect: model.aspect, spacing: 2)
            let width = (proxy.size.width - 2 * CGFloat(max(columns, 1) - 1)) / CGFloat(max(columns, 1))
            let cell = columns == 0 ? fitted.cell : CGSize(width: width, height: width / model.aspect)
            let shown = columns == 0 ? films : Film.allCases
            // Reading the images here makes the grid update as each one is rendered.
            let images = model.thumbnails.merging(model.detailed) { _, sharper in sharper }
            // The whole screen zooms like one photo, to compare the same detail across films.
            ZoomableFilmGrid(layout: .init(columns: columns == 0 ? fitted.columns : columns, cell: cell,
                                           fitsScreen: columns == 0, films: shown),
                             images: images, photoNumber: model.photoNumber,
                             onZoom: sharpen, onSelect: { selected = $0 })
            .frame(width: proxy.size.width, height: proxy.size.height)
            .onChange(of: fitted.columns, initial: true) { _, new in autoColumns = new }
        }
        .contentShape(Rectangle())
        .gesture(ColumnSwipeGesture(onSwipe: slide))
        .overlay(alignment: .top) {
            if showsOption {
                Text(Self.optionTitle(columns))
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.regularMaterial, in: Capsule())
                    .padding(.top, 8)
                    .allowsHitTesting(false)
            }
        }
        .task(id: slideCount) {
            guard slideCount > 0 else { return }
            showsOption = true
            try? await Task.sleep(for: .seconds(1))
            if !Task.isCancelled { showsOption = false }
        }
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                // One item without extra gaps; each control keeps a 44pt touch area.
                HStack(spacing: 0) {
                    GridMenuButton(columns: $columns,
                                   titles: (0...Self.columnRange.upperBound).map(Self.optionTitle))
                    if let onClose {
                        Button("Cancel", systemImage: "xmark", action: onClose)
                            .labelStyle(.iconOnly)
                            .keyboardShortcut(.cancelAction)
                            .frame(minWidth: 44, minHeight: 44)
                    }
                }
            }
        }
        .background {
            // Keyboard zoom on iPad and Mac.
            Group {
                Button("Larger") { resize(-1) }.keyboardShortcut("+")
                Button("Smaller") { resize(1) }.keyboardShortcut("-")
            }
            .opacity(0)
            .accessibilityHidden(true)
        }
        // A choice of 4 or 5 columns saved by an earlier version becomes 3.
        .onAppear { columns = min(columns, Self.columnRange.upperBound) }
        .sensoryFeedback(.selection, trigger: columns)
        .sensoryFeedback(.selection, trigger: selected)
        .fullScreenCover(item: $selected) { film in
            if let data = model.data {
                // Straight to the editor, starting from what the overview showed.
                DetailView(data: data, film: film, adjustments: .popular,
                           allowsRecipes: allowsRecipes, exportMaxPixel: exportMaxPixel) { _ in }
            }
        }
    }

    private func sharpen() {
        // The share extension has much less memory than the app.
        Task { await model.loadDetail(maxPixel: allowsRecipes ? 1200 : 520) }
    }

    private static func optionTitle(_ count: Int) -> String {
        switch count {
        case 0: String(localized: "Fit to screen")
        case 1: String(localized: "1 column")
        default: String(localized: "\(count) columns")
        }
    }

    /// Steps through the menu order: fit to screen, then 1, 2, 3 columns.
    private func slide(_ step: Int) {
        columns = min(max(columns + step, 0), Self.columnRange.upperBound)
        slideCount += 1
    }

    private func resize(_ step: Int) {
        let current = columns == 0 ? autoColumns : columns
        columns = min(max(current + step, Self.columnRange.lowerBound), Self.columnRange.upperBound)
    }
}

struct PressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.6 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
    }
}
