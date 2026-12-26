import Foundation
@testable import Sonas
import Testing

// MARK: - LocationContainerTests

/// Family locations live in one CloudKit container that every platform reads and writes. The Mac and Apple TV
/// bundle IDs end in `.mac` and `.tv`, so the container is named after the iOS bundle ID they share.
@Suite("Family location container")
struct LocationContainerTests {
    @Test(arguments: [
        ("com.yourteam.sonas", "iCloud.com.yourteam.sonas"),
        ("com.yourteam.sonas.mac", "iCloud.com.yourteam.sonas"),
        ("com.yourteam.sonas.tv", "iCloud.com.yourteam.sonas"),
        ("org.example.sonas.tv", "iCloud.org.example.sonas")
    ])
    func `given an app's bundle ID then the container is the iOS app's`(bundleID: String, expected: String) {
        #expect(CloudKitAvailability.containerIdentifier(forBundleIdentifier: bundleID) == expected)
    }

    @Test
    func `given a bundle ID that only contains tv then nothing is dropped`() {
        #expect(CloudKitAvailability.containerIdentifier(forBundleIdentifier: "com.yourteam.sonastv")
            == "iCloud.com.yourteam.sonastv")
    }

    @Test
    func `given no bundle ID then a placeholder container is named`() {
        #expect(CloudKitAvailability.containerIdentifier(forBundleIdentifier: nil) == "iCloud.com.example.sonas")
    }
}
