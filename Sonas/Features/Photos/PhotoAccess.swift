@preconcurrency import Photos

// MARK: - PhotoAccess

/// Single entry point for Photos authorization.
///
/// Both the slideshow load and the album picker need access. Calling
/// `PHPhotoLibrary.requestAuthorization` from each while the system prompt is still showing
/// can leave the prompt or its focus stuck on tvOS, so concurrent callers share one request and
/// an already-decided status never triggers another.
@MainActor
final class PhotoAccess {
    static let shared = PhotoAccess()

    private let currentStatus: @MainActor () -> PHAuthorizationStatus
    private let requestStatus: @MainActor () async -> PHAuthorizationStatus
    private var inFlight: Task<PHAuthorizationStatus, Never>?

    init(
        currentStatus: @escaping @MainActor () -> PHAuthorizationStatus = {
            PHPhotoLibrary.authorizationStatus(for: .readWrite)
        },
        requestStatus: @escaping @MainActor () async -> PHAuthorizationStatus = {
            await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        }
    ) {
        self.currentStatus = currentStatus
        self.requestStatus = requestStatus
    }

    /// Returns whether Photos access is granted (full or limited), prompting at most once.
    func ensureAccess() async -> Bool {
        let status = currentStatus()
        if status != .notDetermined {
            if !Self.isGranted(status) {
                SonasLogger.photos.error("PhotoAccess: status is \(status.rawValue) (1 restricted, 2 denied)")
            }
            return Self.isGranted(status)
        }

        let task = inFlight ?? Task { await requestStatus() }
        inFlight = task
        let result = await task.value
        inFlight = nil
        return Self.isGranted(result)
    }

    private static func isGranted(_ status: PHAuthorizationStatus) -> Bool {
        status == .authorized || status == .limited
    }
}
