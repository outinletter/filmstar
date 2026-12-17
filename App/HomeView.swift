import SwiftUI

struct HomeView: View {
    @State private var model = PhotoModel()
    @State private var picking = false
    @State private var shooting = false
    @State private var showsAbout = false
    /// True while the chosen photo is fetched, which can take a while for iCloud photos.
    @State private var opening = false

    var body: some View {
        NavigationStack {
            Group {
                if model.data != nil {
                    ContactSheetView(model: model, onClose: { model.reset() })
                } else if model.isLoading {
                    ProgressView("Opening photo…")
                } else {
                    ContentUnavailableView {
                        Label("See every film at once", systemImage: "camera.filters")
                    } description: {
                        Text("Choose a photo here, or share one to FilmStar from the Photos app.")
                    } actions: {
                        Button("Choose Photo") { picking = true }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.large)
                        if CameraPicker.isAvailable {
                            Button("Take Photo", systemImage: "camera") { shooting = true }
                                .controlSize(.large)
                        }
                    }
                }
            }
            .overlay {
                // With no photo yet, the full-screen progress view below already shows.
                if opening || (model.isLoading && model.thumbnails.isEmpty && model.data != nil) {
                    ProgressView("Opening photo…")
                        .padding()
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                }
            }
            .navigationTitle("FilmStar")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // With a photo open, the close button sits beside the grid button.
                if model.data == nil && model.isLoading {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel", systemImage: "xmark") { model.reset() }
                            .labelStyle(.iconOnly)
                            .keyboardShortcut(.cancelAction)
                    }
                }
                // One item with no extra gaps, so the three icons sit close together.
                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 0) {
                        Button("About", systemImage: "info.circle") { showsAbout = true }
                            .frame(minWidth: 44, minHeight: 44)
                        if CameraPicker.isAvailable {
                            Button("Take Photo", systemImage: "camera") { shooting = true }
                                .keyboardShortcut("t")
                                .frame(minWidth: 44, minHeight: 44)
                        }
                        Button("Choose Photo", systemImage: "photo.on.rectangle") { picking = true }
                            .keyboardShortcut("o")
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .labelStyle(.iconOnly)
                }
            }
            .safeAreaInset(edge: .bottom) {
                if let message = model.errorMessage {
                    Text(message).font(.footnote).padding()
                }
            }
        }
        .sheet(isPresented: $showsAbout) { AboutView() }
        .fullScreenCover(isPresented: $shooting) {
            CameraPicker { data in
                shooting = false
                guard let data else { return }
                Task { await model.load(data) }
            }
            .ignoresSafeArea()
        }
        .sheet(isPresented: $picking) {
            PhotoPicker { provider in
                picking = false
                guard let provider else { return }
                opening = true
                Task {
                    defer { opening = false }
                    do {
                        let data = try await provider.imageData()
                        opening = false
                        await model.load(data)
                    } catch {
                        model.fail(error)
                    }
                }
            }
            .ignoresSafeArea()
        }
        #if DEBUG
        .task {
            if ProcessInfo.processInfo.arguments.contains("-sample") { await model.load(SamplePhoto.data(portrait: ProcessInfo.processInfo.arguments.contains("-portrait"))) }
        }
        #endif
    }
}
