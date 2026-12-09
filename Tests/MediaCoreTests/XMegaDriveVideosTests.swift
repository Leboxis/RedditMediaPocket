import XCTest
@testable import MediaCore

final class XMegaDriveVideosTests: XCTestCase {
    private static let samplePage = """
    <div id="kt_player"></div>
    <script type="text/javascript">
    var flashvars = {
        video_id: '492208',
        video_title: 'Goddess Agnes Rose - Humiliation Joi Jerk Off To My Feet',
        license_code: '$607641420047152',
        event_reporting2: 'https://www.xmegadrive.com/get_file/4/9d7829f49bdc80f2bd437bae8ad1c4e0/492000/492208/492208.mp4/?v-acctoken=report-secret',
        video_url: 'https://www.xmegadrive.com/get_file/4/fae19490b45298f67c3904965422d382/492000/492208/492208.mp4/?v-acctoken=token480',
        postfix: '.mp4',
        video_url_text: '480p',
        video_alt_url: 'https://www.xmegadrive.com/get_file/4/e1f97e6c342c8387824ebe3d33eb170d/492000/492208/492208_720p.mp4/?v-acctoken=token720',
        video_alt_url_text: '720p',
        video_alt_url_hd: '1',
        preview_url: 'https://www.xmegadrive.com/contents/videos_screenshots/492000/492208/preview.jpg'
    };
    </script>
    """

    func testVideoLinkParsesCanonicalAndVariants() {
        let slug = "goddess-agnes-rose-humiliation-joi-jerk-off-to-my-feet"
        let full = XMegaDriveVideos.videoLink("https://www.xmegadrive.com/videos/\(slug)/")
        XCTAssertEqual(full?.slug, slug)
        XCTAssertEqual(full?.url.absoluteString, "https://www.xmegadrive.com/videos/\(slug)/")

        let noWWW = XMegaDriveVideos.videoLink("xmegadrive.com/videos/\(slug)?utm_source=share#top")
        XCTAssertEqual(noWWW, full)

        let httpNoSlash = XMegaDriveVideos.videoLink("http://www.xmegadrive.com/videos/\(slug)")
        XCTAssertEqual(httpNoSlash, full)

        XCTAssertNil(XMegaDriveVideos.videoLink("https://www.xmegadrive.com/videos/"))
        XCTAssertNil(XMegaDriveVideos.videoLink("https://www.xmegadrive.com/categories/femdom/"))
        XCTAssertNil(XMegaDriveVideos.videoLink("https://www.xmegadrive.com/videos/a/b/"))
        XCTAssertNil(XMegaDriveVideos.videoLink("https://evil.example/videos/\(slug)/"))
    }

    func testFeedSourceParsesXMegaDriveURL() throws {
        let url = "https://www.xmegadrive.com/videos/goddess-agnes-rose-humiliation-joi-jerk-off-to-my-feet/"
        let source = try FeedSource.parse(url)
        guard case .xMegaDrive(let target) = source else {
            return XCTFail("Expected .xMegaDrive, got \(source)")
        }
        XCTAssertEqual(target.videos.count, 1)
        XCTAssertEqual(target.videos[0].slug, "goddess-agnes-rose-humiliation-joi-jerk-off-to-my-feet")
        XCTAssertEqual(source.id, "xmd/videos")
        XCTAssertEqual(source.displayName, "XMegaDrive")
        XCTAssertEqual(source.folderName, "xmd.videos")
        XCTAssertEqual(source.feedURL().absoluteString, url)
    }

    func testParseTargetDeduplicatesMultipleLinks() throws {
        let input = """
        https://www.xmegadrive.com/videos/first-video/
        https://xmegadrive.com/videos/first-video
        https://www.xmegadrive.com/videos/second-video/
        """
        let target = try XMegaDriveVideos.parseTarget(input)
        XCTAssertEqual(target.videos.map(\.slug), ["first-video", "second-video"])
    }

    func testParsePlayerSelectsHighestQuality() throws {
        let video = XMegaDriveVideos.videoLink("https://www.xmegadrive.com/videos/goddess-agnes-rose-humiliation-joi-jerk-off-to-my-feet/")!
        let resolved = try XMegaDriveVideos.parsePlayer(Data(Self.samplePage.utf8), fallback: video)
        XCTAssertEqual(resolved.videoID, "492208")
        XCTAssertEqual(resolved.title, "Goddess Agnes Rose - Humiliation Joi Jerk Off To My Feet")
        XCTAssertEqual(resolved.candidates.count, 2)
        XCTAssertEqual(resolved.bestLabel, "720p")
        XCTAssertTrue(resolved.bestURL.absoluteString.contains("492208_720p.mp4"))
        XCTAssertTrue(resolved.candidates[1].url.absoluteString.contains("492208.mp4"))
    }

    func testParsePlayerSelects4KOver1080pAndIgnoresRedirectTrap() throws {
        let html = """
        <script>
        var flashvars = {
            video_id: '123456',
            video_title: 'Goddess\\'s &amp; Best Video',
            video_url: 'https://www.xmegadrive.com/get_file/4/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa/123000/123456/123456.mp4/?v-acctoken=sd',
            video_url_text: '480p',
            video_alt_url: 'https://www.xmegadrive.com/get_file/4/bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb/123000/123456/123456_720p.mp4/?v-acctoken=hd',
            video_alt_url_text: '720p',
            video_alt_url_hd: '1',
            video_alt_url2: 'https://www.xmegadrive.com/get_file/4/cccccccccccccccccccccccccccccccc/123000/123456/123456_1080p.mp4/?v-acctoken=fhd',
            video_alt_url2_text: '1080p',
            video_alt_url2_hd: '1',
            video_alt_url3: 'https://www.xmegadrive.com/get_file/4/dddddddddddddddddddddddddddddddd/123000/123456/123456_2160p.mp4/?v-acctoken=uhd',
            video_alt_url3_text: '4K',
            video_alt_url3_hd: '1',
            video_alt_url4: 'https://www.xmegadrive.com/get_file/4/eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee/123000/123456/123456_4320p.mp4/?v-acctoken=vip',
            video_alt_url4_text: '8K',
            video_alt_url4_redirect: '1'
        };
        </script>
        """
        let video = XMegaDriveVideos.videoLink("https://www.xmegadrive.com/videos/test-video/")!
        let resolved = try XMegaDriveVideos.parsePlayer(Data(html.utf8), fallback: video)
        XCTAssertEqual(resolved.title, "Goddess's & Best Video")
        XCTAssertEqual(resolved.candidates.map(\.quality), [2160, 1080, 720, 480])
        XCTAssertEqual(resolved.bestLabel, "4K")
        XCTAssertTrue(resolved.bestURL.absoluteString.contains("123456_2160p.mp4"))
    }

    func testDownloadFallsBackOn404AndRefreshesOn403() async throws {
        let video = XMegaDriveVideos.videoLink("https://www.xmegadrive.com/videos/goddess-agnes-rose-humiliation-joi-jerk-off-to-my-feet/")!
        let expected = FileManager.default.temporaryDirectory.appendingPathComponent("xmd-test.mp4")

        // 404 on 720p falls back to 480p.
        var tried: [String] = []
        let fallbackResult = try await XMegaDriveVideos.download(video, page: { _ in
            Data(Self.samplePage.utf8)
        }, transfer: { url, _ in
            tried.append(url.absoluteString)
            if url.absoluteString.contains("720p") { throw NetworkError.refused(404) }
            return expected
        })
        XCTAssertEqual(fallbackResult.file, expected)
        XCTAssertEqual(tried.count, 2)
        XCTAssertTrue(tried[0].contains("720p"))
        XCTAssertTrue(tried[1].contains("492208.mp4"))

        // 403 refreshes the page once and retries with attempt == 1.
        var pageFetches = 0
        var attempts: [Int] = []
        let refreshResult = try await XMegaDriveVideos.download(video, page: { _ in
            pageFetches += 1
            return Data(Self.samplePage.utf8)
        }, transfer: { _, attempt in
            attempts.append(attempt)
            if attempt == 0 { throw NetworkError.refused(403) }
            return expected
        })
        XCTAssertEqual(refreshResult.file, expected)
        XCTAssertEqual(pageFetches, 2)
        XCTAssertEqual(attempts, [0, 1])
    }

    func testFilenamePolicyRatePolicyAndIPv4Support() throws {
        XCTAssertEqual(FilenamePolicy.xMegaDriveMediaID(inFileName: "Goddess Agnes Rose - xmd-492208.mp4"), "xmd-492208")
        XCTAssertEqual(FilenamePolicy.xMegaDriveMediaID(inFileName: "xmd-492208.mp4"), "xmd-492208")
        XCTAssertNil(FilenamePolicy.xMegaDriveMediaID(inFileName: "Goddess Agnes Rose - xfv-492208.mp4"))

        XCTAssertEqual(RatePolicy.service(for: "www.xmegadrive.com"), "XMegaDrive")
        XCTAssertEqual(RatePolicy.service(for: "video3.xmegadrive.com"), "XMegaDrive")

        let getFile = URL(string: "https://www.xmegadrive.com/get_file/4/e1f97e6c342c8387824ebe3d33eb170d/492000/492208/492208_720p.mp4/?v-acctoken=abc")!
        XCTAssertTrue(XFetishIPv4.isSignedMediaRoute(getFile))

        let storage = URL(string: "https://video3.xmegadrive.com/remote_control.php?file=abc.mp4&acctoken=xyz")!
        XCTAssertTrue(XFetishRangeDownload.allowsStorage(storage))

        let pageURL = URL(string: "https://www.xmegadrive.com/videos/test-slug/")!
        let reqData = try XFetishIPv4Pages.requestData(for: pageURL, headers: XMegaDriveAPI.headers(referer: pageURL))
        let reqString = String(decoding: reqData, as: UTF8.self)
        XCTAssertTrue(reqString.contains("Host: www.xmegadrive.com\r\n"))
        XCTAssertTrue(reqString.contains("GET /videos/test-slug/ HTTP/1.1\r\n"))
    }
}
