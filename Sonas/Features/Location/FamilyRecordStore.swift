@preconcurrency import CloudKit
import Foundation

// MARK: - FamilyRecordSchema

/// Names shared by the CloudKit store and the code that reacts to its push notifications.
enum FamilyRecordSchema {
    static let recordType = "FamilyLocation"
    static let subscriptionID = "sonas-family-location-sub"

    /// The record `publish` saves for one person. The type and field names are the CloudKit schema, so a rename
    /// would orphan every record already saved.
    static func record(memberID: String, name: String, location: LocationSnapshot) -> CKRecord {
        let record = CKRecord(recordType: recordType, recordID: CKRecord.ID(recordName: memberID))
        record["displayName"] = name as CKRecordValue
        record["latitude"] = location.coordinate.latitude as CKRecordValue
        record["longitude"] = location.coordinate.longitude as CKRecordValue
        record["placeName"] = location.placeName as CKRecordValue
        record["recordedAt"] = location.recordedAt as CKRecordValue
        return record
    }
}

// MARK: - FamilyRecordStoring

/// Where family locations are kept. `LocationService` talks to this and never to CloudKit directly, so the
/// publish, fetch and subscribe behaviour can be tested without a container or an iCloud account.
protocol FamilyRecordStoring: Sendable {
    /// Every person's latest location that this device can read.
    func fetchAll() async throws -> [FamilyMember]
    /// Writes this person's location, replacing what they published before: one record per person.
    /// - Returns: The member ID this person appears under in `fetchAll()`.
    func publish(name: String, location: LocationSnapshot) async throws -> String
    /// Asks the server to push a notification when any location changes. Safe to call on every launch.
    func subscribe() async throws
}

// MARK: - CloudKitFamilyRecordStore

/// The private CloudKit database. The container is created on first use, because
/// `CKContainer(identifier:)` traps in a build without the iCloud entitlement.
actor CloudKitFamilyRecordStore: FamilyRecordStoring {
    private let containerIdentifier: String
    private var cachedContainer: CKContainer?
    private var cachedMemberID: String?

    init(containerIdentifier: String) {
        self.containerIdentifier = containerIdentifier
    }

    private var container: CKContainer {
        if let cachedContainer { return cachedContainer }
        let created = CKContainer(identifier: containerIdentifier)
        cachedContainer = created
        return created
    }

    /// The private database holds one record per iCloud account (see `publish`), so this fetches that record by
    /// its ID. A query over every record would need a QUERYABLE index on `recordName`, which the schema does not
    /// define; records per device or shared between accounts would need that query and index.
    func fetchAll() async throws -> [FamilyMember] {
        let memberID = try await currentMemberID()
        do {
            let record = try await container.privateCloudDatabase.record(for: CKRecord.ID(recordName: memberID))
            return FamilyMember(from: record).map { [$0] } ?? []
        } catch let error as CKError where error.code == .unknownItem {
            // Nothing published from this account yet.
            return []
        }
    }

    func publish(name: String, location: LocationSnapshot) async throws -> String {
        let memberID = try await currentMemberID()
        let record = FamilyRecordSchema.record(memberID: memberID, name: name, location: location)

        // `.allKeys` overwrites the record that is already there, so a person stays one record
        // and there is no fetch before each write.
        let (saveResults, _) = try await container.privateCloudDatabase.modifyRecords(
            saving: [record],
            deleting: [],
            savePolicy: .allKeys
        )
        for (_, result) in saveResults {
            _ = try result.get()
        }
        return memberID
    }

    func subscribe() async throws {
        let database = container.privateCloudDatabase
        do {
            _ = try await database.subscription(for: FamilyRecordSchema.subscriptionID)
            return
        } catch let error as CKError where error.code == .unknownItem {
            // Not saved yet: fall through and save it.
        }
        let subscription = CKQuerySubscription(
            recordType: FamilyRecordSchema.recordType,
            predicate: NSPredicate(value: true),
            subscriptionID: FamilyRecordSchema.subscriptionID,
            options: [.firesOnRecordCreation, .firesOnRecordUpdate, .firesOnRecordDeletion]
        )
        let info = CKSubscription.NotificationInfo()
        info.shouldSendContentAvailable = true
        subscription.notificationInfo = info
        _ = try await database.save(subscription)
    }

    /// Stable for the iCloud account, the same on every device it is signed in to. CloudKit reserves record
    /// names that start with an underscore, and user record names do, so the ID gets a prefix.
    private func currentMemberID() async throws -> String {
        if let cachedMemberID { return cachedMemberID }
        let user = try await container.userRecordID()
        let memberID = "member-\(user.recordName)"
        cachedMemberID = memberID
        return memberID
    }
}

// MARK: - CKRecord → FamilyMember

extension FamilyMember {
    /// The member a `FamilyLocation` record describes, or nil when a field is missing or has another type.
    init?(from record: CKRecord) {
        guard
            let name = record["displayName"] as? String,
            let lat = record["latitude"] as? Double,
            let lon = record["longitude"] as? Double,
            let place = record["placeName"] as? String,
            let date = record["recordedAt"] as? Date
        else { return nil }

        self.init(
            id: record.recordID.recordName,
            displayName: name,
            location: LocationSnapshot(
                coordinate: .init(latitude: lat, longitude: lon),
                placeName: place,
                recordedAt: date
            )
        )
    }
}
