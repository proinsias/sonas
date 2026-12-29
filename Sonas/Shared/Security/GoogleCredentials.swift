import CryptoKit
import Foundation

// MARK: - GoogleCredentialStore

/// Holds the Google OAuth **refresh token** in the shared, iCloud-synchronizable keychain.
///
/// Why this exists: Apple TV cannot run Google Sign-In, and Google's device-code flow (the usual
/// answer for TVs) does not permit the Calendar scope — only `openid`, `email`, `profile` and the
/// Drive file scopes. So the iPhone/Mac app, which *can* sign in with `calendar.readonly`, publishes
/// its refresh token here (see `SharedKeychain`) and the Apple TV exchanges it for short-lived
/// access tokens with `GoogleAccessTokenProvider`.
///
/// Refresh tokens issued to an iOS OAuth client are valid for that same client ID on any platform,
/// and refreshing needs no client secret, so the TV simply reuses the iOS `GIDClientID`.
enum GoogleCredentialStore {
    static let service = "sonas.google.refreshToken"

    static var refreshToken: String? {
        SharedKeychain.load(service: service)
    }

    static var hasRefreshToken: Bool {
        refreshToken != nil
    }

    /// This device's own record (not synced) of the token it last published, as a SHA-256 fingerprint.
    static let publishedFingerprintKey = "sonas.google.publishedRefreshTokenFingerprint"

    /// Publishes this device's refresh token for the Apple TV, when it should take over the shared item.
    ///
    /// Each iPhone or Mac signed in to Google has a refresh token of its own, and the shared item holds one.
    /// Writing it at every calendar refresh made two signed-in devices overwrite each other every few minutes,
    /// each write re-synced through iCloud Keychain, and the TV used whichever arrived last (another account's,
    /// if they differ). So a device writes only when its token is new since it last published (it has just
    /// connected, or Google issued another) or when nothing is published (another device disconnected): the
    /// device that connected last serves the TV.
    static func publish(refreshToken token: String, defaults: UserDefaults = .standard) {
        let ownFingerprint = Self.fingerprint(of: token)
        let lastPublished = defaults.string(forKey: publishedFingerprintKey)
        guard shouldPublish(
            fingerprint: ownFingerprint, lastPublished: lastPublished, sharedTokenPresent: hasRefreshToken
        ) else { return }
        if refreshToken != token {
            SharedKeychain.save(token, service: service)
        }
        defaults.set(ownFingerprint, forKey: publishedFingerprintKey)
    }

    /// Removes the shared token (signing out of Google), so no device or TV keeps using it.
    static func withdraw(defaults: UserDefaults = .standard) {
        SharedKeychain.save(nil, service: service)
        defaults.removeObject(forKey: publishedFingerprintKey)
    }

    /// Whether this device should write its token: it changed since this device last published it, or the
    /// shared item is empty. `sharedTokenPresent` reads the keychain, so it is only evaluated when needed.
    static func shouldPublish(
        fingerprint: String,
        lastPublished: String?,
        sharedTokenPresent: @autoclosure () -> Bool
    ) -> Bool {
        fingerprint != lastPublished || !sharedTokenPresent()
    }

    /// A one-way fingerprint, so this device can recognise its own token without keeping a second copy of it.
    static func fingerprint(of token: String) -> String {
        SHA256.hash(data: Data(token.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

// MARK: - GoogleTokenError

enum GoogleTokenError: LocalizedError, Equatable {
    /// No refresh token is stored: the user hasn't signed in to Google on iPhone/Mac yet.
    case notConnected
    /// Google rejected the refresh token (revoked, expired or the account password changed).
    case revoked
    /// `GIDClientID` is missing from Info.plist.
    case missingClientID
    case requestFailed(String)

    var errorDescription: String? {
        switch self {
        case .notConnected: "Google Calendar isn't connected."
        case .revoked: "Google access was revoked. Sign in to Google again in Sonas on your iPhone."
        case .missingClientID: "Missing configuration: GIDClientID in Info.plist."
        case let .requestFailed(reason): "Could not refresh the Google token: \(reason)"
        }
    }
}

// MARK: - GoogleAccessTokenProvider

/// Exchanges the stored refresh token for access tokens and caches them until shortly before expiry.
actor GoogleAccessTokenProvider {
    static let shared = GoogleAccessTokenProvider()

    private let session: URLSession
    private let clientIDProvider: @Sendable () -> String?
    private let refreshTokenProvider: @Sendable () -> String?
    private let now: @Sendable () -> Date

    /// An access token, and the refresh token that minted it.
    private struct CachedToken {
        let token: String
        let expiresAt: Date
        let refreshToken: String
    }

    private var cached: CachedToken?

    /// Refresh this long before the real expiry so a request in flight never uses a dead token.
    private static let expirySkew: TimeInterval = 60

    init(
        session: URLSession = .shared,
        clientID: @escaping @Sendable () -> String? = {
            Bundle.main.object(forInfoDictionaryKey: "GIDClientID") as? String
        },
        refreshToken: @escaping @Sendable () -> String? = { GoogleCredentialStore.refreshToken },
        now: @escaping @Sendable () -> Date = { .now }
    ) {
        self.session = session
        clientIDProvider = clientID
        refreshTokenProvider = refreshToken
        self.now = now
    }

    /// A valid access token, refreshing if needed.
    /// - Throws: `GoogleTokenError`.
    func accessToken() async throws -> String {
        let storedRefreshToken = refreshTokenProvider()
        // The cache is only good for the refresh token that minted it. Signing in again on the iPhone (perhaps to
        // another account) publishes a new one, and the old account's access token used to stay in use here for
        // up to an hour.
        if let cached, cached.refreshToken == storedRefreshToken, cached.expiresAt > now() { return cached.token }

        guard let refreshToken = storedRefreshToken, !refreshToken.isEmpty else {
            throw GoogleTokenError.notConnected
        }
        guard let clientID = clientIDProvider(), !clientID.isEmpty, !clientID.hasPrefix("YOUR_") else {
            throw GoogleTokenError.missingClientID
        }
        guard let url = URL(string: "https://oauth2.googleapis.com/token") else {
            throw GoogleTokenError.requestFailed("bad URL")
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = OAuthForm.body([
            "client_id": clientID,
            "refresh_token": refreshToken,
            "grant_type": "refresh_token"
        ])

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw GoogleTokenError.requestFailed(error.localizedDescription)
        }

        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        if let token = json?["access_token"] as? String {
            let lifetime = (json?["expires_in"] as? Double) ?? 3600
            let expiresAt = now().addingTimeInterval(max(lifetime - Self.expirySkew, 0))
            cached = CachedToken(token: token, expiresAt: expiresAt, refreshToken: refreshToken)
            return token
        }
        // `invalid_grant` is the documented answer for a revoked/expired refresh token.
        if (json?["error"] as? String) == "invalid_grant" { throw GoogleTokenError.revoked }
        let status = (response as? HTTPURLResponse)?.statusCode ?? -1
        throw GoogleTokenError.requestFailed("HTTP \(status)")
    }

    /// Drops the cached token (e.g. after the API answered 401) so the next call refreshes.
    func invalidate() {
        cached = nil
    }
}
