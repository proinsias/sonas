import Foundation

// MARK: - ArrivalDetector

/// Spots when a family member's place changes, so only a real move raises an "arrived" notification.
///
/// The first update it sees is taken as the starting point and reports nothing. Without that, every member
/// would look like an arrival each time the app launched.
struct ArrivalDetector {
    struct Arrival: Equatable {
        let memberName: String
        let placeName: String
    }

    private var knownPlaces: [String: String] = [:]
    private var hasSeeded = false

    /// - Returns: The members whose place differs from the last update. Empty for the first update.
    mutating func arrivals(in members: [FamilyMember]) -> [Arrival] {
        defer { hasSeeded = true }
        var arrivals: [Arrival] = []
        for member in members {
            // "Unknown" is a failed reverse geocode, not a place: keep the last real place, so neither the
            // failure nor the recovery reads as an arrival.
            guard let place = member.location?.placeName, !place.isEmpty, place != PlaceNamer.unknown,
                  knownPlaces[member.id] != place else { continue }
            knownPlaces[member.id] = place
            if hasSeeded {
                arrivals.append(Arrival(memberName: member.displayName, placeName: place))
            }
        }
        return arrivals
    }
}
