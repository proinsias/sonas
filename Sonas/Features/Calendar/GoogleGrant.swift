import Foundation

// MARK: - GoogleGrant

/// What Sonas needs from a Google sign-in, and how to read GoogleSignIn's errors. Plain Foundation, so it is
/// testable without signing in. The codes are those of GoogleSignIn-iOS 10.1.0 (`GIDSignInErrorCode`) and the
/// AppAuth 3.1.0 it uses to refresh tokens.
enum GoogleGrant {
    /// The one scope the Calendar panel needs.
    static let calendarScope = "https://www.googleapis.com/auth/calendar.readonly"

    private static let signInDomain = "com.google.GIDSignIn"
    /// `kGIDSignInErrorCodeHasNoAuthInKeychain`: no saved sign-in to refresh.
    private static let hasNoAuthInKeychain = -4
    /// `kGIDSignInErrorCodeCanceled`: the user closed Google's sign-in page.
    private static let canceled = -5
    /// `kGIDSignInErrorCodeRefreshTokenExpired`: a time-limited grant ran out.
    private static let refreshTokenExpired = -11
    /// AppAuth's `OIDOAuthTokenErrorDomain`: Google's token endpoint refused the refresh, and GoogleSignIn passes
    /// that error on unchanged.
    private static let oauthTokenDomain = "org.openid.appauth.oauth_token"
    /// `OIDErrorCodeOAuthInvalidGrant`: the grant was revoked (signed out on another device, removed in the Google
    /// account, password changed) or has expired.
    private static let invalidGrant = -10

    /// True when the user left calendar access ticked on Google's consent screen, where it can be unticked.
    static func allowsCalendar(grantedScopes: [String]?) -> Bool {
        grantedScopes?.contains(calendarScope) == true
    }

    /// True when refreshing the token failed because the grant is gone, so only signing in again helps.
    /// Anything else (offline, a server error) may pass on its own and is not a reason to ask.
    static func needsReconnect(after error: Error) -> Bool {
        let nsError = error as NSError
        switch nsError.domain {
        case signInDomain:
            return nsError.code == hasNoAuthInKeychain || nsError.code == refreshTokenExpired
        case oauthTokenDomain:
            return nsError.code == invalidGrant
        default:
            return false
        }
    }

    /// True when connecting failed only because the user closed Google's sign-in page, which is not a failure to
    /// report. Looks inside `CalendarServiceError.googleAuthFailed`, which wraps every sign-in error.
    static func isCancellation(_ error: Error) -> Bool {
        var nsError = error as NSError
        if case let CalendarServiceError.googleAuthFailed(underlying) = error {
            nsError = underlying as NSError
        }
        return nsError.domain == signInDomain && nsError.code == canceled
    }
}
