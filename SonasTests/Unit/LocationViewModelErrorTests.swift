import CoreLocation
import Foundation
@testable import Sonas
import Testing

// MARK: - LocationViewModelErrorTests

/// The Family panel shows its skeleton, then an error, then the members. A failed fetch must show as an error
/// even before the first list arrives, and a fetch that works again must take the error away.
@MainActor
@Suite("Family panel errors")
struct LocationViewModelErrorTests {
    /// Fails its next `failures` fetches; a fetch that works delivers one member through the stream.
    private final class FlakyLocationService: LocationServiceProtocol, @unchecked Sendable {
        var failures: Int
        private(set) var familyLocations = AsyncStream<[FamilyMember]> { $0.finish() }
        private var continuation: AsyncStream<[FamilyMember]>.Continuation?

        init(failures: Int) {
            self.failures = failures
        }

        func startPublishing() async {
            let (stream, continuation) = AsyncStream.makeStream(of: [FamilyMember].self)
            familyLocations = stream
            self.continuation = continuation
        }

        func stopPublishing() async {
            continuation?.finish()
        }

        func refresh() async throws -> [FamilyMember] {
            if failures > 0 {
                failures -= 1
                throw URLError(.notConnectedToInternet)
            }
            continuation?.yield(Self.members)
            return Self.members
        }

        /// A list arriving without a fetch, as a CloudKit push would bring it.
        func deliver() {
            continuation?.yield(Self.members)
        }

        static let members = [FamilyMember(
            id: "member-alice",
            displayName: "Alice",
            location: LocationSnapshot(
                coordinate: CLLocationCoordinate2D(latitude: 53.35, longitude: -6.26),
                placeName: "Dublin",
                recordedAt: .now
            )
        )]
    }

    private static func makeViewModel(_ service: FlakyLocationService) -> LocationViewModel {
        LocationViewModel(service: service, onArrival: nil, cache: CacheService(container: nil))
    }

    /// Polls, because the view model's stream task runs on its own; the test's time limit ends a wait that
    /// never succeeds.
    private static func waitUntil(_ condition: () -> Bool) async {
        while !condition() {
            try? await Task.sleep(for: .milliseconds(10))
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func `given the first fetch fails when the panel starts then it shows the error, not the skeleton`() async {
        let service = FlakyLocationService(failures: 2)
        let vm = Self.makeViewModel(service)

        let start = Task { await vm.start() }
        await Self.waitUntil { vm.error != nil }

        #expect(vm.isLoading == false)
        #expect(vm.error?.isRetryable == true)
        await vm.stop()
        await start.value
    }

    @Test(.timeLimit(.minutes(1)))
    func `given a failed fetch when Retry works then the error goes and the members show`() async {
        let service = FlakyLocationService(failures: 2)
        let vm = Self.makeViewModel(service)
        let start = Task { await vm.start() }
        await Self.waitUntil { vm.error != nil }

        await vm.refresh()
        #expect(vm.error != nil, "The second failure keeps the error")
        await vm.refresh()
        await start.value

        #expect(vm.error == nil)
        #expect(vm.isLoading == false)
        #expect(vm.members.map(\.id) == ["member-alice"])
        await vm.stop()
    }

    @Test(.timeLimit(.minutes(1)))
    func `given members on screen and a failed refresh when a push brings the family then the error goes`() async {
        let service = FlakyLocationService(failures: 0)
        let vm = Self.makeViewModel(service)
        await vm.start()

        service.failures = 1
        await vm.refresh()
        #expect(vm.error != nil)
        service.deliver()
        await Self.waitUntil { vm.error == nil }

        #expect(vm.members.map(\.id) == ["member-alice"])
        await vm.stop()
    }
}
