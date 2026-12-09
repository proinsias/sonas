import Foundation

// MARK: - PlaceSearchMock

/// A fixed list of places, filtered by what was typed, so UI tests and screenshots don't depend on
/// live MapKit results.
@MainActor
final class PlaceSearchMock: PlaceSearching {
    var onSuggestions: (@MainActor ([PlaceSuggestion]) -> Void)?

    private static let places: [(PlaceSuggestion, HomePlace)] = [
        (
            PlaceSuggestion(id: "dublin-ie", title: "Dublin", subtitle: "Ireland"),
            HomePlace(latitude: 53.3498, longitude: -6.2603, name: "Dublin, Ireland")
        ),
        (
            PlaceSuggestion(id: "dublin-ca", title: "Dublin", subtitle: "California, United States"),
            HomePlace(latitude: 37.7022, longitude: -121.9358, name: "Dublin, California, United States")
        ),
        (
            PlaceSuggestion(id: "cork-ie", title: "Cork", subtitle: "Ireland"),
            HomePlace(latitude: 51.8985, longitude: -8.4756, name: "Cork, Ireland")
        )
    ]

    func updateQuery(_ text: String) {
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let matches = Self.places.map(\.0).filter {
            !query.isEmpty && $0.title.localizedCaseInsensitiveContains(query)
        }
        onSuggestions?(matches)
    }

    func resolve(_ suggestion: PlaceSuggestion) async throws -> HomePlace {
        guard let place = Self.places.first(where: { $0.0 == suggestion })?.1 else {
            throw PlaceSearchError.unknownSuggestion
        }
        return place
    }
}

// MARK: - CurrentPlaceMock

@MainActor
final class CurrentPlaceMock: CurrentPlaceProviding {
    func currentPlace() async throws -> HomePlace {
        HomePlace(latitude: 37.3346, longitude: -122.0090, name: "Cupertino, CA")
    }
}
