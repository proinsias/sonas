import CoreLocation
import SwiftUI

// MARK: - LocationSearchView (placeholder — MKLocalSearchCompleter integration pending)

struct LocationSearchView: View {
    let onSelect: (CLLocationCoordinate2D, String) -> Void
    @State private var searchText = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                // TODO: Integrate MKLocalSearchCompleter for location autocomplete
                Text("Location search coming soon")
                    .foregroundStyle(Color.secondaryLabel)
            }
            .searchable(text: $searchText, prompt: "Search for a city or address")
            .accessibilityLabel("Location Search")
            .navigationTitle("Set Home Location")
            #if !os(macOS)
                .navigationBarTitleDisplayMode(.inline)
            #endif
                .toolbar {
                    #if !os(macOS)
                        ToolbarItem(placement: .topBarLeading) {
                            Button("Cancel") { dismiss() }
                        }
                    #endif
                }
        }
    }
}
