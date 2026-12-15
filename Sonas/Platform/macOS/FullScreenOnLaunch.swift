import AppKit
import SwiftUI

// MARK: - FullScreenOnLaunch

extension View {
    /// Puts the window this view is in into full screen the first time it appears in this launch. Later
    /// windows, for example one reopened from the menu bar, open as usual.
    func fullScreenOnLaunch() -> some View {
        background(FullScreenOnLaunch())
    }
}

private struct FullScreenOnLaunch: NSViewRepresentable {
    func makeNSView(context _: Context) -> NSView {
        WindowWatcherView()
    }

    func updateNSView(_: NSView, context _: Context) {}
}

/// An invisible view that learns which window it ended up in.
private final class WindowWatcherView: NSView {
    private static var hasEnteredFullScreen = false

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard let window, !Self.hasEnteredFullScreen else { return }
        Self.hasEnteredFullScreen = true
        // After this pass of the run loop, so the window is on screen before it is resized.
        DispatchQueue.main.async {
            if !window.styleMask.contains(.fullScreen) { window.toggleFullScreen(nil) }
        }
    }
}
