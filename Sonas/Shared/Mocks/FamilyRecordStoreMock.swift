import Foundation

// MARK: - InMemoryFamilyRecordStore

/// Stands in for the CloudKit private database in tests and mock runs. It keeps one record per person, as
/// the real store does, and counts what it was asked to do.
actor InMemoryFamilyRecordStore: FamilyRecordStoring {
    /// The ID this device's person appears under.
    let ownID: String
    private var members: [String: FamilyMember]
    private(set) var publishCount = 0
    private(set) var subscribeCount = 0

    init(ownID: String = "member-me", others: [FamilyMember] = []) {
        self.ownID = ownID
        members = Dictionary(uniqueKeysWithValues: others.map { ($0.id, $0) })
    }

    func fetchAll() async throws -> [FamilyMember] {
        Array(members.values)
    }

    func publish(name: String, location: LocationSnapshot) async throws -> String {
        publishCount += 1
        members[ownID] = FamilyMember(id: ownID, displayName: name, location: location)
        return ownID
    }

    func subscribe() async throws {
        subscribeCount += 1
    }

    /// Adds or replaces another person's record, as a second device would.
    func seed(_ member: FamilyMember) {
        members[member.id] = member
    }
}
