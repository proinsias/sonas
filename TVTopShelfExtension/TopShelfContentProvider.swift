import Foundation
@preconcurrency import TVServices

// MARK: - TopShelfContentProvider (T032)

final class TopShelfContentProvider: TVTopShelfContentProvider {
    nonisolated(unsafe) private static let userDefaults = UserDefaults(suiteName: "group.com.sonas.topshelf")

    /// The async form, rather than the completion-handler one: current SDKs declare that handler `@Sendable`, and
    /// an override without it doesn't match in Swift 6. TVServices isn't annotated for Sendable, so returning its
    /// content from this nonisolated override needs the `@preconcurrency` import above. Both forms exist from tvOS 13.
    override func loadTopShelfContent() async -> (any TVTopShelfContent)? {
        guard let snapshot = Self.readSnapshot(), !snapshot.isStale else { return nil }

        let photoItem = createPhotoContentItem(from: snapshot)
        let eventItem = createEventContentItem(from: snapshot)

        let collection = TVTopShelfItemCollection(items: [photoItem, eventItem])
        collection.title = "Family Dashboard"

        return TVTopShelfSectionedContent(sections: [collection])
    }

    private static func readSnapshot() -> TVTopShelfSnapshot? {
        guard let data = userDefaults?.data(forKey: "TopShelfSnapshot") else { return nil }
        return try? JSONDecoder().decode(TVTopShelfSnapshot.self, from: data)
    }
}

extension TVTopShelfSnapshot {
    var isStale: Bool {
        Calendar.current.dateComponents([.hour], from: updatedAt, to: Date()).hour ?? 0 > 6
    }
}

private extension TopShelfContentProvider {
    private func createPhotoContentItem(from snapshot: TVTopShelfSnapshot) -> TVTopShelfSectionedItem {
        let item = TVTopShelfSectionedItem(identifier: "photo")
        item.title = "Recent Photo"
        if let photoURL = snapshot.photoFileURL {
            item.setImageURL(photoURL, for: .screenScale1x)
            item.setImageURL(photoURL, for: .screenScale2x)
        }
        item.imageShape = .hdtv
        return item
    }

    private func createEventContentItem(from snapshot: TVTopShelfSnapshot) -> TVTopShelfSectionedItem {
        let item = TVTopShelfSectionedItem(identifier: "event")
        // The snapshot can be hours old, so an event that has started since is no longer "next". Events come from
        // a 48-hour window, so the label gives the day ("Today", "Tomorrow") as well as the time.
        if let title = snapshot.nextEventTitle, let start = snapshot.nextEventStart, start > Date() {
            let formatter = DateFormatter()
            formatter.dateStyle = .short
            formatter.timeStyle = .short
            formatter.doesRelativeDateFormatting = true
            item.title = "\(title) (\(formatter.string(from: start)))"
        } else {
            item.title = "No upcoming events"
        }
        item.imageShape = .square
        return item
    }
}
