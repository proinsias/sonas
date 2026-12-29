import Foundation
@testable import Sonas
import Testing

// MARK: - GoogleGrantTests

/// Reading GoogleSignIn's errors: which mean the grant is gone (offer Reconnect), and which mean the user only
/// closed the sign-in page. Codes as GoogleSignIn-iOS 10.1.0 and AppAuth 3.1.0 send them.
@Suite("Google grant")
struct GoogleGrantTests {
    private static let signIn = "com.google.GIDSignIn"

    @Test(arguments: [
        ("com.google.GIDSignIn", -4, true), // hasNoAuthInKeychain
        ("com.google.GIDSignIn", -11, true), // refreshTokenExpired
        ("org.openid.appauth.oauth_token", -10, true), // invalid_grant: revoked elsewhere or in the account
        ("com.google.GIDSignIn", -7, false), // ambiguousClaims, not an auth failure
        ("org.openid.appauth.oauth_token", -7, false), // server_error: may pass on its own
        (NSURLErrorDomain, NSURLErrorNotConnectedToInternet, false)
    ])
    func `given a token refresh error when classified then only a lost grant needs a reconnect`(
        domain: String, code: Int, expected: Bool
    ) {
        let error = NSError(domain: domain, code: code)
        #expect(GoogleGrant.needsReconnect(after: error) == expected)
    }

    @Test
    func `given the user closed the sign in page when connecting failed then it is a cancellation`() {
        let canceled = NSError(domain: Self.signIn, code: -5)
        #expect(GoogleGrant.isCancellation(CalendarServiceError.googleAuthFailed(canceled)))
        #expect(GoogleGrant.isCancellation(canceled))
    }

    @Test
    func `given another sign in failure when connecting failed then it is not a cancellation`() {
        let missingWindow = NSError(domain: "GoogleSignIn", code: -1)
        let signedOut = NSError(domain: Self.signIn, code: -4)
        let canceled = NSError(domain: Self.signIn, code: -5)
        #expect(!GoogleGrant.isCancellation(CalendarServiceError.googleAuthFailed(missingWindow)))
        #expect(!GoogleGrant.isCancellation(CalendarServiceError.googleAuthFailed(signedOut)))
        #expect(!GoogleGrant.isCancellation(CalendarServiceError.fetchFailed(canceled)))
    }

    @Test
    func `given the granted scopes when calendar access was unticked then it is not allowed`() {
        #expect(GoogleGrant.allowsCalendar(grantedScopes: ["email", "profile", GoogleGrant.calendarScope]))
        #expect(!GoogleGrant.allowsCalendar(grantedScopes: ["email", "profile"]))
        #expect(!GoogleGrant.allowsCalendar(grantedScopes: nil))
    }
}
