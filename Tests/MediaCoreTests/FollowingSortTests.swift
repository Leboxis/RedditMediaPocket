import Foundation
import XCTest
@testable import MediaCore

final class FollowingSortTests: XCTestCase {
    func testDefaultOrderIsKDriveFirst() {
        XCTAssertEqual(FollowingSortOrder.defaultOrder, .kDriveFirst)
    }

    func testKDriveFirstPlacesPresentAccountsBeforeOthersAlphabetically() {
        let accounts = ["zara", "Alpha", "charlie", "beta", "delta"]
        let onKDrive: Set<String> = ["zara", "charlie"]

        let result = FollowingSortOrder.kDriveFirst.sorted(accounts) { onKDrive.contains($0) }

        XCTAssertEqual(result, ["charlie", "zara", "Alpha", "beta", "delta"])
    }

    func testAlphabeticalIgnoresKDrivePresenceAndIsCaseInsensitive() {
        let accounts = ["zara", "Alpha", "charlie", "beta"]
        let onKDrive: Set<String> = ["zara"]

        let result = FollowingSortOrder.alphabetical.sorted(accounts) { onKDrive.contains($0) }

        XCTAssertEqual(result, ["Alpha", "beta", "charlie", "zara"])
    }

    func testKDriveFirstWithNoMatchesFallsBackToAlphabetical() {
        let accounts = ["charlie", "alpha", "beta"]

        let result = FollowingSortOrder.kDriveFirst.sorted(accounts) { _ in false }

        XCTAssertEqual(result, ["alpha", "beta", "charlie"])
    }

    func testKDriveFirstWithAllMatchesSortsAlphabetically() {
        let accounts = ["charlie", "alpha", "beta"]

        let result = FollowingSortOrder.kDriveFirst.sorted(accounts) { _ in true }

        XCTAssertEqual(result, ["alpha", "beta", "charlie"])
    }

    func testRecentlyDownloadedPutsMostRecentFirstAndNeverRunLast() {
        let accounts = ["zara", "alpha", "charlie", "beta"]
        let dates = [
            "alpha": Date(timeIntervalSince1970: 1_760_000_000),
            "charlie": Date(timeIntervalSince1970: 1_760_010_000)
        ]

        let result = FollowingSortOrder.recentlyDownloaded.sorted(
            accounts,
            isOnKDrive: { _ in false },
            lastDownload: { dates[$0] }
        )

        XCTAssertEqual(result, ["charlie", "alpha", "beta", "zara"])
    }

    func testRecentlyDownloadedWithoutDatesFallsBackToAlphabetical() {
        let accounts = ["zara", "Alpha", "charlie"]

        let result = FollowingSortOrder.recentlyDownloaded.sorted(accounts, isOnKDrive: { _ in false })

        XCTAssertEqual(result, ["Alpha", "charlie", "zara"])
    }

    func testRecentlyDownloadedIgnoresKDrivePresence() {
        let accounts = ["bob", "alice"]
        let dates = ["bob": Date(timeIntervalSince1970: 1_760_000_000)]

        let result = FollowingSortOrder.recentlyDownloaded.sorted(
            accounts,
            isOnKDrive: { _ in true },
            lastDownload: { dates[$0] }
        )

        XCTAssertEqual(result, ["bob", "alice"])
    }
}
