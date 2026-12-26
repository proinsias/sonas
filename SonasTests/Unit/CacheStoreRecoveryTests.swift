import Foundation
@testable import Sonas
import SwiftData
import Testing

// MARK: - CacheStoreRecoveryTests

/// A cache store that won't open (a model change SwiftData can't migrate, a damaged file) used to leave the app
/// with no cache for the life of the install. `CacheService.open` deletes and rebuilds the store when that is safe,
/// and otherwise keeps a working in-memory cache for the launch.
@MainActor
@Suite("Cache store recovery")
struct CacheStoreRecoveryTests {
    private struct StoreWontOpen: Error {}

    /// A store file and its two companions in a fresh folder, standing in for a damaged cache.
    private func makeDamagedStore() throws -> URL {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "CacheStoreRecoveryTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for suffix in ["", "-wal", "-shm"] {
            try Data("not a database".utf8).write(to: folder.appending(path: "default.store\(suffix)"))
        }
        return folder.appending(path: "default.store")
    }

    private func storeFilesLeft(_ store: URL) -> [String] {
        ["", "-wal", "-shm"]
            .map { store.lastPathComponent + $0 }
            .filter { name in
                let file = store.deletingLastPathComponent().appending(path: name)
                return FileManager.default.fileExists(atPath: file.path(percentEncoded: false))
            }
    }

    private func inMemoryContainer() throws -> ModelContainer {
        try CacheService.makeContainer(ModelConfiguration(isStoredInMemoryOnly: true))
    }

    @Test
    func `given the store will not open when it may be deleted then it is deleted and opened again`() async throws {
        let store = try makeDamagedStore()
        defer { try? FileManager.default.removeItem(at: store.deletingLastPathComponent()) }
        var attempts: [Bool] = [] // isStoredInMemoryOnly of each attempt

        let configuration = ModelConfiguration(url: store, cloudKitDatabase: .none)
        let sut = CacheService.open(configuration, mayDeleteStore: true) {
            attempts.append($0.isStoredInMemoryOnly)
            guard attempts.count > 1 else { throw StoreWontOpen() }
            return try inMemoryContainer()
        }

        #expect(attempts == [false, false], "The same on-disk store is tried again after it is deleted")
        #expect(storeFilesLeft(store).isEmpty)
        try await sut.saveLocations(LocationServiceMock.fixtures)
        let loaded = await sut.loadLocations()
        #expect(!loaded.isEmpty)
    }

    @Test
    func `given the store will not open when it may not be deleted then the files stay and the cache is in memory`(
    ) async throws {
        let store = try makeDamagedStore()
        defer { try? FileManager.default.removeItem(at: store.deletingLastPathComponent()) }
        var attempts: [Bool] = []

        let configuration = ModelConfiguration(url: store, cloudKitDatabase: .none)
        let sut = CacheService.open(configuration, mayDeleteStore: false) {
            attempts.append($0.isStoredInMemoryOnly)
            guard $0.isStoredInMemoryOnly else { throw StoreWontOpen() }
            return try inMemoryContainer()
        }

        #expect(attempts == [false, true])
        #expect(storeFilesLeft(store).count == 3, "Another app's store of the same name must never be deleted")
        try await sut.saveLocations(LocationServiceMock.fixtures)
        let loaded = await sut.loadLocations()
        #expect(!loaded.isEmpty)
    }

    @Test
    func `given no store can be made when opening then the cache is a no-op instead of a crash`() async throws {
        let store = try makeDamagedStore()
        defer { try? FileManager.default.removeItem(at: store.deletingLastPathComponent()) }

        let configuration = ModelConfiguration(url: store, cloudKitDatabase: .none)
        let sut = CacheService.open(configuration, mayDeleteStore: true) { _ in
            throw StoreWontOpen()
        }

        try await sut.saveLocations(LocationServiceMock.fixtures)
        let loaded = await sut.loadLocations()
        #expect(loaded.isEmpty)
    }
}
