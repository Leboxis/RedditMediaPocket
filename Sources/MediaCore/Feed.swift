import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

public struct Post: Identifiable {
    public let id: String
    public let title: String
    public let html: String
    public let publishedAt: Date?
    public let link: String?
    /// Médias d'une galerie déjà résolus dans le listing JSON (gallery_data +
    /// media_metadata) : évite un appel `/comments/<id>.json` par galerie.
    public let galleryMedia: [Media]?
    public init(id: String, title: String, html: String, publishedAt: Date? = nil, link: String? = nil, galleryMedia: [Media]? = nil) {
        self.id = id; self.title = title; self.html = html; self.publishedAt = publishedAt; self.link = link; self.galleryMedia = galleryMedia
    }
}

public enum Media: Hashable, Sendable {
    case direct(URL), redditVideo(URL), redgifs(String)
    public var key: String {
        switch self {
        case .direct(let url): return url.absoluteString
        case .redditVideo(let url): return url.absoluteString
        case .redgifs(let id): return "redgifs:" + id
        }
    }
}

public enum FeedError: LocalizedError {
    case invalidFeed, invalidUsername, invalidSubreddit, invalidXFetishProfile, loginRequired, unsupportedVideo
    public var errorDescription: String? {
        switch self {
        case .unsupportedVideo: return L("Manifest vidéo segmenté non pris en charge ; aucune qualité inférieure téléchargée.", "Segmented video manifest unsupported; no lower-quality version downloaded.")
        case .invalidFeed: return L("Réponse de listing invalide : Reddit peut refuser cet accès (session requise depuis le 13/11/2026).", "Invalid listing response: Reddit may deny this access (session required since 11/13/2026).")
        case .invalidUsername: return L("Pseudo invalide (3 à 20 lettres, chiffres, tirets ou underscores, ex. u/pseudo).", "Invalid username (3 to 20 letters, digits, hyphens or underscores, e.g. u/username).")
        case .invalidSubreddit: return L("Subreddit invalide (2 à 21 lettres, chiffres ou underscores, ex. r/pics).", "Invalid subreddit (2 to 21 letters, digits or underscores, e.g. r/pics).")
        case .invalidXFetishProfile: return L("Profil X-Fetish invalide. Saisis le nom indiqué après /models/ dans son adresse.", "Invalid X-Fetish profile. Enter the name shown after /models/ in its address.")
        case .loginRequired: return L("Connecte-toi à Reddit dans les Réglages, puis relance : depuis le 13 novembre 2026, Reddit ne sert plus aucun flux sans session.", "Sign in to Reddit in Settings, then try again: since November 13, 2026, Reddit serves no feed without a session.")
        }
    }
}

/// Identité d'une collection. Les trois sources Reddit exposent Atom et
/// utilisent `FeedParser`. X-Fetish passe par `XFetishAlbums` et son parcours
/// séparé. Pour `saved`, résoudre le lien privé avec `SavedFeed`. Pour
/// `twitterSaved`, le nom est l'identifiant du compte X connecté (`twid`).
public enum FeedSource: Hashable, Sendable {
    case user(String)
    case subreddit(String)
    case saved(String)
    case xFetish(XFetishAlbums.Target)
    case redgifsUser(String)
    case redgifsTag(String)
    case redgifsGif(String)
    case twitterUser(String)
    /// Signets (posts enregistrés) du compte X connecté. Le nom est
    /// l'identifiant numérique du compte (`twid`), pas un pseudo : les
    /// signets appartiennent à la session et ne sont pas un profil public.
    case twitterSaved(String)
    case tiktokUser(String)
    /// Vidéo TikTok isolée, désignée par son adresse (page `/video/<id>`,
    /// diaporama `/photo/<id>` ou lien court partagé) : cette seule vidéo est
    /// lue, aucun profil n'est parcouru. Même modèle que les posts Reddit
    /// isolés et les GIF RedGifs isolés.
    case tiktokVideo(TikTokAPI.TikTokVideoRef)
    /// Sauvegardés TikTok du compte connecté (`ts/pseudo`) : publications
    /// enregistrées et dossiers de favoris, par la session WebKit.
    case tiktokSaved(String)
    case instagramUser(String)
    /// Posts Reddit isolés, désignés par leur adresse et non par un flux.
    /// Une sélection ne parcourt aucun catalogue : seuls ces posts sont lus.
    case redditPosts(RedditPostRef.Target)
    /// Vidéos XMegaDrive isolées (`https://www.xmegadrive.com/videos/<slug>/`),
    /// téléchargées dans la meilleure qualité disponible.
    case xMegaDrive(XMegaDriveVideos.Target)

    /// Tri disponible pour les subreddits. `top` utilise `t=month` côté serveur.
    public static let subredditSorts = ["new", "hot", "top"]

    /// Accepte `u/pseudo`, `r/sub`, `saved/pseudo`, `x/profil`,
    /// `rg/pseudo` (ou `g/`), `rg/#tag` et une adresse `redgifs.com/watch/<id>`,
    /// `tw/pseudo` (`@pseudo` ou `x.com/pseudo`), `tws/<identifiant>`
    /// (signets X du compte connecté), `tt/pseudo`
    /// (`@pseudo` ou `tiktok.com/@pseudo`) et une adresse de vidéo TikTok
    /// isolée (`tiktok.com/@pseudo/video/<id>` ou lien court `vm.tiktok.com`),
    /// `ig/pseudo`
    /// (`instagram.com/pseudo`),
    /// une ou plusieurs adresses `reddit.com/r/…/comments/<id>/…` (ou `redd.it/<id>`),
    /// une URL `redgifs.com/users/pseudo` ou un pseudo nu
    /// (compatibilité : profil utilisateur).
    public static func parse(_ text: String) throws -> FeedSource {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()
        // Signets X : l'identifiant numérique est plus long que les 15
        // caractères d'un pseudo, il ne passe donc pas par `XTwitterAPI.username`.
        if lower.hasPrefix("tws/") {
            let raw = String(trimmed.dropFirst(4)).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !raw.isEmpty, raw.range(of: "^[A-Za-z0-9_]{1,64}$", options: .regularExpression) != nil else {
                throw XTwitterError.invalidSavedAccount
            }
            return .twitterSaved(raw)
        }
        // Formes X testées en premier : `x.com/pseudo` contient « / » et serait
        // sinon lu comme un subreddit `x` nommé `com/pseudo`.
        if lower.hasPrefix("tw/") || lower.hasPrefix("@")
            || lower.range(of: "(?:^|//)(?:(?:www|mobile)\\.)?(?:x|twitter)\\.com/", options: .regularExpression) != nil {
            // Un post isolé n'est pas un compte : refuser explicitement plutôt
            // que d'échouer sur « status », qui n'est pas un pseudo valide.
            if XTwitterAPI.isStatusURL(trimmed) { throw XTwitterError.postUnsupported }
            return try .twitterUser(XTwitterAPI.username(trimmed))
        }
        if lower.hasPrefix("tt/") {
            // Une adresse de vidéo isolée collée derrière le préfixe désigne
            // cette seule vidéo, pas le compte de son auteur.
            if let video = TikTokAPI.videoRef(trimmed) { return .tiktokVideo(video) }
            return try .tiktokUser(TikTokAPI.username(trimmed))
        }
        if lower.hasPrefix("ts/") {
            let raw = String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !raw.isEmpty else { throw TikTokError.invalidUsername }
            return .tiktokSaved(raw)
        }
        if lower.contains("tiktok.com/") {
            // Une vidéo isolée (page `/video/<id>` ou lien court partagé)
            // désigne cette seule vidéo : même modèle que les posts Reddit
            // isolés. Le reste d'une adresse tiktok.com reste un compte.
            if let video = TikTokAPI.videoRef(trimmed) { return .tiktokVideo(video) }
            return try .tiktokUser(TikTokAPI.username(trimmed))
        }
        if lower.hasPrefix("ig/") {
            return try .instagramUser(InstagramAPI.username(trimmed))
        }
        if lower.contains("instagram.com/") {
            // Une publication isolée n'est pas un compte : refuser
            // explicitement plutôt que d'échouer sur « p » ou « reel ».
            if InstagramAPI.isPostURL(trimmed) { throw InstagramError.postUnsupported }
            return try .instagramUser(InstagramAPI.username(trimmed))
        }
        if lower.hasPrefix("saved/") {
            return try .saved(MediaExtractor.username(String(trimmed.dropFirst(6))))
        }
        if lower.hasPrefix("rg/") || lower.hasPrefix("g/") {
            return try parseRedgifs(String(trimmed.dropFirst(lower.hasPrefix("rg/") ? 3 : 2)))
        }
        if lower.contains("redgifs.com/users/") {
            let after = lower.components(separatedBy: "redgifs.com/users/").last ?? ""
            let name = after.split(separator: "/").first.map(String.init) ?? ""
            let clean = name.split(separator: "?").first.map(String.init) ?? ""
            return try .redgifsUser(RedgifsAPI.username(clean))
        }
        // Adresse RedGifs d'un GIF ou d'un tag, collée telle quelle.
        if lower.contains("redgifs.com/") {
            return try parseRedgifs(trimmed)
        }
        if lower.hasPrefix("r/") {
            return try .subreddit(subredditName(String(trimmed.dropFirst(2))))
        }
        if lower.hasPrefix("u/") {
            return try .user(MediaExtractor.username(String(trimmed.dropFirst(2))))
        }
        if lower.hasPrefix("x/") {
            return try .xFetish(XFetishAlbums.parseTarget(String(trimmed.dropFirst(2))))
        }
        // Adresse X-Fetish collée sans préfixe : vidéo, album ou profil.
        if lower.contains("x-fetish.tube") {
            if let target = try? XFetishAlbums.parseTarget(trimmed) {
                return .xFetish(target)
            }
        }
        // Adresse XMegaDrive (`/videos/<slug>/`), seule ou en sélection.
        if lower.hasPrefix("xmd/") {
            return try .xMegaDrive(XMegaDriveVideos.parseTarget(String(trimmed.dropFirst(4))))
        }
        if lower.contains("xmegadrive.com") {
            return try .xMegaDrive(XMegaDriveVideos.parseTarget(trimmed))
        }
        // Adresse Reddit d'un post isolé, seule ou en sélection.
        if lower.contains("reddit.com/") || lower.contains("redd.it/") {
            if let target = try? RedditPostRef.parseTarget(trimmed) {
                return .redditPosts(target)
            }
            // Une adresse de subreddit sans `/comments/` reste un subreddit :
            // coller `https://www.reddit.com/r/pics/` doit faire le même effet
            // que saisir `r/pics`.
            if let name = subredditFromURL(trimmed) { return try .subreddit(subredditName(name)) }
        }
        return try .user(MediaExtractor.username(trimmed))
    }

    /// Nom du subreddit lu dans une adresse Reddit (`/r/<nom>/…`), ou `nil`.
    public static func subredditFromURL(_ text: String) -> String? {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: value.contains("://") ? value : "https://" + value),
              url.scheme == "https", let host = url.host?.lowercased(),
              host == "reddit.com" || host.hasSuffix(".reddit.com") else { return nil }
        let parts = url.pathComponents.filter { $0 != "/" }
        guard parts.count >= 2, parts[0].lowercased() == "r" else { return nil }
        return parts[1]
    }

    /// Sous-forme `rg/…` : un tag (`#tag`, `niches/<tag>`) ou un GIF unique
    /// (`/watch/<id>`), le pseudo restant la forme par défaut.
    public static func parseRedgifs(_ text: String) throws -> FeedSource {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = value.lowercased()
        if lower.hasPrefix("#") || lower.contains("/niches/") || lower.contains("/gifs/search") {
            return try .redgifsTag(RedgifsAPI.tag(value))
        }
        if lower.contains("/watch/") || lower.contains("/ifr/") {
            guard let id = RedgifsAPI.gifID(value) else { throw FeedError.invalidUsername }
            return .redgifsGif(id)
        }
        // Un identifiant nu n'est pas distinguable d'un pseudo : la forme
        // explicite reste `rg/<pseudo>`, comme avant.
        return try .redgifsUser(RedgifsAPI.username(value))
    }

    public static func subredditName(_ text: String) throws -> String {
        let name = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard name.range(of: "^[A-Za-z0-9_]{2,21}$", options: .regularExpression) != nil else {
            throw FeedError.invalidSubreddit
        }
        return name
    }

    /// Identifiant canonique stable (`u/pseudo`, `r/sub`, `saved/pseudo`,
    /// `x/profil`, `rg/pseudo`, `rg/#tag`, `rg/gif/<id>`, `tw/pseudo`,
    /// `tws/<identifiant>`, `tt/pseudo`, `ttv/videos` ou `reddit/posts`),
    /// utilisé comme clé de collection. Les vidéos TikTok isolées partagent
    /// toutes `ttv/videos` : un seul dossier, quel que soit le lien collé.
    public var id: String {
        switch self {
        case .user(let name): return "u/\(name)"
        case .subreddit(let name): return "r/\(name)"
        case .saved(let name): return "saved/\(name)"
        case .xFetish(let target): return "x/\(target.collectionName)"
        case .redgifsUser(let name): return "rg/\(name)"
        case .redgifsTag(let tag): return "rg/#\(tag)"
        case .redgifsGif(let id): return "rg/gif/\(id)"
        case .twitterUser(let name): return "tw/\(name)"
        case .twitterSaved(let name): return "tws/\(name)"
        case .tiktokUser(let name): return "tt/\(name)"
        // Vidéos isolées : un dossier global unique, quel que soit le lien
        // collé — l'identifiant de la vidéo reste dans le nom du fichier.
        case .tiktokVideo: return "ttv/videos"
        case .tiktokSaved(let name): return "ts/\(name)"
        case .instagramUser(let name): return "ig/\(name)"
        // Préfixe distinct de `r/` : sans lui, une sélection de posts et un
        // subreddit nommé « posts » partageraient identifiant et dossier.
        case .redditPosts: return "reddit/posts"
        case .xMegaDrive: return "xmd/videos"
        }
    }

    public var displayName: String {
        switch self {
        case .saved: return "Saved"
        case .twitterSaved: return L("Sauvegardés X", "X saved")
        case .tiktokVideo: return "Tiktok - Videos"
        case .xMegaDrive: return "XMegaDrive"
        default: return id
        }
    }

    /// Dossier de stockage. Les préfixes `r.`, `saved.`, `x.`, `redgifs.`,
    /// `tw.`, `tws.` et `tk.` (point interdit dans les pseudos) évitent les
    /// collisions entre sources. `tw.`, `tws.` et `tk.` se distinguent sans
    /// ambiguïté.
    public var folderName: String {
        switch self {
        case .user(let name): return name
        case .subreddit(let name): return "r.\(name)"
        case .saved(let name): return "saved.\(name)"
        case .xFetish(let target): return "x.\(target.collectionName)"
        case .redgifsUser(let name): return "redgifs.\(name)"
        case .redgifsTag(let tag): return "redgifs.tag.\(tag)"
        case .redgifsGif(let id): return "redgifs.gif.\(id)"
        case .twitterUser(let name): return "tw.\(name)"
        case .twitterSaved(let name): return "tws.\(name)"
        case .tiktokUser(let name): return "tk.\(name)"
        // `ttv.` est son propre préfixe : il ne peut pas recouvrir un dossier
        // `tk.<pseudo>` (« tkv. » n'a pas le préfixe « tk. »). Toutes les
        // vidéos isolées partagent le même dossier global `ttv.videos` :
        // le compte de l'auteur est porté par le début du nom de fichier.
        case .tiktokVideo: return "ttv.videos"
        case .tiktokSaved(let name): return "ts.\(name)"
        case .instagramUser(let name): return "ig.\(name)"
        case .redditPosts: return "reddit.posts"
        case .xMegaDrive: return "xmd.videos"
        }
    }

    /// URL de départ du parcours (listing JSON pour Reddit, liste d'albums pour X-Fetish). Reddit : les `.rss` sont coupés depuis le 13/11/2026 (404 partout), les listings `.json` exigent une session (HTTP 403 sinon).
    /// `after` est le curseur `t3_…` du dernier post vu.
    /// `sort` ne s'applique qu'aux subreddits (`new`, `hot`, `top` + `t=month`).
    /// Les comptes RedGifs utilisent l'API `users/<pseudo>/search`
    /// (pas de RSS) : `after` y est ignoré, page 1 par défaut.
    public func feedURL(sort: String = "new", after: String? = nil) -> URL {
        var items: [URLQueryItem] = [URLQueryItem(name: "limit", value: "100")]
        if let after { items.append(URLQueryItem(name: "after", value: after)) }
        switch self {
        case .xFetish(let target):
            if let model = target.model {
                return XFetishAlbums.listingURL(model: model, page: 1)
            }
            // Sélection sans modèle : l'URL de départ ne sert qu'à l'affichage,
            // le parcours lit chaque adresse collée.
            if let first = target.videos.first?.url ?? target.albums.first?.url {
                return first
            }
            return XFetishAlbums.listingURL(model: target.collectionName, page: 1)
        case .user(let name):
            var components = URLComponents(string: "https://www.reddit.com/user/\(name)/submitted.json")!
            components.queryItems = items
            return components.url!
        case .saved(let name):
            var components = URLComponents(string: "https://www.reddit.com/user/\(name)/saved.json")!
            components.queryItems = items
            return components.url!
        case .subreddit(let name):
            let acknowledged = Self.subredditSorts.contains(sort) ? sort : "new"
            let path: String
            switch acknowledged {
            case "hot": path = "hot"
            case "top": path = "top"
            default: path = "new"
            }
            var components = URLComponents(string: "https://www.reddit.com/r/\(name)/\(path).json")!
            if acknowledged == "top" {
                components.queryItems = [URLQueryItem(name: "t", value: "month")] + items
            } else {
                components.queryItems = items
            }
            return components.url!
        case .redgifsUser(let name):
            return RedgifsAPI.userSearchURL(username: name, page: 1)
        case .redgifsTag(let tag):
            return RedgifsAPI.searchURL(text: tag, page: 1)
        case .redgifsGif(let id):
            // Un GIF unique n'a pas de flux : cette adresse ne sert qu'à
            // l'affichage, le parcours le résout directement.
            return RedgifsAPI.gifURL(id: id)
        case .twitterUser(let name):
            // Point d'entrée sans session : sert uniquement à résoudre le
            // compte. Le parcours réel passe par `XTwitterAPI.userMedia` avec
            // les cookies de session, jamais par cette URL.
            return XTwitterAPI.userByScreenName(username: name)
        case .twitterSaved:
            // Point d'entrée des signets : le parcours réel ajoute le curseur
            // et les features via `XTwitterAPI.bookmarks`.
            return XTwitterAPI.bookmarks(cursor: nil)
        case .tiktokUser(let name):
            // Point d'entrée sans session : sert à résoudre le `secUid`. Le
            // parcours réel pagine par la WebView de `TikTokWebPaginator`
            // avec les cookies de session, jamais par cette URL seule.
            return TikTokAPI.profileURL(username: name)
        case .tiktokVideo(let video):
            // Page de la vidéo : c'est aussi l'URL que le parcours charge
            // (les liens courts y sont suivis par la redirection du site).
            return video.url
        case .tiktokSaved:
            // Parcours par la WebView de `TikTokWebPaginator` sur la session
            // connectée : cette URL ne sert qu'à l'affichage.
            return TikTokAPI.savedURL()
        case .instagramUser(let name):
            // Point d'entrée anonyme : la page publique du profil, qui porte
            // les jetons de l'appel GraphQL du parcours.
            return InstagramAPI.profilePageURL(username: name)
        case .redditPosts(let target):
            // Sélection de posts : l'URL de départ ne sert qu'à l'affichage.
            return target.posts.first?.url ?? URL(string: "https://www.reddit.com/")!
        case .xMegaDrive(let target):
            // Vidéos XMegaDrive isolées : l'URL de départ ne sert qu'à l'affichage.
            return target.videos.first?.url ?? XMegaDriveAPI.siteRoot
        }
    }
}

public final class FeedParser: NSObject, XMLParserDelegate {
    private var posts: [Post] = []
    private var inEntry = false
    private var elementStack: [String] = []
    private var element: String { elementStack.last ?? "" }
    private var id = "", title = "", html = "", published = "", link: String?
    private var isFeed = false
    private static func parseDate(_ text: String) -> Date? {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let formatter = ISO8601DateFormatter()
        if let date = formatter.date(from: value) { return date }
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: value)
    }
    public static func parse(_ data: Data) throws -> [Post] {
        let delegate = FeedParser()
        let parser = XMLParser(data: data)
        parser.shouldResolveExternalEntities = false
        parser.delegate = delegate
        guard parser.parse(), delegate.isFeed else { throw FeedError.invalidFeed }
        return delegate.posts
    }
    public func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String]) {
        elementStack.append(name)
        if name == "feed" { isFeed = true }
        if name == "entry" { inEntry = true; id = ""; title = ""; html = ""; published = ""; link = nil }
        if inEntry, name == "link", link == nil, let href = attributes["href"]?.trimmingCharacters(in: .whitespacesAndNewlines), !href.isEmpty {
            link = href
        }
    }
    public func parser(_ parser: XMLParser, foundCharacters text: String) {
        guard inEntry else { return }
        switch element { case "id": id += text; case "title": title += text; case "content": html += text; case "published": published += text; default: break }
    }
    public func parser(_ parser: XMLParser, foundCDATA data: Data) { self.parser(parser, foundCharacters: String(decoding: data, as: UTF8.self)) }
    public func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        if name == "entry" { if !id.isEmpty { posts.append(Post(id: id, title: title, html: html, publishedAt: Self.parseDate(published), link: link)) }; inEntry = false }
        _ = elementStack.popLast()
    }
}

public enum MediaExtractor {
    /// Compilées une fois : `extract`/`previewImage` tournent par post.
    private static let imgRegex = try! NSRegularExpression(pattern: #"(?i)<img\b[^>]*?\s+src\s*=\s*["']([^"']+)["']"#)
    private static let hrefRegex = try! NSRegularExpression(pattern: #"(?i)href\s*=\s*["']([^"']+)["']"#)

    /// RSS thumbnails are for display only; never substitute them for originals.
    public static func previewImage(_ html: String) -> URL? {
        let regex = Self.imgRegex
        let ns = html as NSString
        for match in regex.matches(in: html, range: NSRange(location: 0, length: ns.length)) {
            let raw = ns.substring(with: match.range(at: 1)).replacingOccurrences(of: "&amp;", with: "&")
            guard let url = URL(string: raw), url.scheme == "https", let host = url.host?.lowercased(),
                  ["preview.redd.it", "external-preview.redd.it", "i.redd.it", "i.imgur.com", "a.thumbs.redditmedia.com", "b.thumbs.redditmedia.com"].contains(host) else { continue }
            return url
        }
        return nil
    }

    public static func username(_ text: String) throws -> String {
        var name = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.hasPrefix("u/") { name.removeFirst(2) }
        guard name.range(of: "^[A-Za-z0-9_-]{3,20}$", options: .regularExpression) != nil else { throw FeedError.invalidUsername }
        return name
    }
    public static func extract(_ html: String) -> [Media] {
        // Only linked originals; RSS thumbnails and preview.redd.it are intentionally ignored.
        let regex = Self.hrefRegex
        let ns = html as NSString
        var seen = Set<Media>()
        return regex.matches(in: html, range: NSRange(location: 0, length: ns.length)).compactMap { match in
            let raw = ns.substring(with: match.range(at: 1)).replacingOccurrences(of: "&amp;", with: "&")
            guard let url = URL(string: raw), url.scheme == "https", let host = url.host?.lowercased() else { return nil }
            var media: Media?
            if host == "v.redd.it", let id = url.pathComponents.dropFirst().first, !id.isEmpty {
                guard let videoURL = URL(string: "https://v.redd.it/\(id)") else { return nil }
                media = .redditVideo(videoURL)
            } else if host == "redgifs.com" || host == "www.redgifs.com" {
                let parts = url.pathComponents
                if parts.count >= 3, ["watch", "ifr"].contains(parts[1]), parts[2].range(of: "^[a-zA-Z0-9]+$", options: .regularExpression) != nil {
                    media = .redgifs(parts[2].lowercased())
                }
            } else if ["i.redd.it", "i.imgur.com"].contains(host), ["jpg", "jpeg", "png", "gif", "webp", "mp4"].contains(url.pathExtension.lowercased()) {
                media = .direct(QualityPolicy.originalImageURL(url))
            }
            guard let media, seen.insert(media).inserted else { return nil }
            return media
        }
    }
}

public struct DASHTracks {
    public let video: URL
    public let audio: URL?
}
public final class DASHParser: NSObject, XMLParserDelegate {
    private struct Track {
        let path: String
        let height: Int
        let width: Int
        let fps: Double
        let bandwidth: Int
    }
    private var adaptation: [String: String] = [:]
    private var attributes: [String: String] = [:]
    private var base = "", element = ""
    private var inRepresentation = false
    private var segmented = false
    private var adaptationSegmented = false
    private var unsupportedSegments = false
    private var videos: [Track] = [], audios: [Track] = []

    public static func parse(_ data: Data, relativeTo url: URL) throws -> DASHTracks {
        let d = DASHParser(); let p = XMLParser(data: data); p.delegate = d
        p.shouldResolveExternalEntities = false
        guard p.parse() else { throw FeedError.invalidFeed }
        guard !d.unsupportedSegments else { throw FeedError.unsupportedVideo }
        guard let best = d.videos.max(by: {
            if $0.height != $1.height { return $0.height < $1.height }
            if $0.width != $1.width { return $0.width < $1.width }
            if $0.fps != $1.fps { return $0.fps < $1.fps }
            return $0.bandwidth < $1.bandwidth
        }), let video = URL(string: best.path, relativeTo: url)?.absoluteURL else { throw FeedError.invalidFeed }
        let audio = d.audios.max(by: { $0.bandwidth < $1.bandwidth }).flatMap { URL(string: $0.path, relativeTo: url)?.absoluteURL }
        return DASHTracks(video: video, audio: audio)
    }
    public func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes attrs: [String: String]) {
        element = name
        if name == "AdaptationSet" { adaptation = attrs; adaptationSegmented = false }
        if name == "Representation" {
            inRepresentation = true; attributes = adaptation.merging(attrs) { _, new in new }; base = ""; segmented = adaptationSegmented
        }
        if name == "SegmentTemplate" || name == "SegmentList" {
            unsupportedSegments = true
            if inRepresentation { segmented = true } else { adaptationSegmented = true }
        }
    }
    public func parser(_ parser: XMLParser, foundCharacters text: String) {
        if element == "BaseURL", inRepresentation { base += text }
    }
    public func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        if name == "Representation" {
            let value = base.trimmingCharacters(in: .whitespacesAndNewlines)
            let mime = attributes["mimeType"] ?? attributes["contentType"] ?? ""
            let fpsParts = (attributes["frameRate"] ?? "0").split(separator: "/").compactMap { Double($0) }
            let fps = fpsParts.count == 2 && fpsParts[1] > 0 ? fpsParts[0] / fpsParts[1] : (fpsParts.first ?? 0)
            if !value.isEmpty, !segmented {
                let track = Track(path: value, height: Int(attributes["height"] ?? "0") ?? 0,
                    width: Int(attributes["width"] ?? "0") ?? 0, fps: fps,
                    bandwidth: Int(attributes["bandwidth"] ?? "0") ?? 0)
                if mime.hasPrefix("video") { videos.append(track) }
                if mime.hasPrefix("audio") { audios.append(track) }
            }
            inRepresentation = false
        }
        if name == "AdaptationSet" { adaptation = [:]; adaptationSegmented = false }
        element = ""
    }
}
