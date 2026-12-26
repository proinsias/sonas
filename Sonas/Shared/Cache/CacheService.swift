import Foundation
import SwiftData

// MARK: - CacheServiceProtocol (T022)

protocol CacheServiceProtocol: Sendable {
    // Weather
    func saveWeather(_ snapshot: WeatherSnapshot, forecast: [DayForecast]) async throws
    func loadWeather() async -> WeatherSnapshot?
    func loadForecast() async -> [DayForecast]

    // Location
    func saveLocations(_ members: [FamilyMember]) async throws
    func loadLocations() async -> [FamilyMember]

    // Calendar
    func saveEvents(_ events: [CalendarEvent]) async throws
    func loadEvents() async -> [CalendarEvent]

    // Tasks
    func saveTasks(_ tasks: [TodoTask]) async throws
    func loadTasks() async -> [TodoTask]
    func loadTasksSavedAt() async -> Date?

    // Jam
    func saveJamSession(_ session: JamSession?) async throws
    func loadJamSession() async -> JamSession?

    /// Maintenance
    func evictStaleEntries() async throws
}

// MARK: - CacheService (T024)

/// SwiftData-backed on-device cache for all dashboard panels.
/// A store that won't open is rebuilt or replaced by an in-memory one (see `open`); only when SwiftData can't make
/// even that does the service run as a no-op cache, so the app still launches.
@MainActor
final class CacheService: CacheServiceProtocol {
    private let modelContainer: ModelContainer?

    static var shared: CacheService = {
        // Pre-create Application Support so SwiftData/CoreData doesn't need to self-recover.
        // Without this, CoreData logs several pages of filesystem diagnostics before creating
        // the directory itself; the store still opens successfully but the noise is misleading.
        if let appSupport = FileManager.default.urls(
            for: .applicationSupportDirectory, in: .userDomainMask
        ).first {
            try? FileManager.default.createDirectory(
                at: appSupport, withIntermediateDirectories: true
            )
        }
        return CacheService.open(
            ModelConfiguration(cloudKitDatabase: .none),
            mayDeleteStore: CacheService.storeIsPrivateToSonas,
            makeContainer: CacheService.makeContainer
        )
    }()

    init(container: ModelContainer?) {
        modelContainer = container
    }

    // MARK: - Opening the store

    /// The cache's SwiftData container for `configuration`.
    nonisolated static func makeContainer(_ configuration: ModelConfiguration) throws -> ModelContainer {
        try ModelContainer(
            for: CachedWeatherSnapshot.self,
            CachedLocationSnapshot.self,
            CachedCalendarEvent.self,
            CachedTask.self,
            CachedJamSession.self,
            configurations: configuration
        )
    }

    /// Opens the cache at `configuration`, recovering when the store will not open.
    ///
    /// There is no versioned schema, so a model change SwiftData can't migrate, or a damaged file, made the store
    /// fail to open on every launch, and the app ran with no cache at all (an empty Mac menu bar popover, no first
    /// frame of weather or tasks). Everything in it is re-fetched from its service, so when `mayDeleteStore` is
    /// true the store is deleted and opened again. When it still won't open, or may not be deleted, the cache lives
    /// in memory for this launch, which keeps the menu bar and the first frames working until the app quits.
    static func open(
        _ configuration: ModelConfiguration,
        mayDeleteStore: Bool,
        makeContainer: (ModelConfiguration) throws -> ModelContainer
    ) -> CacheService {
        do {
            return try CacheService(container: makeContainer(configuration))
        } catch {
            SonasLogger.error(SonasLogger.cache, "CacheService: the cache store did not open", error: error)
        }
        if mayDeleteStore {
            deleteStore(at: configuration.url)
            do {
                let container = try makeContainer(configuration)
                SonasLogger.cache.notice("CacheService: deleted and rebuilt the cache store")
                return CacheService(container: container)
            } catch {
                SonasLogger.error(SonasLogger.cache, "CacheService: the rebuilt cache store did not open", error: error)
            }
        }
        do {
            let container = try makeContainer(ModelConfiguration(isStoredInMemoryOnly: true))
            SonasLogger.cache.notice("CacheService: using an in-memory cache for this launch")
            return CacheService(container: container)
        } catch {
            SonasLogger.error(SonasLogger.cache, "CacheService: running without a cache", error: error)
            return CacheService(container: nil)
        }
    }

    /// The store has SwiftData's default name in Application Support. Every app on iOS, tvOS and watchOS, and a
    /// sandboxed Mac app, has that folder to itself; an unsandboxed Mac build shares it with other apps, whose own
    /// `default.store` must never be deleted.
    private static var storeIsPrivateToSonas: Bool {
        #if os(macOS)
            ProcessInfo.processInfo.environment["APP_SANDBOX_CONTAINER_ID"] != nil
        #else
            true
        #endif
    }

    /// Deletes the SQLite store at `url` and its write-ahead log and shared-memory files.
    private static func deleteStore(at url: URL) {
        let folder = url.deletingLastPathComponent()
        let names = [url.lastPathComponent, url.lastPathComponent + "-wal", url.lastPathComponent + "-shm"]
        for name in names {
            let file = folder.appending(path: name)
            guard FileManager.default.fileExists(atPath: file.path(percentEncoded: false)) else { continue }
            do {
                try FileManager.default.removeItem(at: file)
            } catch {
                SonasLogger.error(SonasLogger.cache, "CacheService: could not delete \(name)", error: error)
            }
        }
    }

    // MARK: - TTL constants (research.md §Decision 9)

    private enum TTL {
        /// Weather older than this is still returned (the panel labels it with its age), but no older.
        static let weather: TimeInterval = 24 * 3600
        static let location: TimeInterval = 300 // 5 minutes
        static let task: TimeInterval = 86400 // 24 hours
        // Calendar events: evicted if past their endDate (handled in evictStaleEntries)
    }
}

// MARK: - Weather

extension CacheService {
    func saveWeather(_ snapshot: WeatherSnapshot, forecast: [DayForecast]) async throws {
        guard let modelContainer else { return }
        let context = modelContainer.mainContext
        try context.delete(model: CachedWeatherSnapshot.self)
        let forecastData = try JSONEncoder().encode(forecast.map(DayForecastCodable.init))
        let cached = CachedWeatherSnapshot(
            temperature: snapshot.temperature,
            feelsLike: snapshot.feelsLike,
            conditionDescription: snapshot.conditionDescription,
            conditionSymbolName: snapshot.conditionSymbolName,
            humidity: snapshot.humidity,
            windSpeed: snapshot.windSpeed,
            windDirection: snapshot.windDirection,
            windCompassLabel: snapshot.windCompassLabel,
            pressure: snapshot.pressure,
            pressureTrendRaw: snapshot.pressureTrend.rawValue,
            airQualityIndex: snapshot.airQualityIndex,
            sunriseTime: snapshot.sunriseTime,
            sunsetTime: snapshot.sunsetTime,
            moonPhaseRaw: snapshot.moonPhase.rawValue,
            forecastJSON: forecastData,
            lastUpdated: snapshot.fetchedAt
        )
        context.insert(cached)
        try context.save()
    }

    func loadWeather() async -> WeatherSnapshot? {
        guard let modelContainer else { return nil }
        let context = modelContainer.mainContext
        guard let cached = try? context.fetch(FetchDescriptor<CachedWeatherSnapshot>()).first else {
            return nil
        }
        guard Date.now.timeIntervalSince(cached.lastUpdated) < TTL.weather else { return nil }
        return cached.toWeatherSnapshot()
    }

    func loadForecast() async -> [DayForecast] {
        guard let modelContainer else { return [] }
        let context = modelContainer.mainContext
        guard
            let cached = try? context.fetch(FetchDescriptor<CachedWeatherSnapshot>()).first,
            let forecasts = try? JSONDecoder().decode([DayForecastCodable].self, from: cached.forecastJSON)
        else { return [] }
        return forecasts.map(\.toDayForecast)
    }
}

// MARK: - Location

extension CacheService {
    func saveLocations(_ members: [FamilyMember]) async throws {
        guard let modelContainer else { return }
        let context = modelContainer.mainContext
        try context.delete(model: CachedLocationSnapshot.self)
        for member in members {
            guard let loc = member.location else { continue }
            let cached = CachedLocationSnapshot(
                memberID: member.id,
                displayName: member.displayName,
                latitude: loc.coordinate.latitude,
                longitude: loc.coordinate.longitude,
                placeName: loc.placeName,
                recordedAt: loc.recordedAt,
                lastUpdated: .now
            )
            context.insert(cached)
        }
        try context.save()
    }

    /// When the cached family locations were saved, for the menu bar popover's "last updated".
    func loadLocationsSavedAt() async -> Date? {
        guard let modelContainer else { return nil }
        return try? modelContainer.mainContext.fetch(FetchDescriptor<CachedLocationSnapshot>()).first?.lastUpdated
    }

    func loadLocations() async -> [FamilyMember] {
        guard let modelContainer else { return [] }
        let context = modelContainer.mainContext
        guard let snapshots = try? context.fetch(FetchDescriptor<CachedLocationSnapshot>()) else {
            return []
        }
        return snapshots.map { $0.toFamilyMember() }
    }
}

// MARK: - Calendar

extension CacheService {
    func saveEvents(_ events: [CalendarEvent]) async throws {
        guard let modelContainer else { return }
        let context = modelContainer.mainContext
        try context.delete(model: CachedCalendarEvent.self)
        for event in events {
            let attendeesData = (try? JSONEncoder().encode(event.attendees)) ?? Data()
            let cached = CachedCalendarEvent(
                eventID: event.id,
                title: event.title,
                startDate: event.startDate,
                endDate: event.endDate,
                isAllDay: event.isAllDay,
                calendarName: event.calendarName,
                sourceRaw: event.source.rawValue,
                attendeesJSON: attendeesData,
                calendarColorHex: event.calendarColorHex,
                lastUpdated: .now
            )
            context.insert(cached)
        }
        try context.save()
    }

    /// When the cached events were saved, for the menu bar popover's "last updated".
    func loadEventsSavedAt() async -> Date? {
        guard let modelContainer else { return nil }
        return try? modelContainer.mainContext.fetch(FetchDescriptor<CachedCalendarEvent>()).first?.lastUpdated
    }

    func loadEvents() async -> [CalendarEvent] {
        guard let modelContainer else { return [] }
        let context = modelContainer.mainContext
        guard let cached = try? context.fetch(FetchDescriptor<CachedCalendarEvent>()) else { return [] }
        return cached.compactMap { $0.toCalendarEvent() }
    }
}

// MARK: - Tasks

extension CacheService {
    func saveTasks(_ tasks: [TodoTask]) async throws {
        guard let modelContainer else { return }
        let context = modelContainer.mainContext
        try context.delete(model: CachedTask.self)
        for task in tasks {
            let cached = CachedTask(
                taskID: task.id,
                content: task.content,
                taskDescription: task.description,
                projectID: task.projectID,
                projectName: task.projectName,
                priorityRaw: task.priority.rawValue,
                isCompleted: task.isCompleted,
                dueDate: task.due?.date,
                dueString: task.due?.string,
                isRecurring: task.due?.isRecurring ?? false,
                orderIndex: task.orderIndex,
                lastUpdated: .now
            )
            context.insert(cached)
        }
        try context.save()
    }

    func loadTasks() async -> [TodoTask] {
        guard let modelContainer else { return [] }
        let context = modelContainer.mainContext
        guard let cached = try? context.fetch(FetchDescriptor<CachedTask>()) else { return [] }
        return cached.map { $0.toTodoTask() }
    }

    func loadTasksSavedAt() async -> Date? {
        guard let modelContainer else { return nil }
        return try? modelContainer.mainContext.fetch(FetchDescriptor<CachedTask>()).first?.lastUpdated
    }
}

// MARK: - Jam

extension CacheService {
    func saveJamSession(_ session: JamSession?) async throws {
        guard let modelContainer else { return }
        let context = modelContainer.mainContext
        try context.delete(model: CachedJamSession.self)
        if let session, let joinURL = Optional(session.joinURL.absoluteString) {
            let cached = CachedJamSession(
                sessionID: session.id,
                joinURLString: joinURL,
                statusRaw: session.status.rawValue,
                startedAt: session.startedAt,
                lastUpdated: .now
            )
            context.insert(cached)
        }
        try context.save()
    }

    func loadJamSession() async -> JamSession? {
        guard let modelContainer else { return nil }
        let context = modelContainer.mainContext
        guard let cached = try? context.fetch(FetchDescriptor<CachedJamSession>()).first else { return nil }
        return cached.toJamSession()
    }
}

// MARK: - Eviction (research.md §Decision 9)

extension CacheService {
    func evictStaleEntries() async throws {
        guard let modelContainer else { return }
        let context = modelContainer.mainContext
        evictStaleWeather(context: context)
        evictStaleLocations(context: context)
        evictStaleEvents(context: context)
        evictStaleTasks(context: context)
        evictStaleJamSessions(context: context)
        try context.save()
    }

    private func evictStaleWeather(context: ModelContext) {
        guard let weather = try? context.fetch(FetchDescriptor<CachedWeatherSnapshot>()).first,
              Date.now.timeIntervalSince(weather.lastUpdated) > TTL.weather
        else { return }
        context.delete(weather)
    }

    private func evictStaleLocations(context: ModelContext) {
        guard let locations = try? context.fetch(FetchDescriptor<CachedLocationSnapshot>()) else { return }
        for loc in locations where Date.now.timeIntervalSince(loc.lastUpdated) > TTL.location {
            context.delete(loc)
        }
    }

    private func evictStaleEvents(context: ModelContext) {
        guard let events = try? context.fetch(FetchDescriptor<CachedCalendarEvent>()) else { return }
        for event in events where event.endDate < .now {
            context.delete(event)
        }
    }

    private func evictStaleTasks(context: ModelContext) {
        guard let tasks = try? context.fetch(FetchDescriptor<CachedTask>()) else { return }
        for task in tasks where Date.now.timeIntervalSince(task.lastUpdated) > TTL.task {
            context.delete(task)
        }
    }

    private func evictStaleJamSessions(context: ModelContext) {
        guard let jams = try? context.fetch(FetchDescriptor<CachedJamSession>()) else { return }
        for jam in jams where jam.statusRaw == JamStatus.ended.rawValue {
            context.delete(jam)
        }
    }
}
