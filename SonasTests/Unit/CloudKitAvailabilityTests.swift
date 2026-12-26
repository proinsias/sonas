import Foundation
@testable import Sonas
import Testing

// MARK: - CloudKitAvailabilityTests

/// `CKContainer(identifier:)` traps when the build lacks the iCloud entitlement, which
/// `project.yml.template` leaves off until there is a paid developer account. Family locations
/// must fall back to an error state instead of crashing the app.
@MainActor
@Suite("CloudKit availability")
struct CloudKitAvailabilityTests {
    @Test(arguments: [false, true])
    func `flag value is read from the info dictionary`(flag: Bool) {
        #expect(CloudKitAvailability.isEnabled(info: ["SonasCloudKitEnabled": flag]) == flag)
    }

    @Test
    func `absent key means off`() {
        #expect(CloudKitAvailability.isEnabled(info: [:]) == false)
    }

    @Test
    func `missing info dictionary means off`() {
        #expect(CloudKitAvailability.isEnabled(info: nil) == false)
    }

    @Test
    func `given CloudKit disabled when family panel starts then error state without crashing`() async {
        let vm = LocationViewModel(
            service: LocationService(cloudKitEnabled: false),
            cache: CacheService(container: nil)
        )

        await vm.start()

        #expect(vm.isLoading == false)
        #expect(vm.members.isEmpty)
        #expect(vm.error?.title == "iCloud Unavailable")
    }

    @Test
    func `given CloudKit disabled when the panel refreshes then it keeps the iCloud unavailable state`() async {
        let vm = LocationViewModel(
            service: LocationService(cloudKitEnabled: false),
            cache: CacheService(container: nil)
        )
        await vm.start()

        await vm.refresh()

        #expect(vm.error?.title == "iCloud Unavailable")
    }

    @Test
    func `given CloudKit disabled when refreshing then throws cloudKitUnavailable`() async {
        let service = LocationService(cloudKitEnabled: false)

        await #expect {
            _ = try await service.refresh()
        } throws: { error in
            guard case LocationServiceError.cloudKitUnavailable = error else { return false }
            return true
        }
    }
}
