@preconcurrency import CoreLocation
import Foundation

// MARK: - HomePlace

/// The place the family calls home: where the weather is for, with the name shown in Settings.
struct HomePlace: Codable, Equatable {
    let latitude: Double
    let longitude: Double
    /// For example "Dublin, Ireland".
    let name: String

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}
