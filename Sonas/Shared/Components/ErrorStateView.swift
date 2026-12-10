import SwiftUI

/// Human-readable error display used inside panels when data cannot be loaded.
/// All error messages MUST route through this view to guarantee consistent copy (Constitution §III).
///
/// Rendered by `EmptyStateView`, so errors share the layout of every other panel message
/// (and become a system `ContentUnavailableView` in an expanded panel).
struct ErrorStateView: View {
    let error: PanelError
    let onRetry: (() -> Void)?

    init(error: PanelError, onRetry: (() -> Void)? = nil) {
        self.error = error
        self.onRetry = onRetry
    }

    var body: some View {
        EmptyStateView(error.title, systemImage: Icon.error, message: error.message, symbolTint: .errorRed) {
            if error.isRetryable, let onRetry {
                Button(action: onRetry) {
                    Label("Try Again", systemImage: Icon.retry)
                        .font(.buttonLabel)
                }
                .sonasProminentButton()
                .accessibilityInfo("Try Again", hint: "Attempt to reload this panel")
            }
            if error.offersSettings {
                OpenSettingsButton()
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityError("Panel", message: "\(error.title): \(error.message)")
    }
}
