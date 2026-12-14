import XCTest
@testable import MediaCore

final class XTwitterTests: XCTestCase {

    // MARK: - Pseudo

    func testUsernameValidation() throws {
        XCTAssertEqual(try XTwitterAPI.username("nasa"), "nasa")
        XCTAssertEqual(try XTwitterAPI.username(" tw/NASA "), "NASA")
        XCTAssertEqual(try XTwitterAPI.username("@nasa"), "nasa")
        XCTAssertEqual(try XTwitterAPI.username("x.com/nasa"), "nasa")
        XCTAssertEqual(try XTwitterAPI.username("https://x.com/nasa/status/123"), "nasa")
        XCTAssertEqual(try XTwitterAPI.username("twitter.com/nasa/media"), "nasa")
        XCTAssertEqual(try XTwitterAPI.username("https://www.twitter.com/nasa/media"), "nasa")
        // 15 caractères au plus : au-delà, ce n'est plus un pseudo mais une adresse.
        XCTAssertNoThrow(try XTwitterAPI.username("123456789012345"))
        XCTAssertThrowsError(try XTwitterAPI.username("1234567890123456"))
        XCTAssertThrowsError(try XTwitterAPI.username(""))
        XCTAssertThrowsError(try XTwitterAPI.username("nasa web"))
        // Un caractère cyrillique visuellement identique à un « a » latin : un pseudo
        // qui le contient est refusé, sinon l'utilisateur chercherait un compte
        // qui n'existe pas.
        XCTAssertThrowsError(try XTwitterAPI.username("na\u{0441}a"))
    }

    func testParseTwitterForms() throws {
        XCTAssertEqual(try FeedSource.parse("tw/nasa"), .twitterUser("nasa"))
        XCTAssertEqual(try FeedSource.parse("@nasa"), .twitterUser("nasa"))
        XCTAssertEqual(try FeedSource.parse("https://x.com/nasa"), .twitterUser("nasa"))
        // `x/` reste X-Fetish : le préfixe `tw/` est le seul à déclencher X.
        XCTAssertEqual(try FeedSource.parse("x/someone"), .xFetish(XFetishAlbums.Target(model: "someone", videos: [], albums: [])))
    }

    func testTwitterMapping() {
        let source = FeedSource.twitterUser("nasa")
        XCTAssertEqual(source.id, "tw/nasa")
        XCTAssertEqual(source.folderName, "tw.nasa")
        XCTAssertEqual(source.displayName, "tw/nasa")
    }

    /// Les signets ne sont pas un profil : l'identifiant numérique dépasse la
    /// limite de 15 caractères d'un pseudo et son dossier doit rester distinct
    /// de `tw.<pseudo>`.
    func testTwitterSavedMapping() throws {
        let source = FeedSource.twitterSaved("123456789012345678")
        XCTAssertEqual(source.id, "tws/123456789012345678")
        XCTAssertEqual(source.folderName, "tws.123456789012345678")
        XCTAssertEqual(try FeedSource.parse("tws/123456789012345678"), source)
        XCTAssertThrowsError(try FeedSource.parse("tws/"))
    }

    /// `twid` est la seule identité dont les signets ont besoin : elle évite un
    /// appel de résolution de compte et sépare deux sessions X successives.
    func testTwidUserID() {
        XCTAssertEqual(XTwitterCookiePolicy.userID(cookies: [cookie("twid", "u%3D12345")]), "12345")
        XCTAssertEqual(XTwitterCookiePolicy.userID(cookies: [cookie("twid", "u=12345")]), "12345")
        XCTAssertNil(XTwitterCookiePolicy.userID(cookies: [cookie("twid", "v=12345")]))
        XCTAssertNil(XTwitterCookiePolicy.userID(cookies: [cookie("twid", "u=")]))
        XCTAssertNil(XTwitterCookiePolicy.userID(cookies: [cookie("auth_token", "session")]))
    }

    /// `tw.nasa` ne doit jamais être confondu avec `x.nasa` (X-Fetish) ni avec
    /// un profil Reddit nu.
    func testFolderNoCollision() {
        XCTAssertNotEqual(FeedSource.twitterUser("nasa").folderName,
                          FeedSource.xFetish(XFetishAlbums.Target(model: "nasa", videos: [], albums: [])).folderName)
        XCTAssertNotEqual(FeedSource.twitterUser("nasa").folderName,
                          FeedSource.user("nasa").folderName)
    }

    func testKDriveFolderNameForTwitter() {
        XCTAssertEqual(FilenamePolicy.kDriveFolderName("tw/nasa"), "Nasa - X")
        // Distinct de `u/nasa` : les deux portent le même pseudo.
        XCTAssertNotEqual(FilenamePolicy.kDriveFolderName("tw/nasa"),
                          FilenamePolicy.kDriveFolderName("u/nasa"))
    }

    func testSourceKindCycleReachesTwitter() {
        XCTAssertEqual(SourceKind.xFetish.next, .twitter)
        XCTAssertEqual(SourceKind.twitter.next, .twitterSaved)
        XCTAssertEqual(SourceKind.twitterSaved.next, .tiktok)
        XCTAssertEqual(SourceKind.twitter.rawValue, "tw")
        XCTAssertEqual(SourceKind.twitterSaved.rawValue, "tws")
    }

    // MARK: - URLs

    func testGraphQLURLs() {
        let user = XTwitterAPI.userByScreenName(username: "nasa")
        XCTAssertTrue(user.absoluteString.hasPrefix("https://x.com/i/api/graphql/"))
        XCTAssertTrue(user.absoluteString.contains("/UserByScreenName?"))
        XCTAssertTrue(user.absoluteString.contains("screen_name"))

        let first = XTwitterAPI.userMedia(userID: "123", cursor: nil)
        XCTAssertTrue(first.absoluteString.contains("/UserMedia?"))
        XCTAssertFalse(first.absoluteString.contains("cursor"))

        let second = XTwitterAPI.userMedia(userID: "123", cursor: "DAABC")
        XCTAssertTrue(second.absoluteString.contains("cursor"))
    }

    func testBookmarksGraphQLURL() throws {
        let first = XTwitterAPI.bookmarks(cursor: nil)
        XCTAssertEqual(first.path, "/i/api/graphql/fjf5b5Lu82lYMSBRhppK2g/Bookmarks")
        let items = try XCTUnwrap(URLComponents(url: first, resolvingAgainstBaseURL: false)?.queryItems)
        let featuresRaw = try XCTUnwrap(items.first { $0.name == "features" }?.value)
        let features = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(featuresRaw.utf8)) as? [String: Bool])
        XCTAssertEqual(features["graphql_timeline_v2_bookmark_timeline"], true)
        let variablesRaw = try XCTUnwrap(items.first { $0.name == "variables" }?.value)
        let variables = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(variablesRaw.utf8)) as? [String: Any])
        XCTAssertEqual(variables["count"] as? Int, 100)
        XCTAssertNil(variables["cursor"])

        let next = XTwitterAPI.bookmarks(cursor: "a+b/c=")
        let nextQuery = try XCTUnwrap(URLComponents(url: next, resolvingAgainstBaseURL: false)?.percentEncodedQuery)
        XCTAssertTrue(nextQuery.contains("a%2Bb%2Fc%3D"), "Le + du curseur Base64 doit être encodé en %2B pour x.com")
        XCTAssertFalse(nextQuery.contains("+"))
        let nextItems = try XCTUnwrap(URLComponents(url: next, resolvingAgainstBaseURL: false)?.queryItems)
        let nextRaw = try XCTUnwrap(nextItems.first { $0.name == "variables" }?.value)
        let nextVariables = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(nextRaw.utf8)) as? [String: Any])
        XCTAssertEqual(nextVariables["cursor"] as? String, "a+b/c=")

        let legacy = XTwitterAPI.bookmarks(cursor: nil, legacy: true)
        XCTAssertEqual(legacy.path, "/i/api/graphql/qToeLeMs43Q8cr7tRYXmaQ/Bookmarks")
    }

    /// Le curseur est imbriqué dans le JSON des `variables`, pas dans un
    /// paramètre de l'URL : il n'a donc pas de `queryItems` à lui. Ce qui
    /// compte est que le JSON produit reste valide et que le curseur y figure
    /// avec `+`, `/` et `=` percent-encodés (`%2B`, `%2F`, `%3D`), car x.com
    /// décode les paramètres en `application/x-www-form-urlencoded` et prend
    /// sinon un `+` littéral pour une espace.
    func testCursorIsEmbeddedInValidVariablesJSON() throws {
        let url = XTwitterAPI.userMedia(userID: "1", cursor: "a+b/c=")
        let rawQuery = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false)?.percentEncodedQuery)
        XCTAssertTrue(rawQuery.contains("a%2Bb%2Fc%3D"), "Un + non encodé serait lu comme une espace par x.com")
        XCTAssertFalse(rawQuery.contains("+"))
        let items = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
        let raw = try XCTUnwrap(items.first { $0.name == "variables" }?.value)
        // Rétablit le JSON après le décodage des percent-encodages de l'URL.
        let variables = try XCTUnwrap(raw.removingPercentEncoding ?? raw)
        let decoded = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(variables.utf8))
            as? [String: Any])
        XCTAssertEqual(decoded["userId"] as? String, "1")
        XCTAssertEqual(decoded["count"] as? Int, 100)
        XCTAssertEqual(decoded["cursor"] as? String, "a+b/c=")
        // L'absence de curseur ne doit pas laisser de champ vide derrière.
        let first = try XCTUnwrap(URLComponents(url: XTwitterAPI.userMedia(userID: "1", cursor: nil),
                                                resolvingAgainstBaseURL: false)?
            .queryItems?.first { $0.name == "variables" }?.value)
        let without = try XCTUnwrap(first.removingPercentEncoding ?? first)
        let empty = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(without.utf8)) as? [String: Any])
        XCTAssertNil(empty["cursor"])
    }

    /// Contrat du client web X : le bearer identifie le client public, tandis
    /// que les cookies et le CSRF identifient la session de l'utilisateur.
    func testAuthenticatedWebClientHeaders() {
        XCTAssertEqual(XTwitterAPI.bearer,
                       "AAAAAAAAAAAAAAAAAAAAANRILgAAAAAAnNwIzUejRCOuH5E6I8xnZz4puTs%3D1Zv7ttfk8LF81IUq16cHjhLTvJu4FA33AGWWjCpTnA")
        let headers = XTwitterAPI.headers(csrf: "csrf-value")
        XCTAssertEqual(headers["x-twitter-auth-type"], "OAuth2Session")
        XCTAssertEqual(headers["x-csrf-token"], "csrf-value")
        XCTAssertEqual(headers["x-twitter-active-user"], "yes")
        XCTAssertEqual(headers["Accept"], "application/json")
    }

    func testCurrentGraphQLRequestContract() throws {
        let user = XTwitterAPI.userByScreenName(username: "nasa")
        XCTAssertEqual(user.path, "/i/api/graphql/NimuplG1OB7Fd2btCLdBOw/UserByScreenName")
        let items = try XCTUnwrap(URLComponents(url: user, resolvingAgainstBaseURL: false)?.queryItems)
        let raw = try XCTUnwrap(items.first { $0.name == "features" }?.value)
        let features = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String: Bool])
        XCTAssertEqual(features["responsive_web_graphql_exclude_directive_enabled"], true)
        XCTAssertNotNil(items.first { $0.name == "fieldToggles" })
        let media = XTwitterAPI.userMedia(userID: "123", cursor: nil)
        XCTAssertEqual(media.path, "/i/api/graphql/2tLOJWwGuCTytDrGBg8VwQ/UserMedia")
        let mediaItems = try XCTUnwrap(URLComponents(url: media, resolvingAgainstBaseURL: false)?.queryItems)
        let mediaRaw = try XCTUnwrap(mediaItems.first { $0.name == "features" }?.value)
        let mediaFeatures = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(mediaRaw.utf8)) as? [String: Bool])
        XCTAssertEqual(mediaFeatures["longform_notetweets_consumption_enabled"], true)
        let variablesRaw = try XCTUnwrap(mediaItems.first { $0.name == "variables" }?.value)
        let variables = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(variablesRaw.utf8)) as? [String: Any])
        XCTAssertEqual(variables["withV2Timeline"] as? Bool, true)
    }

    func testGraphQLRouteMissingIsNotUnknownAccount() {
        XCTAssertNotEqual(XTwitterError.unavailableAPI.errorDescription, XTwitterError.unknownAccount.errorDescription)
        XCTAssertTrue(XTwitterError.unavailableAPI.errorDescription?.contains("404") == true)
    }

    func testUserRestIDWithoutLegacy() throws {
        let json = #"{"data":{"user":{"result":{"__typename":"User","rest_id":"123"}}}}"#
        XCTAssertEqual(try XTwitterMedia.parseUser(Data(json.utf8)), "123")
    }

    func testCredentialsRequireMatchingUnexpiredSessionAndCSRF() {
        let auth = cookie("auth_token", "session")
        let csrf = cookie("ct0", "csrf")
        XCTAssertTrue(XTwitterCookiePolicy.hasCredentials(cookies: [auth, csrf]))
        XCTAssertFalse(XTwitterCookiePolicy.hasCredentials(cookies: [auth]))
        XCTAssertFalse(XTwitterCookiePolicy.hasCredentials(cookies: [csrf]))
        let foreign = cookie("ct0", "foreign", domain: ".twitter.com")
        XCTAssertFalse(XTwitterCookiePolicy.hasCredentials(cookies: [auth, foreign]))
        XCTAssertEqual(XTwitterCookiePolicy.csrfToken(cookies: [foreign, csrf]), "csrf")
        let scoped = cookie("ct0", "scoped", path: "/i/flow")
        XCTAssertFalse(XTwitterCookiePolicy.hasCredentials(cookies: [auth, scoped]))
        let properties: [HTTPCookiePropertyKey: Any] = [
            .name: "ct0", .value: "csrf", .domain: ".x.com", .path: "/",
            .expires: Date(timeIntervalSince1970: 1)
        ]
        let expired = HTTPCookie(properties: properties)!
        XCTAssertFalse(XTwitterCookiePolicy.hasCredentials(cookies: [auth, expired]))
        XCTAssertNil(XTwitterCookiePolicy.csrfToken(cookies: [expired]))
    }

    // MARK: - Cookies

    func testCookiePolicyRejectsMediaCDN() {
        // Le CDN est public : la session ne doit jamais y aller.
        XCTAssertFalse(XTwitterCookiePolicy.allows(URL(string: "https://pbs.twimg.com/media/a.jpg")!))
        XCTAssertFalse(XTwitterCookiePolicy.allows(URL(string: "https://video.twimg.com/x.mp4")!))
        XCTAssertTrue(XTwitterCookiePolicy.allows(URL(string: "https://x.com/i/api/graphql/1/UserMedia")!))
        XCTAssertTrue(XTwitterCookiePolicy.allows(URL(string: "https://api.x.com/2/users/1")!))
        XCTAssertFalse(XTwitterCookiePolicy.allows(URL(string: "http://x.com/")!))
    }

    private func cookie(_ name: String, _ value: String, domain: String = ".x.com", path: String = "/") -> HTTPCookie {
        var properties: [HTTPCookiePropertyKey: Any] = [:]
        properties[.name] = name
        properties[.value] = value
        properties[.domain] = domain
        properties[.path] = path
        return HTTPCookie(properties: properties)!
    }

    func testHeaderIncludesSessionCookies() throws {
        let cookies = [cookie("auth_token", "secret"), cookie("ct0", "csrf-value")]
        let header = XTwitterCookiePolicy.header(cookies: cookies,
                                                for: URL(string: "https://x.com/i/api/graphql/1/UserMedia")!)
        XCTAssertNotNil(header)
        XCTAssertTrue(header!.contains("auth_token=secret"))
        XCTAssertTrue(header!.contains("ct0=csrf-value"))
        XCTAssertEqual(XTwitterCookiePolicy.csrfToken(cookies: cookies), "csrf-value")
    }

    func testExpiredCookieIsDropped() throws {
        var properties: [HTTPCookiePropertyKey: Any] = [:]
        properties[.name] = "auth_token"
        properties[.value] = "secret"
        properties[.domain] = ".x.com"
        properties[.path] = "/"
        properties[.expires] = Date().addingTimeInterval(-60)
        let expired = HTTPCookie(properties: properties)!
        XCTAssertNil(XTwitterCookiePolicy.header(cookies: [expired],
                                                 for: URL(string: "https://x.com/i/api/graphql/1/UserMedia")!))
    }

    func testForeignCookieNotForwarded() throws {
        let foreign = cookie("auth_token", "reddit-value", domain: ".reddit.com")
        XCTAssertNil(XTwitterCookiePolicy.header(cookies: [foreign],
                                                 for: URL(string: "https://x.com/i/api/graphql/1/UserMedia")!))
    }

    // MARK: - Résolution du compte

    func testParseUserID() throws {
        let json = """
        {"data":{"user":{"result":{"__typename":"User","legacy":{"id_str":"37258327594","screen_name":"nasa"}}}}}
        """
        XCTAssertEqual(try XTwitterMedia.parseUser(Data(json.utf8)), "37258327594")
    }

    /// Un compte absent ou protégé est signalé comme tel, pas comme un média
    /// absent : le message invite à vérifier le pseudo.
    func testParseUnknownAccountThrows() {
        let json = #"{"data":{"user":{"result":{"__typename":"UserUnavailable"}}}}"#
        XCTAssertThrowsError(try XTwitterMedia.parseUser(Data(json.utf8))) { error in
            guard case XTwitterError.unknownAccount = error else {
                return XCTFail("attendu unknownAccount, reçu \(error)")
            }
        }
    }

    // MARK: - Choix de la qualité

    /// Une image doit être demandée en `name=orig` : c'est l'original
    /// téléversé, pas une vignette.
    func testPhotoUsesOriginal() {
        let entry: [String: Any] = [
            "media_key": "3_1234567890123456789",
            "type": "photo",
            "url": "https://pbs.twimg.com/media/ABCdef.jpg",
            "original_width": 2048,
            "original_height": 1152
        ]
        let media = XTwitterMedia.bestVariant(entry)
        XCTAssertEqual(media?.kind, .image)
        XCTAssertEqual(media?.url.absoluteString, "https://pbs.twimg.com/media/ABCdef.jpg?name=orig")
        XCTAssertEqual(media?.width, 2048)
        XCTAssertEqual(media?.height, 1152)
        // `3_…` : l'identifiant nu, sans le préfixe de type.
        XCTAssertEqual(media?.id, "1234567890123456789")
    }

    /// Une vignette déjà présente dans l'URL est remplacée : demander
    /// `name=large` ne donnerait pas la meilleure qualité.
    func testPhotoReplacesExistingSize() {
        let entry: [String: Any] = [
            "id_str": "999",
            "type": "photo",
            "url": "https://pbs.twimg.com/media/ABCdef.jpg?format=jpg&name=large"
        ]
        let media = XTwitterMedia.bestVariant(entry)
        XCTAssertEqual(media?.url.absoluteString, "https://pbs.twimg.com/media/ABCdef.jpg?name=orig")
    }

    func testVideoPicksHighestBitrate() throws {
        let json = """
        {"media_key":"3_111","type":"video","original_width":1280,"original_height":720,
         "video_info":{"variants":[
           {"content_type":"application/x-mpegURL","url":"https://video.twimg.com/x.m3u8"},
           {"content_type":"video/mp4","bitrate":256000,"url":"https://video.twimg.com/x-256.mp4"},
           {"content_type":"video/mp4","bitrate":2176000,"url":"https://video.twimg.com/x-2176.mp4"},
           {"content_type":"video/mp4","bitrate":832000,"url":"https://video.twimg.com/x-832.mp4"}]}}
        """
        let entry = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        let media = XTwitterMedia.bestVariant(entry)
        XCTAssertEqual(media?.kind, .video)
        XCTAssertEqual(media?.url.absoluteString, "https://video.twimg.com/x-2176.mp4")
        XCTAssertEqual(media?.bitrate, 2176000)
    }

    /// Un GIF animé X est un MP4 : l'extension doit suivre le conteneur réel.
    func testAnimatedGifIsMP4() throws {
        let json = """
        {"media_key":"3_222","type":"animated_gif","original_width":480,"original_height":270,
         "video_info":{"variants":[
           {"content_type":"application/x-mpegURL","url":"https://video.twimg.com/g.m3u8"},
           {"content_type":"video/mp4","bitrate":632000,"url":"https://video.twimg.com/g-632.mp4"}]}}
        """
        let entry = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        let media = XTwitterMedia.bestVariant(entry)
        XCTAssertEqual(media?.kind, .gif)
        XCTAssertEqual(media?.kind.fileExtension, "mp4")
    }

    /// Un flux HLS seul n'est pas téléchargeable : le média est ignoré plutôt
    /// que présenté comme un échec de téléchargement.
    func testHLSONlyIsSkipped() throws {
        let json = """
        {"media_key":"3_333","type":"video",
         "video_info":{"variants":[{"content_type":"application/x-mpegURL","url":"https://video.twimg.com/only.m3u8"}]}}
        """
        let entry = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        XCTAssertNil(XTwitterMedia.bestVariant(entry))
    }

    /// Un compte étranger ne doit pas pouvoir faire télécharger son contenu.
    func testForeignHostRejected() throws {
        let json = """
        {"media_key":"3_444","type":"photo","url":"https://evil.example.com/a.jpg"}
        """
        let entry = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        XCTAssertNil(XTwitterMedia.bestVariant(entry))
    }

    private func gridItem(_ id: String, wrapped: Bool = false) -> [String: Any] {
        let media: [String: Any] = [
            "media_key": "3_\(id)", "type": "photo",
            "media_url_https": "https://pbs.twimg.com/media/\(id).jpg",
            "url": "https://t.co/example",
            "original_info": ["width": 2048, "height": 1152]
        ]
        let tweet: [String: Any] = [
            "rest_id": id,
            "legacy": ["id_str": id, "full_text": "Photo",
                       "extended_entities": ["media": [media]]]
        ]
        let result: [String: Any] = wrapped
            ? ["__typename": "TweetWithVisibilityResults", "tweet": tweet] : tweet
        return ["entryId": "profile-grid-\(id)",
                "item": ["itemContent": ["tweet_results": ["result": result]]]]
    }

    private func gridPage(_ instructions: [[String: Any]]) throws -> XMediaPage {
        let root: [String: Any] = [
            "data": ["user": ["result": ["timeline_v2": ["timeline": ["instructions": instructions]]]]]
        ]
        return try XTwitterMedia.parseMediaPage(JSONSerialization.data(withJSONObject: root))
    }

    private var bottomEntry: [String: Any] {
        ["entryId": "cursor-bottom-1",
         "content": ["cursorType": "Bottom", "value": "NEXT"]]
    }

    func testUserMediaFirstPageGrid() throws {
        let page = try gridPage([
            ["type": "TimelineAddEntries", "entries": [
                ["entryId": "profile-grid-0", "content": [
                    "entryType": "TimelineTimelineModule",
                    "items": [gridItem("1"), gridItem("2", wrapped: true)]]],
                bottomEntry
            ]]
        ])
        XCTAssertEqual(page.posts.map(\.id), ["1", "2"])
        let media = try XCTUnwrap(page.posts.first?.media.first)
        XCTAssertEqual(media.url.absoluteString, "https://pbs.twimg.com/media/1.jpg?name=orig")
        XCTAssertEqual(media.width, 2048)
        XCTAssertEqual(media.height, 1152)
        XCTAssertEqual(page.nextCursor, "NEXT")
    }

    func testUserMediaContinuationModuleItems() throws {
        let page = try gridPage([
            ["type": "TimelineAddToModule", "moduleItems": [gridItem("3"), gridItem("3")]],
            ["type": "TimelineAddEntries", "entries": [bottomEntry]]
        ])
        XCTAssertEqual(page.posts.map(\.id), ["3"])
        XCTAssertEqual(page.nextCursor, "NEXT")
    }

    func testCursorOnlyAndEmptyPagesStopPagination() throws {
        let terminal = try gridPage([["type": "TimelineAddEntries", "entries": [bottomEntry]]])
        XCTAssertTrue(terminal.posts.isEmpty)
        XCTAssertNil(terminal.nextCursor)
        XCTAssertNil(try gridPage([["type": "TimelineAddEntries", "entries": []]]).nextCursor)
        let terminated = try gridPage([
            ["type": "TimelineAddToModule", "moduleItems": [gridItem("4")]],
            ["type": "TimelineAddEntries", "entries": [bottomEntry]],
            ["type": "TimelineTerminateTimeline", "direction": "Bottom"]
        ])
        XCTAssertEqual(terminated.posts.count, 1)
        XCTAssertNil(terminated.nextCursor)
    }

    // MARK: - Fil média

    func testParseMediaPage() throws {
        let json = """
        {"data":{"user":{"result":{"timeline_v2":{"timeline":{"instructions":[
          {"type":"TimelineAddEntries","entries":[
            {"entryId":"tweet-1","content":{"itemContent":{"tweet_results":{"result":{
              "rest_id":"100","legacy":{
                "id_str":"100","full_text":"Photo","created_at":"Wed Oct 10 20:19:24 +0000 2018",
                "extended_entities":{"media":[
                  {"media_key":"3_1","type":"photo","url":"https://pbs.twimg.com/media/AAA.jpg","original_width":1,"original_height":2}]}}}}}}},
            {"entryId":"tweet-2","content":{"itemContent":{"tweet_results":{"result":{
              "rest_id":"200","legacy":{
                "id_str":"200","full_text":"Video","created_at":"Thu Oct 11 20:19:24 +0000 2018",
                "extended_entities":{"media":[
                  {"media_key":"3_2","type":"video","video_info":{"variants":[
                    {"content_type":"video/mp4","bitrate":1000,"url":"https://video.twimg.com/v.mp4"}]}}]}}}}}}},
            {"entryId":"tweet-3","content":{"itemContent":{"tweet_results":{"result":{
              "rest_id":"300","legacy":{"id_str":"300","full_text":"Texte seul"}}}}}},
            {"entryId":"cursor-bottom-1","content":{"value":"CURSOR_NEXT"}}
          ]}]}}}}}}
        """
        let page = try XTwitterMedia.parseMediaPage(Data(json.utf8))
        // Le post texte seul est écarté ; le curseur est conservé.
        XCTAssertEqual(page.posts.count, 2)
        XCTAssertEqual(page.posts.map(\.id), ["100", "200"])
        XCTAssertEqual(page.posts[0].media.first?.kind, .image)
        XCTAssertEqual(page.posts[1].media.first?.kind, .video)
        XCTAssertEqual(page.nextCursor, "CURSOR_NEXT")
        let date = try XCTUnwrap(page.posts[0].publishedAt)
        XCTAssertEqual(Calendar(identifier: .gregorian).component(.year, from: date), 2018)
    }

    /// Deux médias dans un même post doivent rester deux médias distincts.
    func testMultipleMediaPerPost() throws {
        let json = """
        {"data":{"user":{"result":{"timeline_v2":{"timeline":{"instructions":[
          {"entries":[{"entryId":"tweet-1","content":{"itemContent":{"tweet_results":{"result":{
            "legacy":{"id_str":"100","full_text":"Album",
              "extended_entities":{"media":[
                {"media_key":"3_1","type":"photo","url":"https://pbs.twimg.com/media/A.jpg"},
                {"media_key":"3_2","type":"photo","url":"https://pbs.twimg.com/media/B.jpg"},
                {"media_key":"3_2","type":"photo","url":"https://pbs.twimg.com/media/B.jpg"}]}}}}}}}]}]}}}}}}
        """
        let page = try XTwitterMedia.parseMediaPage(Data(json.utf8))
        XCTAssertEqual(page.posts.count, 1)
        // Le doublon `3_2` est écarté.
        XCTAssertEqual(page.posts[0].media.count, 2)
    }

    /// Une réponse sans `instructions` signifie un `queryId` périmé : le dire
    /// explicitement vaut mieux que « aucun média ».
    func testMissingInstructionsThrows() {
        let json = #"{"errors":[{"message":"Could not find operation"}]}"#
        XCTAssertThrowsError(try XTwitterMedia.parseMediaPage(Data(json.utf8))) { error in
            guard case XTwitterError.invalidTimeline = error else {
                return XCTFail("attendu invalidTimeline, reçu \(error)")
            }
        }
    }

    // MARK: - Signets

    func testParseBookmarkPage() throws {
        let json = """
        {"data":{"bookmark_timeline_v2":{"timeline":{"instructions":[
          {"type":"TimelineAddEntries","entries":[
            {"entryId":"tweet-1","content":{"itemContent":{"tweet_results":{"result":{
              "legacy":{"id_str":"100","full_text":"Photo enregistrée",
                "extended_entities":{"media":[
                  {"media_key":"3_1","type":"photo","url":"https://pbs.twimg.com/media/AAA.jpg"}]}}}}}}},
            {"entryId":"tweet-2","content":{"itemContent":{"tweet_results":{"result":{
              "legacy":{"id_str":"200","full_text":"Signet texte seul"}}}}}},
            {"entryId":"cursor-bottom-1","content":{"cursorType":"Bottom","value":"NEXT"}}
          ]}]}}}}
        """
        let page = try XTwitterMedia.parseBookmarkPage(Data(json.utf8))
        XCTAssertEqual(page.posts.map(\.id), ["100"])
        XCTAssertEqual(page.nextCursor, "NEXT")
        XCTAssertEqual(page.posts.first?.media.first?.storageKey, "xm-1")
    }

    /// Le mauvais conteneur (fil média au lieu des signets) doit produire une
    /// erreur dédiée, pas un parcours vide présenté comme un compte sans média.
    func testMissingBookmarkTimelineThrows() {
        let json = #"{"data":{"user":{"result":{"timeline_v2":{"timeline":{"instructions":[]}}}}}}"#
        XCTAssertThrowsError(try XTwitterMedia.parseBookmarkPage(Data(json.utf8))) { error in
            guard case XTwitterError.invalidBookmarks = error else {
                return XCTFail("attendu invalidBookmarks, reçu \(error)")
            }
        }
    }

    /// X a déjà renommé des timelines : la forme sans `_v2` reste lue.
    func testParseBookmarkPageWithoutV2Suffix() throws {
        let json = """
        {"data":{"bookmark_timeline":{"timeline":{"instructions":[
          {"type":"TimelineAddEntries","entries":[
            {"entryId":"cursor-bottom-1","content":{"cursorType":"Bottom","value":"NEXT"}}
          ]}]}}}}
        """
        let page = try XTwitterMedia.parseBookmarkPage(Data(json.utf8))
        XCTAssertTrue(page.posts.isEmpty)
        XCTAssertNil(page.nextCursor)
    }

    func testMalformedJSONThrows() {
        XCTAssertThrowsError(try XTwitterMedia.parseMediaPage(Data("pas du json".utf8)))
        XCTAssertThrowsError(try XTwitterMedia.parseBookmarkPage(Data("pas du json".utf8)))
        XCTAssertThrowsError(try XTwitterMedia.parseUser(Data("[]".utf8)))
    }

    // MARK: - RatePolicy

    /// L'API et son CDN partagent une limite : changer de sous-domaine ne doit
    /// pas permettre de la contourner.
    func testRatePolicyGroupsXHosts() {
        XCTAssertEqual(RatePolicy.service(for: "x.com"), "X")
        XCTAssertEqual(RatePolicy.service(for: "api.x.com"), "X")
        XCTAssertEqual(RatePolicy.service(for: "pbs.twimg.com"), "X")
        XCTAssertEqual(RatePolicy.service(for: "video.twimg.com"), "X")
        XCTAssertEqual(RatePolicy.service(for: "twitter.com"), "X")
    }

    // MARK: - Clés de fichiers

    func testXMediaIDFromFileName() {
        XCTAssertEqual(FilenamePolicy.xMediaID(inFileName: "Photo - xm-1234567890123456789.jpg"),
                       "xm-1234567890123456789")
        XCTAssertEqual(FilenamePolicy.xMediaID(inFileName: "Clip 1 - xmv-987654321.mp4"),
                       "xmv-987654321")
        // Un nom sans clé n'appartient pas à cette source.
        XCTAssertNil(FilenamePolicy.xMediaID(inFileName: "image - 12345.jpg"))
        XCTAssertNil(FilenamePolicy.xMediaID(inFileName: "sans extension"))
        // Un post X sans texte ne laisse que la clé dans le nom : ce nom doit rester
        // relisible, sinon le média serait retéléchargé à chaque exécution.
        XCTAssertEqual(FilenamePolicy.xMediaID(inFileName: "xm-12345.jpg"), "xm-12345")
        XCTAssertEqual(FilenamePolicy.xMediaID(inFileName: "xmv-12345.mp4"), "xmv-12345")
        // Un suffixe de collision de nom n'est pas une clé : il ne doit pas
        // faire passer un doublon `-2` pour le média d'origine.
        XCTAssertNil(FilenamePolicy.xMediaID(inFileName: "Photo - xm-12345-2.jpg"))
        XCTAssertNil(FilenamePolicy.xMediaID(inFileName: "Clip - xmv-98765-3.mp4"))
        XCTAssertNil(FilenamePolicy.xMediaID(inFileName: "xm-12345-2.jpg"))
    }

    /// `xm-` ne doit pas être confondu avec `xmv-` : une vidéo ne peut pas être
    /// sautée parce que son nom ressemble à celui d'une image.
    func testXMediaIDDistinguishesVideoFromImage() {
        let video = try? XCTUnwrap(FilenamePolicy.xMediaID(inFileName: "V - xmv-111.mp4"))
        XCTAssertEqual(video, "xmv-111")
        let image = try? XCTUnwrap(FilenamePolicy.xMediaID(inFileName: "I - xm-111.jpg"))
        XCTAssertEqual(image, "xm-111")
    }

    /// `XMedia.storageKey` écrit la clé, `FilenamePolicy.xMediaID` la relit.
    /// C'est ce couple qui décide qu'un média déjà sur disque n'est pas
    /// retéléchargé : si les deux formes divergent, le fichier repasse pour
    /// nouveau à chaque lancement. L'aller-retour est donc verrouillé ici.
    func testStorageKeyRoundTripsThroughTheFileName() throws {
        let url = try XCTUnwrap(URL(string: "https://pbs.twimg.com/media/a.jpg"))
        let cases: [(XMedia.Kind, String)] = [(.image, "xm-"), (.video, "xmv-"), (.gif, "xmv-")]
        for (kind, prefix) in cases {
            let media = XMedia(id: "1700000000000000001", kind: kind, url: url,
                               width: 1280, height: 720, bitrate: 0)
            let key = media.storageKey
            XCTAssertEqual(key, prefix + "1700000000000000001")

            let stem = FilenamePolicy.downloadStem(title: "Un post X", postID: key)
            let ext = kind == .image ? "jpg" : "mp4"
            XCTAssertEqual(FilenamePolicy.xMediaID(inFileName: "\(stem).\(ext)"), key)

            // Un post sans texte ne produit qu'un nom nu : la forme doit rester relisible.
            let bare = FilenamePolicy.downloadStem(title: "", postID: key)
            XCTAssertEqual(FilenamePolicy.xMediaID(inFileName: "\(bare).\(ext)"), key)
        }
    }

    /// La vignette d'une vidéo X est publiée avec le média (`media_url_https`) :
    /// sans elle, l'aperçu ne peut rien montrer avant la lecture alors que X
    /// fournit le poster.
    func testVideoKeepsItsPoster() throws {
        let entry: [String: Any] = [
            "type": "video",
            "media_key": "7_1234567890",
            "media_url_https": "https://pbs.twimg.com/ext_tw_video_thumb/123/pu/img/poster.jpg",
            "original_info": ["width": 1280, "height": 720],
            "video_info": ["variants": [
                ["content_type": "video/mp4", "url": "https://video.twimg.com/v/480.mp4", "bitrate": 832_000],
                ["content_type": "video/mp4", "url": "https://video.twimg.com/v/720.mp4", "bitrate": 2_176_000],
                ["content_type": "application/x-mpegURL", "url": "https://video.twimg.com/v/playlist.m3u8"]
            ]]
        ]

        let media = try XCTUnwrap(XTwitterMedia.bestVariant(entry))

        XCTAssertEqual(media.kind, .video)
        XCTAssertEqual(media.url.absoluteString, "https://video.twimg.com/v/720.mp4")
        XCTAssertEqual(media.thumbnail?.absoluteString,
                       "https://pbs.twimg.com/ext_tw_video_thumb/123/pu/img/poster.jpg?name=small")
    }

    func testAnimatedGifWithoutPosterHasNoThumbnail() throws {
        let entry: [String: Any] = [
            "type": "animated_gif",
            "media_key": "16_42",
            "video_info": ["variants": [
                ["content_type": "video/mp4", "url": "https://video.twimg.com/tweet_video/a.mp4", "bitrate": 0]
            ]]
        ]

        let media = try XCTUnwrap(XTwitterMedia.bestVariant(entry))

        XCTAssertEqual(media.kind, .gif)
        XCTAssertNil(media.thumbnail)
    }

    /// Une image n'a pas de vignette distincte : son `url` est déjà l'image.
    func testPhotoHasNoSeparateThumbnail() throws {
        let entry: [String: Any] = [
            "type": "photo",
            "media_key": "3_42",
            "media_url_https": "https://pbs.twimg.com/media/a.jpg",
            "original_info": ["width": 900, "height": 1200]
        ]

        let media = try XCTUnwrap(XTwitterMedia.bestVariant(entry))

        XCTAssertEqual(media.url.absoluteString, "https://pbs.twimg.com/media/a.jpg?name=orig")
        XCTAssertNil(media.thumbnail)
    }
}
