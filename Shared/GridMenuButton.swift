import SwiftUI
import UIKit

/// The grid size button. Tap to open the menu, or press, slide to an option and lift to choose it.
struct GridMenuButton: UIViewRepresentable {
    @Binding var columns: Int
    /// Titles indexed by option: 0 is fit to screen, then the column counts.
    let titles: [String]

    func makeUIView(context: Context) -> UIButton {
        let button = UIButton(type: .system)
        button.setImage(UIImage(systemName: "square.grid.3x3"), for: .normal)
        button.showsMenuAsPrimaryAction = true
        // Keep the list in the same order wherever the menu opens.
        button.preferredMenuElementOrder = .fixed
        button.accessibilityLabel = String(localized: "Grid size")
        return button
    }

    func updateUIView(_ button: UIButton, context: Context) {
        let selection = $columns
        button.menu = UIMenu(title: String(localized: "Grid size"), children: titles.indices.map { index in
            UIAction(title: titles[index], state: index == columns ? .on : .off) { _ in
                selection.wrappedValue = index
            }
        })
        button.accessibilityValue = titles.indices.contains(columns) ? titles[columns] : nil
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UIButton, context: Context) -> CGSize? {
        CGSize(width: 44, height: 44)
    }
}
