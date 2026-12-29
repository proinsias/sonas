import Foundation
@testable import Sonas
import Testing

// MARK: - GoogleCredentialPublishTests

/// When an iPhone or Mac writes its Google refresh token to the item the Apple TV reads. Two signed-in devices
/// used to overwrite each other at every calendar refresh.
@Suite("Google credential publishing")
struct GoogleCredentialPublishTests {
    private let own = GoogleCredentialStore.fingerprint(of: "rt-this-device")

    @Test
    func `given this device never published when its token is seen then it publishes`() {
        #expect(GoogleCredentialStore.shouldPublish(fingerprint: own, lastPublished: nil, sharedTokenPresent: true))
    }

    @Test
    func `given another device published since when this device's token is unchanged then it leaves theirs`() {
        #expect(!GoogleCredentialStore.shouldPublish(fingerprint: own, lastPublished: own, sharedTokenPresent: true))
    }

    @Test
    func `given the shared token was withdrawn when this device's token is unchanged then it publishes again`() {
        #expect(GoogleCredentialStore.shouldPublish(fingerprint: own, lastPublished: own, sharedTokenPresent: false))
    }

    @Test
    func `given this device has a new token when it is seen then it publishes without reading the keychain`() {
        let earlier = GoogleCredentialStore.fingerprint(of: "rt-before-reconnecting")
        var keychainRead = false
        let publishes = GoogleCredentialStore.shouldPublish(
            fingerprint: own,
            lastPublished: earlier,
            sharedTokenPresent: {
                keychainRead = true
                return true
            }()
        )

        #expect(publishes)
        #expect(!keychainRead)
    }

    @Test
    func `given a token when fingerprinted then the result is a stable hash that does not hold the token`() {
        let fingerprint = GoogleCredentialStore.fingerprint(of: "rt-this-device")

        #expect(fingerprint == own)
        #expect(fingerprint.count == 64)
        #expect(!fingerprint.contains("rt-this-device"))
        #expect(fingerprint != GoogleCredentialStore.fingerprint(of: "rt-other-device"))
    }
}
