import CoreLocation
import Foundation

// MARK: - PlaceNamer

/// The label a family member's location carries: "Home" near the home place, otherwise the geocoder's name.
enum PlaceNamer {
    /// Within this distance of the home place a person counts as being at home.
    static let homeRadius: CLLocationDistance = 150

    static let unknown = "Unknown"

    /// - Parameters:
    ///   - coordinate: Where the person is.
    ///   - home: The home place, if one is set.
    ///   - geocoded: What reverse geocoding returned, or nil if it failed.
    static func name(
        at coordinate: CLLocationCoordinate2D,
        home: CLLocationCoordinate2D?,
        geocoded: String?
    ) -> String {
        if let home, isHome(coordinate, home: home) { return "Home" }
        guard let geocoded, !geocoded.isEmpty else { return unknown }
        return geocoded
    }

    /// The most specific name a placemark offers: a point of interest, then its name, then its town.
    static func geocodedName(areaOfInterest: String?, name: String?, locality: String?) -> String? {
        [areaOfInterest, name, locality].compactMap(\.self).first { !$0.isEmpty }
    }

    private static func isHome(_ coordinate: CLLocationCoordinate2D, home: CLLocationCoordinate2D) -> Bool {
        let here = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        let there = CLLocation(latitude: home.latitude, longitude: home.longitude)
        return here.distance(from: there) <= homeRadius
    }
}
