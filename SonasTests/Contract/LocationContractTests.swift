import CloudKit
import CoreLocation
import Foundation
@testable import Sonas
import Testing

// MARK: - LocationContractTests (T031)

/// The CloudKit `FamilyLocation` record is a schema other devices read: a renamed field or a changed type would
/// make every device drop every member. These tests pin the record `publish` writes to the member `fetchAll`
/// reads back. A `CKRecord` needs no container or iCloud account to build or read.
@MainActor
@Suite("Location Service Contract Tests")
struct LocationContractTests {
    private static let snapshot = LocationSnapshot(
        coordinate: CLLocationCoordinate2D(latitude: 53.3498, longitude: -6.2603),
        placeName: "Dublin City Centre",
        recordedAt: Date(timeIntervalSince1970: 1_798_000_000)
    )

    @Test
    func `given the record publish builds when it is parsed then the same member comes back`() {
        let record = FamilyRecordSchema.record(memberID: "member-_abc", name: "Alice", location: Self.snapshot)

        let member = FamilyMember(from: record)

        #expect(member == FamilyMember(id: "member-_abc", displayName: "Alice", location: Self.snapshot))
        #expect(record.recordType == "FamilyLocation")
    }

    @Test
    func `given the record publish builds then its field names are the CloudKit schema`() {
        let record = FamilyRecordSchema.record(memberID: "member-_abc", name: "Alice", location: Self.snapshot)

        #expect(Set(record.allKeys()) == ["displayName", "latitude", "longitude", "placeName", "recordedAt"])
    }

    @Test(arguments: ["displayName", "latitude", "longitude", "placeName", "recordedAt"])
    func `given a record without one field when it is parsed then the member is dropped`(field: String) {
        let record = FamilyRecordSchema.record(memberID: "member-_abc", name: "Alice", location: Self.snapshot)
        record[field] = nil

        #expect(FamilyMember(from: record) == nil)
    }

    @Test(.timeLimit(.minutes(1)))
    func `given a stored member when refresh is called then familyLocations emits it`() async throws {
        let other = FamilyMember(id: "member-other", displayName: "Sam", location: Self.snapshot)
        let service = LocationService(
            cloudKitEnabled: true,
            reportsOwnLocation: false,
            store: InMemoryFamilyRecordStore(others: [other]),
            config: AppConfiguration(defaults: UserDefaults(suiteName: "LocationContract-\(UUID())") ?? .standard)
        ) { _ in nil }
        await service.startPublishing()
        var iterator = service.familyLocations.makeAsyncIterator()

        let returned = try await service.refresh()
        let emitted = await iterator.next()

        #expect(returned == [other])
        #expect(emitted == [other])
        await service.stopPublishing()
    }
}
