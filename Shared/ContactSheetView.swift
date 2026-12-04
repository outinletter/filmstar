import SwiftUI

/// Every film applied to one photo.
struct ContactSheetView: View {
    let model: PhotoModel
    var allowsRecipes = true
    var exportMaxPixel = 8000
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
            Group {
                if columns == 0 {
                    grid(films, columns: fitted.columns, cell: fitted.cell)
                        .frame(width: proxy.size.width, height: proxy.size.height)
                } else {
                    let width = (proxy.size.width - 2 * CGFloat(columns - 1)) / CGFloat(columns)
                    ScrollView {
                        grid(Film.allCases, columns: columns,
                             cell: CGSize(width: width, height: width / model.aspect))
                    }
                }
            }
            .onChange(of: fitted.columns, initial: true) { _, new in autoColumns = new }
        }
        .contentShape(Rectangle())
        // Spread to enlarge, pinch to shrink, as in Photos.
        .simultaneousGesture(MagnifyGesture().onEnded { value in
            if value.magnification > 1.15 {
                resize(-1)
            } else if value.magnification < 0.87 {
                resize(1)
            }
        })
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
                GridMenuButton(columns: $columns,
                               titles: (0...Self.columnRange.upperBound).map(Self.optionTitle))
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
                CompareView(data: data, film: film, allowsRecipes: allowsRecipes, exportMaxPixel: exportMaxPixel)
            }
        }
    }

    private func grid(_ films: [Film], columns: Int, cell: CGSize) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(cell.width), spacing: 2), count: columns), spacing: 2) {
            ForEach(films) { button($0, size: cell) }
        }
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

    private func button(_ film: Film, size: CGSize) -> some View {
        Button { selected = film } label: { cell(film) }
            .buttonStyle(PressStyle())
            .frame(width: size.width, height: size.height)
            .accessibilityLabel("\(film.name). \(film.summary)")
            .accessibilityIdentifier("film-\(film.rawValue)")
    }

    private func cell(_ film: Film) -> some View {
        ZStack {
            if let image = model.thumbnails[film] {
                Image(uiImage: image).resizable().scaledToFit()
            } else if model.errorMessage == nil {
                ProgressView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .bottom) {
            // A dark strip keeps the name readable on any photo.
            Text(film.name)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                .padding(.horizontal, 4)
                .frame(maxWidth: .infinity)
                .background(.black.opacity(0.55))
        }
        .contentShape(Rectangle())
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
