import Foundation
@testable import Sonas
import Testing

// MARK: - TVSlideshowTests

/// The Apple TV slideshow tile and photo viewer load a photo when the photo they point at changes. Keyed on the
/// index alone, a tile that appeared before the album loaded, a one-photo album and a newly chosen album of the
/// same length kept the wrong picture (or the "No photos" placeholder) on screen.
@Suite("Apple TV slideshow photo selection")
struct TVSlideshowTests {
    private static func photos(_ ids: [String]) -> [Photo] {
        ids.map { Photo(id: $0, creationDate: nil, width: 4032, height: 3024, contributorName: nil) }
    }

    @Test
    func `given no photos yet when the slideshow asks for the current photo then there is none`() {
        #expect(TVSlideshow.photoID(at: 0, in: []) == nil)
        #expect(TVSlideshow.clampedIndex(3, in: []) == 0)
    }

    @Test
    func `given the album arrives after the tile appeared when the list loads then the photo key changes`() {
        let before = TVSlideshow.photoID(at: 0, in: [])
        let after = TVSlideshow.photoID(at: 0, in: Self.photos(["a", "b"]))

        #expect(before != after)
        #expect(after == "a")
    }

    @Test
    func `given a one photo album when the slideshow advances then the key stays on that photo`() {
        let album = Self.photos(["only"])
        let next = (0 + 1) % album.count

        #expect(TVSlideshow.photoID(at: next, in: album) == "only")
    }

    @Test
    func `given a new album of the same length when it replaces the old one then the photo key changes`() {
        let old = Self.photos(["old-1", "old-2"])
        let new = Self.photos(["new-1", "new-2"])

        #expect(TVSlideshow.photoID(at: 1, in: old) != TVSlideshow.photoID(at: 1, in: new))
    }

    @Test
    func `given a shorter new album when the index is past its end then the last photo is used`() {
        let album = Self.photos(["a", "b", "c"])

        #expect(TVSlideshow.clampedIndex(7, in: album) == 2)
        #expect(TVSlideshow.photoID(at: 7, in: album) == "c")
    }
}
