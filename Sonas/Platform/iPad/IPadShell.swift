import SwiftUI

/// The root navigation shell for iPad regular width layout. All behaviour lives in `SonasShell`,
/// which iPad and Mac share.
struct IPadShell: View {
    var body: some View {
        SonasShell(offline: nil)
    }
}
