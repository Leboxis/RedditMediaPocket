import Foundation

public struct UserCollection: Codable, Identifiable, Equatable {
    public var name: String
    public var isSubreddit = false
    public var isSaved = false
    public var isXFetish = false
    public var isRedGifs = false
    public var isTwitter = false
    /// Signets X du compte connecté (`tws/<identifiant>`) : session WebKit
    /// exigée, route GraphQL `Bookmarks`, aucun profil à parcourir.
    public var isTwitterSaved = false
    /// Compte TikTok (`tt/pseudo`) : session WebKit distincte, parcours paginé
    /// de l'API interne `api/post/item_list`.
    public var isTikTok = false
    /// Vidéo TikTok isolée (`ttv/<id>`) : une seule page lue, un seul média.
    public var isTikTokVideo = false
    /// Sauvegardés TikTok du compte connecté (`ts/pseudo`) : session WebKit
    /// exigée, dossiers de favoris et publications enregistrées.
    public var isTikTokSaved = false
    /// Compte Instagram (`ig/pseudo`) : profil public anonyme via l'API web
    /// `api/v1`, parcours paginé par `feed/user/<id>`.
    public var isInstagram = false
    /// Tag RedGifs (`rg/#tag`) : même parcours paginé qu'un compte, mais la
    /// liste vient de `/v2/gifs/search` au lieu de `/v2/users/…/search`.
    public var isRedGifsTag = false
    /// GIF RedGifs unique (`rg/gif/<id>`) : aucun parcours, un seul média.
    public var isRedGifsGif = false
    /// Posts Reddit isolés (`r/posts`) : seuls les posts collés sont lus.
    public var isRedditPosts = false
    /// Vidéos XMegaDrive isolées (`xmd/videos`) : téléchargées dans la meilleure qualité disponible.
    public var isXMegaDrive = false
    public var archived = false
    public var lastRun: Date?
    /// Clé canonique : `u/pseudo`, `r/sub`, `saved/pseudo`, `x/profil`,
    /// `rg/pseudo`, `rg/#tag`, `rg/gif/<id>`, `tw/pseudo`, `tt/pseudo`,
    /// `ttv/videos`, `reddit/posts` ou `xmd/videos`.
    public var id: String {
        if isTikTokSaved { return "ts/\(name)" }
        if isTikTokVideo { return "ttv/videos" }
        if isTikTok { return "tt/\(name)" }
        if isInstagram { return "ig/\(name)" }
        if isTwitter { return "tw/\(name)" }
        if isTwitterSaved { return "tws/\(name)" }
        if isRedGifsTag { return "rg/#\(name)" }
        if isRedGifsGif { return "rg/gif/\(name)" }
        if isRedGifs { return "rg/\(name)" }
        if isSaved { return "saved/\(name)" }
        if isXFetish { return "x/\(name)" }
        if isRedditPosts { return "reddit/posts" }
        if isXMegaDrive { return "xmd/videos" }
        return (isSubreddit ? "r/" : "u/") + name
    }
    public var displayName: String {
        if isTwitterSaved { return L("Sauvegardés X", "X saved") }
        if isXMegaDrive { return "XMegaDrive" }
        return isTikTokVideo ? "Tiktok - Videos" : (isSaved ? "Saved" : id)
    }
    /// Icône SF Symbol unifiée pour les types de collection.
    public var icon: String {
        if isSaved { return "heart.fill" }
        if isXFetish { return "flame" }
        if isXMegaDrive { return "play.rectangle.fill" }
        if isRedGifs || isRedGifsTag || isRedGifsGif { return "film" }
        if isTwitter { return "at" }
        if isTwitterSaved { return "bookmark.fill" }
        if isTikTokSaved { return "bookmark.fill" }
        if isTikTok || isTikTokVideo { return "music.note" }
        if isInstagram { return "camera" }
        if isSubreddit || isRedditPosts { return "bubble.left.and.bubble.right" }
        return "person.crop.circle"
    }
    /// Libellé canonique transmis à `FilenamePolicy.kDriveFolderName` pour
    /// éviter toute collision entre sources portant le même pseudo.
    public var kDriveLabel: String { id }
    /// Dossier de stockage. Les points de `r.…`, `saved.…`, `x.…`,
    /// `redgifs.…`, `tw.…` et `tk.…` sont interdits dans les pseudos : aucune
    /// collection existante ne peut entrer en collision. Les vidéos TikTok
    /// isolées partagent toutes le dossier global `ttv.videos`.
    public var folderName: String {
        if isTikTokSaved { return "ts.\(name)" }
        if isTikTokVideo { return "ttv.videos" }
        if isTikTok { return "tk.\(name)" }
        if isInstagram { return "ig.\(name)" }
        if isTwitter { return "tw.\(name)" }
        if isTwitterSaved { return "tws.\(name)" }
        if isRedGifsTag { return "redgifs.tag.\(name)" }
        if isRedGifsGif { return "redgifs.gif.\(name)" }
        if isRedGifs { return "redgifs.\(name)" }
        if isSaved { return "saved.\(name)" }
        if isXFetish { return "x.\(name)" }
        if isRedditPosts { return "reddit.posts" }
        if isXMegaDrive { return "xmd.videos" }
        return isSubreddit ? "r.\(name)" : name
    }

    /// Source interrogeable pour vérifier si le dossier kDrive est à jour par
    /// rapport au site source (`nil` pour les sélections de liens isolés).
    public var feedSource: FeedSource? {
        if isTikTokSaved { return .tiktokSaved(name) }
        if isTikTokVideo { return nil }
        if isTikTok { return .tiktokUser(name) }
        if isInstagram { return .instagramUser(name) }
        if isTwitter { return .twitterUser(name) }
        if isTwitterSaved { return .twitterSaved(name) }
        if isRedGifsTag { return .redgifsTag(name) }
        if isRedGifsGif { return .redgifsGif(name) }
        if isRedGifs { return .redgifsUser(name) }
        if isSaved { return .saved(name) }
        if isXFetish {
            if let parsed = try? FeedSource.parse("x/\(name)") { return parsed }
            return .xFetish(XFetishAlbums.Target(model: name, videos: [], albums: []))
        }
        if isRedditPosts || isXMegaDrive { return nil }
        return isSubreddit ? .subreddit(name) : .user(name)
    }

    public enum CodingKeys: String, CodingKey {
        case name, isSubreddit, isSaved, isXFetish, isRedGifs, isTwitter, isTwitterSaved, isTikTok, isTikTokVideo, isTikTokSaved, isInstagram, isRedGifsTag, isRedGifsGif, isRedditPosts, isXMegaDrive, archived, lastRun
    }
    public init(name: String, isSubreddit: Bool = false, isSaved: Bool = false, isXFetish: Bool = false, isRedGifs: Bool = false, isTwitter: Bool = false, isTwitterSaved: Bool = false, isTikTok: Bool = false, isTikTokVideo: Bool = false, isTikTokSaved: Bool = false, isInstagram: Bool = false, isRedGifsTag: Bool = false, isRedGifsGif: Bool = false, isRedditPosts: Bool = false, isXMegaDrive: Bool = false, archived: Bool = false, lastRun: Date? = nil) {
        self.name = name
        self.isSubreddit = isSubreddit
        self.isSaved = isSaved
        self.isXFetish = isXFetish
        self.isRedGifs = isRedGifs
        self.isTwitter = isTwitter
        self.isTwitterSaved = isTwitterSaved
        self.isTikTok = isTikTok
        self.isTikTokVideo = isTikTokVideo
        self.isTikTokSaved = isTikTokSaved
        self.isInstagram = isInstagram
        self.isRedGifsTag = isRedGifsTag
        self.isRedGifsGif = isRedGifsGif
        self.isRedditPosts = isRedditPosts
        self.isXMegaDrive = isXMegaDrive
        self.archived = archived
        self.lastRun = lastRun
    }
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = try container.decode(String.self, forKey: .name)
        isSubreddit = try container.decodeIfPresent(Bool.self, forKey: .isSubreddit) ?? false
        isSaved = try container.decodeIfPresent(Bool.self, forKey: .isSaved) ?? false
        isXFetish = try container.decodeIfPresent(Bool.self, forKey: .isXFetish) ?? false
        isRedGifs = try container.decodeIfPresent(Bool.self, forKey: .isRedGifs) ?? false
        isTwitter = try container.decodeIfPresent(Bool.self, forKey: .isTwitter) ?? false
        isTwitterSaved = try container.decodeIfPresent(Bool.self, forKey: .isTwitterSaved) ?? false
        isTikTok = try container.decodeIfPresent(Bool.self, forKey: .isTikTok) ?? false
        isTikTokVideo = try container.decodeIfPresent(Bool.self, forKey: .isTikTokVideo) ?? false
        isTikTokSaved = try container.decodeIfPresent(Bool.self, forKey: .isTikTokSaved) ?? false
        isInstagram = try container.decodeIfPresent(Bool.self, forKey: .isInstagram) ?? false
        isRedGifsTag = try container.decodeIfPresent(Bool.self, forKey: .isRedGifsTag) ?? false
        isRedGifsGif = try container.decodeIfPresent(Bool.self, forKey: .isRedGifsGif) ?? false
        isRedditPosts = try container.decodeIfPresent(Bool.self, forKey: .isRedditPosts) ?? false
        isXMegaDrive = try container.decodeIfPresent(Bool.self, forKey: .isXMegaDrive) ?? false
        archived = try container.decodeIfPresent(Bool.self, forKey: .archived) ?? false
        lastRun = try container.decodeIfPresent(Date.self, forKey: .lastRun)
    }

    /// Collection correspondant à une source. Point unique de vérité pour la
    /// correspondance source → collection : les six commutateurs qui la
    /// répétaient pouvaient diverger, ce qui suffisait à créer deux entrées
    /// pour la même source.
    public init(source: FeedSource) {
        switch source {
        case .user(let name): self.init(name: name)
        case .subreddit(let name): self.init(name: name, isSubreddit: true)
        case .saved(let name): self.init(name: name, isSaved: true)
        case .xFetish(let target): self.init(name: target.collectionName, isXFetish: true)
        case .redgifsUser(let name): self.init(name: name, isRedGifs: true)
        case .redgifsTag(let tag): self.init(name: tag, isRedGifsTag: true)
        case .redgifsGif(let id): self.init(name: id, isRedGifsGif: true)
        case .twitterUser(let name): self.init(name: name, isTwitter: true)
        case .twitterSaved(let name): self.init(name: name, isTwitterSaved: true)
        case .tiktokUser(let name): self.init(name: name, isTikTok: true)
        case .tiktokVideo: self.init(name: "videos", isTikTokVideo: true)
        case .tiktokSaved(let name): self.init(name: name, isTikTokSaved: true)
        case .instagramUser(let name): self.init(name: name, isInstagram: true)
        case .redditPosts: self.init(name: "posts", isRedditPosts: true)
        case .xMegaDrive: self.init(name: "videos", isXMegaDrive: true)
        }
    }
}
