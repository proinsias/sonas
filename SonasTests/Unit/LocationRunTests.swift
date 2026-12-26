import Foundation
@testable import Sonas
import Testing

// MARK: - LocationRunTests

/// `LocationViewModel.run()` counts the panels showing the family; the last to leave stops the service. These
/// cover a run that ends while the service is still starting (a slow CloudKit round trip). The overlapping card
/// and detail case is in PanelRestartTests.
@MainActor
@Suite("Family panel runs")
struct LocationRunTests {
    /// Its first `startPublishing()` waits for `release()`, as a slow CloudKit round trip would. Each start opens a
    /// new stream and ends the previous one, as the real service does, and reads of the stream are counted.
    private final class SlowStartLocationService: LocationServiceProtocol, @unchecked Sendable {
        private(set) var starts = 0
        private(set) var stops = 0
        private(set) var streamReads = 0
        private var stream = AsyncStream<[FamilyMember]> { $0.finish() }
        private var continuation: AsyncStream<[FamilyMember]>.Continuation?
        private var waiter: CheckedContinuation<Void, Never>?

        var familyLocations: AsyncStream<[FamilyMember]> {
            streamReads += 1
            return stream
        }

        func startPublishing() async {
            starts += 1
            continuation?.finish()
            let (stream, continuation) = AsyncStream.makeStream(of: [FamilyMember].self)
            self.stream = stream
            self.continuation = continuation
            if starts == 1 {
                await withCheckedContinuation { waiter = $0 }
            }
        }

        func release() {
            waiter?.resume()
            waiter = nil
        }

        func deliver(_ members: [FamilyMember]) {
            continuation?.yield(members)
        }

        func stopPublishing() async {
            stops += 1
            continuation?.finish()
        }

        func refresh() async throws -> [FamilyMember] {
            []
        }
    }

    private static func member(_ name: String) -> FamilyMember {
        FamilyMember(id: "member-\(name)", displayName: name, location: nil)
    }

    /// Polls a condition the view model's own tasks make true; the test's time limit ends a wait that never does.
    private static func waitUntil(_ condition: () -> Bool) async {
        while !condition() {
            try? await Task.sleep(for: .milliseconds(10))
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func `given a run cancelled while the service is starting when it ends then the service stops and stays idle`(
    ) async throws {
        let service = SlowStartLocationService()
        let vm = LocationViewModel(service: service, onArrival: nil, cache: CacheService(container: nil))

        let card = Task { await vm.run() }
        await Self.waitUntil { service.starts == 1 }
        card.cancel()
        await card.value
        #expect(service.stops == 1, "The last panel to leave stops the service, even before any family arrived")

        service.release()
        try await Task.sleep(for: .milliseconds(100))
        #expect(service.streamReads == 0, "The cancelled start does not go on to read the family stream")
    }

    @Test(.timeLimit(.minutes(1)))
    func `given a run cancelled while the service is starting when a new run starts then the family stays live`(
    ) async throws {
        let service = SlowStartLocationService()
        let vm = LocationViewModel(service: service, onArrival: nil, cache: CacheService(container: nil))
        let card = Task { await vm.run() }
        await Self.waitUntil { service.starts == 1 }
        card.cancel()
        await card.value

        let detail = Task { await vm.run() }
        await Self.waitUntil { service.starts == 2 }
        service.deliver([Self.member("Alice")])
        await Self.waitUntil { vm.members.count == 1 }
        // The first start resumes only now, after the second opened its stream.
        service.release()
        try await Task.sleep(for: .milliseconds(100))
        service.deliver([Self.member("Alice"), Self.member("Bob")])
        await Self.waitUntil { vm.members.count == 2 }

        #expect(vm.members.map(\.displayName) == ["Alice", "Bob"])
        detail.cancel()
        await detail.value
    }
}
