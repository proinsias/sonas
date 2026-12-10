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

// MARK: - Syncing the home place

private final class InMemoryHomePlaceStore: HomePlaceStoring, @unchecked Sendable {
    var stored: SyncedHomePlace?

    init(_ stored: SyncedHomePlace? = nil) {
        self.stored = stored
    }

    func load() -> SyncedHomePlace? {
        stored
    }

    func save(_ place: SyncedHomePlace) {
        stored = place
    }
}

private let cork = HomePlace(latitude: 51.8985, longitude: -8.4756, name: "Cork, Ireland")
private let noon = Date(timeIntervalSinceReferenceDate: 10_000_000)

private func makeSyncedConfig(store: InMemoryHomePlaceStore?) -> AppConfiguration {
    let suite = "sonas.tests.\(UUID().uuidString)"
    return AppConfiguration(defaults: UserDefaults(suiteName: suite) ?? .standard, homePlaceStore: store)
}

@Suite("Home place sync")
@MainActor
struct HomePlaceSyncTests {
    @Test
    func `choosing a place publishes it with the time it was chosen`() {
        let store = InMemoryHomePlaceStore()
        let config = makeSyncedConfig(store: store)

        config.setHome(dublin, now: noon)

        #expect(store.stored == SyncedHomePlace(place: dublin, updatedAt: noon))
    }

    @Test
    func `a newer synced place replaces the local one`() {
        let store = InMemoryHomePlaceStore()
        let config = makeSyncedConfig(store: store)
        config.setHome(dublin, now: noon)
        store.stored = SyncedHomePlace(place: cork, updatedAt: noon.addingTimeInterval(60))

        let adopted = config.adoptSyncedHomePlace()

        #expect(adopted)
        #expect(config.homeLocationName == "Cork, Ireland")
        #expect(config.homeLocation?.latitude == 51.8985)
    }

    @Test
    func `an older synced place is ignored`() {
        let store = InMemoryHomePlaceStore()
        let config = makeSyncedConfig(store: store)
        config.setHome(dublin, now: noon)
        store.stored = SyncedHomePlace(place: cork, updatedAt: noon.addingTimeInterval(-60))

        let adopted = config.adoptSyncedHomePlace()

        #expect(!adopted)
        #expect(config.homeLocationName == "Dublin, Ireland")
    }

    @Test
    func `a device with no place adopts the synced one`() {
        let store = InMemoryHomePlaceStore(SyncedHomePlace(place: cork, updatedAt: noon))
        let config = makeSyncedConfig(store: store)

        let adopted = config.adoptSyncedHomePlace()

        #expect(adopted)
        #expect(config.homeLocationName == "Cork, Ireland")
    }

    @Test
    func `adopting a place does not publish it again`() {
        let synced = SyncedHomePlace(place: cork, updatedAt: noon)
        let store = InMemoryHomePlaceStore(synced)
        let config = makeSyncedConfig(store: store)

        config.adoptSyncedHomePlace()

        #expect(store.stored == synced)
    }

    @Test
    func `a place chosen before syncing existed is published on first adopt`() {
        let store = InMemoryHomePlaceStore()
        let defaults = UserDefaults(suiteName: "sonas.tests.\(UUID().uuidString)") ?? .standard
        AppConfiguration(defaults: defaults, homePlaceStore: nil).setHome(dublin, now: noon)
        let laterConfig = AppConfiguration(defaults: defaults, homePlaceStore: store)

        let adopted = laterConfig.adoptSyncedHomePlace()

        #expect(!adopted)
        #expect(store.stored?.place == dublin)
    }

    @Test
    func `without a store nothing syncs`() {
        let config = makeSyncedConfig(store: nil)

        config.setHome(dublin, now: noon)

        #expect(!config.adoptSyncedHomePlace())
        #expect(config.homeLocationName == "Dublin, Ireland")
    }

    @Test
    func `a synced place survives encoding`() throws {
        let synced = SyncedHomePlace(place: dublin, updatedAt: noon)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        let decoded = try decoder.decode(SyncedHomePlace.self, from: encoder.encode(synced))

        #expect(decoded == synced)
    }
}
