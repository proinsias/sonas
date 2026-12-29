import Foundation

// MARK: - TVCalendarServiceProtocol

@MainActor
protocol TVCalendarServiceProtocol: AnyObject, Sendable {
    func fetchUpcomingEvents(hours: Int) async throws -> [CalendarEvent]
    var isGoogleConnected: Bool { get }
    var needsReauth: Bool { get }
}

// MARK: - TVCalendarService

@MainActor
final class TVCalendarService: TVCalendarServiceProtocol {
    private let client: TVCalendarClientProtocol
    /// True when connection state comes from the shared keychain (production). Tests that inject
    /// `isConnected` pin the state instead.
    private let readsSharedCredentials: Bool

    private(set) var isGoogleConnected: Bool = false
    private(set) var needsReauth: Bool = false

    /// Production initialiser. The Apple TV can't sign in to Google itself (Google's device flow
    /// doesn't allow the Calendar scope), so "connected" means the iPhone/Mac app has published
    /// a refresh token to the shared iCloud Keychain — see `GoogleCredentialStore`.
    init(client: TVCalendarClientProtocol = GoogleCalendarClient()) {
        self.client = client
        readsSharedCredentials = true
        isGoogleConnected = GoogleCredentialStore.hasRefreshToken
    }

    init(client: TVCalendarClientProtocol, isConnected: Bool) {
        self.client = client
        readsSharedCredentials = false
        isGoogleConnected = isConnected
    }

    func fetchUpcomingEvents(hours: Int = 48) async throws -> [CalendarEvent] {
        // The iPhone may have signed in (or the keychain item may have synced) since the last poll.
        if readsSharedCredentials { isGoogleConnected = GoogleCredentialStore.hasRefreshToken }

        guard isGoogleConnected else {
            // Surfaces the "connect Google Calendar" prompt instead of a generic fetch failure.
            needsReauth = true
            throw CalendarServiceError.googleAuthFailed(
                NSError(domain: "TVCS", code: -1)
            )
        }

        let now = Date.now
        let end = now.addingTimeInterval(TimeInterval(hours) * 3600)
        // Only this attempt decides: after a reconnect, a network failure is a failed fetch, not a reason to keep
        // asking for Google Calendar to be connected.
        needsReauth = false

        do {
            let events = try await client.fetchEvents(from: now, to: end)
            return events.sorted { $0.startDate < $1.startDate }
        } catch let error as CalendarServiceError {
            if case .googleAuthFailed = error {
                needsReauth = true
            }
            throw error
        } catch {
            let nsError = error as NSError
            if nsError.code == 401 {
                needsReauth = true
                throw CalendarServiceError.googleAuthFailed(error)
            }
            throw CalendarServiceError.fetchFailed(error)
        }
    }
}
