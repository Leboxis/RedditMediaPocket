import XCTest
@testable import RedditMediaPocket

/// Tri, filtre et index de recherche de la galerie : ils décident de ce que
/// l'utilisateur voit, sans toucher aux fichiers téléchargés.
final class GalleryOrderingTests: XCTestCase {
    private func url(_ name: String) -> URL {
        URL(fileURLWithPath: "/tmp/galerie").appendingPathComponent(name)
    }

    @MainActor
    func testNewestPutsKnownDatesDescendingAndUnknownLast() {
        let ancien = url("ancien.jpg")
        let recent = url("recent.jpg")
        let sansDate = url("sans-date.jpg")
        let dates = [
            ancien: Date(timeIntervalSince1970: 100),
            recent: Date(timeIntervalSince1970: 200),
        ]
        let trie = Downloader.GallerySort.newest.sorted([ancien, recent, sansDate], dates: dates, sizes: [:])
        XCTAssertEqual(trie.map(\.lastPathComponent), ["recent.jpg", "ancien.jpg", "sans-date.jpg"])
    }

    @MainActor
    func testOldestRaisesTheOldestFirst() {
        let ancien = url("ancien.jpg")
        let recent = url("recent.jpg")
        let dates = [
            ancien: Date(timeIntervalSince1970: 100),
            recent: Date(timeIntervalSince1970: 200),
        ]
        let trie = Downloader.GallerySort.oldest.sorted([recent, ancien], dates: dates, sizes: [:])
        XCTAssertEqual(trie.map(\.lastPathComponent), ["ancien.jpg", "recent.jpg"])
    }

    @MainActor
    func testLargestSortsBySizeAndBreaksTiesByName() {
        let petit = url("petit.mp4")
        let gros = url("gros.mp4")
        let tailles: [URL: Int64] = [petit: 10, gros: 4_096]
        XCTAssertEqual(
            Downloader.GallerySort.largest.sorted([petit, gros], dates: [:], sizes: tailles).map(\.lastPathComponent),
            ["gros.mp4", "petit.mp4"]
        )
        XCTAssertEqual(
            Downloader.GallerySort.smallest.sorted([petit, gros], dates: [:], sizes: tailles).map(\.lastPathComponent),
            ["petit.mp4", "gros.mp4"]
        )
    }

    @MainActor
    func testKindFilterMatchesExtensionCaseInsensitively() {
        XCTAssertTrue(Downloader.GalleryKindFilter.images.allows(url("photo.JPG")))
        XCTAssertTrue(Downloader.GalleryKindFilter.images.allows(url("animation.gif")))
        XCTAssertFalse(Downloader.GalleryKindFilter.images.allows(url("clip.mp4")))
        XCTAssertTrue(Downloader.GalleryKindFilter.videos.allows(url("clip.MP4")))
        XCTAssertFalse(Downloader.GalleryKindFilter.videos.allows(url("photo.png")))
        XCTAssertTrue(Downloader.GalleryKindFilter.all.allows(url("n-importe-quoi.bin")))
    }

    @MainActor
    func testSearchIndexUsesAuthorAndPostLinkFromSidecar() throws {
        let dossier = FileManager.default.temporaryDirectory
            .appendingPathComponent("GalleryOrderingTests-\(UUID().uuidString)", isDirectory: true)
        let metadonnees = dossier.appendingPathComponent(".metadata", isDirectory: true)
        try FileManager.default.createDirectory(at: metadonnees, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dossier) }

        let media = dossier.appendingPathComponent("media.jpg")
        let sidecar = metadonnees.appendingPathComponent("media.jpg.json")
        let contenu = #"{"downloadedAt":760000000,"postDate":null,"author":"Alice","postLink":"https://www.reddit.com/r/pics/comments/abc/"}"#
        try contenu.write(to: sidecar, atomically: true, encoding: .utf8)

        let index = Downloader.buildSearchIndex([media])
        XCTAssertEqual(index[media], "alice https://www.reddit.com/r/pics/comments/abc/")
    }

    @MainActor
    func testSearchIndexIgnoresMediaWithoutSidecar() {
        let media = url("orphelin.jpg")
        XCTAssertTrue(Downloader.buildSearchIndex([media]).isEmpty)
    }
}
