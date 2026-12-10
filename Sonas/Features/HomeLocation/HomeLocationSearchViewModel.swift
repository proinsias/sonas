import Foundation
import Observation

// MARK: - HomeLocationSearchViewModel

/// Drives the "Set Home Location" sheet: suggestions as you type, and the two ways to pick a place.
/// It returns the chosen place and leaves saving it to the caller, so it never touches settings.
@Observable
@MainActor
final class HomeLocationSearchViewModel {
    private(set) var suggestions: [PlaceSuggestion] = []
    private(set) var isWorking = false
    /// Why the last attempt failed, in words the person can act on.
    private(set) var message: String?

    private let search: any PlaceSearching
    private let currentPlace: (any CurrentPlaceProviding)?

    /// False where there is no current-location lookup (Apple TV): the sheet hides the button.
    var canUseCurrentLocation: Bool {
        currentPlace != nil
    }

    init(search: any PlaceSearching, currentPlace: (any CurrentPlaceProviding)?) {
        self.search = search
        self.currentPlace = currentPlace
        search.onSuggestions = { [weak self] suggestions in
            self?.suggestions = suggestions
        }
    }

    /// Real MapKit search and Core Location, or the fixed mocks when `USE_MOCK_LOCATION=1`.
    static func makeDefault() -> HomeLocationSearchViewModel {
        if ProcessInfo.processInfo.environment["USE_MOCK_LOCATION"] == "1" {
            return HomeLocationSearchViewModel(search: PlaceSearchMock(), currentPlace: CurrentPlaceMock())
        }
        #if os(tvOS)
            return HomeLocationSearchViewModel(search: MapKitPlaceSearch(), currentPlace: nil)
        #else
            return HomeLocationSearchViewModel(search: MapKitPlaceSearch(), currentPlace: CoreLocationCurrentPlace())
        #endif
    }

    func updateQuery(_ text: String) {
        message = nil
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            suggestions = []
        }
        search.updateQuery(text)
    }

    func select(_ suggestion: PlaceSuggestion) async -> HomePlace? {
        await run(failure: "Couldn't find that place. Try another search.") {
            try await self.search.resolve(suggestion)
        }
    }

    func useCurrentLocation() async -> HomePlace? {
        await run(failure: "Couldn't find your location. Check that Location Services is on, or search instead.") {
            guard let currentPlace = self.currentPlace else { throw PlaceSearchError.locationUnavailable }
            return try await currentPlace.currentPlace()
        }
    }

    private func run(failure: String, _ work: () async throws -> HomePlace) async -> HomePlace? {
        isWorking = true
        defer { isWorking = false }
        message = nil
        do {
            return try await work()
        } catch {
            // The place is private: log the kind of failure, never the place or the query.
            SonasLogger.app.info("HomeLocationSearchViewModel: place lookup failed")
            message = failure
            return nil
        }
    }
}
