import Foundation
@testable import Sonas
import Testing

// MARK: - PhotoImageRequestTests

/// A photo the user moved past is cancelled: its Photos request stops and the caller gets `CancellationError`,
/// exactly once, whatever order the cancellation and Photos' callback come in.
@Suite("Photo request cancellation")
struct PhotoImageRequestTests {
    private typealias ImageContinuation = CheckedContinuation<UncheckedImage, Error>

    /// Set from any thread, read by the test.
    private final class Marker: @unchecked Sendable {
        private let lock = NSLock()
        private var marked = false

        var isMarked: Bool {
            lock.withLock { marked }
        }

        func mark() {
            lock.withLock { marked = true }
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func `given a started request when the task is cancelled then the request stops and the caller is cancelled`(
    ) async {
        let request = PhotoImageRequest()
        let began = Marker()
        let stopped = Marker()
        let load = Task {
            try await withCheckedThrowingContinuation { (continuation: ImageContinuation) in
                guard request.begin(continuation) else { return }
                request.started { stopped.mark() }
                began.mark()
            }
        }
        while !began.isMarked {
            try? await Task.sleep(for: .milliseconds(10))
        }

        request.cancel()
        // Photos then calls back with its own cancellation, or a late image: the caller is not resumed twice.
        request.finish(.success(UncheckedImage(image: PlatformImage())))

        await #expect(throws: CancellationError.self) { try await load.value }
        #expect(stopped.isMarked)
    }

    @Test(.timeLimit(.minutes(1)))
    func `given the task was cancelled before the request started then no request starts`() async {
        let request = PhotoImageRequest()
        let began = Marker()
        request.cancel()

        let load = Task {
            try await withCheckedThrowingContinuation { (continuation: ImageContinuation) in
                if request.begin(continuation) { began.mark() }
            }
        }

        await #expect(throws: CancellationError.self) { try await load.value }
        #expect(!began.isMarked)
    }

    @Test(.timeLimit(.minutes(1)))
    func `given the image arrives then the caller gets it`() async throws {
        let request = PhotoImageRequest()
        let load = Task {
            try await withCheckedThrowingContinuation { (continuation: ImageContinuation) in
                _ = request.begin(continuation)
                request.finish(.success(UncheckedImage(image: PlatformImage())))
            }
        }

        _ = try await load.value
    }
}
