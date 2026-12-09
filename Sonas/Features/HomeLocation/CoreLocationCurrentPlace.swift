import CoreLocation

// MARK: - CoreLocationCurrentPlace

/// "Use Current Location": one fix from Core Location, then a reverse lookup for the name.
@MainActor
final class CoreLocationCurrentPlace: CurrentPlaceProviding {
    /// Without a fix by then, give up so the sheet doesn't wait for ever.
    private static let timeout: Duration = .seconds(15)

    func currentPlace() async throws -> HomePlace {
        let location = try await firstLocation()
        let name = await placeName(for: location)
        return HomePlace(latitude: location.coordinate.latitude, longitude: location.coordinate.longitude, name: name)
    }

    private func firstLocation() async throws -> CLLocation {
        try await withThrowingTaskGroup(of: CLLocation.self) { group in
            group.addTask {
                for try await update in CLLocationUpdate.liveUpdates() {
                    if let location = update.location { return location }
                    if #available(iOS 18.0, macOS 15.0, *) {
                        if update.authorizationDenied || update.authorizationRestricted {
                            throw PlaceSearchError.locationDenied
                        }
                    }
                }
                throw PlaceSearchError.locationUnavailable
            }
            group.addTask {
                try await Task.sleep(for: Self.timeout)
                throw PlaceSearchError.locationUnavailable
            }
            defer { group.cancelAll() }
            guard let first = try await group.next() else { throw PlaceSearchError.locationUnavailable }
            return first
        }
    }

    /// "Dublin, Ireland" when the lookup works; a plain label otherwise, so a place is still chosen.
    private func placeName(for location: CLLocation) async -> String {
        let placemark = try? await CLGeocoder().reverseGeocodeLocation(location).first
        let parts = [placemark?.locality, placemark?.country].compactMap(\.self).filter { !$0.isEmpty }
        return parts.isEmpty ? "Current Location" : parts.joined(separator: ", ")
    }
}
