@testable import Sonas
import Testing

// MARK: - LocationPanelMessageTests

/// Only an iPhone shares its own location; an iPad or Mac dashboard only reads it. With nobody shared yet, the
/// empty Family panel has to say where sharing is turned on.
@MainActor
@Suite("Family panel empty state")
struct LocationPanelMessageTests {
    @Test
    func `given a device that only reads when nobody is shared then the panel points to the iPhone`() {
        let message = LocationPanelView.emptyMessage(reportsOwnLocation: false)
        #expect(message.contains("iPhone"))
        #expect(!message.contains("Privacy & Security"))
    }

    @Test
    func `given an iPhone when nobody is shared then the panel points to its location setting`() {
        #expect(LocationPanelView.emptyMessage(reportsOwnLocation: true).contains("Privacy & Security"))
    }
}
