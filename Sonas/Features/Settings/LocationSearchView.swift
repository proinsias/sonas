import SwiftUI

// MARK: - LocationSearchView

/// "Set Home Location": search as you type, or use the current location. Calls `onSelect` with the chosen
/// place and leaves saving it to the caller.
struct LocationSearchView: View {
    let onSelect: (HomePlace) -> Void
    @State private var viewModel = HomeLocationSearchViewModel.makeDefault()
    @State private var searchText = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if viewModel.canUseCurrentLocation {
                    Section {
                        Button {
                            Task { await choose { await viewModel.useCurrentLocation() } }
                        } label: {
                            Label("Use Current Location", systemImage: Icon.location)
                                .foregroundStyle(Color.accent)
                        }
                        .disabled(viewModel.isWorking)
                        .accessibilityIdentifier("UseCurrentLocationButton")
                    }
                }
                if let message = viewModel.message {
                    Section {
                        Text(message).foregroundStyle(Color.errorRed)
                    }
                }
                Section {
                    ForEach(viewModel.suggestions) { suggestion in
                        Button {
                            Task { await choose { await viewModel.select(suggestion) } }
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(suggestion.title).foregroundStyle(Color.primary)
                                if !suggestion.subtitle.isEmpty {
                                    Text(suggestion.subtitle)
                                        .font(.caption)
                                        .foregroundStyle(Color.secondaryLabel)
                                }
                            }
                        }
                        .accessibilityIdentifier("LocationSuggestion-\(suggestion.id)")
                    }
                }
            }
            .searchable(text: $searchText, prompt: "Search for a city or address")
            .onChange(of: searchText) { _, text in viewModel.updateQuery(text) }
            .accessibilityLabel("Location Search")
            .navigationTitle("Set Home Location")
            #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
            #endif
                .toolbar {
                    // On every platform: on Mac the sheet has no other way to close.
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }
                    }
                }
        }
        #if os(macOS)
        .frame(minWidth: 420, minHeight: 480)
        #endif
    }

    private func choose(_ pick: () async -> HomePlace?) async {
        if let place = await pick() { onSelect(place) }
    }
}
