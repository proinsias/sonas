import Foundation

// MARK: - PlaceSuggestion

/// One line in the list that fills as you type, before it is resolved to a coordinate.
struct PlaceSuggestion: Identifiable, Equatable {
    let id: String
    let title: String
    let subtitle: String

    /// "Dublin, Ireland": what Settings shows once the place is chosen.
    var displayName: String {
        [title, subtitle].filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

// MARK: - PlaceSearching

/// Search-as-you-type for a place. MapKit implements it for real runs; a fixed list stands in for
/// UI tests so they don't depend on live results.
@MainActor
protocol PlaceSearching: AnyObject {
    /// Called each time the suggestions for the latest query change.
    var onSuggestions: (@MainActor ([PlaceSuggestion]) -> Void)? { get set }
    func updateQuery(_ text: String)
    /// The coordinate and name for a suggestion the user picked.
    func resolve(_ suggestion: PlaceSuggestion) async throws -> HomePlace
}

// MARK: - CurrentPlaceProviding

/// Where the device is now, as a named place ("Use Current Location").
@MainActor
protocol CurrentPlaceProviding: AnyObject {
    func currentPlace() async throws -> HomePlace
}

// MARK: - PlaceSearchError

enum PlaceSearchError: Error {
    case unknownSuggestion
    case noResult
    case locationDenied
    case locationUnavailable
}
