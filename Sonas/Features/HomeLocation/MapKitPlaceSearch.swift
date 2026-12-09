import MapKit

// MARK: - MapKitPlaceSearch

/// Search-as-you-type with `MKLocalSearchCompleter`, then `MKLocalSearch` to turn the chosen line into
/// a coordinate.
@MainActor
final class MapKitPlaceSearch: NSObject, PlaceSearching, @preconcurrency MKLocalSearchCompleterDelegate {
    var onSuggestions: (@MainActor ([PlaceSuggestion]) -> Void)?

    private let completer = MKLocalSearchCompleter()
    private var completions: [String: MKLocalSearchCompletion] = [:]

    override init() {
        super.init()
        completer.delegate = self
        // Cities and addresses: the weather needs a place, not a shop.
        completer.resultTypes = .address
    }

    func updateQuery(_ text: String) {
        completer.queryFragment = text
    }

    func resolve(_ suggestion: PlaceSuggestion) async throws -> HomePlace {
        guard let completion = completions[suggestion.id] else { throw PlaceSearchError.unknownSuggestion }
        let response = try await MKLocalSearch(request: MKLocalSearch.Request(completion: completion)).start()
        guard let item = response.mapItems.first else { throw PlaceSearchError.noResult }
        let coordinate = Self.coordinate(of: item)
        return HomePlace(latitude: coordinate.latitude, longitude: coordinate.longitude, name: suggestion.displayName)
    }

    // MARK: MKLocalSearchCompleterDelegate

    /// MapKit calls its delegate on the main thread, which the `@preconcurrency` conformance checks.
    func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        var byID: [String: MKLocalSearchCompletion] = [:]
        var suggestions: [PlaceSuggestion] = []
        for completion in completer.results {
            let suggestion = PlaceSuggestion(
                id: "\(completion.title)|\(completion.subtitle)",
                title: completion.title,
                subtitle: completion.subtitle
            )
            guard byID[suggestion.id] == nil else { continue }
            byID[suggestion.id] = completion
            suggestions.append(suggestion)
        }
        completions = byID
        onSuggestions?(suggestions)
    }

    // MARK: Private

    private static func coordinate(of item: MKMapItem) -> CLLocationCoordinate2D {
        if #available(iOS 26.0, macOS 26.0, tvOS 26.0, *) {
            item.location.coordinate
        } else {
            item.placemark.coordinate
        }
    }
}
