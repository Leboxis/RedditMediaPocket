import Foundation
import XCTest
@testable import MediaCore

final class FollowingPreviewTests: XCTestCase {
    func testPostXMappeSesMediasEtLeurNature() {
        let posts = [
            XPost(id: "1", text: "deux médias", publishedAt: Date(timeIntervalSince1970: 1_760_000_000), media: [
                XMedia(id: "11", kind: .image, url: URL(string: "https://pbs.twimg.com/media/a.jpg?name=orig")!,
                       width: 100, height: 100, bitrate: 0),
                XMedia(id: "12", kind: .gif, url: URL(string: "https://video.twimg.com/b.mp4")!,
                       width: 100, height: 100, bitrate: 320_000,
                       thumbnail: URL(string: "https://pbs.twimg.com/poster.jpg?name=small"))
            ])
        ]

        let apercu = FollowingPreviewPost.fromX(posts)

        XCTAssertEqual(apercu.count, 1)
        XCTAssertEqual(apercu[0].id, "1")
        XCTAssertEqual(apercu[0].text, "deux médias")
        XCTAssertEqual(apercu[0].media.map(\.id), ["11", "12"])
        XCTAssertEqual(apercu[0].imageCount, 1)
        XCTAssertEqual(apercu[0].videoCount, 1)
        XCTAssertEqual(apercu[0].media[0].url.absoluteString,
                       "https://pbs.twimg.com/media/a.jpg?name=orig")
        XCTAssertEqual(apercu[0].media[0].thumbnail?.absoluteString,
                       "https://pbs.twimg.com/media/a.jpg?name=medium")
        XCTAssertEqual(apercu[0].media[1].thumbnail?.absoluteString,
                       "https://pbs.twimg.com/poster.jpg?name=small")
    }

    func testPostXSansMediaExploitableEstEcarté() {
        let post = XPost(id: "1", text: "texte seul", publishedAt: nil, media: [])
        XCTAssertTrue(FollowingPreviewPost.fromX([post]).isEmpty)
    }

    func testPostTikTokMappeDiaporamaEtVideo() {
        let mirror = URL(string: "https://v19.tiktokcdn.com/video/tos/stream")!
        let headers = TikTokAPI.mediaHeaders(browserAgent: TikTokAPI.desktopUserAgent)
        let posts = [
            TikTokPost(id: "9", text: "vidéo", publishedAt: nil, media: [
                TikTokMedia(id: "91", kind: .video,
                            url: URL(string: "https://v16.tiktokcdn.com/video/tos/stream?mime_type=video_mp4")!,
                            mirrors: [mirror],
                            thumbnail: URL(string: "https://p16.tiktokcdn.com/cover.jpg"))
            ]),
            TikTokPost(id: "10", text: "diaporama", publishedAt: nil, media: [
                TikTokMedia(id: "101", kind: .image, url: URL(string: "https://p16.tiktokcdn.com/1.jpg")!),
                TikTokMedia(id: "102", kind: .image, url: URL(string: "https://p16.tiktokcdn.com/2.jpg")!)
            ])
        ]

        let apercu = FollowingPreviewPost.fromTikTok(posts, mediaHeaders: headers)

        XCTAssertEqual(apercu.map(\.id), ["9", "10"])
        XCTAssertEqual(apercu[0].videoCount, 1)
        XCTAssertEqual(apercu[0].imageCount, 0)
        XCTAssertTrue(apercu[0].media[0].isVideo)
        XCTAssertEqual(apercu[0].media[0].mirrors, [mirror])
        XCTAssertEqual(apercu[0].media[0].headers, headers)
        XCTAssertEqual(apercu[0].media[0].thumbnail?.absoluteString,
                       "https://p16.tiktokcdn.com/cover.jpg")
        XCTAssertEqual(apercu[1].videoCount, 0)
        XCTAssertEqual(apercu[1].imageCount, 2)
    }
}
