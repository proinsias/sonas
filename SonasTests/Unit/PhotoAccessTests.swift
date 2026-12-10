import Photos
@testable import Sonas
import Testing

// MARK: - PhotoAccessTests

@MainActor
@Suite("Photo Access Unit Tests")
struct PhotoAccessTests {
    /// Stands in for the system: starts undecided, answers the prompt after a suspension.
    @MainActor
    private final class FakeLibrary {
        var status: PHAuthorizationStatus = .notDetermined
        var answer: PHAuthorizationStatus = .authorized
        private(set) var requestCount = 0

        func request() async -> PHAuthorizationStatus {
            requestCount += 1
            await Task.yield()
            status = answer
            return answer
        }
    }

    private func makeAccess(_ library: FakeLibrary) -> PhotoAccess {
        PhotoAccess(currentStatus: { library.status }, requestStatus: { await library.request() })
    }

    @Test
    func `given undecided status when two callers ask concurrently then one request is made`() async {
        let library = FakeLibrary()
        let access = makeAccess(library)

        async let first = access.ensureAccess()
        async let second = access.ensureAccess()
        let results = await [first, second]

        #expect(results == [true, true])
        #expect(library.requestCount == 1)
    }

    @Test
    func `given decided status when asked then no request is made`() async {
        let library = FakeLibrary()
        library.status = .limited
        let access = makeAccess(library)

        #expect(await access.ensureAccess() == true)
        #expect(library.requestCount == 0)
    }

    @Test
    func `given denied status when asked then access is refused without prompting`() async {
        let library = FakeLibrary()
        library.status = .denied
        let access = makeAccess(library)

        #expect(await access.ensureAccess() == false)
        #expect(library.requestCount == 0)
    }

    @Test
    func `given user denies prompt when asked twice then second call does not prompt again`() async {
        let library = FakeLibrary()
        library.answer = .denied
        let access = makeAccess(library)

        #expect(await access.ensureAccess() == false)
        #expect(await access.ensureAccess() == false)
        #expect(library.requestCount == 1)
    }
}
