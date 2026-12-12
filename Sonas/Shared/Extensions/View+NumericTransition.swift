import SwiftUI

extension View {
    /// Rolls the digits of a ticking number or temperature when `value` changes, instead of swapping the text.
    /// Pass the value the text is built from. With Reduce Motion on, the text changes without animating.
    func numericTransition(value: some Equatable) -> some View {
        modifier(NumericTransition(value: value))
    }
}

private struct NumericTransition<Value: Equatable>: ViewModifier {
    let value: Value
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .contentTransition(.numericText())
            .animation(reduceMotion ? nil : .snappy, value: value)
    }
}
