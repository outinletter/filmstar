import SwiftUI

struct AboutView: View {
    static let privacyPolicy = URL(string: "https://outinletter.github.io/privacy-policy/filmboard.html")!

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Link(destination: Self.privacyPolicy) {
                        Label("Privacy Policy", systemImage: "hand.raised")
                    }
                } footer: {
                    Text("Photos are processed only on this device. Film looks are original approximations and are not affiliated with any camera or film maker.")
                }
                LabeledContent("Version",
                               value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")
            }
            .navigationTitle("About")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }
}
