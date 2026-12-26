#if !os(tvOS)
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
    /// True when Google's grant is gone (refused token, revoked or expired), so only signing in again helps.
    var needsGoogleReconnect: Bool { get }
    /// True when the last fetch returned the device's own events without Google's, because Google's request
    /// failed. The events panel then keeps the Google events it already had and marks them as not up to date.
    var googleFetchFailed: Bool { get }
}

extension CalendarServiceProtocol {
    /// Services with no Google half (mocks, test doubles) never miss it.
    var googleFetchFailed: Bool {
        false
    }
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
    /// Most pages of events read per calendar (250 each), far more than a 48-hour window holds.
    static let maxEventPages = 10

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
        let baseItems: [URLQueryItem] = [
            .init(name: "timeMin", value: formatter.string(from: timeMin)),
            .init(name: "timeMax", value: formatter.string(from: timeMax)),
            .init(name: "singleEvents", value: "true"),
            .init(name: "orderBy", value: "startTime"),
            .init(name: "maxResults", value: "250")
        ]

        // A busy shared calendar can have more events in the window than one page holds; the first 50 used to be
        // all that showed. Pages are capped so a server that keeps sending a token can't loop for ever.
        var items: [GoogleCalendarItem] = []
        var pageToken: String?
        var pages = 0
        repeat {
            components.queryItems = baseItems + (pageToken.map { [URLQueryItem(name: "pageToken", value: $0)] } ?? [])
            guard let url = components.url else {
                throw CalendarServiceError.fetchFailed(NSError(domain: "GoogleCalendar", code: -1))
            }
            let page = try await fetchEventPage(url: url, accessToken: accessToken)
            items += page.items
            pageToken = page.nextPageToken
            pages += 1
        } while pageToken != nil && pages < Self.maxEventPages

        // A working location ("Home", "Office") is a status Google Calendar shows beside the day, not an event;
        // listed as one, it opened the agenda as an all-day entry every weekday.
        let shown = items.filter { $0.eventType != "workingLocation" }
        return shown.map {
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
        private let eventKit = EventKitReader()
        private let googleClient: GoogleCalendarClient
        private(set) var isGoogleConnected: Bool
        private(set) var needsGoogleReconnect: Bool = false
        private(set) var googleFetchFailed: Bool = false

        init(googleClient: GoogleCalendarClient = GoogleCalendarClient()) {
            self.googleClient = googleClient
            isGoogleConnected = GIDSignIn.sharedInstance.hasPreviousSignIn()
        }

        func fetchUpcomingEvents(hours: Int = 48) async throws -> [CalendarEvent] {
            SonasLogger.calendar.info("CalendarService: fetchUpcomingEvents hours=\(hours)")
            let now = Date.now
            let end = now.addingTimeInterval(TimeInterval(hours) * 3600)
            async let iCloudEvents = eventKitOutcome(from: now, to: end)
            async let googleEvents = googleOutcome(from: now, to: end)
            let google = await googleEvents
            let iCloud = await iCloudEvents
            googleFetchFailed = false
            // Read after both fetches: a Google sign-in that can't be restored turns isGoogleConnected off.
            let outcome = try CalendarMerge.combine(
                iCloud: iCloud, google: google, isGoogleConnected: isGoogleConnected, now: now
            )
            if outcome.googleFailed, case let .failure(error) = google {
                SonasLogger.error(SonasLogger.calendar, "CalendarService: Google events unavailable", error: error)
                googleFetchFailed = true
            }
            SonasLogger.calendar.info("CalendarService: returning \(outcome.events.count) events")
            return outcome.events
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

            let result: GIDSignInResult
            do {
                result = try await GIDSignIn.sharedInstance.signIn(
                    withPresenting: presenting, hint: nil, additionalScopes: [GoogleGrant.calendarScope]
                )
            } catch {
                throw CalendarServiceError.googleAuthFailed(error)
            }
            try requireCalendarAccess(in: result)
            isGoogleConnected = true
            needsGoogleReconnect = false
            SonasLogger.calendar.info("CalendarService: Google account connected")
        }

        /// Google's consent screen lets the user untick calendar access. Connected without it, every fetch is
        /// refused (403) with no reconnect offered, and the saved sign-in brought that back at each launch
        /// (`hasPreviousSignIn()`), so this signs out again. Signing out only forgets the grant on this device:
        /// revoking it could cut off another device's working one.
        private func requireCalendarAccess(in result: GIDSignInResult) throws {
            guard !GoogleGrant.allowsCalendar(grantedScopes: result.user.grantedScopes) else { return }
            GIDSignIn.sharedInstance.signOut()
            isGoogleConnected = false
            throw CalendarServiceError.googleAuthFailed(
                NSError(
                    domain: "GoogleSignIn",
                    code: -2,
                    userInfo: [
                        NSLocalizedDescriptionKey: "Calendar access wasn't allowed. "
                            + "Connect again and allow Sonas to see your calendars."
                    ]
                )
            )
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

        private func googleOutcome(from start: Date, to end: Date) async -> Result<[CalendarEvent], Error> {
            do {
                return try await .success(fetchGoogleEvents(from: start, to: end))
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
                // HTTP 401 from the REST client: the token is refused despite a successful refresh. Like the other
                // reconnect cases this returns no Google events rather than failing, so the panel shows the
                // reconnect prompt (and the device's own events) instead of "Calendar Unavailable".
                guard case .googleAuthFailed = calendarError else { throw calendarError }
                needsGoogleReconnect = true
                isGoogleConnected = false
                return []
            } catch {
                // GoogleSignIn's token refresh. A grant revoked or expired while the app runs used to fall through
                // to fetchFailed, so the reconnect prompt only came after a relaunch.
                if GoogleGrant.needsReconnect(after: error) {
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
    }
#endif // !os(tvOS)
