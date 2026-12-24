#if !os(tvOS)
    @preconcurrency import EventKit
    @preconcurrency import GoogleSignIn
#endif
import Foundation
#if os(macOS)
    import AppKit
#elseif !os(tvOS)
    import UIKit
#endif

// MARK: - CalendarServiceProtocol (T027)

@MainActor
protocol CalendarServiceProtocol: AnyObject, Sendable {
    /// Fetch upcoming calendar events within the specified hour window (default: 48h).
    func fetchUpcomingEvents(hours: Int) async throws -> [CalendarEvent]
    /// Present Google Sign-In OAuth flow and store token in Keychain.
    func connectGoogleAccount() async throws
    /// Revoke Google token and remove from Keychain.
    func disconnectGoogleAccount() async
    /// True when a valid Google OAuth token is stored in Keychain.
    var isGoogleConnected: Bool { get }
    /// True when the last Google token refresh returned 401.
    var needsGoogleReconnect: Bool { get }
}

// MARK: - CalendarServiceError

enum CalendarServiceError: LocalizedError {
    case eventKitPermissionDenied
    case googleAuthFailed(Error)
    case fetchFailed(Error)
    case missingConfiguration(String)

    var errorDescription: String? {
        switch self {
        case .eventKitPermissionDenied:
            "Calendar access is required to show your events. Enable it in Settings."
        case let .googleAuthFailed(err):
            "Google Calendar connection failed: \(err.localizedDescription)"
        case let .fetchFailed(err):
            "Could not load calendar events: \(err.localizedDescription)"
        case let .missingConfiguration(key):
            "Missing configuration: \(key). See SETUP.md."
        }
    }
}

// MARK: - GoogleCalendarClient (T032)

// Handles Google Calendar REST v3 fetch with OAuth token management.

// MARK: - TVCalendarClientProtocol

protocol TVCalendarClientProtocol: AnyObject, Sendable {
    func fetchEvents(from start: Date, to end: Date) async throws -> [CalendarEvent]
}

final class GoogleCalendarClient: Sendable, TVCalendarClientProtocol {
    private enum Endpoint {
        static func events(calendarID: String) -> String {
            // Calendar ids hold characters such as `#` (holiday calendars) that a path cannot carry as they are.
            var allowed = CharacterSet.urlPathAllowed
            allowed.remove(charactersIn: "/")
            let escaped = calendarID.addingPercentEncoding(withAllowedCharacters: allowed) ?? calendarID
            return "https://www.googleapis.com/calendar/v3/calendars/\(escaped)/events"
        }
    }

    /// Shared with the calendar-list extension in `GoogleCalendarList.swift`.
    let session: URLSession
    /// Supplies and invalidates access tokens for `fetchEvents(from:to:)` (the tvOS path).
    private let tokenProvider: GoogleAccessTokenProvider

    init(session: URLSession = .shared, tokenProvider: GoogleAccessTokenProvider = .shared) {
        self.session = session
        self.tokenProvider = tokenProvider
    }

    /// Fetch events from one Google calendar (the primary one unless `calendar` is given) for the time window.
    /// - Throws `CalendarServiceError.fetchFailed` on network or decoding error.
    /// - Throws `CalendarServiceError.googleAuthFailed` on HTTP 401.
    func fetchEvents(
        accessToken: String,
        timeMin: Date,
        timeMax: Date,
        calendar: GoogleCalendarListEntry? = nil
    ) async throws -> [CalendarEvent] {
        guard var components = URLComponents(string: Endpoint.events(calendarID: calendar?.id ?? "primary")) else {
            throw CalendarServiceError.fetchFailed(NSError(domain: "GoogleCalendar", code: -1))
        }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        components.queryItems = [
            .init(name: "timeMin", value: formatter.string(from: timeMin)),
            .init(name: "timeMax", value: formatter.string(from: timeMax)),
            .init(name: "singleEvents", value: "true"),
            .init(name: "orderBy", value: "startTime"),
            .init(name: "maxResults", value: "50")
        ]

        guard let url = components.url else {
            throw CalendarServiceError.fetchFailed(NSError(domain: "GoogleCalendar", code: -1))
        }
        var request = URLRequest(url: url)
        request.addValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401 {
            throw CalendarServiceError.googleAuthFailed(
                NSError(domain: "GoogleCalendar", code: 401, userInfo: [NSLocalizedDescriptionKey: "Token expired"]),
            )
        }
        // A 403, 429 or 5xx carries an error body, not events: say so instead of failing to decode it.
        // Matches `fetchCalendarList`.
        guard status == 200 else {
            throw CalendarServiceError.fetchFailed(NSError(domain: "GoogleCalendar", code: status))
        }

        let decoded = try JSONDecoder().decode(GoogleCalendarResponse.self, from: data)
        return decoded.items.map {
            $0.toCalendarEvent(
                calendarName: calendar?.displayName ?? "Google Calendar",
                colorHex: calendar?.backgroundColor
            )
        }
    }

    /// Fetches with a token minted from the shared refresh token (see `GoogleCredentialStore`).
    func fetchEvents(from start: Date, to end: Date) async throws -> [CalendarEvent] {
        let token: String
        do {
            token = try await tokenProvider.accessToken()
        } catch let error as GoogleTokenError {
            switch error {
            case .notConnected, .revoked, .missingClientID:
                throw CalendarServiceError.googleAuthFailed(error)
            case .requestFailed:
                throw CalendarServiceError.fetchFailed(error)
            }
        }
        do {
            return try await fetchShownCalendarEvents(accessToken: token, timeMin: start, timeMax: end)
        } catch let CalendarServiceError.googleAuthFailed(error) {
            // The API rejected a token we believed valid: drop it so the next attempt refreshes.
            await tokenProvider.invalidate()
            throw CalendarServiceError.googleAuthFailed(error)
        }
    }
}

// MARK: - CalendarService (T033)

#if !os(tvOS)
    @MainActor
    final class CalendarService: CalendarServiceProtocol {
        #if !os(tvOS)
            private let eventKit = EventKitReader()
        #endif
        private let googleClient: GoogleCalendarClient
        private(set) var isGoogleConnected: Bool
        private(set) var needsGoogleReconnect: Bool = false

        init(googleClient: GoogleCalendarClient = GoogleCalendarClient()) {
            self.googleClient = googleClient
            isGoogleConnected = GIDSignIn.sharedInstance.hasPreviousSignIn()
        }

        func fetchUpcomingEvents(hours: Int = 48) async throws -> [CalendarEvent] {
            SonasLogger.calendar.info("CalendarService: fetchUpcomingEvents hours=\(hours)")
            let now = Date.now
            let end = now.addingTimeInterval(TimeInterval(hours) * 3600)
            #if !os(tvOS)
                async let iCloudEvents = eventKitOutcome(from: now, to: end)
            #endif
            async let googleEvents = fetchGoogleEvents(from: now, to: end)
            #if !os(tvOS)
                let gcal = try await googleEvents
                let ical: [CalendarEvent]
                switch await iCloudEvents {
                case let .success(events):
                    ical = events
                case let .failure(error):
                    // Without calendar permission the Google events are still worth showing; only a
                    // user with no connected Google account gets the permission error.
                    guard isGoogleConnected, case CalendarServiceError.eventKitPermissionDenied = error else {
                        throw error
                    }
                    ical = []
                }
                let merged = deduplicated(ical + gcal)
            #else
                let gcal = try await googleEvents
                let merged = gcal
            #endif
            let sorted = merged
                .filter { $0.endDate > now }
                .sorted { $0.startDate < $1.startDate }
            SonasLogger.calendar.info("CalendarService: returning \(sorted.count) events")
            return sorted
        }

        func connectGoogleAccount() async throws {
            guard let clientID = Bundle.main.object(forInfoDictionaryKey: "GIDClientID") as? String,
                  !clientID.isEmpty
            else {
                throw CalendarServiceError.missingConfiguration("GIDClientID in Info.plist")
            }
            GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)

            #if os(macOS)
                guard let presenting = rootWindow() else {
                    throw CalendarServiceError.googleAuthFailed(
                        NSError(
                            domain: "GoogleSignIn",
                            code: -1,
                            userInfo: [NSLocalizedDescriptionKey: "No presenting window available"]
                        )
                    )
                }
            #else
                guard let presenting = rootViewController() else {
                    throw CalendarServiceError.googleAuthFailed(
                        NSError(
                            domain: "GoogleSignIn",
                            code: -1,
                            userInfo: [NSLocalizedDescriptionKey: "No presenting view controller available"]
                        )
                    )
                }
            #endif

            do {
                _ = try await GIDSignIn.sharedInstance.signIn(
                    withPresenting: presenting,
                    hint: nil,
                    additionalScopes: ["https://www.googleapis.com/auth/calendar.readonly"]
                )
                isGoogleConnected = true
                needsGoogleReconnect = false
                SonasLogger.calendar.info("CalendarService: Google account connected")
            } catch {
                throw CalendarServiceError.googleAuthFailed(error)
            }
        }

        func disconnectGoogleAccount() async {
            // Revoke the grant at Google, not only forget it here: the refresh token was also copied
            // to every device on this Apple ID (see `GoogleCredentialStore`), and a signed-out token
            // would otherwise stay valid until the user removes Sonas in their Google account settings.
            // Offline or already revoked: still clear everything locally.
            if GIDSignIn.sharedInstance.currentUser == nil {
                _ = try? await GIDSignIn.sharedInstance.restorePreviousSignIn()
            }
            if GIDSignIn.sharedInstance.currentUser != nil {
                do {
                    try await GIDSignIn.sharedInstance.disconnect()
                } catch {
                    SonasLogger.error(SonasLogger.calendar, "CalendarService: Google revoke failed", error: error)
                }
            }
            GIDSignIn.sharedInstance.signOut()
            GoogleCredentialStore.save(refreshToken: nil)
            isGoogleConnected = false
            needsGoogleReconnect = false
            SonasLogger.calendar.info("CalendarService: Google account disconnected")
        }

        // MARK: - Private

        private func eventKitOutcome(from start: Date, to end: Date) async -> Result<[CalendarEvent], Error> {
            do {
                return try await .success(fetchEventKitEvents(from: start, to: end))
            } catch {
                return .failure(error)
            }
        }

        private func fetchEventKitEvents(from start: Date, to end: Date) async throws -> [CalendarEvent] {
            guard try await eventKit.requestAccess() else {
                throw CalendarServiceError.eventKitPermissionDenied
            }
            return await eventKit.occurrences(from: start, to: end)
        }

        private func fetchGoogleEvents(from start: Date, to end: Date) async throws -> [CalendarEvent] {
            guard isGoogleConnected else { return [] }

            // Silently restore a previous sign-in if we have credentials but no active user.
            if GIDSignIn.sharedInstance.currentUser == nil {
                do {
                    try await GIDSignIn.sharedInstance.restorePreviousSignIn()
                } catch {
                    needsGoogleReconnect = true
                    isGoogleConnected = false
                    SonasLogger.calendar.info("CalendarService: silent restore failed — reconnect needed")
                    return []
                }
            }

            guard let user = GIDSignIn.sharedInstance.currentUser else {
                needsGoogleReconnect = true
                isGoogleConnected = false
                return []
            }

            do {
                let refreshedUser = try await user.refreshTokensIfNeeded()
                // Hand the refresh token to the Apple TV (shared iCloud Keychain); see GoogleCredentialStore.
                GoogleCredentialStore.save(refreshToken: refreshedUser.refreshToken.tokenString)
                let token = refreshedUser.accessToken.tokenString
                return try await googleClient.fetchShownCalendarEvents(accessToken: token, timeMin: start, timeMax: end)
            } catch let calendarError as CalendarServiceError {
                // HTTP 401 from the REST client — token is invalid despite successful refresh
                if case .googleAuthFailed = calendarError {
                    needsGoogleReconnect = true
                    isGoogleConnected = false
                }
                throw calendarError
            } catch {
                // GIDSignIn token-refresh errors
                let nsError = error as NSError
                let isAuthError = nsError.domain == "com.google.GIDSignIn" &&
                    (nsError.code == -4 || nsError.code == -7) // hasNoAuthInKeychain, noCurrentUser
                if isAuthError {
                    needsGoogleReconnect = true
                    isGoogleConnected = false
                    SonasLogger.calendar.info("CalendarService: token refresh auth failure — reconnect needed")
                    return []
                }
                throw CalendarServiceError.fetchFailed(error)
            }
        }

        #if os(macOS)
            private func rootWindow() -> NSWindow? {
                NSApplication.shared.windows
                    .first { $0.isKeyWindow }
            }
        #else
            private func rootViewController() -> UIViewController? {
                UIApplication.shared.connectedScenes
                    .compactMap { $0 as? UIWindowScene }
                    .first { $0.activationState == .foregroundActive }?
                    .windows
                    .first(where: \.isKeyWindow)?
                    .rootViewController
            }
        #endif

        private func deduplicated(_ events: [CalendarEvent]) -> [CalendarEvent] {
            var seen = Set<String>()
            return events.filter { event in
                let key = "\(event.title)|\(event.startDate.timeIntervalSince1970)"
                return seen.insert(key).inserted
            }
        }
    }

    // MARK: - EventKitReader

    /// Reads the device's calendars off the main actor. `events(matching:)` is synchronous, and with several
    /// calendars it can take a noticeable moment; it used to run on the main thread at every refresh.
    private actor EventKitReader {
        /// One store for the app's lifetime; while it exists, EventKit posts `EKEventStoreChanged`.
        private let store = EKEventStore()

        func requestAccess() async throws -> Bool {
            try await store.requestFullAccessToEvents()
        }

        func occurrences(from start: Date, to end: Date) -> [CalendarEvent] {
            let predicate = store.predicateForEvents(withStart: start, end: end, calendars: nil)
            return store.events(matching: predicate).map { event in
                CalendarEvent(
                    id: CalendarEvent.occurrenceID(
                        eventIdentifier: event.eventIdentifier,
                        calendarItemIdentifier: event.calendarItemIdentifier,
                        startDate: event.startDate
                    ),
                    title: event.title ?? "(No title)",
                    startDate: event.startDate,
                    endDate: event.endDate,
                    isAllDay: event.isAllDay,
                    calendarName: event.calendar?.title ?? "iCloud",
                    source: .iCloud,
                    attendees: event.attendees?.compactMap(\.name) ?? [],
                    calendarColorHex: nil,
                )
            }
        }
    }
#endif // !os(tvOS)
