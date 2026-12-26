import CoreLocation
import Foundation
@testable import Sonas
import Testing

// MARK: - Helpers

private let dublin = CLLocation(latitude: 53.3498, longitude: -6.2603)
private let cork = CLLocation(latitude: 51.8985, longitude: -8.4756)
private let galway = CLLocation(latitude: 53.2707, longitude: -9.0568)

/// `origin` moved north by about `metres`.
private func north(of origin: CLLocation, metres: Double) -> CLLocation {
    CLLocation(latitude: origin.coordinate.latitude + metres / 111_000, longitude: origin.coordinate.longitude)
}

/// Counts reverse geocodes. With `holdingFirst`, the first lookup waits until `release()`, so a test can
/// publish while a write is in flight.
private actor Lookups {
    private(set) var count = 0
    private var holdsFirst: Bool
    private var waiter: CheckedContinuation<Void, Never>?

    init(holdingFirst: Bool = false) {
        holdsFirst = holdingFirst
    }

    func lookUp() async -> String? {
        count += 1
        if holdsFirst, count == 1 {
            await withCheckedContinuation { waiter = $0 }
        }
        return "Somewhere"
    }

    func release() {
        holdsFirst = false
        waiter?.resume()
        waiter = nil
    }
}

// MARK: - LocationPublishPolicyTests

@Suite("Location publish policy")
struct LocationPublishPolicyTests {
    private let now = Date(timeIntervalSince1970: 1_798_000_000)

    private func place(at location: CLLocation, secondsAgo: TimeInterval) -> GeocodedPlace {
        GeocodedPlace(location: location, name: "Trinity College", date: now - secondsAgo)
    }

    @Test
    func `given a lookup an hour ago on the same spot then its name is reused`() {
        let last = place(at: dublin, secondsAgo: 3600)
        #expect(LocationPublishPolicy.reusableName(last, for: north(of: dublin, metres: 30), now: now)
            == "Trinity College")
    }

    @Test
    func `given a lookup seconds ago 100 m back then its name is reused`() {
        let last = place(at: dublin, secondsAgo: 20)
        #expect(LocationPublishPolicy.reusableName(last, for: north(of: dublin, metres: 100), now: now)
            == "Trinity College")
    }

    @Test
    func `given a lookup two minutes ago 100 m back then a new lookup is needed`() {
        let last = place(at: dublin, secondsAgo: 120)
        #expect(LocationPublishPolicy.reusableName(last, for: north(of: dublin, metres: 100), now: now) == nil)
    }

    @Test
    func `given a lookup seconds ago 500 m back then a new lookup is needed`() {
        let last = place(at: dublin, secondsAgo: 5)
        #expect(LocationPublishPolicy.reusableName(last, for: north(of: dublin, metres: 500), now: now) == nil)
    }

    @Test
    func `given no lookup yet then a lookup is needed`() {
        #expect(LocationPublishPolicy.reusableName(nil, for: dublin, now: now) == nil)
    }

    @Test
    func `given a failed lookup near the last name then that name is kept`() {
        let last = place(at: dublin, secondsAgo: 600)
        #expect(LocationPublishPolicy.fallbackName(last, for: north(of: dublin, metres: 100)) == "Trinity College")
    }

    @Test
    func `given a failed lookup far from the last name then no name is kept`() {
        let last = place(at: dublin, secondsAgo: 5)
        #expect(LocationPublishPolicy.fallbackName(last, for: cork) == nil)
    }

    @Test
    func `given a publish three minutes ago then no heartbeat is due, and at four minutes one is`() {
        let fourMinutesAgo = now - LocationPublishPolicy.heartbeatInterval
        #expect(!LocationPublishPolicy.shouldHeartbeat(lastPublish: now - 180, now: now))
        #expect(LocationPublishPolicy.shouldHeartbeat(lastPublish: fourMinutesAgo, now: now))
    }
}

// MARK: - LocationPublishTests

@MainActor
@Suite("Location publishing")
struct LocationPublishTests {
    private static func makeService(
        store: InMemoryFamilyRecordStore,
        lookups: Lookups
    ) -> LocationService {
        let defaults = UserDefaults(suiteName: "LocationPublishTests-\(UUID().uuidString)") ?? .standard
        return LocationService(
            cloudKitEnabled: true,
            reportsOwnLocation: false,
            store: store,
            config: AppConfiguration(defaults: defaults)
        ) { _ in await lookups.lookUp() }
    }

    @Test(.timeLimit(.minutes(1)))
    func `given two publishes on the same spot then the place is looked up once`() async throws {
        let lookups = Lookups()
        let service = Self.makeService(store: InMemoryFamilyRecordStore(), lookups: lookups)

        await service.publish(location: dublin, force: true)
        await service.publish(location: north(of: dublin, metres: 30), force: true)

        #expect(await lookups.count == 1)
        #expect(try await service.refresh().first?.location?.placeName == "Somewhere")
    }

    @Test(.timeLimit(.minutes(1)))
    func `given publishes while a write is in flight then only the newest is written after it`() async throws {
        let lookups = Lookups(holdingFirst: true)
        let store = InMemoryFamilyRecordStore()
        let service = Self.makeService(store: store, lookups: lookups)

        let first = Task { await service.publish(location: dublin, force: true) }
        while await lookups.count == 0 {
            try await Task.sleep(for: .milliseconds(10))
        }
        await service.publish(location: cork, force: true)
        await service.publish(location: galway, force: true)
        await lookups.release()
        await first.value

        #expect(await store.publishCount == 2, "The first write, then the newest pending one")
        #expect(try await store.fetchAll().first?.location?.coordinate == galway.coordinate)
        #expect(await lookups.count == 2)
    }
}
