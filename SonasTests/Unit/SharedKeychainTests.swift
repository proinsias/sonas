import Foundation
import Security
@testable import Sonas
import Testing

// MARK: - SharedKeychainTests

/// `SharedKeychain` holds every secret the app keeps, and its comments record two past regressions (a
/// delete-then-add that could lose the secret, and a re-sync on every launch). These run its fallbacks, its
/// local-copy cleanup and its once-per-launch migration against `FakeKeychain`, never the real keychain.
@Suite("SharedKeychain")
struct SharedKeychainTests {
    private static let group = "TEAMID.com.example.sonas.shared"
    private static let afterFirstUnlock = kSecAttrAccessibleAfterFirstUnlock as String
    private static let whenUnlocked = kSecAttrAccessibleWhenUnlocked as String

    /// A service no other test uses: `load` migrates each service at most once per process.
    private func uniqueService() -> String {
        "sonas.tests.\(UUID().uuidString)"
    }

    // MARK: save

    @Test
    func `given the shared group is refused when saving then one synchronizable copy is kept outside it`() {
        let keychain = FakeKeychain()
        keychain.refusedGroups = [Self.group]
        let service = uniqueService()

        SharedKeychain.save("token", service: service, in: keychain, group: Self.group)

        #expect(keychain.items.count == 1)
        #expect(keychain.items.first?.group == FakeKeychain.defaultGroup)
        #expect(keychain.items.first?.synchronizable == true)
        #expect(keychain.items.first?.accessibility == Self.afterFirstUnlock)
    }

    @Test
    func `given a device-local copy when a synchronizable save succeeds then the local copy is removed`() {
        let keychain = FakeKeychain()
        let service = uniqueService()
        keychain.seed(
            service: service, group: FakeKeychain.defaultGroup, synchronizable: false,
            data: Data("old".utf8), accessibility: Self.afterFirstUnlock
        )

        SharedKeychain.save("new", service: service, in: keychain, group: Self.group)

        #expect(keychain.items.count == 1)
        #expect(keychain.items.first?.group == Self.group)
        #expect(keychain.items.first?.synchronizable == true)
        #expect(SharedKeychain.load(service: service, in: keychain, group: Self.group) == "new")
    }

    @Test
    func `given iCloud refuses synchronizable items when saving then a device-local copy is kept`() {
        let keychain = FakeKeychain()
        keychain.refusesSynchronizable = true
        let service = uniqueService()

        SharedKeychain.save("token", service: service, in: keychain, group: Self.group)

        #expect(keychain.items.map(\.synchronizable) == [false])
        #expect(SharedKeychain.load(service: service, in: keychain, group: Self.group) == "token")
    }

    @Test
    func `given copies inside and outside the group when saving nil then every copy is deleted`() {
        let keychain = FakeKeychain()
        let service = uniqueService()
        keychain.seed(
            service: service, group: Self.group, synchronizable: true,
            data: Data("shared".utf8), accessibility: Self.afterFirstUnlock
        )
        keychain.seed(
            service: service, group: FakeKeychain.defaultGroup, synchronizable: false,
            data: Data("local".utf8), accessibility: Self.whenUnlocked
        )

        SharedKeychain.save(nil, service: service, in: keychain, group: Self.group)

        #expect(keychain.items.isEmpty)
    }

    // MARK: load

    @Test
    func `given an item already in the shared form when loading then it is not saved again`() {
        let keychain = FakeKeychain()
        let service = uniqueService()
        keychain.seed(
            service: service, group: Self.group, synchronizable: true,
            data: Data("token".utf8), accessibility: Self.afterFirstUnlock
        )

        let value = SharedKeychain.load(service: service, in: keychain, group: Self.group)

        #expect(value == "token")
        #expect(keychain.writeCount == 0)
    }

    @Test
    func `given a shared item with the old accessibility when loading then it moves to the new accessibility`() {
        let keychain = FakeKeychain()
        let service = uniqueService()
        keychain.seed(
            service: service, group: Self.group, synchronizable: true,
            data: Data("token".utf8), accessibility: Self.whenUnlocked
        )

        _ = SharedKeychain.load(service: service, in: keychain, group: Self.group)

        #expect(keychain.items.count == 1)
        #expect(keychain.items.first?.accessibility == Self.afterFirstUnlock)
    }

    @Test
    func `given a legacy item the move cannot finish when loading repeatedly then it is re-saved only once`() {
        let keychain = FakeKeychain()
        keychain.refusedGroups = [Self.group]
        let service = uniqueService()
        keychain.seed(
            service: service, group: FakeKeychain.defaultGroup, synchronizable: false,
            data: Data("legacy".utf8), accessibility: Self.whenUnlocked
        )

        let first = SharedKeychain.load(service: service, in: keychain, group: Self.group)
        let writesAfterFirstLoad = keychain.writeCount
        for _ in 0 ..< 3 {
            _ = SharedKeychain.load(service: service, in: keychain, group: Self.group)
        }

        #expect(first == "legacy")
        #expect(writesAfterFirstLoad > 0)
        #expect(keychain.writeCount == writesAfterFirstLoad)
    }

    @Test
    func `given the keychain refuses reads when loading then nil is returned and nothing is written`() {
        let keychain = FakeKeychain()
        let service = uniqueService()
        keychain.seed(
            service: service, group: FakeKeychain.defaultGroup, synchronizable: false,
            data: Data("token".utf8), accessibility: Self.whenUnlocked
        )
        keychain.readStatus = errSecInteractionNotAllowed

        let value = SharedKeychain.load(service: service, in: keychain, group: Self.group)

        #expect(value == nil)
        #expect(keychain.writeCount == 0)
        #expect(keychain.items.first?.data == Data("token".utf8))
    }

    @Test
    func `given an item that is not UTF-8 when loading then nil is returned and nothing is written`() {
        let keychain = FakeKeychain()
        let service = uniqueService()
        keychain.seed(
            service: service, group: Self.group, synchronizable: true,
            data: Data([0xFF, 0xFE, 0xFD]), accessibility: Self.whenUnlocked
        )

        #expect(SharedKeychain.load(service: service, in: keychain, group: Self.group) == nil)
        #expect(keychain.writeCount == 0)
    }

    // MARK: Status classification

    @Test(arguments: [
        (errSecSuccess, false),
        (errSecItemNotFound, false),
        (errSecInteractionNotAllowed, true),
        (errSecMissingEntitlement, true),
        (errSecDecode, true)
    ] as [(OSStatus, Bool)])
    func `given a keychain status when classified then only refusals count as unexpected`(
        status: OSStatus, expected: Bool
    ) {
        #expect(SharedKeychain.isUnexpected(status) == expected)
    }
}
