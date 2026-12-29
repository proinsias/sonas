import CoreLocation
import Foundation

// MARK: - GeocodedPlace

/// A name reverse geocoding found, and where and when it was looked up.
struct GeocodedPlace {
    let location: CLLocation
    let name: String
    let date: Date
}

// MARK: - LocationPublishPolicy

/// When this device republishes without moving, and when a publish needs a new reverse geocode. Pure rules, so
/// they are testable without Core Location's updates or CloudKit.
enum LocationPublishPolicy {
    /// A device that has not moved republishes this long after its last publish while it is publishing. Other
    /// screens show a fix older than five minutes as "Last seen", so this keeps a still device fresh at one
    /// CloudKit write every few minutes rather than every minute.
    static let heartbeatInterval: TimeInterval = 4 * 60

    /// Within this distance of a lookup the device is on the same spot (GPS jitter, a heartbeat), whose name does
    /// not change, so the name is reused however old it is.
    static let sameSpotDistance: CLLocationDistance = 50

    /// On the move, a name stays good for this long within `PlaceNamer.homeRadius` of its lookup. A walk or a
    /// ride then costs about one lookup a minute instead of one every 50 m, well inside what `CLGeocoder` allows.
    static let nameLifetime: TimeInterval = 60

    /// Whether a still device is due to republish.
    static func shouldHeartbeat(lastPublish: Date, now: Date) -> Bool {
        now.timeIntervalSince(lastPublish) >= heartbeatInterval
    }

    /// The name to reuse for `location` instead of a new lookup, or nil when a lookup is needed.
    static func reusableName(_ last: GeocodedPlace?, for location: CLLocation, now: Date) -> String? {
        guard let last else { return nil }
        let distance = location.distance(from: last.location)
        if distance < sameSpotDistance { return last.name }
        if distance < PlaceNamer.homeRadius, now.timeIntervalSince(last.date) < nameLifetime { return last.name }
        return nil
    }

    /// The name to fall back on when a lookup found nothing: the last name, if the device is still near where it
    /// was found. Farther away the place really is unknown.
    static func fallbackName(_ last: GeocodedPlace?, for location: CLLocation) -> String? {
        guard let last, location.distance(from: last.location) < PlaceNamer.homeRadius else { return nil }
        return last.name
    }
}
