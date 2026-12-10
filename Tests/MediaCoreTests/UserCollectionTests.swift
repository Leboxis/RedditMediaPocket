import XCTest
import Foundation
import MediaCore

final class UserCollectionTests: XCTestCase {
    func testFeedSourceRoundTrip() {
        XCTAssertEqual(UserCollection(name: "alice").feedSource, .user("alice"))
        XCTAssertEqual(UserCollection(name: "pics", isSubreddit: true).feedSource, .subreddit("pics"))
        XCTAssertEqual(UserCollection(name: "alice", isSaved: true).feedSource, .saved("alice"))
        XCTAssertEqual(UserCollection(name: "nasa", isTwitter: true).feedSource, .twitterUser("nasa"))
        XCTAssertEqual(UserCollection(name: "123456789012345678", isTwitterSaved: true).feedSource, .twitterSaved("123456789012345678"))
        XCTAssertEqual(UserCollection(name: "nasa", isTikTok: true).feedSource, .tiktokUser("nasa"))
        XCTAssertEqual(UserCollection(name: "nasa", isTikTokSaved: true).feedSource, .tiktokSaved("nasa"))
        XCTAssertEqual(UserCollection(name: "nasa", isInstagram: true).feedSource, .instagramUser("nasa"))
        XCTAssertEqual(UserCollection(name: "creator", isRedGifs: true).feedSource, .redgifsUser("creator"))
        XCTAssertEqual(UserCollection(name: "nature", isRedGifsTag: true).feedSource, .redgifsTag("nature"))
        XCTAssertEqual(UserCollection(name: "abc123", isRedGifsGif: true).feedSource, .redgifsGif("abc123"))
        XCTAssertNil(UserCollection(name: "videos", isTikTokVideo: true).feedSource)
        XCTAssertNil(UserCollection(name: "posts", isRedditPosts: true).feedSource)
    }

    func testCanonicalIDAndFolderNameStayStable() {
        XCTAssertEqual(UserCollection(name: "alice").id, "u/alice")
        XCTAssertEqual(UserCollection(name: "pics", isSubreddit: true).id, "r/pics")
        XCTAssertEqual(UserCollection(name: "alice", isSaved: true).folderName, "saved.alice")
        XCTAssertEqual(UserCollection(name: "videos", isTikTokVideo: true).folderName, "ttv.videos")
    }

    func testDecodingToleratesMissingFlagsAndKeepsLastRun() throws {
        let legacy = try JSONDecoder().decode(UserCollection.self, from: Data(#"{"name":"alice"}"#.utf8))
        XCTAssertEqual(legacy, UserCollection(name: "alice"))
        XCTAssertNil(legacy.lastRun)
    }
}
