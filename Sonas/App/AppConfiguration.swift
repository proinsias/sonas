import CoreLocation
import Foundation
import Security

// MARK: - AppConfiguration

// UserDefaults-backed app settings. Sensitive tokens are stored in the shared Keychain (see SharedKeychain).
// All computed properties call access/withMutation so @Observable tracks them correctly.

@Observable
final class AppConfiguration {
    // MARK: Shared singleton

    nonisolated(unsafe) static let shared = AppConfiguration(homePlaceStore: sharedHomePlaceStore)

    // MARK: Weather / Location

    /// Home location coordinate used by WeatherService and as the map origin.
    var homeLocation: CLLocationCoordinate2D? {
        get {
            access(keyPath: \.homeLocation)
            guard
                let lat = defaults.object(forKey: Keys.homeLat) as? Double,
                let lon = defaults.object(forKey: Keys.homeLon) as? Double
            else { return nil }
            return CLLocationCoordinate2D(latitude: lat, longitude: lon)
        }
        set {
            withMutation(keyPath: \.homeLocation) {
                defaults.set(newValue?.latitude, forKey: Keys.homeLat)
                defaults.set(newValue?.longitude, forKey: Keys.homeLon)
            }
        }
    }

    /// Human-readable home location name (e.g., "Dublin, Ireland")
    var homeLocationName: String {
        get {
            access(keyPath: \.homeLocationName)
            return defaults.string(forKey: Keys.homeLocationName) ?? ""
        }
        set {
            withMutation(keyPath: \.homeLocationName) {
                defaults.set(newValue, forKey: Keys.homeLocationName)
            }
        }
    }

    /// The name the user typed for the Family panel. Empty until they set one.
    var userName: String {
        get {
            access(keyPath: \.userName)
            return defaults.string(forKey: Keys.userName) ?? ""
        }
        set {
            withMutation(keyPath: \.userName) {
                defaults.set(newValue, forKey: Keys.userName)
            }
        }
    }

    /// The name family members see: what the user typed, else the Mac user's first name, else "Someone".
    var sharedDisplayName: String {
        let typed = userName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !typed.isEmpty { return typed }
        return Self.deviceOwnerFirstName ?? "Someone"
    }

    /// Only a Mac knows its user's name; iOS gives apps a generic device name.
    private static var deviceOwnerFirstName: String? {
        #if os(macOS)
            NSFullUserName().split(separator: " ").first.map(String.init)
        #else
            nil
        #endif
    }

    /// Sets the home place: the one write path for it, so the coordinate and name change together.
    func setHome(_ place: HomePlace, now: Date = .now) {
        write(place, updatedAt: now)
        homePlaceStore?.save(SyncedHomePlace(place: place, updatedAt: now))
    }

    /// Takes the home place another device chose if it is newer than this one. Returns true if it changed.
    /// A place chosen before syncing existed is published on the first call, so the other devices get it.
    @discardableResult
    func adoptSyncedHomePlace() -> Bool {
        guard let store = homePlaceStore else { return false }
        guard let synced = store.load() else {
            if let coordinate = homeLocation {
                let place = HomePlace(
                    latitude: coordinate.latitude, longitude: coordinate.longitude, name: homeLocationName
                )
                store.save(SyncedHomePlace(place: place, updatedAt: homePlaceUpdatedAt ?? .now))
            }
            return false
        }
        guard synced.updatedAt > (homePlaceUpdatedAt ?? .distantPast) else { return false }
        write(synced.place, updatedAt: synced.updatedAt)
        return true
    }

    /// When the home place was chosen (on this or another device), if known.
    var homePlaceUpdatedAt: Date? {
        defaults.object(forKey: Keys.homePlaceUpdatedAt) as? Date
    }

    private func write(_ place: HomePlace, updatedAt: Date) {
        homeLocation = place.coordinate
        homeLocationName = place.name
        defaults.set(updatedAt, forKey: Keys.homePlaceUpdatedAt)
    }

    /// Mock runs never sync: they would push a made-up place to the family's real devices.
    private static var sharedHomePlaceStore: (any HomePlaceStoring)? {
        let environment = ProcessInfo.processInfo.environment
        if environment["USE_MOCK_WEATHER"] == "1" || environment["USE_MOCK_LOCATION"] == "1" { return nil }
        return KeychainHomePlaceStore()
    }

    // MARK: Todoist

    /// Todoist API token stored securely in Keychain
    var todoistAPIToken: String? {
        get {
            access(keyPath: \.todoistAPIToken)
            return SharedKeychain.load(service: Keys.todoistToken)
        }
        set {
            withMutation(keyPath: \.todoistAPIToken) {
                SharedKeychain.save(newValue, service: Keys.todoistToken)
            }
        }
    }

    /// User-selected Todoist project IDs to display (comma-separated in UserDefaults)
    var selectedTodoistProjectIDs: [String] {
        get {
            access(keyPath: \.selectedTodoistProjectIDs)
            return defaults.stringArray(forKey: Keys.todoistProjects) ?? []
        }
        set {
            withMutation(keyPath: \.selectedTodoistProjectIDs) {
                defaults.set(newValue, forKey: Keys.todoistProjects)
            }
        }
    }

    // MARK: Photos

    /// Local identifier of the selected iCloud Shared Album (`PHAssetCollection.localIdentifier`)
    var selectedAlbumIdentifier: String? {
        get {
            access(keyPath: \.selectedAlbumIdentifier)
            return defaults.string(forKey: Keys.albumIdentifier)
        }
        set {
            withMutation(keyPath: \.selectedAlbumIdentifier) {
                defaults.set(newValue, forKey: Keys.albumIdentifier)
            }
        }
    }

    /// Display name of the selected album, cached for UI
    var selectedAlbumName: String? {
        get {
            access(keyPath: \.selectedAlbumName)
            return defaults.string(forKey: Keys.albumName)
        }
        set {
            withMutation(keyPath: \.selectedAlbumName) {
                defaults.set(newValue, forKey: Keys.albumName)
            }
        }
    }

    // MARK: Display preferences

    // MARK: Appearance

    /// Light / dark / system / auto-by-time-of-day. Default `.system`.
    var appearanceMode: AppearanceMode {
        get {
            access(keyPath: \.appearanceMode)
            return defaults.string(forKey: Keys.appearanceMode).flatMap(AppearanceMode.init(rawValue:)) ?? .system
        }
        set {
            withMutation(keyPath: \.appearanceMode) {
                defaults.set(newValue.rawValue, forKey: Keys.appearanceMode)
            }
        }
    }

    /// iPad only: keep the screen on and protect it from burn-in (pixel shift + ambient animation).
    /// For a wall-mounted iPad. Default off so a normally used iPad still auto-locks.
    var alwaysOnDisplay: Bool {
        get {
            access(keyPath: \.alwaysOnDisplay)
            return defaults.bool(forKey: Keys.alwaysOnDisplay)
        }
        set {
            withMutation(keyPath: \.alwaysOnDisplay) {
                defaults.set(newValue, forKey: Keys.alwaysOnDisplay)
            }
        }
    }

    /// Temperature unit: true = Fahrenheit, false = Celsius. Follows the region (like wind and pressure)
    /// until the user picks one.
    var useFahrenheit: Bool {
        get {
            access(keyPath: \.useFahrenheit)
            return defaults.object(forKey: Keys.useFahrenheit) as? Bool ?? (locale.measurementSystem == .us)
        }
        set {
            withMutation(keyPath: \.useFahrenheit) {
                defaults.set(newValue, forKey: Keys.useFahrenheit)
            }
        }
    }

    // MARK: Notifications (Mac)

    /// Post a notification when a family member arrives somewhere. Off until the user turns it on, which is
    /// also when the system permission is asked for.
    var notifyArrivals: Bool {
        get {
            access(keyPath: \.notifyArrivals)
            return defaults.bool(forKey: Keys.notifyArrivals)
        }
        set {
            withMutation(keyPath: \.notifyArrivals) {
                defaults.set(newValue, forKey: Keys.notifyArrivals)
            }
        }
    }

    /// Post a reminder 15 minutes before each calendar event. Off until the user turns it on.
    var notifyEvents: Bool {
        get {
            access(keyPath: \.notifyEvents)
            return defaults.bool(forKey: Keys.notifyEvents)
        }
        set {
            withMutation(keyPath: \.notifyEvents) {
                defaults.set(newValue, forKey: Keys.notifyEvents)
            }
        }
    }

    /// True once the user, or the one-time carry-over of old permission, has set either notification switch.
    var hasChosenNotifications: Bool {
        defaults.object(forKey: Keys.notifyArrivals) != nil || defaults.object(forKey: Keys.notifyEvents) != nil
    }

    // MARK: Private

    private let defaults: UserDefaults
    private let locale: Locale
    private let homePlaceStore: (any HomePlaceStoring)?

    /// Tests pass their own `defaults` suite so they never touch the real settings. With no
    /// `homePlaceStore` the home place stays on this device.
    init(defaults: UserDefaults = .standard, homePlaceStore: (any HomePlaceStoring)? = nil, locale: Locale = .current) {
        self.defaults = defaults
        self.homePlaceStore = homePlaceStore
        self.locale = locale
    }
}

// MARK: - Keys

private enum Keys {
    static let homeLat = "sonas.home.lat"
    static let homeLon = "sonas.home.lon"
    static let homeLocationName = "sonas.home.name"
    static let userName = "sonas.user.name"
    static let homePlaceUpdatedAt = "sonas.home.updatedAt"
    static let todoistToken = "sonas.todoist.token"
    static let todoistProjects = "sonas.todoist.projects"
    static let albumIdentifier = "sonas.photos.albumID"
    static let albumName = "sonas.photos.albumName"
    static let useFahrenheit = "sonas.weather.fahrenheit"
    static let appearanceMode = "sonas.appearance.mode"
    static let alwaysOnDisplay = "sonas.display.alwaysOn"
    static let notifyArrivals = "sonas.notify.arrivals"
    static let notifyEvents = "sonas.notify.events"
}
