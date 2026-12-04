import SwiftUI
import UIKit

/// Success is a brief banner that needs no tap; only errors interrupt with an alert.
struct SaveFeedback {
    var toast: String?
    var error: String?
    var needsSettings = false
    var successCount = 0

    mutating func succeed(_ message: String) {
        toast = message
        successCount += 1
    }

    mutating func fail(_ failure: Error) {
        needsSettings = (failure as? PhotoError) == .saveDenied
        error = failure.localizedDescription
    }
}

private struct SaveFeedbackModifier: ViewModifier {
    @Binding var feedback: SaveFeedback
    @Environment(\.openURL) private var openURL

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) {
                if let toast = feedback.toast {
                    Label(toast, systemImage: "checkmark.circle.fill")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(.regularMaterial, in: Capsule())
                        .padding(.top, 8)
                        .allowsHitTesting(false)
                }
            }
            .task(id: feedback.successCount) {
                guard let toast = feedback.toast else { return }
                AccessibilityNotification.Announcement(toast).post()
                try? await Task.sleep(for: .seconds(2))
                if !Task.isCancelled { feedback.toast = nil }
            }
            .sensoryFeedback(.success, trigger: feedback.successCount)
            .sensoryFeedback(.error, trigger: feedback.error) { _, new in new != nil }
            .alert("Something went wrong", isPresented: Binding(get: { feedback.error != nil },
                                                               set: { if !$0 { feedback.error = nil } })) {
                // Extensions cannot open Settings.
                if feedback.needsSettings, Bundle.main.bundleURL.pathExtension != "appex" {
                    Button("Open Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }
                }
                Button("OK", role: .cancel) {}
            } message: {
                Text(feedback.error ?? "")
            }
    }
}

extension View {
    func saveFeedback(_ feedback: Binding<SaveFeedback>) -> some View {
        modifier(SaveFeedbackModifier(feedback: feedback))
    }
}
