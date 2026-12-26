import CryptoKit
import Foundation

// MARK: - SpotifyConfig

/// The Spotify app registration Sonas signs in with.
///
/// Sign-in uses the Authorization Code with PKCE flow, which needs no client secret, so the
/// iPhone, iPad, Mac and Apple TV apps all use the same client ID: the one entered in Settings
/// (shared through iCloud Keychain, see `SpotifyClientIDStore`), else the one in Info.plist (`SPTClientID`).
/// Register `redirectURI` for that client in the Spotify developer dashboard.
/// https://developer.spotify.com/documentation/web-api/tutorials/code-pkce-flow
struct SpotifyConfig: Equatable {
    /// Spotify asks for a scheme used only for its sign-in, so this is not the app's `sonas://`.
    /// https://developer.spotify.com/documentation/web-api/concepts/apps
    static let redirectURI = "sonas-spotify://callback"
    static let callbackScheme = "sonas-spotify"
    /// Read-only: Now Playing needs nothing else.
    static let scopes = "user-read-currently-playing"

    let clientID: String

    /// Nil for a missing, empty or placeholder client ID, so Sonas never opens a sign-in page
    /// that is certain to fail.
    init?(clientID: String?) {
        guard let clientID, !clientID.isEmpty, clientID != "placeholder",
              !clientID.hasPrefix("YOUR_"), !clientID.contains("$(")
        else { return nil }
        self.clientID = clientID
    }

    /// The client ID entered in Settings wins over the one built into Info.plist, so a user can set up
    /// Spotify without rebuilding the app. Nil when neither is a real client ID.
    static func resolve(stored: String?, bundled: String?) -> SpotifyConfig? {
        SpotifyConfig(clientID: stored) ?? SpotifyConfig(clientID: bundled)
    }

    /// The configuration this app signs in with right now.
    static var current: SpotifyConfig? {
        resolve(
            stored: SpotifyClientIDStore.clientID,
            bundled: Bundle.main.object(forInfoDictionaryKey: "SPTClientID") as? String
        )
    }
}

// MARK: - SpotifyError

enum SpotifyError: LocalizedError, Equatable {
    /// No real Spotify client ID is saved in Settings or set as `SPTClientID` in Info.plist.
    case notConfigured
    /// No refresh token is stored: nobody has connected Spotify on this Apple ID yet.
    case notConnected
    /// Spotify rejected the stored refresh token (revoked, or the app was removed from the account).
    case revoked
    /// The user declined access on Spotify's sign-in page.
    case denied
    /// The sign-in callback did not carry the `state` Sonas sent (a stale or forged redirect).
    case stateMismatch
    /// Spotify answered 429: wait `retryAfter` seconds before asking again.
    case rateLimited(retryAfter: TimeInterval)
    case requestFailed(String)

    var errorDescription: String? {
        switch self {
        case .notConfigured: "Spotify isn't set up: enter a Spotify client ID in Sonas's Settings."
        case .notConnected: "Spotify isn't connected."
        case .revoked: "Spotify access has expired. Connect Spotify again in Settings."
        case .denied: "Spotify access was declined."
        case .stateMismatch: "The Spotify sign-in didn't match this request. Try again."
        case let .rateLimited(retryAfter): "Spotify asked Sonas to wait \(Int(retryAfter)) seconds."
        case let .requestFailed(reason): "Spotify request failed: \(reason)"
        }
    }
}

// MARK: - SpotifyCredentialStore

/// Holds the Spotify refresh token in the shared, iCloud-synchronizable keychain (`SharedKeychain`),
/// so the Apple TV, which cannot show Spotify's sign-in page, uses the account connected on the
/// iPhone, iPad or Mac.
enum SpotifyCredentialStore {
    static let service = "sonas.spotify.refreshToken"

    static var refreshToken: String? {
        SharedKeychain.load(service: service)
    }

    /// Stores (or, with `nil`, removes) the refresh token, skipping unchanged writes so the
    /// keychain item isn't re-synced on every refresh.
    static func save(refreshToken newValue: String?) {
        guard newValue != refreshToken else { return }
        SharedKeychain.save(newValue, service: service)
    }
}

// MARK: - SpotifyClientIDStore

/// Holds the Spotify client ID entered in Settings in the shared, iCloud-synchronizable keychain, so
/// it only has to be typed once per Apple ID. A client ID is public, but the keychain is what already
/// syncs between the iPhone, iPad, Mac and Apple TV apps.
enum SpotifyClientIDStore {
    static let service = "sonas.spotify.clientID"

    static var clientID: String? {
        SharedKeychain.load(service: service)
    }

    /// Stores (or, with `nil`, removes) the client ID, skipping unchanged writes.
    static func save(clientID newValue: String?) {
        guard newValue != clientID else { return }
        SharedKeychain.save(newValue, service: service)
    }
}

// MARK: - SpotifyPKCE

/// The pure parts of the PKCE flow (RFC 7636): verifier, challenge, authorize URL and callback.
enum SpotifyPKCE {
    private static let unreserved = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")

    /// A 64-character code verifier. `SystemRandomNumberGenerator` is cryptographically secure on
    /// Apple platforms.
    static func makeVerifier() -> String {
        var generator = SystemRandomNumberGenerator()
        return String((0 ..< 64).map { _ in unreserved.randomElement(using: &generator) ?? "a" })
    }

    /// `BASE64URL(SHA256(verifier))` without padding (the `S256` method).
    static func challenge(for verifier: String) -> String {
        Data(SHA256.hash(data: Data(verifier.utf8))).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    static func authorizeURL(clientID: String, challenge: String, state: String) -> URL? {
        var components = URLComponents(string: "https://accounts.spotify.com/authorize")
        components?.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "redirect_uri", value: SpotifyConfig.redirectURI),
            URLQueryItem(name: "scope", value: SpotifyConfig.scopes),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "code_challenge", value: challenge)
        ]
        return components?.url
    }

    /// The authorization code from Spotify's redirect, after checking `state`.
    static func code(fromCallback url: URL, expectedState: String) throws(SpotifyError) -> String {
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? {
            items.first { $0.name == name }?.value
        }
        guard value("state") == expectedState else { throw .stateMismatch }
        if value("error") != nil { throw .denied }
        guard let code = value("code"), !code.isEmpty else { throw .requestFailed("no code in callback") }
        return code
    }
}

// MARK: - SpotifyAccessTokenProvider

/// Opens Spotify's sign-in page in a system web sheet. The caller maps a user cancel to
/// `CancellationError`. Arguments: the authorize URL and the callback scheme.
typealias SpotifyWebAuthenticator = @MainActor @Sendable (URL, String) async throws -> URL

/// Signs in with PKCE, stores the refresh token and hands out access tokens, refreshing them
/// shortly before they expire. Mirrors `GoogleAccessTokenProvider`.
actor SpotifyAccessTokenProvider {
    static let shared = SpotifyAccessTokenProvider()

    private let session: URLSession
    private let configProvider: @Sendable () -> SpotifyConfig?
    private let loadRefreshToken: @Sendable () -> String?
    private let saveRefreshToken: @Sendable (String?) -> Void
    private let now: @Sendable () -> Date

    private var cached: (token: String, expiresAt: Date)?
    /// The refresh under way, which concurrent `accessToken()` callers join instead of starting their own.
    private var inFlightRefresh: Task<String, any Error>?

    /// Refresh this long before the real expiry so a request in flight never uses a dead token.
    private static let expirySkew: TimeInterval = 60

    init(
        session: URLSession = .shared,
        config: @escaping @Sendable () -> SpotifyConfig? = { SpotifyConfig.current },
        loadRefreshToken: @escaping @Sendable () -> String? = { SpotifyCredentialStore.refreshToken },
        saveRefreshToken: @escaping @Sendable (String?) -> Void = { SpotifyCredentialStore.save(refreshToken: $0) },
        now: @escaping @Sendable () -> Date = { .now }
    ) {
        self.session = session
        configProvider = config
        self.loadRefreshToken = loadRefreshToken
        self.saveRefreshToken = saveRefreshToken
        self.now = now
    }

    nonisolated var isConfigured: Bool {
        configProvider() != nil
    }

    nonisolated var isConnected: Bool {
        !(loadRefreshToken() ?? "").isEmpty
    }

    // MARK: Sign-in

    /// Runs the whole PKCE sign-in and stores the resulting tokens.
    /// - Throws: `SpotifyError`, or whatever `authenticate` throws (`CancellationError` on cancel).
    func signIn(authenticate: SpotifyWebAuthenticator) async throws {
        guard let config = configProvider() else { throw SpotifyError.notConfigured }
        let verifier = SpotifyPKCE.makeVerifier()
        let state = UUID().uuidString
        guard let url = SpotifyPKCE.authorizeURL(
            clientID: config.clientID,
            challenge: SpotifyPKCE.challenge(for: verifier),
            state: state
        ) else { throw SpotifyError.requestFailed("bad authorize URL") }

        let callback = try await authenticate(url, SpotifyConfig.callbackScheme)
        let code = try SpotifyPKCE.code(fromCallback: callback, expectedState: state)
        try await exchange(code: code, verifier: verifier)
    }

    /// Swaps an authorization code for tokens (the second half of `signIn`).
    func exchange(code: String, verifier: String) async throws {
        guard let config = configProvider() else { throw SpotifyError.notConfigured }
        _ = try await requestToken([
            "grant_type": "authorization_code",
            "code": code,
            "redirect_uri": SpotifyConfig.redirectURI,
            "client_id": config.clientID,
            "code_verifier": verifier
        ])
    }

    /// Forgets the tokens on every device that shares the keychain.
    func signOut() {
        cached = nil
        saveRefreshToken(nil)
    }

    // MARK: Access tokens

    /// A valid access token, refreshing if needed.
    /// - Throws: `SpotifyError`.
    func accessToken() async throws -> String {
        if let cached, cached.expiresAt > now() { return cached.token }
        // Two refreshes with the same refresh token race: when the first answer rotates it, the second answer
        // looks like a different account's (see `requestToken`) and fails. One refresh serves every caller.
        if let inFlightRefresh { return try await inFlightRefresh.value }
        let task = Task { try await refreshAccessToken() }
        inFlightRefresh = task
        defer { if inFlightRefresh == task { inFlightRefresh = nil } }
        return try await task.value
    }

    /// Drops the cached token (for example after the API answered 401) so the next call refreshes.
    func invalidate() {
        cached = nil
    }

    // MARK: Private

    /// Gets a new access token with the stored refresh token. Only `accessToken()` calls this, one at a time.
    private func refreshAccessToken() async throws -> String {
        guard let config = configProvider() else { throw SpotifyError.notConfigured }
        guard let refreshToken = loadRefreshToken(), !refreshToken.isEmpty else { throw SpotifyError.notConnected }

        do {
            return try await refresh(with: refreshToken, clientID: config.clientID)
        } catch SpotifyError.revoked {
            // FIXIT: Spotify may rotate the refresh token on each refresh, and the iPhone and Apple
            // TV refresh independently. If another device rotated it, the keychain may already hold
            // the new one: retry once with it. A rotation not yet synced still reports `revoked`
            // until the next try; move refreshing to one device if this shows up in practice.
            guard let latest = loadRefreshToken(), latest != refreshToken else { throw SpotifyError.revoked }
            return try await refresh(with: latest, clientID: config.clientID)
        }
    }

    private func refresh(with refreshToken: String, clientID: String) async throws -> String {
        try await requestToken([
            "grant_type": "refresh_token",
            "refresh_token": refreshToken,
            "client_id": clientID
        ])
    }

    /// Posts to the token endpoint, caches the access token and stores any new refresh token.
    private func requestToken(_ fields: [String: String]) async throws -> String {
        guard let url = URL(string: "https://accounts.spotify.com/api/token") else {
            throw SpotifyError.requestFailed("bad URL")
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = OAuthForm.body(fields)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw SpotifyError.requestFailed(error.localizedDescription)
        }

        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        if let token = json?["access_token"] as? String {
            // The actor was free while the request was in flight. A sign-out, or a sign-in to another account,
            // that happened meanwhile wins: storing this answer's tokens would undo it on every device.
            if let used = fields["refresh_token"] {
                guard let stored = loadRefreshToken(), !stored.isEmpty else { throw SpotifyError.notConnected }
                guard stored == used else {
                    throw SpotifyError.requestFailed("the Spotify account changed during a refresh")
                }
            }
            if let rotated = json?["refresh_token"] as? String, !rotated.isEmpty {
                saveRefreshToken(rotated)
            }
            let lifetime = (json?["expires_in"] as? Double) ?? 3600
            cached = (token, now().addingTimeInterval(max(lifetime - Self.expirySkew, 0)))
            return token
        }
        // `invalid_grant` is the documented answer for a revoked or expired refresh token.
        // https://developer.spotify.com/documentation/web-api/tutorials/refreshing-tokens
        if (json?["error"] as? String) == "invalid_grant" { throw SpotifyError.revoked }
        let status = (response as? HTTPURLResponse)?.statusCode ?? -1
        throw SpotifyError.requestFailed("HTTP \(status)")
    }
}
