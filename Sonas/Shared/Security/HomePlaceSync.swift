import Foundation

// MARK: - SyncedHomePlace

/// A home place and when it was chosen, so the newest choice wins when devices disagree.
struct SyncedHomePlace: Codable, Equatable {
    let place: HomePlace
    let updatedAt: Date
}

// MARK: - HomePlaceStoring

/// Where the home place is shared between the family's devices.
protocol HomePlaceStoring: Sendable {
    func load() -> SyncedHomePlace?
    func save(_ place: SyncedHomePlace)
}

// MARK: - KeychainHomePlaceStore

/// Keeps the home place in the shared keychain (`SharedKeychain`), the route the Spotify token and the Jam
/// link take, so a place chosen on the iPhone reaches the Apple TV. iCloud key-value storage would never
/// sync here: the iCloud capability is off in this project.
struct KeychainHomePlaceStore: HomePlaceStoring {
    static let service = "sonas.home.place"

    func load() -> SyncedHomePlace? {
        guard let json = SharedKeychain.load(service: Self.service) else { return nil }
        return try? Self.decoder.decode(SyncedHomePlace.self, from: Data(json.utf8))
    }

    func save(_ place: SyncedHomePlace) {
        guard let data = try? Self.encoder.encode(place), let json = String(data: data, encoding: .utf8) else { return }
        SharedKeychain.save(json, service: Self.service)
    }

    private static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    private static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
