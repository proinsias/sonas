import CoreLocation
import Foundation
@testable import Sonas
import Testing

// MARK: - Fakes

private let dublin = HomePlace(latitude: 53.3498, longitude: -6.2603, name: "Dublin, Ireland")
private let suggestion = PlaceSuggestion(id: "dublin", title: "Dublin", subtitle: "Ireland")

private struct SearchFailure: Error {}

@MainActor
private final class FakePlaceSearch: PlaceSearching {
    var onSuggestions: (@MainActor ([PlaceSuggestion]) -> Void)?
    private(set) var queries: [String] = []
    var resolveResult: Result<HomePlace, Error> = .success(dublin)

    func updateQuery(_ text: String) {
        queries.append(text)
    }

    func resolve(_: PlaceSuggestion) async throws -> HomePlace {
        try resolveResult.get()
    }
}

@MainActor
private final class FakeCurrentPlace: CurrentPlaceProviding {
    var result: Result<HomePlace, Error> = .success(dublin)

    func currentPlace() async throws -> HomePlace {
        try result.get()
    }
}

@MainActor
private func makeViewModel(search: FakePlaceSearch = FakePlaceSearch(), current: FakeCurrentPlace = FakeCurrentPlace())
    -> HomeLocationSearchViewModel {
    HomeLocationSearchViewModel(search: search, currentPlace: current)
}

/// An `AppConfiguration` on a throwaway defaults suite, so tests never touch the real settings.
private func makeConfig() -> AppConfiguration {
    let suite = "sonas.tests.\(UUID().uuidString)"
    return AppConfiguration(defaults: UserDefaults(suiteName: suite) ?? .standard)
}

// MARK: - HomeLocationSearchViewModel

@Suite("HomeLocationSearchViewModel")
@MainActor
struct HomeLocationSearchViewModelTests {
    @Test
    func `typing sends the text to the search`() {
        let search = FakePlaceSearch()
        let vm = makeViewModel(search: search)

        vm.updateQuery("Dub")
        vm.updateQuery("Dubl")

        #expect(search.queries == ["Dub", "Dubl"])
    }

    @Test
    func `suggestions from the search are shown`() {
        let search = FakePlaceSearch()
        let vm = makeViewModel(search: search)

        search.onSuggestions?([suggestion])

        #expect(vm.suggestions == [suggestion])
    }

    @Test
    func `emptying the text clears the suggestions`() {
        let search = FakePlaceSearch()
        let vm = makeViewModel(search: search)
        search.onSuggestions?([suggestion])

        vm.updateQuery("  ")

        #expect(vm.suggestions.isEmpty)
    }

    @Test
    func `choosing a suggestion returns the place it resolves to`() async {
        let vm = makeViewModel()

        let place = await vm.select(suggestion)

        #expect(place == dublin)
        #expect(vm.message == nil)
    }

    @Test
    func `a suggestion that cannot be resolved shows a message and no place`() async {
        let search = FakePlaceSearch()
        search.resolveResult = .failure(SearchFailure())
        let vm = makeViewModel(search: search)

        let place = await vm.select(suggestion)

        #expect(place == nil)
        #expect(vm.message == "Couldn't find that place. Try another search.")
    }

    @Test
    func `using the current location returns that place`() async {
        let vm = makeViewModel()

        let place = await vm.useCurrentLocation()

        #expect(place == dublin)
    }

    @Test
    func `a current location that cannot be found shows a message and no place`() async {
        let current = FakeCurrentPlace()
        current.result = .failure(SearchFailure())
        let vm = makeViewModel(current: current)

        let place = await vm.useCurrentLocation()

        #expect(place == nil)
        #expect(vm.message == "Couldn't find your location. Check that Location Services is on, or search instead.")
    }
}

// MARK: - AppConfiguration.setHome

@Suite("AppConfiguration home location")
@MainActor
struct HomeLocationConfigurationTests {
    @Test
    func `setting the home place stores its coordinate and name`() {
        let config = makeConfig()

        config.setHome(dublin)

        #expect(config.homeLocation?.latitude == 53.3498)
        #expect(config.homeLocation?.longitude == -6.2603)
        #expect(config.homeLocationName == "Dublin, Ireland")
    }

    @Test
    func `a new configuration has no home place`() {
        let config = makeConfig()

        #expect(config.homeLocation == nil)
        #expect(config.homeLocationName.isEmpty)
    }
}

// MARK: - WeatherViewModel reacts to the home place

@Suite("WeatherViewModel home location")
@MainActor
struct WeatherHomeLocationTests {
    @Test
    func `weather loads once a home place is set`() async {
        let config = makeConfig()
        let vm = WeatherViewModel(service: WeatherServiceMock(), cache: CacheService(container: nil), config: config)

        await vm.refresh()
        #expect(vm.snapshot == nil)
        #expect(vm.error == .notConfigured)

        config.setHome(dublin)
        await vm.refresh()

        #expect(vm.snapshot != nil)
        #expect(vm.error == nil)
    }
}
