import CoreLocation
import Foundation
@testable import Sonas
import Testing

// MARK: - Helpers

private let home = CLLocationCoordinate2D(latitude: 53.3498, longitude: -6.2603)
private let dublinCentre = CLLocation(latitude: 53.3498, longitude: -6.2603)
private let farAway = CLLocation(latitude: 51.8985, longitude: -8.4756) // Cork

private func member(_ id: String, _ name: String, place: String?) -> FamilyMember {
    FamilyMember(
        id: id,
        displayName: name,
        location: place.map { LocationSnapshot(coordinate: home, placeName: $0, recordedAt: .now) }
    )
}

@MainActor
private func makeConfig(userName: String = "Alice") -> AppConfiguration {
    let suite = "FamilyLocationTests-\(UUID().uuidString)"
    let config = AppConfiguration(defaults: UserDefaults(suiteName: suite) ?? .standard)
    config.userName = userName
    return config
}

/// The tests publish by calling `publish` themselves. Reporting its own location would drive the host app's real
/// location manager, which adds publishes of the simulator's location (or a permission prompt on CI).
@MainActor
private func makeService(
    store: InMemoryFamilyRecordStore,
    config: AppConfiguration = makeConfig(),
    geocoded: String? = "Cork"
) -> LocationService {
    LocationService(cloudKitEnabled: true, reportsOwnLocation: false, store: store, config: config) { _ in geocoded }
}

/// Waits for a stream value that satisfies `matches`. The test's time limit ends a wait that never succeeds.
@MainActor
private func nextMembers(
    from service: LocationService,
    where matches: ([FamilyMember]) -> Bool = { !$0.isEmpty }
) async -> [FamilyMember]? {
    for await members in service.familyLocations where matches(members) {
        return members
    }
    return nil
}

/// Polls until `condition` holds; the test's time limit ends a wait that never succeeds.
@MainActor
private func waitUntil(_ condition: () async -> Bool) async {
    while await !condition() {
        try? await Task.sleep(for: .milliseconds(10))
    }
}

private actor ArrivalLog {
    private(set) var arrivals: [String] = []
    func add(_ name: String, _ place: String) {
        arrivals.append("\(name)@\(place)")
    }
}

// MARK: - PlaceNamer

@Suite("Place naming")
struct PlaceNamerTests {
    @Test
    func `given a spot within 150 m of home then it is called Home`() {
        let nearby = CLLocationCoordinate2D(latitude: home.latitude + 0.001, longitude: home.longitude) // about 111 m
        #expect(PlaceNamer.name(at: nearby, home: home, geocoded: "Dublin") == "Home")
    }

    @Test
    func `given a spot beyond 150 m from home then the geocoded name is used`() {
        let away = CLLocationCoordinate2D(latitude: home.latitude + 0.002, longitude: home.longitude) // about 222 m
        #expect(PlaceNamer.name(at: away, home: home, geocoded: "Trinity College") == "Trinity College")
    }

    @Test
    func `given no home place then the geocoded name is used`() {
        #expect(PlaceNamer.name(at: home, home: nil, geocoded: "Dublin") == "Dublin")
    }

    @Test
    func `given geocoding failed then the place is Unknown`() {
        #expect(PlaceNamer.name(at: home, home: nil, geocoded: nil) == "Unknown")
        #expect(PlaceNamer.name(at: home, home: nil, geocoded: "") == "Unknown")
    }

    @Test
    func `given a placemark then a point of interest beats its name and its town`() {
        #expect(PlaceNamer.geocodedName(areaOfInterest: "Phoenix Park", name: "Park Rd", locality: "Dublin")
            == "Phoenix Park")
        #expect(PlaceNamer.geocodedName(areaOfInterest: nil, name: "Park Rd", locality: "Dublin") == "Park Rd")
        #expect(PlaceNamer.geocodedName(areaOfInterest: nil, name: "", locality: "Dublin") == "Dublin")
        #expect(PlaceNamer.geocodedName(areaOfInterest: nil, name: nil, locality: nil) == nil)
    }
}

// MARK: - ArrivalDetector

@Suite("Arrival detection")
struct ArrivalDetectorTests {
    @Test
    func `given the first update then nobody has arrived`() {
        var detector = ArrivalDetector()
        let arrivals = detector.arrivals(in: [member("a", "Alice", place: "Home"), member("b", "Bob", place: "Cork")])
        #expect(arrivals.isEmpty)
    }

    @Test
    func `given the same places again then nobody has arrived`() {
        var detector = ArrivalDetector()
        let members = [member("a", "Alice", place: "Home")]
        _ = detector.arrivals(in: members)
        #expect(detector.arrivals(in: members).isEmpty)
    }

    @Test
    func `given a member moves then that member has arrived`() {
        var detector = ArrivalDetector()
        _ = detector.arrivals(in: [member("a", "Alice", place: "Home"), member("b", "Bob", place: "Cork")])

        let arrivals = detector.arrivals(in: [member("a", "Alice", place: "Work"), member("b", "Bob", place: "Cork")])

        #expect(arrivals == [ArrivalDetector.Arrival(memberName: "Alice", placeName: "Work")])
    }

    @Test
    func `given a member with no place then nothing is reported`() {
        var detector = ArrivalDetector()
        _ = detector.arrivals(in: [member("a", "Alice", place: "Home")])
        #expect(detector.arrivals(in: [member("a", "Alice", place: nil)]).isEmpty)
        #expect(detector.arrivals(in: [member("a", "Alice", place: "")]).isEmpty)
    }

    @Test
    func `given a failed place lookup then nobody has arrived, and nobody when the place comes back`() {
        var detector = ArrivalDetector()
        _ = detector.arrivals(in: [member("a", "Alice", place: "Dublin Airport")])

        let duringFailure = detector.arrivals(in: [member("a", "Alice", place: PlaceNamer.unknown)])
        let afterRecovery = detector.arrivals(in: [member("a", "Alice", place: "Dublin Airport")])

        #expect(duringFailure.isEmpty)
        #expect(afterRecovery.isEmpty)
    }
}

// MARK: - Your name

@MainActor
@Suite("Family display name")
struct SharedDisplayNameTests {
    @Test
    func `given a typed name then it is shared, trimmed`() {
        #expect(makeConfig(userName: "  Alice  ").sharedDisplayName == "Alice")
    }

    @Test
    func `given a blank name then a fallback is shared`() {
        #expect(!makeConfig(userName: "   ").sharedDisplayName.isEmpty)
    }
}

// MARK: - LocationService with an in-memory store

@MainActor
@Suite("Family location service")
struct FamilyLocationServiceTests {
    @Test(.timeLimit(.minutes(1)))
    func `given two publishes from one device then the family has one member`() async throws {
        let store = InMemoryFamilyRecordStore()
        let service = makeService(store: store)
        await service.startPublishing()

        await service.publish(location: dublinCentre, force: true)
        await service.publish(location: farAway, force: true)

        let members = try await service.refresh()
        #expect(members.count == 1)
        #expect(members.first?.id == "member-me")
        #expect(await store.publishCount == 2)
    }

    @Test(.timeLimit(.minutes(1)))
    func `given a device that cannot report its location then it still shows the family`() async {
        let other = FamilyMember(
            id: "member-other",
            displayName: "Sam",
            location: LocationSnapshot(coordinate: dublinCentre.coordinate, placeName: "Cork", recordedAt: .now)
        )
        let store = InMemoryFamilyRecordStore(others: [other])
        let service = LocationService(
            cloudKitEnabled: true,
            reportsOwnLocation: false,
            store: store,
            config: makeConfig()
        ) { _ in nil }
        await service.startPublishing()

        let members = await nextMembers(from: service)

        #expect(members?.map(\.id) == ["member-other"])
        #expect(await store.subscribeCount == 1)
        #expect(await store.publishCount == 0)
    }

    @Test(.timeLimit(.minutes(1)))
    func `given a name in Settings then it is the published display name`() async throws {
        let service = makeService(store: InMemoryFamilyRecordStore(), config: makeConfig(userName: "Alice"))
        await service.startPublishing()

        await service.publish(location: farAway, force: true)

        #expect(try await service.refresh().first?.displayName == "Alice")
    }

    @Test(.timeLimit(.minutes(1)))
    func `given a spot near the home place then it is published as Home`() async throws {
        let config = makeConfig()
        config.setHome(HomePlace(latitude: home.latitude, longitude: home.longitude, name: "Dublin, Ireland"))
        let service = makeService(store: InMemoryFamilyRecordStore(), config: config)
        await service.startPublishing()

        await service.publish(location: dublinCentre, force: true)

        #expect(try await service.refresh().first?.location?.placeName == "Home")
    }

    @Test(.timeLimit(.minutes(1)))
    func `given a spot away from home then the geocoded place is published`() async throws {
        let service = makeService(store: InMemoryFamilyRecordStore(), geocoded: "Cork")
        await service.startPublishing()

        await service.publish(location: farAway, force: true)

        #expect(try await service.refresh().first?.location?.placeName == "Cork")
    }

    @Test(.timeLimit(.minutes(1)))
    func `given the service is stopped then started then updates still arrive`() async {
        let service = makeService(store: InMemoryFamilyRecordStore())
        await service.startPublishing()
        await service.stopPublishing()
        await service.startPublishing()

        await service.publish(location: farAway, force: true)

        let members = await nextMembers(from: service)
        #expect(members?.map(\.id) == ["member-me"])
    }

    @Test(.timeLimit(.minutes(1)))
    func `given a push from CloudKit then another person's change is fetched`() async throws {
        let store = InMemoryFamilyRecordStore()
        let service = makeService(store: store)
        await service.startPublishing()

        await store.seed(member("member-bob", "Bob", place: "Cork"))
        // The listener registers asynchronously after startPublishing(); post until the change is seen rather
        // than guessing how long registration takes.
        let poster = Task {
            while !Task.isCancelled {
                NotificationCenter.default.post(name: .familyLocationsDidChange, object: nil)
                try? await Task.sleep(for: .milliseconds(50))
            }
        }
        let members = await nextMembers(from: service)
        poster.cancel()
        #expect(members?.map(\.displayName) == ["Bob"])
    }

    @Test(.timeLimit(.minutes(1)))
    func `given CloudKit is off then nothing is published`() async {
        let store = InMemoryFamilyRecordStore()
        let service = LocationService(cloudKitEnabled: false, store: store, config: makeConfig())

        await service.publish(location: farAway, force: true)

        #expect(await store.publishCount == 0)
        #expect(service.unavailableReason != nil)
    }

    @Test(.timeLimit(.minutes(1)))
    func `given the service starts then it subscribes to changes`() async {
        let store = InMemoryFamilyRecordStore()
        let service = makeService(store: store)

        await service.startPublishing()

        #expect(await store.subscribeCount == 1)
    }

    @Test(.timeLimit(.minutes(1)))
    func `given the panel opens again then the subscription is not saved again`() async {
        let store = InMemoryFamilyRecordStore()
        let service = makeService(store: store)

        await service.startPublishing()
        await service.stopPublishing()
        await service.startPublishing()

        #expect(await store.subscribeCount == 1)
    }
}

// MARK: - Announcing on open

@MainActor
@Suite("Announcing this device")
struct AnnounceTests {
    private let now = Date(timeIntervalSince1970: 1_798_000_000)

    @Test
    func `given a publish a minute ago under the same name then the panel announces nothing`() {
        #expect(!LocationService.shouldAnnounce(name: "Ann", lastName: "Ann", lastPublish: now - 60, now: now))
    }

    @Test
    func `given a new name then the panel announces it at once`() {
        #expect(LocationService.shouldAnnounce(name: "Annie", lastName: "Ann", lastPublish: now - 60, now: now))
    }

    @Test
    func `given nothing published since launch then the panel announces`() {
        #expect(LocationService.shouldAnnounce(name: "Ann", lastName: nil, lastPublish: .distantPast, now: now))
    }

    @Test
    func `given a long-still device then the panel announces again`() {
        let stale = now - LocationService.announceInterval
        #expect(LocationService.shouldAnnounce(name: "Ann", lastName: "Ann", lastPublish: stale, now: now))
    }
}

// MARK: - LocationViewModel arrivals

@MainActor
@Suite("Family arrivals")
struct FamilyArrivalTests {
    @Test(.timeLimit(.minutes(1)))
    func `given the first load then no arrival is reported, and a later move reports one`() async throws {
        let store = InMemoryFamilyRecordStore(others: [member("member-bob", "Bob", place: "Cork")])
        let service = makeService(store: store)
        let log = ArrivalLog()
        let viewModel = LocationViewModel(
            service: service,
            onArrival: { name, place in await log.add(name, place) },
            cache: CacheService(container: nil)
        )

        await viewModel.start()
        try await Task.sleep(for: .milliseconds(100))
        #expect(await log.arrivals.isEmpty)

        await store.seed(member("member-bob", "Bob", place: "Dublin"))
        _ = try await service.refresh()
        await waitUntil { await !log.arrivals.isEmpty }

        #expect(await log.arrivals == ["Bob@Dublin"])
        await viewModel.stop()
    }
}
