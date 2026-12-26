@preconcurrency import CoreLocation
import Foundation
#if os(iOS)
    import UIKit
#endif

// MARK: - LocationServiceProtocol (T026)

@MainActor
protocol LocationServiceProtocol: AnyObject, Sendable {
    /// Continuous stream of the current family member list (all members, including own device).
    /// `startPublishing()` opens a new stream and `stopPublishing()` ends it, so read this after starting.
    var familyLocations: AsyncStream<[FamilyMember]> { get }

    /// Start publishing this device's location to CloudKit and subscribing for others.
    func startPublishing() async
    /// Stop publishing and cancel all subscriptions.
    func stopPublishing() async
    /// One-shot fetch of the latest family member locations from CloudKit.
    func refresh() async throws -> [FamilyMember]
    /// Why the service cannot run at all in this build (for example no CloudKit), or nil.
    var unavailableReason: LocationServiceError? { get }
}

extension LocationServiceProtocol {
    var unavailableReason: LocationServiceError? {
        nil
    }
}

// MARK: - LocationServiceError

enum LocationServiceError: LocalizedError {
    case permissionDenied
    case cloudKitUnavailable
    case geocodingFailed(Error)
    case subscriptionSetupFailed(Error)

    var errorDescription: String? {
        switch self {
        case .permissionDenied:
            "Location permission is required to show family members on the map."
        case .cloudKitUnavailable:
            "iCloud is unavailable. Family locations cannot be synced."
        case let .geocodingFailed(err):
            "Could not determine place name: \(err.localizedDescription)"
        case let .subscriptionSetupFailed(err):
            "Could not subscribe to location updates: \(err.localizedDescription)"
        }
    }
}

// MARK: - LocationService (T030)

@MainActor
final class LocationService: NSObject, LocationServiceProtocol {
    // MARK: Constants

    private enum Constants {
        static let minDistance: CLLocationDistance = 50 // metres
        static let maxInterval: TimeInterval = 60 // seconds
    }

    /// How long this device can go without publishing before opening the panel announces it again.
    static let announceInterval: TimeInterval = 15 * 60

    // MARK: AsyncStream bookkeeping

    private var continuation: AsyncStream<[FamilyMember]>.Continuation?
    private(set) var familyLocations: AsyncStream<[FamilyMember]>

    // MARK: Private state

    private let locationManager = CLLocationManager()
    private let store: any FamilyRecordStoring
    private let config: AppConfiguration
    private let geocode: @Sendable (CLLocation) async -> String?
    private var remoteChangeTask: Task<Void, Never>?

    private var lastPublishedLocation: CLLocation?
    private var lastPublishDate: Date = .distantPast
    /// The name the last publish went out under, so a renamed device announces itself at once.
    private var lastPublishedName: String?
    /// The CloudKit subscription is saved on the server, so one successful save per launch is enough.
    private var hasSubscribed = false
    /// Republishes a device that has not moved, from startPublishing() until stopPublishing().
    private var heartbeatTask: Task<Void, Never>?
    /// The last reverse geocode that found a name, reused for publishes near it.
    private var lastGeocode: GeocodedPlace?
    /// True while a publish is writing; a publish arriving meanwhile waits in `pendingPublish`.
    private var isPublishing = false
    /// The newest location that arrived while a publish was writing, and whether any of those was forced.
    private var pendingPublish: (location: CLLocation, force: Bool)?

    // MARK: Init

    /// False when the build lacks the iCloud entitlement; every CloudKit call is then skipped,
    /// because creating the container would trap.
    private let cloudKitEnabled: Bool

    /// False on devices that only read the family's locations: everything but an iPhone (see
    /// `deviceReportsLocation`).
    private let reportsOwnLocation: Bool

    var unavailableReason: LocationServiceError? {
        cloudKitEnabled ? nil : .cloudKitUnavailable
    }

    /// - Parameters:
    ///   - reportsOwnLocation: Whether this device publishes its own location. Defaults to true on an iPhone only.
    ///   - store: Where locations are kept. Defaults to the private CloudKit database.
    ///   - geocode: Names a coordinate. Defaults to `CLGeocoder`.
    init(
        containerIdentifier: String = CloudKitAvailability.containerIdentifier,
        cloudKitEnabled: Bool = CloudKitAvailability.isEnabled(),
        reportsOwnLocation: Bool = LocationService.deviceReportsLocation,
        store: (any FamilyRecordStoring)? = nil,
        config: AppConfiguration = .shared,
        geocode: @escaping @Sendable (CLLocation) async -> String? = LocationService.reverseGeocode
    ) {
        self.cloudKitEnabled = cloudKitEnabled
        self.reportsOwnLocation = reportsOwnLocation
        self.store = store ?? CloudKitFamilyRecordStore(containerIdentifier: containerIdentifier)
        self.config = config
        self.geocode = geocode
        var continuation: AsyncStream<[FamilyMember]>.Continuation?
        familyLocations = AsyncStream { cont in continuation = cont }
        super.init()
        self.continuation = continuation
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        locationManager.distanceFilter = Constants.minDistance
    }

    // MARK: - LocationServiceProtocol

    func startPublishing() async {
        // A stream ends in stopPublishing(), so every start needs a new one. Read `familyLocations`
        // after this call.
        openStream()
        guard cloudKitEnabled else {
            SonasLogger.location.info("LocationService: CloudKit disabled in this build; not publishing")
            return
        }
        SonasLogger.location.info("LocationService: startPublishing")
        if reportsOwnLocation {
            startLocationUpdates()
            startHeartbeat()
        }
        listenForRemoteChanges()
        await subscribe()
        _ = try? await refresh()
        // Announce this device when the panel opens, so a changed name or a long-still device shows
        // up without waiting for the next move. Coming back to the panel a minute later announces nothing:
        // each announcement costs a reverse geocode and a CloudKit write.
        if reportsOwnLocation, let location = currentLocation,
           Self.shouldAnnounce(
               name: config.sharedDisplayName, lastName: lastPublishedName, lastPublish: lastPublishDate, now: .now
           ) {
            await publish(location: location, force: true)
        }
    }

    /// Asks for permission, or starts the location manager when it is already allowed. Apple TV has no
    /// location services, so it never gets here.
    private func startLocationUpdates() {
        #if !os(tvOS)
            switch locationManager.authorizationStatus {
            case .notDetermined:
                #if os(macOS)
                    locationManager.requestAlwaysAuthorization()
                #else
                    locationManager.requestWhenInUseAuthorization()
                #endif
            #if os(macOS)
                case .authorizedAlways:
                    locationManager.startUpdatingLocation()
            #else
                case .authorizedWhenInUse, .authorizedAlways:
                    locationManager.startUpdatingLocation()
            #endif
            default:
                break
            }
        #endif
    }

    private var currentLocation: CLLocation? {
        #if os(tvOS)
            nil
        #else
            locationManager.location
        #endif
    }

    func stopPublishing() async {
        locationManager.stopUpdatingLocation()
        remoteChangeTask?.cancel()
        remoteChangeTask = nil
        heartbeatTask?.cancel()
        heartbeatTask = nil
        continuation?.finish()
        SonasLogger.location.info("LocationService: stopped")
    }

    func refresh() async throws -> [FamilyMember] {
        guard cloudKitEnabled else { throw LocationServiceError.cloudKitUnavailable }
        SonasLogger.location.info("LocationService: refresh")
        let members = try await store.fetchAll()
        continuation?.yield(members)
        return members
    }

    // MARK: - Stream and remote changes

    private func openStream() {
        continuation?.finish()
        var next: AsyncStream<[FamilyMember]>.Continuation?
        familyLocations = AsyncStream { cont in next = cont }
        continuation = next
    }

    /// Refreshes when CloudKit pushes a change; the app delegate posts `.familyLocationsDidChange`.
    private func listenForRemoteChanges() {
        remoteChangeTask?.cancel()
        remoteChangeTask = Task { [weak self] in
            for await _ in NotificationCenter.default.notifications(named: .familyLocationsDidChange) {
                guard !Task.isCancelled else { return }
                _ = try? await self?.refresh()
            }
        }
    }

    private func subscribe() async {
        guard !hasSubscribed else { return }
        do {
            try await store.subscribe()
            hasSubscribed = true
        } catch {
            SonasLogger.error(SonasLogger.location, "LocationService: subscription setup", error: error)
        }
    }

    /// Whether opening the panel should publish this device's location even though it has not moved: when
    /// its shared name changed, or nothing has gone out for `announceInterval`.
    ///
    /// ```swift
    /// LocationService.shouldAnnounce(name: "Ann", lastName: "Ann", lastPublish: .now, now: .now) // false
    /// ```
    static func shouldAnnounce(name: String, lastName: String?, lastPublish: Date, now: Date) -> Bool {
        name != lastName || now.timeIntervalSince(lastPublish) >= announceInterval
    }

    // MARK: - Geocoding

    /// Whether this device publishes its own location: only an iPhone, the device a person carries.
    ///
    /// Every device on one Apple ID writes the same record, last writer wins. An iPad, Mac or Apple TV left on as
    /// a dashboard would publish where it stands (often "Home") over where the person's iPhone is, so they only
    /// read. Apple TV has no location services anyway.
    static var deviceReportsLocation: Bool {
        #if os(iOS)
            UIDevice.current.userInterfaceIdiom == .phone
        #else
            false
        #endif
    }

    @Sendable
    static func reverseGeocode(_ location: CLLocation) async -> String? {
        guard let placemark = try? await CLGeocoder().reverseGeocodeLocation(location).first else { return nil }
        return PlaceNamer.geocodedName(
            areaOfInterest: placemark.areasOfInterest?.first,
            name: placemark.name,
            locality: placemark.locality
        )
    }
}

// MARK: - Publishing

extension LocationService {
    /// Writes this device's location. `force` skips the movement throttle.
    ///
    /// A publish that arrives while another is writing becomes the one pending location (the newest wins, and it
    /// stays forced if any of them was), written when the current write ends. Writes therefore go out in order,
    /// and a fast walk does not stack up lookups and saves.
    func publish(location: CLLocation, force: Bool = false) async {
        guard cloudKitEnabled else { return }
        guard !isPublishing else {
            pendingPublish = (location, force || (pendingPublish?.force ?? false))
            return
        }
        isPublishing = true
        defer { isPublishing = false }
        var next: (location: CLLocation, force: Bool)? = (location, force)
        while let current = next {
            if current.force || shouldPublish(newLocation: current.location) {
                await write(current.location)
            }
            next = pendingPublish
            pendingPublish = nil
        }
    }

    private func shouldPublish(newLocation: CLLocation) -> Bool {
        if let last = lastPublishedLocation,
           newLocation.distance(from: last) < Constants.minDistance,
           Date.now.timeIntervalSince(lastPublishDate) < Constants.maxInterval {
            return false
        }
        return true
    }

    private func write(_ location: CLLocation) async {
        let placeName = await placeName(for: location)
        let snapshot = LocationSnapshot(coordinate: location.coordinate, placeName: placeName, recordedAt: .now)
        let name = config.sharedDisplayName
        do {
            let memberID = try await store.publish(name: name, location: snapshot)
            lastPublishedLocation = location
            lastPublishDate = .now
            lastPublishedName = name
            SonasLogger.locationUpdate(memberID: memberID, placeName: placeName)
            _ = try? await refresh()
        } catch {
            SonasLogger.error(SonasLogger.location, "LocationService: publish failed", error: error)
        }
    }

    /// Reuses the last name near where it was found, so a still device or a walk does not geocode on every
    /// publish, and keeps it when a lookup fails nearby instead of replacing a good name with "Unknown".
    private func placeName(for location: CLLocation) async -> String {
        let now = Date.now
        var geocoded = LocationPublishPolicy.reusableName(lastGeocode, for: location, now: now)
        if geocoded == nil {
            if let found = await geocode(location), !found.isEmpty {
                lastGeocode = GeocodedPlace(location: location, name: found, date: now)
                geocoded = found
            } else {
                geocoded = LocationPublishPolicy.fallbackName(lastGeocode, for: location)
            }
        }
        return PlaceNamer.name(at: location.coordinate, home: config.homeLocation, geocoded: geocoded)
    }

    /// Core Location sends a still device nothing (`distanceFilter`), so without this its location would read as
    /// stale on other screens after five minutes although it is right there and sharing.
    private func startHeartbeat() {
        heartbeatTask?.cancel()
        heartbeatTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(Constants.maxInterval))
                guard !Task.isCancelled, let self else { return }
                guard LocationPublishPolicy.shouldHeartbeat(lastPublish: lastPublishDate, now: .now),
                      let location = currentLocation else { continue }
                await publish(location: location, force: true)
            }
        }
    }
}

// MARK: - CLLocationManagerDelegate

extension LocationService: CLLocationManagerDelegate {
    nonisolated func locationManagerDidChangeAuthorization(_: CLLocationManager) {
        Task { @MainActor [self] in
            // The system also calls this when the manager is created, and on any permission change after
            // stopPublishing(). Only start updates while publishing: remoteChangeTask is set from a
            // CloudKit-enabled startPublishing() until stopPublishing().
            guard reportsOwnLocation, remoteChangeTask != nil else { return }
            startLocationUpdates()
        }
    }

    nonisolated func locationManager(
        _: CLLocationManager,
        didUpdateLocations locations: [CLLocation],
    ) {
        guard let loc = locations.last else { return }
        Task { @MainActor in
            await publish(location: loc)
        }
    }
}
