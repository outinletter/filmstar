import SwiftUI
import UIKit
import UniformTypeIdentifiers

final class ShareViewController: UIViewController {
    private let model = PhotoModel()

    override func viewDidLoad() {
        super.viewDidLoad()
        let root = ShareRootView(model: model) { [weak self] in
            self?.extensionContext?.completeRequest(returningItems: nil)
        }
        let host = UIHostingController(rootView: root)
        addChild(host)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(host.view)
        host.didMove(toParent: self)
        loadSharedPhoto()
    }

    private func loadSharedPhoto() {
        let providers = (extensionContext?.inputItems as? [NSExtensionItem])?.flatMap { $0.attachments ?? [] } ?? []
        guard let provider = providers.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.image.identifier) })
        else { return model.fail(PhotoError.unreadable) }
        let model = model
        _ = provider.loadDataRepresentation(for: .image) { data, _ in
            Task { @MainActor in
                if let data { await model.load(data) } else { model.fail(PhotoError.unreadable) }
            }
        }
    }
}

private struct ShareRootView: View {
    let model: PhotoModel
    let done: () -> Void

    var body: some View {
        NavigationStack {
            Group {
                if model.data != nil {
                    // Extensions have a tight memory limit, so exports are capped; 4096px exports were ended by the system before saving.
                    ContactSheetView(model: model, allowsRecipes: false, exportMaxPixel: 2048)
                } else if let message = model.errorMessage {
                    ContentUnavailableView(message, systemImage: "exclamationmark.triangle")
                } else {
                    ProgressView("Opening photo…")
                }
            }
            .navigationTitle("FilmStar")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done", action: done) }
            }
        }
    }
}
