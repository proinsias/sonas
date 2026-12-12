import SwiftUI

extension View {
    /// Bounces a symbol once when it first appears (a state change the user should notice), and not at all with
    /// Reduce Motion on. Apply to an `Image(systemName:)`. It never loops, which a wall-mounted display shouldn't do.
    func symbolBounceOnAppear() -> some View {
        modifier(SymbolBounceOnAppear())
    }
}

private struct SymbolBounceOnAppear: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false

    func body(content: Content) -> some View {
        content
            .symbolEffect(.bounce, options: .nonRepeating, value: appeared)
            .onAppear { appeared = !reduceMotion }
    }
}
