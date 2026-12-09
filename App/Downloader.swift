import Foundation
import Combine
import AVFoundation
import CryptoKit
import ImageIO
import UIKit
import MediaCore
import Observation

struct UserCollection: Codable, Identifiable, Equatable {
    var name: String
    var isSubreddit = false
    var isSaved = false
    var isXFetish = false
    var isRedGifs = false
    var isTwitter = false
    /// Signets X du compte connecté (`tws/<identifiant>`) : session WebKit
    /// exigée, route GraphQL `Bookmarks`, aucun profil à parcourir.
    var isTwitterSaved = false
    /// Compte TikTok (`tt/pseudo`) : session WebKit distincte, parcours paginé
    /// de l'API interne `api/post/item_list`.
    var isTikTok = false
    /// Vidéo TikTok isolée (`ttv/<id>`) : une seule page lue, un seul média.
    var isTikTokVideo = false
    /// Sauvegardés TikTok du compte connecté (`ts/pseudo`) : session WebKit
    /// exigée, dossiers de favoris et publications enregistrées.
    var isTikTokSaved = false
    /// Compte Instagram (`ig/pseudo`) : profil public anonyme via l'API web
    /// `api/v1`, parcours paginé par `feed/user/<id>`.
    var isInstagram = false
    /// Tag RedGifs (`rg/#tag`) : même parcours paginé qu'un compte, mais la
    /// liste vient de `/v2/gifs/search` au lieu de `/v2/users/…/search`.
    var isRedGifsTag = false
    /// GIF RedGifs unique (`rg/gif/<id>`) : aucun parcours, un seul média.
    var isRedGifsGif = false
    /// Posts Reddit isolés (`r/posts`) : seuls les posts collés sont lus.
    var isRedditPosts = false
    /// Vidéos XMegaDrive isolées (`xmd/videos`) : téléchargées dans la meilleure qualité disponible.
    var isXMegaDrive = false
    var archived = false
    var lastRun: Date?
    /// Clé canonique : `u/pseudo`, `r/sub`, `saved/pseudo`, `x/profil`,
    /// `rg/pseudo`, `rg/#tag`, `rg/gif/<id>`, `tw/pseudo`, `tt/pseudo`,
    /// `ttv/videos`, `reddit/posts` ou `xmd/videos`.
    var id: String {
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
    var displayName: String {
        if isTwitterSaved { return L("Sauvegardés X", "X saved") }
        if isXMegaDrive { return "XMegaDrive" }
        return isTikTokVideo ? "Tiktok - Videos" : (isSaved ? "Saved" : id)
    }
    /// Icône SF Symbol unifiée pour les types de collection.
    var icon: String {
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
    var kDriveLabel: String { id }
    /// Dossier de stockage. Les points de `r.…`, `saved.…`, `x.…`,
    /// `redgifs.…`, `tw.…` et `tk.…` sont interdits dans les pseudos : aucune
    /// collection existante ne peut entrer en collision. Les vidéos TikTok
    /// isolées partagent toutes le dossier global `ttv.videos`.
    var folderName: String {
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
    var feedSource: FeedSource? {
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

    enum CodingKeys: String, CodingKey {
        case name, isSubreddit, isSaved, isXFetish, isRedGifs, isTwitter, isTwitterSaved, isTikTok, isTikTokVideo, isTikTokSaved, isInstagram, isRedGifsTag, isRedGifsGif, isRedditPosts, isXMegaDrive, archived, lastRun
    }
    init(name: String, isSubreddit: Bool = false, isSaved: Bool = false, isXFetish: Bool = false, isRedGifs: Bool = false, isTwitter: Bool = false, isTwitterSaved: Bool = false, isTikTok: Bool = false, isTikTokVideo: Bool = false, isTikTokSaved: Bool = false, isInstagram: Bool = false, isRedGifsTag: Bool = false, isRedGifsGif: Bool = false, isRedditPosts: Bool = false, isXMegaDrive: Bool = false, archived: Bool = false, lastRun: Date? = nil) {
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
    init(from decoder: Decoder) throws {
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
    init(source: FeedSource) {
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

extension Notification.Name {
    /// Fichiers supprimés du téléphone après un envoi kDrive : la galerie
    /// relit la collection active pour actualiser ses compteurs.
    static let rmpFilesDeletedLocally = Notification.Name("rmpFilesDeletedLocally")
}

@MainActor @Observable
final class Downloader {
    /// Observateur des suppressions locales (feuilles d'envoi kDrive).
    private var filesDeletedObserver: NSObjectProtocol?
    /// Sauvegardés TikTok : état du sélecteur de dossiers de favoris.
    /// `tikTokSavedChoice` est `nil` pour « toutes les publications
    /// enregistrées ».
    var tikTokSavedChoice: TikTokSavedCollection?
    private(set) var tikTokSavedCollections: [TikTokSavedCollection] = []
    private(set) var tikTokSavedLoading = false
    var tikTokSavedListError: String?
    var tikTokSavedAccount: String?
    /// Identifiant du compte X dont les signets sont parcourus (`twid`).
    /// Résolu au lancement : le mode n'a pas de champ de saisie.
    var twitterSavedAccount: String?
    var username = UserDefaults.standard.string(forKey: "lastUsername") ?? ""
    var collections: [UserCollection] = []
    var activeUser: String?
    var running = false
    private(set) var stopping = false
    var status = ""
    var errorMessage: String?
    /// Vrai quand le dernier parcours s'est arrêté avant la fin du contenu
    /// disponible : le budget de pages a été atteint et il reste des pages à
    /// voir. Relancer reprend exactement où le parcours s'était arrêté, donc
    /// aucun média n'est perdu — mais l'archive n'est pas complète. Le bandeau
    /// d'information le signale sans bloquer, et disparaît au lancement suivant.
    private(set) var scanIncomplete = false
    var files: [URL] = []
    private(set) var loadingFiles = false
    var count = 0
    private(set) var totalBytes: Int64 = 0
    private(set) var discovered = 0
    /// Avancé de l'unité de téléchargement en cours : un album, ou la liste
    /// des vidéos collectées (100 pages maximum). La barre porte sur cette
    /// unité connue, pas sur un historique exhaustif du profil. Les octets des
    /// vidéos en cours complètent les fichiers terminés, et le compteur
    /// « repérés » garde son sens propre.
    struct TransferUnit: Equatable {
        var done = 0
        var total = 0
        var inFlight: [String: Double] = [:]
        var fraction: Double { total > 0 ? min(1, (Double(done) + inFlight.values.reduce(0, +)) / Double(total)) : 0 }
    }
    private(set) var transferUnit: TransferUnit?
    var totalSize: String { ByteCountFormatter.string(fromByteCount: totalBytes, countStyle: .file) }

    /// Médias reçus lors du dernier parcours terminé, par collection. Sert au
    /// compteur « nouveautés » des pastilles : `lastRun` existait déjà mais
    /// n'était affiché nulle part, ce qui rendait invisible ce qui avait été
    /// réellement ajouté au passage précédent.
    private(set) var lastRunCounts: [String: Int] = [:]

    /// Filtres de téléchargement, par collection. Rechargé au changement de
    /// collection active, jamais partagé entre deux sources.
    var downloadFilter = DownloadFilter()

    /// Plafond d'espace disque, global. Zéro signifie « sans limite ».
    var storageQuota = StorageQuota.load() {
        didSet { StorageQuota.save(storageQuota) }
    }

    /// Dernier écart lié au plafond d'espace : affiché en information, pas en
    /// erreur — rien n'est cassé, la session s'est arrêtée proprement.
    private(set) var storageLimitReached = false

    /// Recherche et tri de la galerie. Purement locaux : ils ne changent que
    /// l'ordre d'affichage des fichiers déjà sur l'écran, jamais ce qui est
    /// téléchargé.
    var gallerySearch = "" {
        didSet {
            searchDebounceTask?.cancel()
            let trimmed = gallerySearch.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                applyGalleryOrdering()
            } else {
                searchDebounceTask = Task { @MainActor [weak self] in
                    try? await Task.sleep(nanoseconds: 150_000_000)
                    guard !Task.isCancelled else { return }
                    self?.applyGalleryOrdering()
                }
            }
        }
    }
    private var searchDebounceTask: Task<Void, Never>?
    private var orderingCoalesceTask: Task<Void, Never>?
    var gallerySort: GallerySort = {
        GallerySort(rawValue: UserDefaults.standard.string(forKey: "gallerySort") ?? "") ?? .newest
    }() {
        didSet {
            UserDefaults.standard.set(gallerySort.rawValue, forKey: "gallerySort")
            applyGalleryOrdering()
        }
    }
    var galleryKindFilter: GalleryKindFilter = .all {
        didSet { applyGalleryOrdering() }
    }

    var galleryFavoritesOnly: Bool = UserDefaults.standard.bool(forKey: "galleryFavoritesOnly") {
        didSet {
            UserDefaults.standard.set(galleryFavoritesOnly, forKey: "galleryFavoritesOnly")
            applyGalleryOrdering()
        }
    }

    private(set) var favoriteKeys: Set<String> = [] {
        didSet { applyGalleryOrdering() }
    }

    static let favoritesFileName = "favorites.json"

    private var favoritesFileURL: URL { root.appendingPathComponent(Self.favoritesFileName) }

    func isFavorite(_ url: URL) -> Bool {
        GalleryFavorites.isFavorite(favoriteKeys, url)
    }

    func toggleFavorite(_ url: URL) {
        GalleryFavorites.toggle(&favoriteKeys, url)
        saveFavorites()
    }

    func setFavorite(_ urls: [URL], _ favorite: Bool) {
        let keys = Set(urls.map { GalleryFavorites.key(for: $0) })
        if favorite { favoriteKeys.formUnion(keys) } else { favoriteKeys.subtract(keys) }
        saveFavorites()
    }

    private func loadFavorites() {
        guard let data = try? Data(contentsOf: favoritesFileURL) else { return }
        favoriteKeys = (try? GalleryFavorites.decode(data)) ?? []
    }

    private func saveFavorites() {
        let keys = favoriteKeys
        let file = favoritesFileURL
        Task.detached(priority: .utility) {
            guard let data = try? GalleryFavorites.encode(keys) else { return }
            try? data.write(to: file, options: .atomic)
        }
    }

    /// Fichiers affichés par la galerie : `files` filtré et trié.
    ///
    /// C'est une valeur **stockée**, recalculée par `applyGalleryOrdering()`
    /// chaque fois qu'une entrée change. La calculer à la volée dans le corps
    /// de la vue ne suffisait pas : SwiftUI ne relit une propriété dérivée que
    /// s'il a une raison de réévaluer le corps, et le tri semblait alors sans
    /// effet. Une valeur publiée rend le changement explicite.
    private(set) var displayedFiles: [URL] = []

    /// Recalcule `displayedFiles` à partir de l'état courant. Appelée au
    /// rechargement et à chaque changement de recherche, de tri ou de filtre.
    private func applyGalleryOrdering() {
        let query = gallerySearch.trimmingCharacters(in: .whitespacesAndNewlines)
        var result = files.filter { url in
            guard galleryKindFilter.allows(url) else { return false }
            guard !query.isEmpty else { return true }
            // `localizedStandardContains` gère casse et diacritiques, comme la
            // recherche d'un `UISearchBar` : « cafe » trouve « Café ».
            if url.lastPathComponent.localizedStandardContains(query) { return true }
            return searchIndex[url]?.localizedStandardContains(query) == true
        }
        result = GalleryFavorites.filter(result, favorites: favoriteKeys, onlyFavorites: galleryFavoritesOnly)
        result = gallerySort.sorted(result, dates: fileDates, sizes: fileSizes)
        if result != displayedFiles { displayedFiles = result }
    }

    /// Date de création et taille par fichier, relevées au rechargement avec la
    /// liste. Les trier à la volée aurait relu les attributs de chaque fichier
    /// à chaque rendu, sur une collection qui peut compter des milliers
    /// d'entrées.
    private var fileDates: [URL: Date] = [:]
    private var fileSizes: [URL: Int64] = [:]
    private var searchIndex: [URL: String] = [:]

    /// Coalesce `applyGalleryOrdering()` pendant un téléchargement actif pour
    /// éviter un tri O(N log N) sur le thread principal à chaque fichier sauvé.
    private func scheduleGalleryOrderingDuringRun() {
        guard orderingCoalesceTask == nil else { return }
        orderingCoalesceTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard let self else { return }
            self.orderingCoalesceTask = nil
            self.applyGalleryOrdering()
        }
    }

    /// Reconstruit l'index de recherche depuis les sidecars. Appelé par
    /// `reload()`, hors du chemin de rendu, avec un seul `JSONDecoder`.
    nonisolated static func buildSearchIndex(_ files: [URL]) -> [URL: String] {
        var index: [URL: String] = [:]
        let decoder = JSONDecoder()
        for url in files {
            if Task.isCancelled { break }
            let metaURL = url.deletingLastPathComponent()
                .appendingPathComponent(".metadata", isDirectory: true)
                .appendingPathComponent(url.lastPathComponent + ".json")
            guard let data = try? Data(contentsOf: metaURL),
                  let metadata = try? decoder.decode(MediaMetadata.self, from: data) else { continue }
            let parts = [metadata.author, metadata.postLink].compactMap { $0 }
            guard !parts.isEmpty else { continue }
            index[url] = parts.joined(separator: " ").lowercased()
        }
        return index
    }

    /// Ordres proposés par la galerie.
    enum GallerySort: String, CaseIterable, Sendable {
        case newest, oldest, largest, smallest, name

        var label: String {
            switch self {
            case .newest: return L("Plus récent", "Newest")
            case .oldest: return L("Plus ancien", "Oldest")
            case .largest: return L("Plus lourd", "Largest")
            case .smallest: return L("Plus léger", "Smallest")
            case .name: return L("Nom", "Name")
            }
        }

        /// Un fichier sans date connue passe toujours en dernier : il ne doit
        /// pas se retrouver artificiellement en tête d'un tri par récence.
        /// `dates` et `sizes` sont les tables relevées au rechargement : aucun
        /// accès disque n'est fait ici.
        func sorted(_ files: [URL], dates: [URL: Date], sizes: [URL: Int64]) -> [URL] {
            switch self {
            case .newest, .oldest:
                let ascending = self == .oldest
                return files.sorted { lhs, rhs in
                    let left = dates[lhs], right = dates[rhs]
                    switch (left, right) {
                    case let (l?, r?):
                        if l == r { return lhs.lastPathComponent < rhs.lastPathComponent }
                        return ascending ? l < r : l > r
                    case (nil, nil): return lhs.lastPathComponent < rhs.lastPathComponent
                    case (nil, _): return false
                    case (_, nil): return true
                    }
                }
            case .largest, .smallest:
                let ascending = self == .smallest
                return files.sorted { lhs, rhs in
                    let left = sizes[lhs] ?? 0, right = sizes[rhs] ?? 0
                    if left == right { return lhs.lastPathComponent < rhs.lastPathComponent }
                    return ascending ? left < right : left > right
                }
            case .name:
                return files.sorted {
                    $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending
                }
            }
        }
    }

    /// Filtre rapide par type, indépendant du filtre de téléchargement.
    enum GalleryKindFilter: String, CaseIterable, Sendable {
        case all, images, videos

        var label: String {
            switch self {
            case .all: return L("Tout", "All")
            case .images: return L("Images", "Images")
            case .videos: return L("Vidéos", "Videos")
            }
        }

        func allows(_ url: URL) -> Bool {
            let ext = url.pathExtension.lowercased()
            switch self {
            case .all: return true
            case .images: return ["jpg", "jpeg", "png", "gif", "webp"].contains(ext)
            case .videos: return ["mp4", "mov", "m4v"].contains(ext)
            }
        }
    }

    private static func savedMediaCountKey(_ canonical: String) -> String { "savedMediaCount.\(canonical)" }
    private static func lastRunCountKey(_ canonical: String) -> String { "lastRunCount.\(canonical)" }

    private static func loadLastRunCount(_ canonical: String) -> Int? {
        let value = UserDefaults.standard.object(forKey: lastRunCountKey(canonical)) as? NSNumber
        return value?.intValue
    }

    private func recordLastRunCount(_ canonical: String) {
        lastRunCounts[canonical] = count
        UserDefaults.standard.set(count, forKey: Self.lastRunCountKey(canonical))
    }

    static func savedMediaCount(for canonical: String) -> SavedMediaCount? {
        guard let data = UserDefaults.standard.data(forKey: savedMediaCountKey(canonical)) else { return nil }
        return try? JSONDecoder().decode(SavedMediaCount.self, from: data)
    }

    static func clearSavedMediaCount(for canonical: String) {
        UserDefaults.standard.removeObject(forKey: savedMediaCountKey(canonical))
    }
    private var storedConcurrentLimit = UserDefaults.standard.object(forKey: "concurrentLimit") as? Int
    var concurrentLimit: Int {
        get {
            let isXFetish: Bool
            if let source = resolvedSource {
                if case .xFetish = source { isXFetish = true }
                else { isXFetish = false }
            } else { isXFetish = sourceKind == "x" }
            return ConcurrentDownloads.configuredLimit(storedConcurrentLimit, isXFetish: isXFetish)
        }
        set {
            let valid = ConcurrentDownloads.configuredLimit(newValue)
            storedConcurrentLimit = valid
            UserDefaults.standard.set(valid, forKey: "concurrentLimit")
        }
    }
    private(set) var sessionLimit = ConcurrentDownloads.defaultLimit
    var xFetishSegments = XFetishRangeDownload.segmentCount(
        UserDefaults.standard.object(forKey: XFetishRangeDownload.defaultsKey) as? Int) {
        didSet {
            let valid = XFetishRangeDownload.segmentCount(xFetishSegments)
            if valid != xFetishSegments { xFetishSegments = valid }
            UserDefaults.standard.set(valid, forKey: XFetishRangeDownload.defaultsKey)
        }
    }
    private(set) var sessionSegments = XFetishRangeDownload.segmentCount(nil)
    /// Sélecteur de source : `u` profil, `r` subreddit, `rg` compte RedGifs,
    /// `saved` éléments sauvegardés du compte connecté,
    /// `x` albums publics d'un profil X-Fetish,
    /// `tw` médias publics d'un compte X,
    /// `tws` signets du compte X connecté,
    /// `tt` médias publics d'un compte TikTok,
    /// `ig` médias publics d'un compte Instagram.
    /// Le cœur ignore la saisie ; pour u/, r/ et rg/, un texte contenant
    /// déjà `/` ou une URL RedGifs garde la priorité.
    var sourceKind: String = {
        let saved = UserDefaults.standard.string(forKey: "sourceKind") ?? "u"
        return SourceKind(rawValue: saved) == nil ? "u" : saved
    }() {
        didSet {
            let valid = SourceKind(rawValue: sourceKind) == nil ? "u" : sourceKind
            if valid != sourceKind { sourceKind = valid; return }
            UserDefaults.standard.set(valid, forKey: "sourceKind")
        }
    }
    /// Source effective : le sélecteur complète les noms nus, le texte explicite gagne sinon.
    var resolvedSource: FeedSource? {
        if sourceKind == "saved" || sourceKind == "ts" || sourceKind == "tws" { return nil }
        if username.lowercased().contains("xmegadrive.com") {
            return try? FeedSource.parse(username)
        }
        // `tw` accepte `@pseudo` et une adresse `x.com/pseudo` collée telle
        // quelle ; le préfixe ne doit pas être ajouté dans ces cas.
        if sourceKind == "tw" {
            let text = username.contains("/") || username.hasPrefix("@") ? username : "tw/\(username)"
            return try? FeedSource.parse(text)
        }
        // `tt` accepte `@pseudo` et une adresse `tiktok.com/@pseudo` collée
        // telle quelle ; `@pseudo` nu sans domaine TikTok reste en mode `tt/`.
        if sourceKind == "tt" {
            let text = username.contains("/") || username.lowercased().contains("tiktok.com")
                ? username : "tt/\(username)"
            return try? FeedSource.parse(text)
        }
        if sourceKind == "rg" {
            let text = username.contains("/") || username.lowercased().contains("redgifs.com")
                ? username : "rg/\(username)"
            return try? FeedSource.parse(text)
        }
        // `ig` accepte une adresse `instagram.com/pseudo` collée telle quelle ;
        // le préfixe ne doit pas être ajouté dans ce cas.
        if sourceKind == "ig" {
            let text = username.contains("/") || username.lowercased().contains("instagram.com")
                ? username : "ig/\(username)"
            return try? FeedSource.parse(text)
        }
        // En mode `r`, une adresse de post collée est une sélection, pas un
        // subreddit nommé `pics` : le texte explicite garde la priorité.
        if sourceKind == "r", username.lowercased().contains("reddit.com/") || username.lowercased().contains("redd.it/") {
            return try? FeedSource.parse(username)
        }
        let text = username.contains("/") ? username : "\(sourceKind)/\(username)"
        return try? FeedSource.parse(text)
    }

    /// Vrai quand la source effective exige une session du service concerné.
    var needsSession: Bool {
        if sourceKind == "saved" { return true }
        if sourceKind == "ts" { return true }
        if sourceKind == "tws" { return true }
        if let source = resolvedSource {
            switch source {
            // Depuis le 13/11/2026, Reddit ne sert plus aucun flux sans
            // session (RSS coupé, `.json` anonyme en HTTP 403).
            case .saved, .user, .subreddit, .redditPosts, .twitterUser, .twitterSaved, .tiktokUser: return true
            // Une vidéo TikTok isolée est une page publique : aucune session
            // n'est exigée pour la lire et télécharger son média.
            default: return false
            }
        }
        // Champ vide/invalide : le sélecteur X conserve son aide de connexion.
        return sourceKind == "tw" || sourceKind == "tt"
    }
    var subSort: String = {
        let saved = UserDefaults.standard.string(forKey: "subSort") ?? "new"
        return FeedSource.subredditSorts.contains(saved) ? saved : "new"
    }() {
        didSet {
            let valid = FeedSource.subredditSorts.contains(subSort) ? subSort : "new"
            if valid != subSort { subSort = valid; return }
            UserDefaults.standard.set(valid, forKey: "subSort")
        }
    }
    /// Médias X-Fetish retenus : images d'album seules (défaut historique),
    /// vidéos seules, ou les deux. `x/nom` reste une seule collection : le
    /// dossier et le dossier kDrive ne changent pas.
    var xFetishMediaKind: XFetishMediaKind = {
        guard let raw = UserDefaults.standard.string(forKey: XFetishMediaKind.defaultsKey),
              let kind = XFetishMediaKind(rawValue: raw) else { return .images }
        return kind
    }() {
        didSet {
            let valid = XFetishMediaKind(rawValue: xFetishMediaKind.rawValue) ?? .images
            if valid != xFetishMediaKind { xFetishMediaKind = valid; return }
            UserDefaults.standard.set(valid.rawValue, forKey: XFetishMediaKind.defaultsKey)
        }
    }
    /// Nombre maximal de posts avec média retenus pour les signets X (`tws`).
    /// `.all` conserve le comportement historique (tout le fil disponible).
    var xBookmarkPostLimit: XBookmarkPostLimit = {
        XBookmarkPostLimit.resolved(UserDefaults.standard.string(forKey: XBookmarkPostLimit.defaultsKey))
    }() {
        didSet {
            UserDefaults.standard.set(xBookmarkPostLimit.rawValue, forKey: XBookmarkPostLimit.defaultsKey)
        }
    }
    var active = 0
    private var failed = 0
    /// Contexte du parcours en cours, pour le journal des échecs : collection
    /// et dossier des médias dont le transfert échoue.
    private var currentCanonical: String?
    private var currentFolder: URL?
    private let network = Network()
    /// Requête Relay d'Instagram lue dans les paquets de la page, gardée le
    /// temps d'une session : la relire à chaque profil coûterait plusieurs
    /// mégaoctets pour une valeur qui ne change pas d'un compte à l'autre.
    private static var instagramRelayCache: (operation: InstagramRelayOperation, date: Date)?
    private static let instagramRelayCacheLifetime: TimeInterval = 3600
    private let previewCache: NSCache<NSURL, NSData> = {
        let cache = NSCache<NSURL, NSData>()
        cache.totalCostLimit = 32 * 1024 * 1024
        cache.countLimit = 100
        return cache
    }()
    private let previewThumbnailCache: NSCache<NSURL, UIImage> = {
        let cache = NSCache<NSURL, UIImage>()
        cache.totalCostLimit = 32 * 1024 * 1024
        cache.countLimit = 100
        return cache
    }()
    private var previewSessionRevision = -1
    private var task: Task<Void, Never>?
    private var reloadTask: Task<Void, Never>?
    private var searchIndexTask: Task<Void, Never>?
    private var reloadRevision = 0
    private var displayedCollectionID: String?
    private var lastLoadedFolderMTime: Date?
    private var pendingSavedDuringReload: [(url: URL, size: Int64, date: Date, searchEntry: String?)] = []
    private var tokenTask: Task<String, Error>?
    private var token: String?
    private var tokenDate = Date.distantPast
    private var pendingRemoteIndex: KDriveRemoteIndex?
    private var activeRemoteIndex: KDriveRemoteIndex?
    private let fm = FileManager.default
    private var root: URL { fm.urls(for: .documentDirectory, in: .userDomainMask)[0] }
    var archivedCollections: [UserCollection] { collections.filter(\.archived) }
    var liveCollections: [UserCollection] { collections.filter { !$0.archived } }
    var activeCollection: UserCollection? { collections.first { $0.id == activeUser } }

    init() {
        loadCachedCollections()
        loadFavorites()
        // Fichiers supprimés du téléphone (envoi kDrive) : le compte de
        // médias de la collection active et la galerie sont relus aussitôt ;
        // une collection devenue vide est retirée.
        filesDeletedObserver = NotificationCenter.default.addObserver(
            forName: .rmpFilesDeletedLocally, object: nil, queue: .main
        ) { [weak self] notification in
            if let collectionID = notification.object as? String {
                self?.removeCollectionIfEmpty(id: collectionID)
            } else {
                self?.reload()
            }
        }
        // Compteurs « nouveautés » du passage précédent : relus une fois pour
        // que les pastilles les affichent dès l'ouverture, sans attendre un
        // premier parcours.
        for collection in collections {
            if let value = Self.loadLastRunCount(collection.id) { lastRunCounts[collection.id] = value }
        }
        if activeUser == nil { activeUser = liveCollections.first?.id ?? collections.first?.id }
        if let current = collections.first(where: { $0.id == activeUser }) { display(current) }
        // Champ de saisie vide au lancement : le placeholder reprend la main,
        // la collection active reste sélectionnée (pastille + type de source).
        username = ""
        reload()
        runStartupMaintenance()
    }

    private func runStartupMaintenance() {
        let rootURL = root
        let cached = collections
        Task.detached(priority: .utility) {
            CollectionFiles.migrateLegacyTikTokVideoFolders(
                root: rootURL,
                into: rootURL.appendingPathComponent("ttv.videos", isDirectory: true)
            )
            Self.cleanupStalePreviewTemps()
            let nonEmptyIDs = Set(cached.filter {
                CollectionFiles.hasMedia(in: rootURL.appendingPathComponent($0.folderName, isDirectory: true))
            }.map(\.id))
            let knownFolders = Set(cached.filter { nonEmptyIDs.contains($0.id) }.map(\.folderName))
            let discovered = Self.scanFreshFolders(root: rootURL, excluding: knownFolders)
            await MainActor.run { [weak self] in
                guard let self else { return }
                let beforeIDs = self.collections.map(\.id)
                self.collections.removeAll { !nonEmptyIDs.contains($0.id) && !CollectionFiles.hasMedia(in: self.root.appendingPathComponent($0.folderName, isDirectory: true)) }
                var seen = Set(self.collections.map(\.id))
                for col in discovered where seen.insert(col.id).inserted {
                    self.collections.append(col)
                }
                self.sortCollections()
                if self.collections.map(\.id) != beforeIDs {
                    self.saveCollections()
                    if let active = self.activeUser, !self.collections.contains(where: { $0.id == active }) {
                        self.activeUser = self.liveCollections.first?.id ?? self.collections.first?.id
                    }
                    if self.activeUser == nil {
                        self.activeUser = self.liveCollections.first?.id ?? self.collections.first?.id
                    }
                    self.reload()
                }
            }
        }
    }

    /// Décision Jev A bug 12 : carnet + ménage. Les aperçus oubliés (quitte au
    /// mauvais moment) sont nettoyés au démarrage : fichiers temporaires de
    /// plus de 24h dans le dossier temporaire.
    nonisolated static func cleanupStalePreviewTemps() {
        let fm = FileManager.default
        let tmp = fm.temporaryDirectory
        guard let entries = try? fm.contentsOfDirectory(at: tmp, includingPropertiesForKeys: [.contentModificationDateKey], options: [.skipsHiddenFiles]) else { return }
        let limit = Date().addingTimeInterval(-24 * 3600)
        for url in entries {
            let ext = url.pathExtension.lowercased()
            guard ["mp4", "mov", "m4v", "jpg", "jpeg", "png", "gif", "webp"].contains(ext) else { continue }
            if let date = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate,
               date < limit {
                try? fm.removeItem(at: url)
            }
        }
    }

    /// Affiche une collection dans le champ : nom nu + sélecteur positionné.
    /// Clé mémorisant les adresses collées d'une sélection X-Fetish (`x.videos`
    /// ou `x.albums`) : sans modèle, le champ ne peut pas être reconstruit
    /// depuis le seul nom de la collection.
    private static func xFetishSelectionKey(_ canonical: String) -> String {
        "xFetishSelection.\(canonical)"
    }

    /// Même besoin pour une sélection de posts Reddit (`r/posts`) : le champ ne
    /// peut pas être reconstruit depuis le seul nom de collection.
    private static func redditSelectionKey(_ canonical: String) -> String {
        "redditSelection.\(canonical)"
    }

    /// Même besoin pour les vidéos TikTok isolées : toutes les collections
    /// s'appellent `ttv/videos`, la dernière adresse collée est donc mémorisée
    /// pour que « Reprendre » relise cette vidéo-là et non une adresse morte.
    static let tikTokVideoSelectionKey = "tikTokVideoSelection.ttv/videos"

    /// Même besoin pour les vidéos XMegaDrive isolées (`xmd/videos`).
    private static func xMegaDriveSelectionKey(_ canonical: String) -> String {
        "xMegaDriveSelection.\(canonical)"
    }

    private func display(_ collection: UserCollection) {
        if collection.isSaved { sourceKind = "saved" }
        else if collection.isTwitter { sourceKind = "tw" }
        else if collection.isTwitterSaved { sourceKind = "tws" }
        else if collection.isTikTokSaved { sourceKind = "ts" }
        else if collection.isTikTok || collection.isTikTokVideo { sourceKind = "tt" }
        else if collection.isInstagram { sourceKind = "ig" }
        else if collection.isXFetish || collection.isXMegaDrive { sourceKind = "x" }
        else if collection.isRedGifs || collection.isRedGifsTag || collection.isRedGifsGif { sourceKind = "rg" }
        else if collection.isSubreddit || collection.isRedditPosts { sourceKind = "r" }
        else { sourceKind = "u" }
        if collection.isXFetish, (collection.name == "videos" || collection.name == "albums") {
            username = UserDefaults.standard.string(forKey: Self.xFetishSelectionKey(collection.id)) ?? ""
        } else if collection.isXMegaDrive {
            username = UserDefaults.standard.string(forKey: Self.xMegaDriveSelectionKey(collection.id)) ?? ""
        } else if collection.isRedditPosts {
            username = UserDefaults.standard.string(forKey: Self.redditSelectionKey(collection.id)) ?? ""
        } else if collection.isTikTokVideo {
            username = ""
        } else if collection.isTikTokSaved {
            tikTokSavedAccount = collection.name
            username = collection.name
        } else if collection.isTwitterSaved {
            twitterSavedAccount = collection.name
            username = collection.name
        } else if collection.isRedGifsTag {
            username = "#\(collection.name)"
        } else if collection.isRedGifsGif {
            username = "redgifs.com/watch/\(collection.name)"
        } else {
            username = collection.name
        }
        // Les filtres sont propres à chaque collection : les recharger ici
        // évite qu'un filtre posé sur une source s'applique silencieusement à
        // la suivante.
        downloadFilter = DownloadFilterStore.load(collection.id)
    }

    private func sortCollections() {
        collections.sort { $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending }
    }

    private func loadCachedCollections() {
        if let data = UserDefaults.standard.data(forKey: "collections"),
           let saved = try? JSONDecoder().decode([UserCollection].self, from: data) {
            collections = saved.map {
                var collection = $0
                collection.archived = false
                return collection
            }
            var seenIDs = Set<String>()
            collections = collections.filter { seenIDs.insert($0.id).inserted }
            sortCollections()
            if collections.count != saved.count || saved.contains(where: \.archived) { saveCollections() }
        }
        if let last = UserDefaults.standard.string(forKey: "lastUsername") {
            // Anciennes versions : pseudo nu sans préfixe ; versions récentes :
            // `u/…`, `r/…`, `rg/…`, `x/…`, `tw/…`, `tws/…` ou URL d'hébergeur.
            if let source = try? FeedSource.parse(last.contains("/") || last.lowercased().contains("redgifs.com") ? last : "u/\(last)") {
                switch source {
                case .user(let name): sourceKind = "u"; username = name
                case .subreddit(let name): sourceKind = "r"; username = name
                case .saved(let name): sourceKind = "saved"; username = name
                case .xFetish(let target): sourceKind = "x"; username = target.model ?? UserDefaults.standard.string(forKey: Self.xFetishSelectionKey(source.id)) ?? ""
                case .redgifsUser(let name): sourceKind = "rg"; username = name
                case .redgifsTag(let tag): sourceKind = "rg"; username = "#\(tag)"
                case .redgifsGif(let id): sourceKind = "rg"; username = "redgifs.com/watch/\(id)"
                case .twitterUser(let name): sourceKind = "tw"; username = name
                case .twitterSaved(let name): sourceKind = "tws"; twitterSavedAccount = name; username = name
                case .tiktokUser(let name): sourceKind = "tt"; username = name
                case .tiktokVideo(let ref): sourceKind = "tt"; username = ref.url.absoluteString
                case .tiktokSaved(let name): sourceKind = "ts"; tikTokSavedAccount = name
                case .instagramUser(let name): sourceKind = "ig"; username = name
                case .redditPosts: sourceKind = "r"; username = UserDefaults.standard.string(forKey: Self.redditSelectionKey(source.id)) ?? ""
                case .xMegaDrive: sourceKind = "x"; username = UserDefaults.standard.string(forKey: Self.xMegaDriveSelectionKey(source.id)) ?? ""
                }
            } else {
                username = last
            }
            let canonical = last.contains("/") ? last : "u/\(last)"
            if collections.contains(where: { $0.id == canonical }) { activeUser = canonical }
        }
    }

    /// Recharge les collections après une restauration depuis le serveur.
    func appliquerDonneesDuServeur() {
        loadCachedCollections()
        reloadIfFolderChanged()
    }

    private func saveCollections() {
        if let data = try? JSONEncoder().encode(collections) {
            UserDefaults.standard.set(data, forKey: "collections")
        }
    }

    nonisolated private static func scanFreshFolders(root: URL, excluding known: Set<String>) -> [UserCollection] {
        let fm = FileManager.default
        let folders = (try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]))?
            .filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true } ?? []
        let fresh = folders.map(\.lastPathComponent).filter { !known.contains($0) && $0 != "Inbox" }.sorted()
        guard !fresh.isEmpty else { return [] }
        var discovered: [UserCollection] = []
        for folder in fresh {
            let folderURL = root.appendingPathComponent(folder, isDirectory: true)
            guard CollectionFiles.hasMedia(in: folderURL) else { continue }
            if folder.hasPrefix("r."), let sub = try? FeedSource.subredditName(String(folder.dropFirst(2))) {
                discovered.append(UserCollection(name: sub, isSubreddit: true))
            } else if folder == "reddit.posts" {
                discovered.append(UserCollection(name: "posts", isRedditPosts: true))
            } else if folder == "xmd.videos" {
                discovered.append(UserCollection(name: "videos", isXMegaDrive: true))
            } else if folder.hasPrefix("redgifs.tag."), let tag = try? RedgifsAPI.tag(String(folder.dropFirst(12))) {
                discovered.append(UserCollection(name: tag, isRedGifsTag: true))
            } else if folder.hasPrefix("redgifs.gif."), let id = RedgifsAPI.gifID(String(folder.dropFirst(12))) {
                discovered.append(UserCollection(name: id, isRedGifsGif: true))
            } else if folder.hasPrefix("redgifs."), let owner = try? RedgifsAPI.username(String(folder.dropFirst(8))) {
                discovered.append(UserCollection(name: owner, isRedGifs: true))
            } else if folder.hasPrefix("saved."), let owner = try? MediaExtractor.username(String(folder.dropFirst(6))) {
                discovered.append(UserCollection(name: owner, isSaved: true))
            } else if folder.hasPrefix("x."), let model = try? XFetishAlbums.modelName(String(folder.dropFirst(2))) {
                discovered.append(UserCollection(name: model, isXFetish: true))
            } else if folder.hasPrefix("tw."), let handle = try? XTwitterAPI.username(String(folder.dropFirst(3))) {
                discovered.append(UserCollection(name: handle, isTwitter: true))
            } else if folder.hasPrefix("tws."), !folder.dropFirst(4).isEmpty {
                discovered.append(UserCollection(name: String(folder.dropFirst(4)), isTwitterSaved: true))
            } else if folder == "ttv.videos" {
                if !discovered.contains(where: { $0.id == "ttv/videos" }) {
                    discovered.append(UserCollection(name: "videos", isTikTokVideo: true))
                }
            } else if folder.hasPrefix("ttv.") {
                continue
            } else if folder.hasPrefix("tk."), let handle = try? TikTokAPI.username(String(folder.dropFirst(3))) {
                discovered.append(UserCollection(name: handle, isTikTok: true))
            } else if folder.hasPrefix("ts."), !folder.dropFirst(3).isEmpty {
                discovered.append(UserCollection(name: String(folder.dropFirst(3)), isTikTokSaved: true))
            } else if folder.hasPrefix("ig."), let handle = try? InstagramAPI.username(String(folder.dropFirst(3))) {
                discovered.append(UserCollection(name: handle, isInstagram: true))
            } else {
                discovered.append(UserCollection(name: folder))
            }
        }
        return discovered
    }

    func selectUser(_ id: String) {
        guard !running else { return }
        guard let collection = collections.first(where: { $0.id == id }) else { return }
        activeUser = collection.id
        display(collection)
        UserDefaults.standard.set(collection.id, forKey: "lastUsername")
        reload()
    }

    /// Mémorise les filtres de la collection active. Appelé par le panneau de
    /// filtres : sans cet enregistrement, un réglage saisi serait perdu à la
    /// fermeture de la feuille.
    func saveActiveFilter() {
        guard let id = activeUser else { return }
        DownloadFilterStore.save(downloadFilter, for: id)
    }

    /// Compteurs « nouveautés » du passage précédent, pour l'affichage.
    func lastRunCount(for id: String) -> Int? { lastRunCounts[id] }

    func download(user id: String, skippingRemoteMedia remoteIndex: KDriveRemoteIndex? = nil) {
        guard !running else { return }
        pendingRemoteIndex = remoteIndex
        if let collection = collections.first(where: { $0.id == id }) {
            display(collection)
            if collection.isTikTokVideo {
                // Collection globale partagée par tous les liens unitaires :
                // le champ ne peut pas être reconstruit depuis son nom, on
                // rétablit la dernière adresse collée.
                username = UserDefaults.standard.string(forKey: Self.tikTokVideoSelectionKey) ?? ""
            }
        } else if let source = try? FeedSource.parse(id) {
            switch source {
            case .user(let name): sourceKind = "u"; username = name
            case .subreddit(let name): sourceKind = "r"; username = name
            case .saved(let name): sourceKind = "saved"; username = name
            case .xFetish(let target): sourceKind = "x"; username = target.model ?? UserDefaults.standard.string(forKey: Self.xFetishSelectionKey(source.id)) ?? ""
            case .redgifsUser(let name): sourceKind = "rg"; username = name
            case .redgifsTag(let tag): sourceKind = "rg"; username = "#\(tag)"
            case .redgifsGif(let id): sourceKind = "rg"; username = "redgifs.com/watch/\(id)"
            case .twitterUser(let name): sourceKind = "tw"; username = name
            case .twitterSaved(let name): sourceKind = "tws"; twitterSavedAccount = name; username = name
            case .tiktokUser(let name): sourceKind = "tt"; username = name
            case .tiktokVideo(let ref): sourceKind = "tt"; username = ref.url.absoluteString
            case .tiktokSaved(let name): sourceKind = "ts"; tikTokSavedAccount = name
            case .instagramUser(let name): sourceKind = "ig"; username = name
            case .redditPosts: sourceKind = "r"; username = UserDefaults.standard.string(forKey: Self.redditSelectionKey(source.id)) ?? ""
            case .xMegaDrive: sourceKind = "x"; username = UserDefaults.standard.string(forKey: Self.xMegaDriveSelectionKey(source.id)) ?? ""
            }
        } else {
            username = id
        }
        // Sélection X-Fetish sans adresses mémorisées : afficher la collection
        // sans lancer un parcours du modèle neutre (`videos`/`albums`).
        if sourceKind == "x", username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            pendingRemoteIndex = nil
            activeUser = id
            UserDefaults.standard.set(id, forKey: "lastUsername")
            reload()
            return
        }
        start()
    }

    private func upsertCollection(_ source: FeedSource) {
        let id = source.id
        if let index = collections.firstIndex(where: { $0.id == id }) {
            collections[index].archived = false
        } else {
            collections.append(UserCollection(source: source))
            sortCollections()
        }
        saveCollections()
    }

    /// Vidéos TikTok isolées : les versions précédentes créaient un dossier
    /// par lien (`ttv.<id>`, collection `ttv/<id>`). Depuis le dossier global
    /// `ttv.videos`, tout est fusionné : fichiers, sidecars `.metadata`, puis
    /// suppression des dossiers vides et de leurs collections héritées. Un
    /// fichier déjà présent sous le même nom (même vidéo relancée) écrase sa
    /// copie identique ; les autres noms sont uniques par clé média du titre.
    static func migrateLegacyTikTokVideoFolders(root: URL, into globalFolder: URL) {
        let result = CollectionFiles.migrateLegacyTikTokVideoFolders(root: root, into: globalFolder)
        for failure in result.failures {
            LogCenter.err(L("Fusion TikTok : \(failure.fileName) non déplacé (\(failure.errorDescription)).",
                            "TikTok merge: \(failure.fileName) not moved (\(failure.errorDescription))."))
        }
        for entry in result.movedByFolder {
            LogCenter.info(L("TikTok : \(entry.moved) fichier(s) du dossier \(entry.folderName) déplacés vers \(globalFolder.lastPathComponent).",
                             "TikTok: \(entry.moved) file(s) from \(entry.folderName) moved to \(globalFolder.lastPathComponent)."))
        }
    }

    func deleteDownloads(for id: String) {
        guard !running, let collection = collections.first(where: { $0.id == id }) else { return }

        let folder = root.appendingPathComponent(collection.folderName, isDirectory: true)
        let rootURL = root
        let isTikTokVideo = collection.isTikTokVideo
        let folderPath = folder.standardizedFileURL.path + "/"
        let favoriteCountBefore = favoriteKeys.count
        favoriteKeys = Set(favoriteKeys.filter { !$0.hasPrefix(folderPath) })
        if favoriteKeys.count != favoriteCountBefore { saveFavorites() }
        Task.detached(priority: .utility) {
            try? FileManager.default.removeItem(at: folder)
            if isTikTokVideo {
                CollectionFiles.removeLegacyTikTokVideoFolders(in: rootURL)
            }
        }
        if isTikTokVideo {
            UserDefaults.standard.removeObject(forKey: Self.tikTokVideoSelectionKey)
        }
        // Purge l'historique : sans ça, ré-ajouter la source après suppression
        // ne re-téléchargerait rien (posts déjà marqués vus).
        UserDefaults.standard.removeObject(forKey: Self.visitedKey(id))
        UserDefaults.standard.removeObject(forKey: Self.cursorKey(id))
        UserDefaults.standard.removeObject(forKey: Self.frontierKey(id))
        Self.clearSavedMediaCount(for: id)
        UserDefaults.standard.removeObject(forKey: "xMediaResume.\(id)")
        UserDefaults.standard.removeObject(forKey: "xBookmarkResume.\(id)")
        UserDefaults.standard.removeObject(forKey: "tikTokResume.\(id)")
        UserDefaults.standard.removeObject(forKey: Self.xFetishVideoResumeKey(id))
        UserDefaults.standard.removeObject(forKey: Self.xFetishSelectionKey(id))
        collections.removeAll { $0.id == id }
        saveCollections()

        guard activeUser == id else { return }
        if let next = liveCollections.first ?? collections.first {
            activeUser = next.id
            display(next)
            UserDefaults.standard.set(next.id, forKey: "lastUsername")
        } else {
            activeUser = nil
            username = ""
            twitterSavedAccount = nil
            UserDefaults.standard.removeObject(forKey: "lastUsername")
        }
        status = ""
        reload()
    }

    /// Après un nettoyage manuel kDrive : retire la collection quand son
    /// dossier ne contient plus aucun média. Un média resté sur place (échec
    /// d'envoi, doublon non supprimé) la conserve et la galerie est relue.
    func removeCollectionIfEmpty(id: String) {
        guard !running, let collection = collections.first(where: { $0.id == id }) else {
            reload()
            return
        }
        let folder = root.appendingPathComponent(collection.folderName, isDirectory: true)
        Task.detached(priority: .userInitiated) {
            let hasMedia = CollectionFiles.hasMedia(in: folder)
            await MainActor.run { [weak self] in
                guard let self else { return }
                if !hasMedia {
                    self.deleteDownloads(for: id)
                } else {
                    self.reload()
                }
            }
        }
    }

    func deleteMedia(_ url: URL) {
        deleteMedia([url])
    }

    /// Suppression d'un lot : un seul rechargement de la galerie à la fin,
    /// et les chemins hors du dossier de la collection active sont ignorés
    /// comme pour la suppression d'un seul média.
    func deleteMedia(_ urls: [URL]) {
        guard !running, let collection = activeCollection else { return }
        let folder = root.appendingPathComponent(collection.folderName, isDirectory: true).standardizedFileURL
        let fileSet = Set(files)
        let removable = urls.filter { url in
            fileSet.contains(url)
                && url.standardizedFileURL.deletingLastPathComponent() == folder
        }
        guard !removable.isEmpty else { return }

        let removedKeys = Set(removable.map { GalleryFavorites.key(for: $0) })
        let favoriteCountBefore = favoriteKeys.count
        favoriteKeys.subtract(removedKeys)
        if favoriteKeys.count != favoriteCountBefore { saveFavorites() }

        loadingFiles = true
        Task { @MainActor [weak self] in
            let failures = await Task.detached(priority: .userInitiated) { () -> Int in
                let fm = FileManager.default
                var failures = 0
                for url in removable {
                    guard (try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])).map({
                        $0.isRegularFile == true && $0.isSymbolicLink != true
                    }) == true else { continue }
                    do {
                        try fm.removeItem(at: url)
                        MediaMetadata.remove(for: url)
                    } catch {
                        failures += 1
                    }
                }
                return failures
            }.value
            guard let self else { return }
            if failures > 0 {
                self.errorMessage = L("\(failures) média(s) n’ont pas pu être supprimés.", "\(failures) media file(s) could not be deleted.")
            }
            self.reload()
        }
    }

    func deleteAllDownloads() {
        guard !running else { return }
        let rootURL = root
        Task.detached(priority: .utility) {
            let fm = FileManager.default
            let folders = (try? fm.contentsOfDirectory(at: rootURL, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]))?
                .filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true && $0.lastPathComponent != "Inbox" } ?? []
            folders.forEach { try? fm.removeItem(at: $0) }
        }
        for collection in collections {
            Self.clearSavedMediaCount(for: collection.id)
            UserDefaults.standard.removeObject(forKey: "xMediaResume.\(collection.id)")
            UserDefaults.standard.removeObject(forKey: "xBookmarkResume.\(collection.id)")
            UserDefaults.standard.removeObject(forKey: "tikTokResume.\(collection.id)")
            UserDefaults.standard.removeObject(forKey: Self.xFetishVideoResumeKey(collection.id))
        }
        UserDefaults.standard.removeObject(forKey: Self.tikTokVideoSelectionKey)
        favoriteKeys.removeAll()
        saveFavorites()
        collections = []
        saveCollections()
        activeUser = nil
        username = ""
        twitterSavedAccount = nil
        UserDefaults.standard.removeObject(forKey: "lastUsername")
        status = ""
        reload()
    }

    func reloadIfFolderChanged() {
        guard !running, let collection = activeCollection else { return }
        let folder = root.appendingPathComponent(collection.folderName, isDirectory: true)
        let currentMTime = (try? folder.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
        if displayedCollectionID == activeUser, let currentMTime, currentMTime == lastLoadedFolderMTime {
            return
        }
        reload()
    }

    func reload() {
        reloadTask?.cancel()
        searchIndexTask?.cancel()
        searchIndexTask = nil
        pendingSavedDuringReload.removeAll()
        reloadRevision += 1
        let revision = reloadRevision
        if displayedCollectionID != activeUser {
            files = []
            totalBytes = 0
            lastLoadedFolderMTime = nil
            displayedCollectionID = activeUser
            searchIndex = [:]
            fileDates = [:]
            fileSizes = [:]
            applyGalleryOrdering()
        }
        guard let collection = activeCollection else {
            files = []; totalBytes = 0; reloadTask = nil
            loadingFiles = false
            applyGalleryOrdering()
            return
        }
        loadingFiles = true
        let folder = root.appendingPathComponent(collection.folderName, isDirectory: true)
        reloadTask = Task { [weak self] in
            let worker = Task.detached(priority: .userInitiated) {
                let snapshot = try CollectionFiles.scan(folder)
                let mtime = (try? folder.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
                return (snapshot, mtime)
            }
            do {
                let (snapshot, mtime) = try await withTaskCancellationHandler {
                    try await worker.value
                } onCancel: {
                    worker.cancel()
                }
                guard !Task.isCancelled, let self, self.reloadRevision == revision else { return }
                self.reloadTask = nil
                self.loadingFiles = false
                self.lastLoadedFolderMTime = mtime
                self.fileDates = snapshot.dates
                self.fileSizes = snapshot.sizes
                var nextFiles = snapshot.files
                var nextBytes = snapshot.totalBytes
                var seen = Set(nextFiles)
                for saved in self.pendingSavedDuringReload.reversed() where seen.insert(saved.url).inserted {
                    nextFiles.insert(saved.url, at: 0)
                    nextBytes += saved.size
                    self.fileSizes[saved.url] = saved.size
                    self.fileDates[saved.url] = saved.date
                    if let entry = saved.searchEntry { self.searchIndex[saved.url] = entry }
                }
                self.pendingSavedDuringReload.removeAll()
                self.files = nextFiles
                self.totalBytes = nextBytes
                self.applyGalleryOrdering()
                // Indexation des sidecars en tâche de fond après affichage immédiat.
                let filesForIndex = nextFiles
                self.searchIndexTask = Task { [weak self] in
                    let indexWorker = Task.detached(priority: .utility) {
                        Downloader.buildSearchIndex(filesForIndex)
                    }
                    let index = await withTaskCancellationHandler {
                        await indexWorker.value
                    } onCancel: {
                        indexWorker.cancel()
                    }
                    guard !Task.isCancelled, let self, self.reloadRevision == revision else { return }
                    for (k, v) in index { self.searchIndex[k] = v }
                    if !self.gallerySearch.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        self.applyGalleryOrdering()
                    }
                }
            } catch is CancellationError {
                return
            } catch {
                LogCenter.err(L("Galerie illisible : \(error.localizedDescription)", "Gallery unreadable: \(error.localizedDescription)"))
                guard let self, self.reloadRevision == revision else { return }
                self.reloadTask = nil
                self.loadingFiles = false
                return
            }
        }
    }

    func stop() {
        guard running else { return }
        if !stopping {
            stopping = true
            status = L("Arrêt en cours…", "Stopping…")
            LogCenter.info(L("Arrêt demandé.", "Stop requested."))
        }
        task?.cancel()
        tokenTask?.cancel()
        tokenTask = nil
    }
    func start() {
        guard !running else { return }
        activeRemoteIndex = pendingRemoteIndex
        pendingRemoteIndex = nil
        sessionLimit = max(1, min(ConcurrentDownloads.maximumLimit, concurrentLimit))
        sessionSegments = XFetishRangeDownload.segmentCount(xFetishSegments)
        errorMessage = nil
        let target = sourceKind == "saved" ? "saved/"
            : sourceKind == "ts" ? "ts/\(tikTokSavedAccount ?? "")"
            : sourceKind == "tws" ? "tws/\(twitterSavedAccount ?? "")"
            : "\(sourceKind)/\(username)"
        let started = Date()
        // Compte suivi visé (Reddit, X ou TikTok) : figé au démarrage, l'utilisateur
        // peut changer de source pendant le parcours sans fausser la date enregistrée.
        let compteSuivi: (plateforme: PlateformeSuivi, pseudo: String)? = {
            guard !username.isEmpty else { return nil }
            if sourceKind == "u" {
                return (.reddit, username.lowercased())
            }
            if sourceKind == "tw" {
                let propre = (try? XTwitterAPI.username(username)) ?? username
                return (.x, propre.lowercased())
            }
            if sourceKind == "tt" {
                let text = username.contains("/") || username.lowercased().contains("tiktok.com")
                    ? username : "tt/\(username)"
                if case .tiktokUser(let name) = try? FeedSource.parse(text) {
                    return (.tiktok, name.lowercased())
                }
            }
            return nil
        }()
        LogCenter.info(L("Démarrage : \(target), \(sessionLimit) transferts simultanés.", "Starting: \(target), \(sessionLimit) simultaneous transfers."))
        // Relance manuelle : on oublie les pauses enregistrées et on retente
        // vraiment le serveur au lieu de bloquer en local.
        network.resetRateLimits()
        running = true; stopping = false; discovered = 0; count = 0; status = ""; failed = 0
        scanIncomplete = false
        transferUnit = nil
        task = Task {
            defer {
                orderingCoalesceTask?.cancel()
                orderingCoalesceTask = nil
                applyGalleryOrdering()
                activeRemoteIndex = nil
                running = false; stopping = false; active = 0; task = nil
            }
            do {
                try await run()
                if let compteSuivi {
                    SuiviStore.noterTelechargement(pseudo: compteSuivi.pseudo, plateforme: compteSuivi.plateforme)
                }
                LogCenter.info(L("Parcours terminé : \(count) téléchargés, \(failed) ignorés en \(Int(Date().timeIntervalSince(started))) s.", "Run finished: \(count) downloaded, \(failed) skipped in \(Int(Date().timeIntervalSince(started))) s."))
            }
            catch {
                tokenTask?.cancel(); tokenTask = nil; token = nil
                if Task.isCancelled || DownloadFailurePolicy.isCancellation(error) {
                    status = L("Arrêté", "Stopped")
                    LogCenter.info(L("Parcours arrêté après \(Int(Date().timeIntervalSince(started))) s : \(count) fichiers conservés pendant cette session.", "Run stopped after \(Int(Date().timeIntervalSince(started))) s: \(count) files kept during this run."))
                } else if case XFetishError.tooManyPages = error {
                    // X-Fetish compte ses pages à part et signale le plafond en
                    // levant. Ce n'est pas une panne : rien n'est perdu et une
                    // relance reprend après la dernière page parcourue. Le
                    // traiter comme une erreur envoyait une alerte rouge pour
                    // un simple « il reste des pages ».
                    scanIncomplete = true
                    status = L("Parcours incomplet — relance pour continuer", "Scan incomplete — relaunch to continue")
                    LogCenter.info(L("Parcours X-Fetish incomplet après \(Int(Date().timeIntervalSince(started))) s : \(count) conservés. Relance pour continuer.", "Incomplete X-Fetish scan after \(Int(Date().timeIntervalSince(started))) s: \(count) kept. Relaunch to continue."))
                } else {
                    status = ""
                    LogCenter.err(L("Parcours interrompu après \(Int(Date().timeIntervalSince(started))) s (\(count) conservés, \(failed) ignorés) : \(error.localizedDescription)", "Run failed after \(Int(Date().timeIntervalSince(started))) s (\(count) kept, \(failed) skipped): \(error.localizedDescription)"))
                    // Count the collection on disk, including earlier runs,
                    // rather than the counter reset at every manual restart.
                    let kept = activeCollection.flatMap {
                        try? CollectionFiles.scan(root.appendingPathComponent($0.folderName, isDirectory: true)).files.count
                    } ?? files.count
                    errorMessage = error.localizedDescription + "\n" + L("\(kept) médias conservés.", "\(kept) media files kept.")
                }
            }
        }
    }

    /// Comptes suivis du compte connecté, extraits de la page privée
    /// `prefs/friends`. Le compte connecté lui-même (détecté via `prefs/feeds`)
    /// est exclu ; si cette détection échoue, la liste brute est conservée.
    func followedUsers() async throws -> [String] {
        LogCenter.net(L("Lecture des comptes suivis…", "Reading followed accounts…"))
        await RedditSession.shared.refresh()
        guard RedditSession.shared.hasSession else { throw FeedError.loginRequired }
        do {
            async let friendsData = network.data(URL(string: "https://old.reddit.com/prefs/friends/")!)
            async let feedsData = network.data(URL(string: "https://old.reddit.com/prefs/feeds/")!)
            let friendsHTML = String(decoding: try await friendsData, as: UTF8.self)
            let own = (try? SavedFeed(preferencesHTML: String(decoding: try await feedsData, as: UTF8.self)))?.username
            try Task.checkCancellation()
            let names = FriendsFeed.parse(friendsHTML)
            LogCenter.info(L("Comptes suivis : \(names.count) trouvés.", "Followed accounts: \(names.count) found."))
            guard let own else { return names }
            return names.filter { $0.caseInsensitiveCompare(own) != .orderedSame }
        } catch NetworkError.refused(let code) where code == 401 || code == 403 {
            throw NetworkError.invalid(L("Reddit refuse l’accès aux comptes suivis (HTTP \(code)). Vérifie la session dans les Réglages, puis relance.", "Reddit denied access to followed accounts (HTTP \(code)). Check your session in Settings, then try again."))
        }
    }

    /// Aperçu en lecture seule des posts d'un profil (listing JSON), sans
    /// aucun téléchargement.
    func previewPosts(username: String) async throws -> [Post] {
        let source = FeedSource.user(try MediaExtractor.username(username))
        let url = source.feedURL()
        do {
            let body = try await network.data(url)
            try Task.checkCancellation()
            return try RedditListing.parse(body)
        } catch NetworkError.refused(let code) where code == 401 || code == 403 {
            throw FeedError.loginRequired
        }
    }

    /// Charge la page Sauvegardés du compte connecté et la liste de ses
    /// dossiers de favoris (`/api/user/collection_list`, signé par la page),
    /// pour le sélecteur avant téléchargement. Une page muette n'est pas une
    /// erreur : le choix « toutes les publications enregistrées » reste
    /// proposé, et le parcours expliquera en journal ce qu'il aura vu.
    func loadTikTokSavedCollections() async {
        guard !tikTokSavedLoading else { return }
        tikTokSavedLoading = true
        tikTokSavedListError = nil
        guard await TikTokSession.shared.hasSession else {
            tikTokSavedLoading = false
            tikTokSavedListError = TikTokError.loginRequired.localizedDescription
            return
        }
        let paginator = TikTokWebPaginator()
        defer { paginator.close() }
        // Voie d\u{00e9}terministe : accueil desktop charg\u{00e9} sur la session, compte
        // connect\u{00e9} r\u{00e9}solu dans la page, puis appels `collection_list` sign\u{00e9}s
        // par le JavaScript de TikTok \u{2014} plus de grattage du DOM.
        if await paginator.start(url: TikTokWebNavigation.loginURL, desktopUserAgent: true) {
            guard let account = await Self.resolveTikTokOwnAccount(paginator) else {
                LogCenter.info(L("TikTok : voie sign\u{00e9}e des dossiers abandonn\u{00e9}e (compte non r\u{00e9}solu) \u{2014} repli.",
                                 "TikTok: signed folder route abandoned (account unresolved) \u{2014} falling back."))
                await openTikTokSavedCollectionsFallback(paginator)
                return
            }
            if (tikTokSavedAccount ?? "").isEmpty { tikTokSavedAccount = account.username }
            var collections: [TikTokSavedCollection] = []
            var seen = Set<String>()
            var cursor = ""
            var pages = 0
            var lastCollectionListBody = ""
            while pages < 20 {
                if Task.isCancelled { break }
                guard let response = await paginator.signedFetch(
                        TikTokAPI.collectionListURL(secUid: account.profile.secUid, cursor: cursor)),
                      response.status == 200, !response.body.isEmpty,
                      response.body.contains("collectionList"),
                      let pageData = response.body.data(using: .utf8),
                      let page = try? TikTokWeb.parseCollectionListPage(pageData) else { break }
                pages += 1
                lastCollectionListBody = response.body
                for folder in page.folders where seen.insert(folder.id).inserted {
                    collections.append(folder)
                }
                guard page.hasMore, let next = page.nextCursor, !next.isEmpty else { break }
                cursor = next
            }
            if !collections.isEmpty {
                LogCenter.info(L("TikTok : \(collections.count) dossier(s) de favoris d\u{00e9}tect\u{00e9}(s).",
                                 "TikTok: \(collections.count) favorites folder(s) detected."))
                tikTokSavedCollections = collections
                tikTokSavedLoading = false
                return
            }
            if !lastCollectionListBody.isEmpty {
                LogCenter.info(L("TikTok : r\u{00e9}ponse collection_list lue mais aucun dossier extrait \u{2014} \(Self.savedResponseDiagnostics(Data(lastCollectionListBody.utf8))).",
                                 "TikTok: collection_list response read but no folder extracted \u{2014} \(Self.savedResponseDiagnostics(Data(lastCollectionListBody.utf8)))."))
            }
            LogCenter.info(L("TikTok : voie directe des dossiers refus\u{00e9}e (r\u{00e9}ponse sans liste) \u{2014} repli sur la page Sauvegard\u{00e9}s.",
                             "TikTok: direct folder route refused (no list in response) \u{2014} falling back to the Saved page."))
        }
        await openTikTokSavedCollectionsFallback(paginator)
    }

    /// Repli de la liste des dossiers : la page Sauvegard\u{e9}s pilote elle-m\u{00ea}me
    /// la pagination du site, et les r\u{00e9}ponses `collection_list` qu'elle
    /// provoque sont captur\u{00e9}es pendant la navigation.
    private func openTikTokSavedCollectionsFallback(_ paginator: TikTokWebPaginator) async {
        guard await Self.openTikTokSavedPage(paginator: paginator) else {
            tikTokSavedLoading = false
            tikTokSavedListError = NetworkError.invalid(L(
                "Page Sauvegard\u{00e9}s TikTok injoignable depuis le menu du profil : consulte le journal (lignes \u{ab} TikTok web : \u{bb}).",
                "TikTok Saved page unreachable from the profile menu: check the log (\u{201c}TikTok web:\u{201d} lines).")).localizedDescription
            LogCenter.info(L(
                "TikTok : ouverture de la page Sauvegard\u{00e9}s \u{00e9}chou\u{00e9}e \u{2014} lien du menu profil introuvable, vois le journal.",
                "TikTok: opening the Saved page failed \u{2014} profile-menu link not found, see the log."))
            return
        }
        if let name = paginator.pageUsername { tikTokSavedAccount = name }
        var collections: [TikTokSavedCollection] = []
        // Jusqu'\u{00e0} quelques r\u{00e9}ponses `collection_list` (pages de 35). Si la
        // page reste muette, l'onglet Favorites/Collections est ouvert par un
        // clic simul\u{00e9} avant une derni\u{00e8}re attente \u{2014} jamais de spinner sans
        // fin : chaque attente est born\u{00e9}e par le paginateur.
        var data = await paginator.nextPage(matching: "/collection_list")
        if data == nil {
            let clicked = await paginator.clickNamed([
                "Favorites", "Collections", "All favorites",
                L("Favoris", "Favorites"), L("Collections", "Collections")])
            if let clicked {
                LogCenter.info(L("TikTok : onglet \u{ab} \(clicked) \u{bb} ouvert pour chercher les collections.", "TikTok: \u{201c}\(clicked)\u{201d} tab opened to look for collections."))
            }
            data = await paginator.nextPage(matching: "/collection_list")
        }
        while data != nil {
            if Task.isCancelled { break }
            guard let page = try? TikTokWeb.parseCollectionListPage(data!) else {
                LogCenter.info(L("TikTok : r\u{e9}ponse collection_list non exploitable \u{2014} \(Self.savedResponseDiagnostics(data!)).",
                                 "TikTok: unusable collection_list response \u{2014} \(Self.savedResponseDiagnostics(data!))."))
                break
            }
            let known = Set(collections.map({ $0.id }))
            collections += page.folders.filter { !known.contains($0.id) }
            if !page.hasMore { break }
            data = await paginator.nextPage(matching: "/collection_list")
        }
        if !collections.isEmpty {
            LogCenter.info(L("TikTok : \(collections.count) dossier(s) de favoris d\u{00e9}tect\u{00e9}(s).", "TikTok: \(collections.count) favorites folder(s) detected."))
        } else {
            LogCenter.info(L("TikTok : aucun dossier de favoris d\u{00e9}tect\u{00e9} sur la page Sauvegard\u{00e9}s.", "TikTok: no favorites folder detected on the Saved page."))
        }
        tikTokSavedCollections = collections
        tikTokSavedLoading = false
    }

    /// Diagnostic d'une r\u{00e9}ponse `collection_list` que le parseur n'a pas
    /// exploit\u{00e9}e : cl\u{00e9}s de l'enveloppe et du premier objet du premier
    /// tableau \u{2014} de quoi nommer la g\u{00e9}n\u{00e9}ration du front qui r\u{00e9}pond, sans
    /// jeter de valeurs priv\u{00e9}es dans le journal.
    private static func savedResponseDiagnostics(_ body: Data) -> String {
        guard let json = try? JSONSerialization.jsonObject(with: body) else {
            return "corps non JSON (\(body.count) octets)"
        }
        var description = ""
        if let dict = json as? [String: Any] {
            description += "cl\u{e9}s enveloppe [\(dict.keys.sorted().joined(separator: ", "))]"
            for (key, value) in dict.sorted(by: { $0.key < $1.key }) {
                if let array = value as? [[String: Any]], let first = array.first {
                    description += " ; tableau \(key) (\(array.count) objets, cl\u{e9}s n\u{0153}ud [\(first.keys.sorted().joined(separator: ", "))])"
                }
            }
        } else if let array = json as? [[String: Any]], let first = array.first {
            description = "tableau nu de \(array.count) objets, cl\u{e9}s [\(first.keys.sorted().joined(separator: ", "))]"
        }
        return description.isEmpty ? "structure JSON non reconnue (\(body.count) octets)" : description
    }

    func previewSavedPosts() async throws -> [Post] {
        LogCenter.info(L("Aperçu des sauvegardés…", "Previewing saved posts…"))
        let feed = try await network.savedFeed()
        try Task.checkCancellation()
        let posts = try await network.savedPosts(feed, after: nil)
        LogCenter.info(L("Aperçu sauvegardés : \(posts.count) posts.", "Saved preview: \(posts.count) posts."))
        return posts
    }

    func previewImageData(_ url: URL) async throws -> Data {
        try Task.checkCancellation()
        let revision = RedditSession.shared.revision
        if previewSessionRevision != revision {
            previewCache.removeAllObjects()
            previewThumbnailCache.removeAllObjects()
            previewSessionRevision = revision
        }
        if let cached = previewCache.object(forKey: url as NSURL) { return cached as Data }
        let data = try await network.data(url)
        try Task.checkCancellation()
        // Do not let a response from an earlier session populate the current cache.
        if RedditSession.shared.revision == revision, data.count <= 4 * 1024 * 1024 {
            previewCache.setObject(data as NSData, forKey: url as NSURL, cost: data.count)
        }
        return data
    }

    /// Vignette pré-décodée hors `@MainActor` (960 px max, décodage immédiat)
    /// pour éviter les micro-saccades de `FollowingView` et `SavedPostsView`.
    func previewThumbnail(_ url: URL) async throws -> UIImage? {
        try Task.checkCancellation()
        let revision = RedditSession.shared.revision
        if previewSessionRevision != revision {
            previewCache.removeAllObjects()
            previewThumbnailCache.removeAllObjects()
            previewSessionRevision = revision
        }
        if let cached = previewThumbnailCache.object(forKey: url as NSURL) { return cached }
        let data = try await previewImageData(url)
        try Task.checkCancellation()
        let decoded = await Task.detached(priority: .utility) { () -> UIImage? in
            guard let source = CGImageSourceCreateWithData(data as CFData, nil),
                  let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceThumbnailMaxPixelSize: 960,
                    kCGImageSourceShouldCacheImmediately: true
                  ] as CFDictionary) else { return nil }
            return UIImage(cgImage: cg)
        }.value
        if let decoded, !Task.isCancelled, RedditSession.shared.revision == revision {
            previewThumbnailCache.setObject(decoded, forKey: url as NSURL,
                                            cost: Int(decoded.size.width * decoded.size.height * 4))
        }
        return decoded
    }

    private var galleryCache: [String: [Media]] = [:]
    private var galleryCacheRevision = -1

    /// Médias d'un carrousel : le RSS n'expose que la couverture, la liste
    /// ordonnée vient du JSON du post (mise en cache par session).
    func previewGalleryMedia(feedID: String, galleryID: String? = nil) async throws -> [Media] {
        let revision = RedditSession.shared.revision
        if revision != galleryCacheRevision { galleryCache.removeAll(); galleryCacheRevision = revision }
        if let cached = galleryCache[feedID] { return cached }
        var media = try await galleryMedia(feedID: feedID)
        // Galerie crosspostée ou lien galerie distinct du post : second essai
        // sur l'identifiant de page galerie exposé par le RSS.
        let postID = feedID.hasPrefix("t3_") ? String(feedID.dropFirst(3)) : feedID
        if media.isEmpty, let galleryID, galleryID != postID {
            media = try await galleryMedia(feedID: galleryID)
        }
        // Do not let a response from an earlier session populate the current cache.
        guard RedditSession.shared.revision == revision else { return media }
        if galleryCache.count >= 50 { galleryCache.removeAll() }
        galleryCache[feedID] = media
        return media
    }

    private func galleryMedia(feedID: String) async throws -> [Media] {
        guard let url = GalleryFeed.commentsJSONURL(feedID: feedID) else { return [] }
        return try GalleryFeed.parse(try await network.data(url))
    }

    /// Résout chaque média en original temporaire, dans l'ordre, avec une
    /// concurrence bornée ; l'échec d'un média ne bloque pas les autres et la
    /// position de chaque résultat reste alignée sur la liste demandée.
    func previewMediaList(_ media: [Media]) async throws -> [URL?] {
        guard !media.isEmpty else { return [] }
        LogCenter.net(L("Aperçu : résolution de \(media.count) médias…", "Preview: resolving \(media.count) media…"))
        var slots = [URL?](repeating: nil, count: media.count)
        var failure: String?
        var next = 0
        try await withThrowingTaskGroup(of: (Int, URL?, String?).self) { group in
            func enqueue(until limit: Int) {
                while next < min(limit, media.count) {
                    let index = next
                    next += 1
                    group.addTask {
                        do { return (index, try await self.resolveAndDownload(media[index]).url, nil) }
                        catch is CancellationError { return (index, nil, nil) }
                        catch { return (index, nil, error.localizedDescription) }
                    }
                }
            }
            enqueue(until: 3)
            for try await (index, url, error) in group {
                if let url { slots[index] = url }
                else if let error { failure = failure ?? error }
                enqueue(until: next + 1)
            }
        }
        if Task.isCancelled {
            for url in slots.compactMap({ $0 }) { try? fm.removeItem(at: url) }
            throw CancellationError()
        }
        // Un échec partiel est toléré : le lecteur ouvre avec les médias obtenus.
        let got = slots.compactMap({ $0 }).count
        LogCenter.net(L("Aperçu résolu : \(got)/\(media.count) prêts.", "Preview resolved: \(got)/\(media.count) ready."))
        if let failure, got == 0 { LogCenter.err(failure) }
        guard got > 0 else {
            throw NetworkError.invalid(failure ?? L("Média indisponible.", "Media unavailable."))
        }
        return slots
    }

    private struct Download: Sendable {
        let media: Media
        let destination: URL
        let postDate: Date?
        let author: String
        let postLink: String?
        let headers: [String: String]?
        var xFetishVideo: XFetishVideos.Video? = nil
        var xMegaDriveVideo: XMegaDriveVideos.Video? = nil
        var xMegaDriveResolved: XMegaDriveVideos.ResolvedVideo? = nil
        /// Miroirs CDN d'un média TikTok : essayés dans l'ordre quand
        /// l'adresse primaire est refusée (HTTP 403).
        var mirrors: [URL] = []
    }

    private func run() async throws {
        let source: FeedSource
        let privateFeed: SavedFeed?
        if sourceKind == "ts" {
            status = L("Ouverture des sauvegardés TikTok du compte connecté…", "Opening the TikTok saved posts of the signed-in account…")
            let account = (tikTokSavedAccount ?? "").isEmpty ? "saved" : tikTokSavedAccount!
            source = .tiktokSaved(account)
            privateFeed = nil
        } else if sourceKind == "tws" {
            status = L("Ouverture des signets du compte X connecté…", "Opening the signed-in X account's bookmarks…")
            guard await XSession.shared.hasSession else { throw XTwitterError.loginRequired }
            let account = await XSession.shared.userID() ?? "account"
            if account == "account" {
                LogCenter.info(L("X signets : cookie twid absent, collection générique utilisée.",
                                 "X bookmarks: twid cookie missing, using the generic collection."))
            }
            twitterSavedAccount = account
            source = .twitterSaved(account)
            privateFeed = nil
        } else if sourceKind == "saved" {
            status = L("Recherche des sauvegardés du compte connecté…", "Finding saved posts for the signed-in account…")
            let feed = try await network.savedFeed()
            try Task.checkCancellation()
            source = .saved(feed.username)
            privateFeed = feed
        } else {
            // `@pseudo` n'est conservé tel quel que pour X (`tw`) : en mode
            // TikTok (`tt`), `@pseudo` doit rester `tt/@pseudo` (jamais basculer vers X).
            let lowerUser = username.lowercased()
            let skipPrefix = username.contains("/")
                || (sourceKind == "tw" && username.hasPrefix("@"))
                || lowerUser.contains("redgifs.com")
                || lowerUser.contains("tiktok.com")
                || lowerUser.contains("instagram.com")
                || lowerUser.contains("x.com/")
                || lowerUser.contains("twitter.com/")
                || lowerUser.contains("x-fetish.tube")
                || lowerUser.contains("xmegadrive.com")
                || lowerUser.contains("reddit.com/")
                || lowerUser.contains("redd.it/")
            let text = skipPrefix ? username : "\(sourceKind)/\(username)"
            source = try FeedSource.parse(text)
            if case .saved(let name) = source {
                status = L("Vérification du compte et du flux privé…", "Checking account and private feed…")
                privateFeed = try await network.savedFeed(username: name)
            } else { privateFeed = nil }
        }
        let canonical = source.id
        if case .tiktokVideo(let video) = source {
            // La collection est partagée par tous les liens unitaires :
            // on retient l'adresse exacte pour le bouton « Reprendre ».
            UserDefaults.standard.set(video.url.absoluteString, forKey: Self.tikTokVideoSelectionKey)
            // Collections héritées `ttv/<id>` (un dossier par lien) : retirées
            // dès que le dossier global a repris le service.
            collections.removeAll { $0.isTikTokVideo && $0.id != canonical }
        }
        UserDefaults.standard.set(canonical, forKey: "lastUsername")
        activeUser = canonical
        upsertCollection(source)
        reload()
        let folder = root.appendingPathComponent(source.folderName, isDirectory: true)
        currentCanonical = canonical
        currentFolder = folder
        defer { currentCanonical = nil; currentFolder = nil }
        if !fm.fileExists(atPath: folder.path) {
            UserDefaults.standard.removeObject(forKey: "xMediaResume.\(canonical)")
            UserDefaults.standard.removeObject(forKey: "xBookmarkResume.\(canonical)")
            UserDefaults.standard.removeObject(forKey: "tikTokResume.\(canonical)")
            UserDefaults.standard.removeObject(forKey: Self.xFetishVideoResumeKey(canonical))
        }
        // Durcissement : dossier absent ou vide (suppression hors app) → l'historique
        // des posts vus est obsolète, on le purge pour que le run re-télécharge tout.
        if (try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]))?.isEmpty ?? true {
            LogCenter.info(L("Dossier absent ou vide : reprise précédente effacée.", "Folder missing or empty: previous checkpoint cleared."))
            UserDefaults.standard.removeObject(forKey: Self.visitedKey(canonical))
            UserDefaults.standard.removeObject(forKey: Self.cursorKey(canonical))
            UserDefaults.standard.removeObject(forKey: Self.frontierKey(canonical))
        }
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        // Plafond d'espace : vérifié avant tout parcours, puis à chaque page par
        // `checkStorageQuota`. Un plafond atteint arrête proprement la session
        // au lieu de remplir l'appareil ; les fichiers terminés sont conservés.
        storageLimitReached = false
        try checkStorageQuota(folder: folder, canonical: canonical)
        if case .xFetish(let target) = source {
            // Les adresses collées sont mémorisées : sans modèle, le champ ne
            // pourrait pas être reconstruit au prochain lancement.
            if !target.videos.isEmpty || !target.albums.isEmpty {
                UserDefaults.standard.set(username, forKey: Self.xFetishSelectionKey(canonical))
            }
            try await runXFetish(target: target, canonical: canonical, folder: folder)
            return
        }
        if case .xMegaDrive(let target) = source {
            UserDefaults.standard.set(username, forKey: Self.xMegaDriveSelectionKey(canonical))
            try await runXMegaDrive(target: target, canonical: canonical, folder: folder)
            return
        }
        // Comptes X : fil `/media` ou signets du compte connecté, reprise au
        // dernier lot terminé, dédoublonnage par noms de fichiers. Le chemin
        // est séparé avant la reprise RSS, dont la migration v2 est sans objet.
        let xFeed: XTimelineFeed?
        switch source {
        case .twitterUser(let handle): xFeed = .profile(username: handle)
        case .twitterSaved(let account): xFeed = .bookmarks(account: account)
        default: xFeed = nil
        }
        if let xFeed {
            var seenMedia = Set<Media>()
            var usedFilenames = Set<String>()
            var preparedCount = 0
            let completed = try await runXTimeline(feed: xFeed, canonical: canonical,
                                                   folder: folder, seenMedia: &seenMedia,
                                                   usedFilenames: &usedFilenames,
                                                   preparedCount: &preparedCount)
            if !completed {
                scanIncomplete = true
                status = xFeed.isBookmarks
                    ? L("Parcours des signets X incomplet : relance pour reprendre après la dernière page terminée.", "X bookmarks scan incomplete: relaunch to resume after the last completed page.")
                    : L("Parcours X incomplet : relance pour reprendre après la dernière page terminée.", "X scan incomplete: relaunch to resume after the last completed page.")
            }
            return
        }
        // Sauvegardés TikTok : publications enregistrées du compte connecté
        // ou d'un dossier de favoris choisi, via la page Sauvegardés signée
        // par le JavaScript de TikTok. Chemin séparé, comme tt/.
        if case .tiktokSaved = source {
            var seenMedia = Set<Media>()
            var usedFilenames = Set<String>()
            var preparedCount = 0
            try await runTikTokSaved(canonical: canonical, folder: folder,
                                     choice: tikTokSavedChoice,
                                     seenMedia: &seenMedia,
                                     usedFilenames: &usedFilenames,
                                     preparedCount: &preparedCount)
            return
        }
        // Vidéo TikTok isolée : une seule page lue, seuls ses propres médias
        // sont préparés, aucun profil n'est parcouru. Chemin séparé, comme
        // les autres sources non RSS.
        if case .tiktokVideo(let ref) = source {
            var seenMedia = Set<Media>()
            var usedFilenames = Set<String>()
            var preparedCount = 0
            try await runTikTokVideo(ref, canonical: canonical, folder: folder,
                                     seenMedia: &seenMedia,
                                     usedFilenames: &usedFilenames,
                                     preparedCount: &preparedCount)
            return
        }
        // Comptes TikTok : publications authentifiées, reprise au dernier lot
        // terminé, dédoublonnage par noms de fichiers. Le chemin est séparé
        // avant la reprise RSS, dont la migration v2 est sans objet ici.
        if case .tiktokUser(let handle) = source {
            var seenMedia = Set<Media>()
            var usedFilenames = Set<String>()
            var preparedCount = 0
            let completed = try await runTikTok(username: handle, canonical: canonical,
                                                folder: folder, seenMedia: &seenMedia,
                                                usedFilenames: &usedFilenames,
                                                preparedCount: &preparedCount)
            if !completed {
                scanIncomplete = true
                status = L("Parcours TikTok incomplet : relance pour reprendre après la dernière page terminée.", "TikTok scan incomplete: relaunch to resume after the last completed page.")
            }
            return
        }
        // Comptes Instagram : publications publiques anonymes, dédoublonnage
        // par clés de médias. Chemin séparé, comme X et TikTok.
        if case .instagramUser(let handle) = source {
            var seenMedia = Set<Media>()
            var usedFilenames = Set<String>()
            var preparedCount = 0
            let completed = try await runInstagram(username: handle, canonical: canonical,
                                                   folder: folder, seenMedia: &seenMedia,
                                                   usedFilenames: &usedFilenames,
                                                   preparedCount: &preparedCount)
            if !completed {
                scanIncomplete = true
                status = L("Parcours Instagram incomplet : relance pour reprendre après la dernière page terminée.", "Instagram scan incomplete: relaunch to resume after the last completed page.")
            }
            return
        }
        // Older versions swallowed media 429s and marked incomplete pages as
        // visited. Re-scan once; existing files are skipped by prepareDownloads.
        let migrationKey = "resumePolicyVersion.\(canonical)"
        if UserDefaults.standard.integer(forKey: migrationKey) < 2 {
            LogCenter.info(L("Migration de reprise : ancien historique effacé pour revérifier les médias.", "Checkpoint migration: old history cleared to recheck media."))
            UserDefaults.standard.removeObject(forKey: Self.visitedKey(canonical))
            UserDefaults.standard.removeObject(forKey: Self.cursorKey(canonical))
            UserDefaults.standard.removeObject(forKey: Self.frontierKey(canonical))
            UserDefaults.standard.set(2, forKey: migrationKey)
        }
        var seenMedia = Set<Media>()
        var usedFilenames = Set<String>()
        var preparedCount = 0
        // Posts Reddit collés : seuls ces posts sont lus, aucun flux parcouru.
        if case .redditPosts(let target) = source {
            UserDefaults.standard.set(username, forKey: Self.redditSelectionKey(canonical))
            try await runRedditSelection(target, canonical: canonical, folder: folder,
                                         seenMedia: &seenMedia, usedFilenames: &usedFilenames,
                                         preparedCount: &preparedCount)
            return
        }
        // Un GIF RedGifs unique ne demande aucun parcours : la route `gif` du
        // chemin existant suffit, et la clé de collection le rend relançable.
        if case .redgifsGif(let gifID) = source {
            let downloads = prepareRedgifsDownloads([gifID], folder: folder,
                seenMedia: &seenMedia, usedFilenames: &usedFilenames, author: canonical)
            if downloads.isEmpty {
                status = L("GIF déjà présent", "GIF already saved")
            } else {
                beginTransferUnit(total: downloads.count)
                try await executeDownloads(downloads, &preparedCount)
                status = count == 0 ? L("GIF déjà présent", "GIF already saved")
                                    : L("\(count) GIF téléchargé", "\(count) GIF downloaded")
            }
            if let index = collections.firstIndex(where: { $0.id == canonical }) {
                collections[index].lastRun = Date()
                saveCollections()
            }
            recordLastRunCount(canonical)
            if failed > 0 {
                let kept = (try? CollectionFiles.scan(folder).files.count) ?? files.count
                errorMessage = L("Média RedGifs inaccessible.\n\(kept) médias conservés.",
                                 "RedGifs media unavailable.\n\(kept) media files kept.")
            }
            return
        }
        // Tags RedGifs : même pagination et même préparation qu'un compte, seule
        // la route de listing change (`/v2/gifs/search`).
        if case .redgifsTag(let tag) = source {
            let completed = try await runRedgifsTag(
                tag: tag, canonical: canonical, folder: folder,
                seenMedia: &seenMedia, usedFilenames: &usedFilenames,
                preparedCount: &preparedCount)
            if let index = collections.firstIndex(where: { $0.id == canonical }) {
                collections[index].lastRun = Date()
                saveCollections()
            }
            recordLastRunCount(canonical)
            if !completed {
                scanIncomplete = true
                status = L("Parcours incomplet — relance pour continuer", "Scan incomplete — relaunch to continue")
            } else if failed == 0 {
                status = count == 0 ? L("Aucun nouveau média accessible", "No new accessible media") : L("\(count) téléchargés", "\(count) downloaded")
            }
            if failed > 0 {
                let kept = (try? CollectionFiles.scan(folder).files.count) ?? files.count
                errorMessage = L("\(failed) médias inaccessibles ou non enregistrés (le plus souvent supprimés par leur hébergeur).\n\(kept) médias conservés.",
                                 "\(failed) media files unavailable or unsaved (most often deleted by their host).\n\(kept) media files kept.")
            }
            return
        }
        // Comptes RedGifs : pagination numérique de l'API search, pas de RSS.
        // La meilleure qualité (HD puis SD) passe par le chemin existant
        // `downloadRedgifs(id:)` ; le listing ne sert qu'à recenser les IDs.
        if case .redgifsUser(let rgName) = source {
            let visited = UserDefaults.standard.stringArray(forKey: Self.visitedKey(canonical)) ?? []
            LogCenter.info(L("Dossier : \(source.folderName), \(visited.count) déjà vus.", "Folder: \(source.folderName), \(visited.count) seen."))
            let completed = try await runRedgifsUser(
                username: rgName, canonical: canonical, folder: folder,
                seenMedia: &seenMedia, usedFilenames: &usedFilenames,
                preparedCount: &preparedCount)
            if let index = collections.firstIndex(where: { $0.id == canonical }) {
                collections[index].lastRun = Date()
                saveCollections()
            }
            recordLastRunCount(canonical)
            if !completed {
                scanIncomplete = true
                status = L("Parcours incomplet — relance pour continuer", "Scan incomplete — relaunch to continue")
            } else if failed == 0 {
                status = count == 0 ? L("Aucun nouveau média accessible", "No new accessible media") : L("\(count) téléchargés", "\(count) downloaded")
            }
            if failed > 0 {
                let kept = (try? CollectionFiles.scan(folder).files.count) ?? files.count
                errorMessage = L("\(failed) médias inaccessibles ou non enregistrés (le plus souvent supprimés par leur hébergeur).\n\(kept) médias conservés.",
                                 "\(failed) media files unavailable or unsaved (most often deleted by their host).\n\(kept) media files kept.")
            }
            return
        }
        // Older gallery failures were committed as empty posts. Revisit those
        // pages once; the existing filenames still prevent duplicate downloads.
        let galleryMigrationKey = "galleryResolutionVersion.\(canonical)"
        if UserDefaults.standard.integer(forKey: galleryMigrationKey) < 1 {
            UserDefaults.standard.removeObject(forKey: Self.visitedKey(canonical))
            UserDefaults.standard.removeObject(forKey: Self.cursorKey(canonical))
            UserDefaults.standard.removeObject(forKey: Self.frontierKey(canonical))
            UserDefaults.standard.set(1, forKey: galleryMigrationKey)
        }
        let checkpoint = FeedCheckpoint(
            cursor: UserDefaults.standard.string(forKey: Self.cursorKey(canonical)),
            frontier: UserDefaults.standard.string(forKey: Self.frontierKey(canonical)),
            visited: UserDefaults.standard.stringArray(forKey: Self.visitedKey(canonical)) ?? []
        )
        LogCenter.info(L("Dossier : \(source.folderName), \(checkpoint.visited.count) déjà vus, curseur \(checkpoint.cursor ?? "début"), frontière \(checkpoint.frontier ?? "aucune").", "Folder: \(source.folderName), \(checkpoint.visited.count) seen, cursor \(checkpoint.cursor ?? "start"), frontier \(checkpoint.frontier ?? "none")."))
        var pageNumber = 0
        var remoteCaughtUpIdlePages = 0
        let completed = try await FeedTraversal.run(checkpoint: checkpoint,
            validCursor: { Self.validPageCursor($0, privateFeed: privateFeed) },
            fetch: { after in
                self.status = L("Recherche…", "Searching…")
                pageNumber += 1
                let shownAfter = after.map { String($0.suffix(8)) } ?? "début"
                LogCenter.net(L("Page \(pageNumber) demandée après \(shownAfter)…", "Page \(pageNumber) requested after \(shownAfter)…"))
                let posts: [Post]
                do {
                    posts = try await self.fetchPosts(source: source, privateFeed: privateFeed, after: after)
                } catch {
                    if !(error is CancellationError) {
                        LogCenter.err(L("Page \(pageNumber) interrompue après \(shownAfter) : \(error.localizedDescription). Reprise conservée au dernier point validé.", "Page \(pageNumber) failed after \(shownAfter): \(error.localizedDescription). Checkpoint kept at the last completed page."))
                    }
                    throw error
                }
                LogCenter.net(L("Page \(pageNumber) reçue : \(posts.count) posts.", "Page \(pageNumber) received: \(posts.count) posts."))
                return posts
            }, process: { posts in
                LogCenter.info(L("Page \(pageNumber) : préparation de \(posts.count) posts…", "Page \(pageNumber): preparing \(posts.count) posts…"))
                // Plafond d'espace vérifié à chaque page : `prepareDownloads`
                // n'écrit rien, mais la page suivante ne doit pas démarrer si
                // la précédente a rempli le quota.
                try self.checkStorageQuota(folder: folder, canonical: canonical)
                // Miroir full-res pour les posts image Reddit : la source
                // `preview.redd.it` du listing JSON (avec ses paramètres de
                // taille d'origine) est tentée si `i.redd.it` répond 404.
                var redditMirrors: [String: [URL]] = [:]
                for post in posts {
                    let media = MediaExtractor.extract(post.html)
                    guard media.count == 1, case .direct(let url) = media[0],
                          url.host?.lowercased() == "i.redd.it",
                          let preview = MediaExtractor.previewImage(post.html) else { continue }
                    redditMirrors[post.id] = [preview]
                }
                let (downloads, pageSkipped) = try await self.prepareDownloadsWithStats(posts, folder: folder,
                    seenMedia: &seenMedia, usedFilenames: &usedFilenames, author: canonical,
                    mediaMirrors: redditMirrors)
                if self.activeRemoteIndex != nil {
                    if !downloads.isEmpty {
                        remoteCaughtUpIdlePages = 0
                    } else if pageSkipped > 0 {
                        remoteCaughtUpIdlePages += 1
                    }
                }
                LogCenter.info(L("Page \(pageNumber) : \(downloads.count) nouveaux médias à prendre.", "Page \(pageNumber): \(downloads.count) new media to fetch."))
                try await self.executeDownloads(downloads, &preparedCount)
                LogCenter.info(L("Page \(pageNumber) terminée : total préparé \(preparedCount).", "Page \(pageNumber) done: total prepared \(preparedCount)."))
            }, persist: { state in
                Self.persistResumeState(canonical: canonical, cursor: state.cursor, visited: state.visited)
                Self.persistFrontier(canonical, state.frontier)
                LogCenter.info(L("Point de reprise : curseur \(state.cursor.map { String($0.suffix(8)) } ?? "fin"), frontière \(state.frontier.map { String($0.suffix(8)) } ?? "aucune"), \(state.visited.count) vus.", "Checkpoint: cursor \(state.cursor.map { String($0.suffix(8)) } ?? "end"), frontier \(state.frontier.map { String($0.suffix(8)) } ?? "none"), \(state.visited.count) seen."))
            }, trace: { LogCenter.info($0) },
               shouldStopAfterPage: { self.activeRemoteIndex != nil && remoteCaughtUpIdlePages >= 2 })
        LogCenter.info(L("Parcours des pages : \(pageNumber) lues, \(completed ? "complet" : "limite atteinte"), \(preparedCount) médias préparés.", "Page scan: \(pageNumber) read, \(completed ? "complete" : "limit reached"), \(preparedCount) media prepared."))
        if completed, sourceKind == "saved", let index = collections.firstIndex(where: { $0.id == canonical }), collections[index].isSaved {
            let snapshot = try SavedMediaCount(folder: folder)
            if let data = try? JSONEncoder().encode(snapshot) {
                UserDefaults.standard.set(data, forKey: Self.savedMediaCountKey(canonical))
            }
        }
        if let index = collections.firstIndex(where: { $0.id == canonical }) {
            collections[index].lastRun = Date()
            saveCollections()
        }
        recordLastRunCount(canonical)
        if !completed {
            scanIncomplete = true
            status = L("Parcours incomplet — relance pour continuer", "Scan incomplete — relaunch to continue")
        } else if failed == 0 {
            status = count == 0 ? L("Aucun nouveau média accessible", "No new accessible media") : L("\(count) téléchargés", "\(count) downloaded")
        }
        if failed > 0 {
            status = ""
            let kept = (try? CollectionFiles.scan(folder).files.count) ?? files.count
            errorMessage = L("\(failed) médias inaccessibles ou non enregistrés (le plus souvent supprimés par leur hébergeur).\n\(kept) médias conservés.",
                             "\(failed) media files unavailable or unsaved (most often deleted by their host).\n\(kept) media files kept.")
        }
    }

    /// X-Fetish has no RSS cursor. Rescan every public page on each run so new
    /// media in an older album or a new video is found; stable `xf-…` / `xfv-…`
    /// keys skip the files already on disk.
    /// An unfinished video scan resumes its next batch before returning to the head.
    private func runXFetish(target: XFetishAlbums.Target, canonical: String, folder: URL) async throws {
        // Adresses collées : seuls ces albums et vidéos sont téléchargés, sans
        // parcourir le catalogue. Ce sont les adresses qui décident, pas le
        // sélecteur Images / Vidéos.
        if !target.videos.isEmpty || !target.albums.isEmpty {
            try await runXFetishSelected(target: target, canonical: canonical, folder: folder)
            if let index = collections.firstIndex(where: { $0.id == canonical }) {
                collections[index].lastRun = Date()
                saveCollections()
            }
            return
        }
        guard let model = target.model else { throw FeedError.invalidXFetishProfile }
        var seenMedia = Set<Media>()
        var usedFilenames = Set<String>()
        var preparedCount = 0
        // A single scan feeds both keys: switching the selector must not make
        // already-saved files look new, and vice versa.
        var savedIDs = Set(try CollectionFiles.scan(folder).files.compactMap {
            FilenamePolicy.xFetishMediaID(inFileName: $0.lastPathComponent)
        })
        if let remote = activeRemoteIndex {
            savedIDs.formUnion(remote.xFetishMediaIDs)
        }

        if xFetishMediaKind.includesImages {
            try await runXFetishAlbums(model: model, canonical: canonical, folder: folder,
                                       savedImageIDs: Set(savedIDs.filter { $0.hasPrefix("xf-") }),
                                       seenMedia: &seenMedia, usedFilenames: &usedFilenames,
                                       preparedCount: &preparedCount)
        }
        if xFetishMediaKind.includesVideos {
            try await runXFetishVideos(model: model, canonical: canonical, folder: folder,
                                       savedVideoIDs: Set(savedIDs.filter { $0.hasPrefix("xfv-") }),
                                       seenMedia: &seenMedia, usedFilenames: &usedFilenames,
                                       preparedCount: &preparedCount)
        }

        recordLastRunCount(canonical)
        if let index = collections.firstIndex(where: { $0.id == canonical }) {
            collections[index].lastRun = Date()
            saveCollections()
        }
        LogCenter.info(L("X-Fetish : \(preparedCount) médias préparés.", "X-Fetish: \(preparedCount) media prepared."))
        if failed > 0 {
            status = ""
            let kept = (try? CollectionFiles.scan(folder).files.count) ?? files.count
            switch xFetishMediaKind {
            case .images:
                errorMessage = L("\(failed) images inaccessibles ou non enregistrées.\n\(kept) médias conservés.",
                                 "\(failed) images unavailable or unsaved.\n\(kept) media files kept.")
            case .videos:
                errorMessage = L("\(failed) vidéos inaccessibles ou non enregistrées.\n\(kept) médias conservés.",
                                 "\(failed) videos unavailable or unsaved.\n\(kept) media files kept.")
            case .both:
                errorMessage = L("\(failed) médias inaccessibles ou non enregistrés.\n\(kept) médias conservés.",
                                 "\(failed) media unavailable or unsaved.\n\(kept) media files kept.")
            }
            return
        }
        switch xFetishMediaKind {
        case .images:
            status = count == 0 ? L("Aucune nouvelle image accessible", "No new accessible images")
                                : L("\(count) images téléchargées", "\(count) images downloaded")
        case .videos:
            status = count == 0 ? L("Aucune nouvelle vidéo accessible", "No new accessible videos")
                                : L("\(count) vidéos téléchargées", "\(count) videos downloaded")
        case .both:
            status = count == 0 ? L("Aucun nouveau média accessible", "No new accessible media")
                                : L("\(count) médias téléchargés", "\(count) media downloaded")
        }
    }

    /// Téléchargement d'un album déjà connu (catalogue ou adresse collée) :
    /// galerie + fragments Show More, puis mise en file des originaux.
    private func downloadXFetishAlbum(_ album: XFetishAlbums.Album, canonical: String, folder: URL,
                                      savedImageIDs: Set<String>,
                                      seenMedia: inout Set<Media>, usedFilenames: inout Set<String>,
                                      preparedCount: inout Int) async throws {
        let galleryData = try await network.data(album.url)
        let gallery = try XFetishAlbums.parseGallery(galleryData, album: album)
        var images = gallery.images
        var imageIDs = Set(images.map(\.id))

        if gallery.extraPages > 0 {
            for extraPage in 1...gallery.extraPages {
                try Task.checkCancellation()
                let fragment = try await network.data(XFetishAlbums.extraImagesURL(album: album, page: extraPage))
                guard let extraImages = try XFetishAlbums.parseExtraImages(fragment, albumID: album.id,
                                                                           hasEarlierImages: !images.isEmpty) else {
                    LogCenter.info(L("X-Fetish : album \(album.id), page supplémentaire vide, fin de la galerie.",
                                     "X-Fetish: album \(album.id), empty extra page, end of gallery."))
                    break
                }
                for image in extraImages where imageIDs.insert(image.id).inserted {
                    images.append(image)
                }
            }
        }
        LogCenter.info(L("X-Fetish : album \(album.id), \(images.count) images.", "X-Fetish: album \(album.id), \(images.count) images."))

        var mediaOverrides: [String: [Media]] = [:]
        var mediaHeaders: [String: [String: String]] = [:]
        let newImages = images.filter { !savedImageIDs.contains("xf-\(album.id)-\($0.id)") }
        let posts = newImages.map { image -> Post in
            let id = "xf-\(album.id)-\(image.id)"
            let media = Media.direct(image.url)
            mediaOverrides[id] = [media]
            // Anti-hotlink : le stockage exige le Referer de l'album.
            mediaHeaders[id] = XFetishAPI.headers(referer: album.url)
            return Post(id: id, title: album.title, html: "", link: album.url.absoluteString)
        }
        let downloads = try await prepareDownloads(posts, folder: folder,
            seenMedia: &seenMedia, usedFilenames: &usedFilenames,
            author: canonical, mediaOverrides: mediaOverrides, mediaHeaders: mediaHeaders)
        beginTransferUnit(total: downloads.count)
        try await executeDownloads(downloads, &preparedCount)
    }

    /// Adresses uniques collées dans le champ : seuls ces albums et vidéos sont
    /// téléchargés, sans lire le catalogue du modèle. Les clés stables
    /// (`xf-…` / `xfv-…`) évitent tout retéléchargement à la relance.
    private func runXFetishSelected(target: XFetishAlbums.Target, canonical: String, folder: URL) async throws {
        var seenMedia = Set<Media>()
        var usedFilenames = Set<String>()
        var preparedCount = 0
        var savedIDs = Set(try CollectionFiles.scan(folder).files.compactMap {
            FilenamePolicy.xFetishMediaID(inFileName: $0.lastPathComponent)
        })
        if let remote = activeRemoteIndex {
            savedIDs.formUnion(remote.xFetishMediaIDs)
        }
        let savedImageIDs = Set(savedIDs.filter { $0.hasPrefix("xf-") })
        let savedVideoIDs = Set(savedIDs.filter { $0.hasPrefix("xfv-") })
        var seenAlbums = Set<String>()
        var seenVideos = Set<String>()

        for album in target.albums {
            try Task.checkCancellation()
            guard seenAlbums.insert(album.id).inserted else { continue }
            status = L("Album : \(album.title)", "Album: \(album.title)")
            try await downloadXFetishAlbum(album, canonical: canonical, folder: folder,
                                           savedImageIDs: savedImageIDs,
                                           seenMedia: &seenMedia, usedFilenames: &usedFilenames,
                                           preparedCount: &preparedCount)
        }

        // La route signée `get_file` n'est résolue qu'au moment du transfert
        // (voir `save`), jamais mise en file : aucun `v-acctoken` ne vieillit.
        var mediaOverrides: [String: [Media]] = [:]
        var videos: [String: XFetishVideos.Video] = [:]
        var posts: [Post] = []
        for video in target.videos {
            try Task.checkCancellation()
            guard seenVideos.insert(video.id).inserted else { continue }
            guard !savedVideoIDs.contains("xfv-\(video.id)") else { continue }
            let id = "xfv-\(video.id)"
            videos[id] = video
            mediaOverrides[id] = [.direct(video.url)]
            posts.append(Post(id: id, title: video.title, html: "", link: video.url.absoluteString))
        }
        let downloads = try await prepareDownloads(posts, folder: folder,
            seenMedia: &seenMedia, usedFilenames: &usedFilenames,
            author: canonical, mediaOverrides: mediaOverrides, xFetishVideos: videos)
        beginTransferUnit(total: downloads.count)
        try await executeDownloads(downloads, &preparedCount)
        recordLastRunCount(canonical)
        LogCenter.info(L("X-Fetish sélection : \(preparedCount) médias préparés.", "X-Fetish selection: \(preparedCount) media prepared."))
        if failed > 0 {
            status = ""
            let kept = (try? CollectionFiles.scan(folder).files.count) ?? files.count
            errorMessage = L("\(failed) médias inaccessibles ou non enregistrés.\n\(kept) médias conservés.",
                             "\(failed) media unavailable or unsaved.\n\(kept) media files kept.")
            return
        }
        status = count == 0 ? L("Aucun nouveau média accessible", "No new accessible media")
                            : L("\(count) médias téléchargés", "\(count) media downloaded")
    }

    /// Vidéos XMegaDrive collées (`/videos/<slug>/`) : chaque page est lue pour
    /// sélectionner la variante MP4 de meilleure qualité disponible, puis
    /// téléchargée avec dédoublonnage par `xmd-<video_id>`.
    private func runXMegaDrive(target: XMegaDriveVideos.Target, canonical: String, folder: URL) async throws {
        var seenMedia = Set<Media>()
        var usedFilenames = Set<String>()
        var preparedCount = 0
        let savedIDs = Set(try CollectionFiles.scan(folder).files.compactMap {
            FilenamePolicy.xMegaDriveMediaID(inFileName: $0.lastPathComponent)
        })
        var mediaOverrides: [String: [Media]] = [:]
        var resolvedMap: [String: (video: XMegaDriveVideos.Video, resolved: XMegaDriveVideos.ResolvedVideo)] = [:]
        var posts: [Post] = []
        var seenIDs = Set<String>()

        for video in target.videos {
            try Task.checkCancellation()
            status = L("Lecture de la vidéo XMegaDrive…", "Reading XMegaDrive video…")
            let headers = XMegaDriveAPI.headers(referer: video.url, accept: "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8")
            let pageData: Data
            do {
                pageData = try await network.data(video.url, headers: headers)
            } catch {
                if case NetworkError.refused(let code) = error, code == 404 || code == 410 {
                    LogCenter.info(L("Vidéo XMegaDrive introuvable, ignorée : \(video.slug).", "XMegaDrive video not found, skipped: \(video.slug)."))
                    failed += 1
                    continue
                }
                throw error
            }
            let resolved: XMegaDriveVideos.ResolvedVideo
            do {
                resolved = try XMegaDriveVideos.parsePlayer(pageData, fallback: video)
            } catch {
                LogCenter.err(L("Page XMegaDrive illisible : \(video.slug).", "Unreadable XMegaDrive page: \(video.slug)."))
                failed += 1
                continue
            }
            let id = "xmd-\(resolved.videoID.lowercased())"
            guard seenIDs.insert(id).inserted else { continue }
            guard !savedIDs.contains(id) else {
                LogCenter.info(L("Vidéo XMegaDrive déjà présente : \(id).", "XMegaDrive video already saved: \(id)."))
                continue
            }
            LogCenter.info(L("XMegaDrive : qualité \(resolved.bestLabel) retenue pour \(resolved.title).",
                             "XMegaDrive: selected \(resolved.bestLabel) quality for \(resolved.title)."))
            resolvedMap[id] = (video: video, resolved: resolved)
            mediaOverrides[id] = [.direct(video.url)]
            posts.append(Post(id: id, title: resolved.title, html: "", link: video.url.absoluteString))
        }

        let downloads = try await prepareDownloads(posts, folder: folder,
            seenMedia: &seenMedia, usedFilenames: &usedFilenames,
            author: canonical, mediaOverrides: mediaOverrides, xMegaDriveVideos: resolvedMap)
        beginTransferUnit(total: downloads.count)
        try await executeDownloads(downloads, &preparedCount)
        if let index = collections.firstIndex(where: { $0.id == canonical }) {
            collections[index].lastRun = Date()
            saveCollections()
        }
        recordLastRunCount(canonical)
        LogCenter.info(L("XMegaDrive : \(preparedCount) médias préparés.", "XMegaDrive: \(preparedCount) media prepared."))
        if failed > 0 {
            status = ""
            let kept = (try? CollectionFiles.scan(folder).files.count) ?? files.count
            errorMessage = L("\(failed) vidéos inaccessibles ou non enregistrées.\n\(kept) médias conservés.",
                             "\(failed) videos unavailable or unsaved.\n\(kept) media files kept.")
            return
        }
        status = count == 0 ? L("Aucun nouveau média accessible", "No new accessible media")
                            : L("\(count) médias téléchargés", "\(count) media downloaded")
    }

    private func runXFetishAlbums(model: String, canonical: String, folder: URL,
                                  savedImageIDs: Set<String>,
                                  seenMedia: inout Set<Media>, usedFilenames: inout Set<String>,
                                  preparedCount: inout Int) async throws {
        var page = 1
        var scannedPages = Set<Int>()
        var scannedAlbums = Set<String>()

        while true {
            try Task.checkCancellation()
            try checkStorageQuota(folder: folder, canonical: canonical)
            guard scannedPages.insert(page).inserted, scannedPages.count <= 500 else {
                throw XFetishError.tooManyPages
            }
            status = L("Recherche des albums X-Fetish…", "Finding X-Fetish albums…")
            let listingData = try await network.data(XFetishAlbums.listingURL(model: model, page: page))
            let listing = try XFetishAlbums.parseListing(listingData, model: model, page: page)
            LogCenter.info(L("X-Fetish : page \(page), \(listing.albums.count) albums.", "X-Fetish: page \(page), \(listing.albums.count) albums."))

            for album in listing.albums {
                try Task.checkCancellation()
                guard scannedAlbums.insert(album.id).inserted else { continue }
                status = L("Album \(scannedAlbums.count) : \(album.title)", "Album \(scannedAlbums.count): \(album.title)")
                try await downloadXFetishAlbum(album, canonical: canonical, folder: folder,
                                               savedImageIDs: savedImageIDs,
                                               seenMedia: &seenMedia, usedFilenames: &usedFilenames,
                                               preparedCount: &preparedCount)
            }

            guard let next = listing.nextPage else { break }
            guard next > page else { throw XFetishError.invalidListing }
            page = next
        }

        LogCenter.info(L("X-Fetish albums : \(scannedPages.count) pages, \(scannedAlbums.count) albums, \(preparedCount) images préparées.", "X-Fetish albums: \(scannedPages.count) pages, \(scannedAlbums.count) albums, \(preparedCount) images prepared."))
    }

    /// The signed `get_file` route only lives inside the player script of the
    /// video page and expires quickly, so each not-yet-saved video page is read
    /// again on every run. Saved `xfv-…` keys skip both the page and the file.
    private func runXFetishVideos(model: String, canonical: String, folder: URL,
                                  savedVideoIDs: Set<String>,
                                  seenMedia: inout Set<Media>, usedFilenames: inout Set<String>,
                                  preparedCount: inout Int) async throws {
        let resumeKey = Self.xFetishVideoResumeKey(canonical)
        let firstPage = max(1, UserDefaults.standard.integer(forKey: resumeKey))
        var scannedPages = 0
        var scannedVideos = 0
        let completed = try await XFetishVideos.run(page: firstPage, fetch: { page in
            try self.checkStorageQuota(folder: folder, canonical: canonical)
            scannedPages += 1
            status = L("Recherche des vidéos X-Fetish… page \(page)", "Finding X-Fetish videos… page \(page)")
            let listingData = try await network.data(XFetishVideos.listingURL(model: model, page: page))
            let listing = try XFetishVideos.parseListing(listingData, model: model, page: page)
            LogCenter.info(L("X-Fetish vidéos : page \(page), \(listing.videos.count) vidéos.", "X-Fetish videos: page \(page), \(listing.videos.count) videos."))
            return listing
        }, process: { listed in
            scannedVideos = listed.count
            let pending = listed.filter { !savedVideoIDs.contains("xfv-\($0.id)") }
            // La liste ne garde que les pages publiques, jamais les URL signées.
            // Chaque worker résout sa vidéo dès qu'un transfert se libère : aucun
            // `v-acctoken` ne vieillit dans une file ou derrière un lot lent.
            var mediaOverrides: [String: [Media]] = [:]
            var videos: [String: XFetishVideos.Video] = [:]
            let posts = pending.map { video -> Post in
                let id = "xfv-\(video.id)"
                videos[id] = video
                mediaOverrides[id] = [.direct(video.url)]
                return Post(id: id, title: video.title, html: "", link: video.url.absoluteString)
            }
            let downloads = try await prepareDownloads(posts, folder: folder,
                seenMedia: &seenMedia, usedFilenames: &usedFilenames,
                author: canonical, mediaOverrides: mediaOverrides, xFetishVideos: videos)
            beginTransferUnit(total: downloads.count)
            try await executeDownloads(downloads, &preparedCount)
        }, persist: { next in
            if let next { UserDefaults.standard.set(next, forKey: resumeKey) }
            else { UserDefaults.standard.removeObject(forKey: resumeKey) }
        })
        LogCenter.info(L("X-Fetish vidéos : \(scannedPages) pages, \(scannedVideos) vidéos, \(preparedCount) médias préparés.", "X-Fetish videos: \(scannedPages) pages, \(scannedVideos) videos, \(preparedCount) media prepared."))
        if !completed { throw XFetishError.tooManyPages }
    }

    /// Les deux timelines X partagent le même pipeline de transfert : seul le
    /// point d'entrée GraphQL et le libellé changent.
    private enum XTimelineFeed {
        case profile(username: String)
        case bookmarks(account: String)

        var isBookmarks: Bool {
            if case .bookmarks = self { return true }
            return false
        }
    }

    /// Parcours du fil `/media` d'un compte X ou des signets du compte connecté.
    ///
    /// Le curseur est conservé uniquement pendant un parcours incomplet.
    /// Après la fin, le parcours suivant revient aux publications récentes.
    /// Les clés `xm-…` / `xmv-…` évitent de retélécharger les fichiers présents.
    private func runXTimeline(feed: XTimelineFeed, canonical: String, folder: URL,
                              seenMedia: inout Set<Media>, usedFilenames: inout Set<String>,
                              preparedCount: inout Int) async throws -> Bool {
        guard await XSession.shared.hasSession else { throw XTwitterError.loginRequired }
        let isBookmarks = feed.isBookmarks
        let postLimit = isBookmarks ? xBookmarkPostLimit.maximumPosts : nil
        let identity: String
        let resumeKey: String
        switch feed {
        case .profile(let username):
            status = L("Résolution du compte X…", "Resolving X account…")
            identity = try await fetchXUserID(username: username)
            resumeKey = "xMediaResume.\(canonical)"
            LogCenter.info(L("X : compte \(username) résolu.", "X: account \(username) resolved."))
        case .bookmarks(let account):
            // L'identifiant vient du cookie `twid` : aucun compte à résoudre,
            // les signets sont scopés par la session elle-même.
            status = L("Lecture des signets X…", "Reading X bookmarks…")
            identity = account
            resumeKey = "xBookmarkResume.\(canonical)"
        }

        // Clés déjà sur disque : une clé média suffit, sans dépendre du titre
        // ni du post qui l'a publié.
        var savedIDs = Set(try CollectionFiles.scan(folder).files.compactMap {
            FilenamePolicy.xMediaID(inFileName: $0.lastPathComponent)
        })
        if let remote = activeRemoteIndex {
            savedIDs.formUnion(remote.xMediaIDs)
        }
        let stored = UserDefaults.standard.dictionary(forKey: resumeKey) as? [String: String]
        // Les anciens points de reprise du fil média utilisent `userID` : le
        // lire encore évite de relire un profil déjà archivé après mise à jour.
        let storedIdentity = stored?["identity"] ?? stored?["userID"]
        let resumeCursor = (postLimit == nil && storedIdentity == identity) ? stored?["cursor"] : nil
        var scanned = Set<String>()
        var scannedPages = 0
        var xAPIAcceptedThisRun = false
        // Pipeline continu : les médias préparés rejoignent un canal que
        // `sessionLimit` consommateurs vident sans arrêt. Plus de lots
        // discrets : une vidéo lente n'immobilise plus les suivantes, la
        // pagination continue pendant les transferts, et un créneau libéré
        // est immédiatement repris par le média suivant.
        let channel = ConcurrentChannel<(Download, Int)>()
        let limit = max(1, sessionLimit)
        // La barre couvre tout le parcours : le total croît à chaque média
        // repéré, X n'annonce aucun total global.
        transferUnit = TransferUnit()
        var pipelineError: Error?
        var preparedHere = 0
        var nextPageIndex = 0
        var activePageIndex = -1
        var pageOrder: [Int] = []
        var pageRemaining: [Int: Int] = [:]
        var pageCheckpoints: [Int: String?] = [:]
        func flushCheckpoints() {
            while let head = pageOrder.first, pageRemaining[head, default: 0] == 0 {
                pageOrder.removeFirst()
                pageRemaining.removeValue(forKey: head)
                guard let storedCursor = pageCheckpoints.removeValue(forKey: head) else { continue }
                if let cursor = storedCursor {
                    UserDefaults.standard.set(["identity": identity, "cursor": cursor], forKey: resumeKey)
                } else {
                    UserDefaults.standard.removeObject(forKey: resumeKey)
                }
            }
        }
        var workers: [Task<Void, Never>] = []
        // Les consommateurs tournent sur l'acteur principal pour la tenue de
        // l'état, mais chaque transfert réseau s'exécute hors acteur : la
        // concurrence réelle reste celle des Réglages. Une erreur fatale
        // (429, session révoquée) ferme le canal et arrête le parcours ; une
        // simple annulation fait sortir le consommateur sans erreur.
        for _ in 0..<limit {
            workers.append(Task { @MainActor [channel, self] in
                while let (item, pageIndex) = await channel.next() {
                    do {
                        try await self.saveIgnoringInaccessible(item)
                        self.recordTransferredItem()
                        pageRemaining[pageIndex, default: 0] -= 1
                        flushCheckpoints()
                    } catch {
                        if DownloadFailurePolicy.isCancellation(error) { return }
                        if pipelineError == nil { pipelineError = error }
                        channel.finish()
                        return
                    }
                }
            })
        }
        // Une tâche non structurée n’hérite pas de l’annulation : arrêter le
        // parcours doit arrêter les transferts encore en vol.
        defer {
            channel.finish()
            for worker in workers { worker.cancel() }
        }
        let completed = try await XMediaTraversal.run(
            cursor: resumeCursor,
            maximumPages: 100,
            maximumPosts: postLimit,
            // Les signets contiennent des posts texte seul : deux pages sans
            // média nouveau ne prouvent pas que les plus anciens sont archivés.
            stopAfterIdlePages: !isBookmarks,
            fetch: { cursor in
            // Une erreur fatale survenue chez un consommateur arrête aussi la
            // pagination : inutile de lire des pages que personne ne videra.
            if let pipelineError { throw pipelineError }
            try self.checkStorageQuota(folder: folder, canonical: canonical)
            activePageIndex = nextPageIndex
            nextPageIndex += 1
            pageOrder.append(activePageIndex)
            scannedPages += 1
            let page: XMediaPage
            switch feed {
            case .profile:
                self.status = L("Recherche des médias X… page \(scannedPages)", "Searching X media… page \(scannedPages)")
                let data = try await self.fetchXMediaPage(userID: identity, cursor: cursor)
                page = try XTwitterMedia.parseMediaPage(data)
                LogCenter.info(L("X : page \(scannedPages), \(page.posts.count) posts avec média.", "X: page \(scannedPages), \(page.posts.count) posts with media."))
            case .bookmarks:
                self.status = L("Recherche dans les signets X… page \(scannedPages)", "Searching X bookmarks… page \(scannedPages)")
                page = try await self.fetchXBookmarksPage(cursor: cursor)
                LogCenter.info(L("X signets : page \(scannedPages), \(page.posts.count) posts avec média.", "X bookmarks: page \(scannedPages), \(page.posts.count) posts with media."))
                // Même preuve que la résolution d'un profil pour `tw` : une
                // page lue confirme que la session X est acceptée par l'API.
                if !xAPIAcceptedThisRun {
                    xAPIAcceptedThisRun = true
                    XSession.shared.recordAPIAcceptance(true)
                }
            }
            return page
        }, process: { pagePosts -> Bool in
            var fresh: [XPost] = []
            for post in pagePosts where scanned.insert(post.id).inserted {
                // Un média déjà enregistré ne vaut pas une seconde page à relire
                // pour lui : le post entier est écarté si tous ses médias sont là.
                let missing = post.media.filter { !savedIDs.contains($0.storageKey) }
                guard !missing.isEmpty else { continue }
                fresh.append(XPost(id: post.id, text: post.text, publishedAt: post.publishedAt, media: missing))
            }
            // Rien de nouveau sur cette page : le parcours la comptera comme
            // « rattrapé ». Un média en échec reste `missing`, donc sa page est
            // toujours considérée comme nouvelle et se voit retenter.
            guard !fresh.isEmpty else { return false }

            var mediaOverrides: [String: [Media]] = [:]
            var posts: [Post] = []
            for post in fresh {
                for media in post.media {
                    // L'identifiant du média entre dans le nom de fichier :
                    // c'est lui que `FilenamePolicy.xMediaID` relit au
                    // lancement suivant pour ne pas retélécharger. Un
                    // identifiant de post ne conviendrait pas, un même média
                    // pouvant apparaître dans plusieurs posts. `storageKey`
                    // est la forme canonique, écrite à côté de sa lecture.
                    let id = media.storageKey
                    mediaOverrides[id] = [.direct(media.url)]
                    posts.append(Post(id: id, title: post.text, html: "",
                                      publishedAt: post.publishedAt,
                                      link: "https://x.com/i/status/\(post.id)"))
                }
            }
            let downloads = try await prepareDownloads(posts, folder: folder,
                seenMedia: &seenMedia, usedFilenames: &usedFilenames,
                author: canonical, mediaOverrides: mediaOverrides, mediaHeaders: [:])
            guard !downloads.isEmpty else { return false }
            discovered += downloads.count
            preparedHere += downloads.count
            // Le total de la barre suit le parcours : chaque page repérée
            // l'étend, les transferts terminés remplissent la fraction.
            if transferUnit?.total != discovered {
                transferUnit?.total = discovered
            }
            pageRemaining[activePageIndex] = downloads.count
            for item in downloads { channel.send((item, activePageIndex)) }
            return true
        }, persist: { cursor in
            // Un parcours borné part toujours des signets récents sans écraser
            // une reprise `Tous` en cours.
            guard postLimit == nil else { return }
            pageCheckpoints[activePageIndex] = cursor
            flushCheckpoints()
        })
        // Fin du parcours : ferme le canal et attend que les transferts en
        // cours se terminent. Une erreur fatale (429, session révoquée)
        // l'emporte sur une annulation de parcours.
        channel.finish()
        for worker in workers { await worker.value }
        if let pipelineError { throw pipelineError }
        try Task.checkCancellation()
        flushCheckpoints()
        preparedCount += preparedHere
        guard completed else { return false }
        if postLimit == nil { UserDefaults.standard.removeObject(forKey: resumeKey) }

        if let index = collections.firstIndex(where: { $0.id == canonical }) {
            collections[index].lastRun = Date()
            saveCollections()
        }
        recordLastRunCount(canonical)
        LogCenter.info(isBookmarks
            ? L("X signets : \(scannedPages) pages, \(preparedCount) médias préparés.", "X bookmarks: \(scannedPages) pages, \(preparedCount) media prepared.")
            : L("X : \(scannedPages) pages, \(preparedCount) médias préparés.", "X: \(scannedPages) pages, \(preparedCount) media prepared."))
        if failed > 0 {
            status = ""
            let kept = (try? CollectionFiles.scan(folder).files.count) ?? files.count
            errorMessage = isBookmarks
                ? L("\(failed) médias des signets X inaccessibles ou non enregistrés.\n\(kept) médias conservés.",
                    "\(failed) X bookmark media unavailable or unsaved.\n\(kept) media files kept.")
                : L("\(failed) médias X inaccessibles ou non enregistrés.\n\(kept) médias conservés.",
                    "\(failed) X media unavailable or unsaved.\n\(kept) media files kept.")
            return true
        }
        status = isBookmarks
            ? (count == 0 ? L("Aucun nouveau média dans les signets X", "No new media in X bookmarks")
                          : L("\(count) médias des signets X téléchargés", "\(count) X bookmark media downloaded"))
            : (count == 0 ? L("Aucun nouveau média X accessible", "No new accessible X media")
                          : L("\(count) médias X téléchargés", "\(count) X media downloaded"))
        return true
    }

    /// Résout `@pseudo` en identifiant numérique, la seule forme acceptée par
    /// la route `/media`. Le succès vaut aussi preuve que l'API accepte la
    /// session, d'où l'enregistrement ci-dessous.
    private func fetchXUserID(username: String) async throws -> String {
        let data = try await fetchX(XTwitterAPI.userByScreenName(username: username))
        let userID = try XTwitterMedia.parseUser(data)
        await XSession.shared.recordAPIAcceptance(true)
        return userID
    }

    private func fetchXMediaPage(userID: String, cursor: String?) async throws -> Data {
        try await fetchX(XTwitterAPI.userMedia(userID: userID, cursor: cursor))
    }

    /// Page des signets. Le `queryId` change quand X met à jour son front :
    /// après un 404 (ou une réponse illisible qui trahit un identifiant
    /// périmé), l'ancien identifiant connu est essayé une fois.
    private func fetchXBookmarksPage(cursor: String?) async throws -> XMediaPage {
        func load(legacy: Bool) async throws -> XMediaPage {
            let data = try await fetchX(XTwitterAPI.bookmarks(cursor: cursor, legacy: legacy))
            return try XTwitterMedia.parseBookmarkPage(data)
        }
        do {
            return try await load(legacy: false)
        } catch XTwitterError.unavailableAPI {
            LogCenter.info(L("X signets : route Bookmarks introuvable, essai de l'ancien identifiant.",
                             "X bookmarks: Bookmarks route missing, trying the previous query ID."))
        } catch XTwitterError.invalidBookmarks {
            LogCenter.info(L("X signets : réponse illisible, essai de l'ancien identifiant.",
                             "X bookmarks: unreadable response, trying the previous query ID."))
        } catch NetworkError.refused(let code) where code == 400 {
            LogCenter.info(L("X signets : route Bookmarks refusée (HTTP 400), essai de l'ancien identifiant.",
                             "X bookmarks: Bookmarks route refused (HTTP 400), trying the previous query ID."))
        }
        return try await load(legacy: true)
    }

    /// Un appel GraphQL authentifié.
    private func fetchX(_ url: URL) async throws -> Data {
        // `csrfToken` lit les cookies à chaque appel : X renouvelle `ct0` en
        // cours de session et un jeton périmé se manifeste par un HTTP 403.
        // `refresh()` n'est pas appelé ici, l'observateur du cookie store tient
        // déjà `hasSession` à jour et le rappeler ici déclencherait une mise à
        // jour d'interface par requête.
        guard let csrf = await XSession.shared.csrfToken() else { throw XTwitterError.loginRequired }
        do {
            return try await network.data(url, bearer: XTwitterAPI.bearer,
                                         headers: XTwitterAPI.headers(csrf: csrf))
        } catch NetworkError.refused(let code) where code == 401 || code == 403 {
            // Une session expirée se voit ici. L'utilisateur est invité à se
            // reconnecter plutôt que de boucler sur un refus identique. Le
            // cache CSRF est invalidé : le jeton servi était peut-être périmé.
            await XSession.shared.invalidateCSRF()
            await XSession.shared.refresh()
            if code == 401 { await XSession.shared.recordAPIAcceptance(false) }
            guard await XSession.shared.hasSession else { throw XTwitterError.loginRequired }
            throw XTwitterError.deniedAccess
        } catch NetworkError.refused(let code) where code == 404 {
            throw XTwitterError.unavailableAPI
        }
    }

    /// Rapatriement d'un média par la page TikTok, branché par `runTikTok`
    /// pendant le parcours : le CDN refuse le direct (403) mais accepte la
    /// requête du vrai client navigateur. `nil` hors parcours TikTok.
    private var tikTokWebFetch: ((URL) async -> Data?)?

    /// Dernier repli CDN : téléchargement conduit par la pile réseau d'une
    /// WebView (WKDownload), quand URLSession ET le fetch de page sont refusés.
    private var tikTokWebDownload: ((URL) async -> Data?)?

    /// Refus consécutifs (HTTP 403) du CDN TikTok après toute la chaîne de
    /// repli : quatre médias refusés d'affilée signifient que la session qui a
    /// obtenu les URL n'est plus acceptée — aucun des suivants ne passera,
    /// alors le lot est interrompu au lieu de tirer 200 requêtes vouées au 403.
    private var tikTokCDNRefusals = 0

    /// Seuil d'interruption d'un lot TikTok sur refus CDN consécutifs.
    private static let tikTokCDNRefusalLimit = 4

    /// Vidéo TikTok isolée (adresse collée) : la page de la publication est
    /// lue, seuls ses médias sont préparés, aucun profil n'est parcouru.
    ///
    /// Le lien court est suivi par la redirection URLSession : la page
    /// canonique livre le post et son auteur. La préparation, le dédoublonnage
    /// par clé média et le transfert (miroirs CDN compris) sont ceux de
    /// `runTikTok`, restreints à une seule publication.
    private func runTikTokVideo(_ ref: TikTokAPI.TikTokVideoRef, canonical: String,
                                folder: URL, seenMedia: inout Set<Media>,
                                usedFilenames: inout Set<String>,
                                preparedCount: inout Int) async throws {
        status = L("Résolution de la vidéo TikTok…", "Resolving TikTok video…")
        // Fusion des dossiers hérités (`ttv.<id>` d'avant le dossier global)
        // avant la lecture : les fichiers déjà là jouent leur rôle de
        // dédoublonnage dans le dossier partagé.
        Self.migrateLegacyTikTokVideoFolders(root: root, into: folder)
        // Clés déjà sur disque : une clé média suffit, comme dans le parcours
        // `tt/` — la même vidéo relancée ne retélécharge rien.
        let savedIDs = Set(try CollectionFiles.scan(folder).files.compactMap {
            FilenamePolicy.tikTokMediaID(inFileName: $0.lastPathComponent)
        })
        try Task.checkCancellation()
        // Résolution en cascade (`TikTokVideoResolution`, MediaCore testé) :
        // URLSession directe avec l'UA desktop, puis WebView cachée branchée
        // sur la session TikTok (présentée desktop, puis à l'UA iPhone). TikTok
        // tient parfois à chaque client un squelette sans JSON d'hydratation
        // (vérification silencieuse, variante mobile de la page) : la WebView
        // fait ce que fait la page elle-même — charger, exécuter, servir son
        // propre JSON. L'UA qui a obtenu la page sert aussi au transfert des
        // médias : les URL CDN n'acceptent que l'UA qui les a obtenues.
        let cascade = TikTokVideoResolution.cascade(directUserAgent: TikTokAPI.desktopUserAgent,
                                                    mobileUserAgent: TikTokAPI.userAgent)
        var pageAgent = TikTokVideoResolution.mediaUserAgent(for: cascade[0])
        let detail: TikTokWeb.TikTokVideoDetail
        do {
            let headers = TikTokAPI.headers(referer: ref.url, browserAgent: pageAgent)
            detail = try TikTokWeb.parseVideoPage(try await network.data(ref.url, headers: headers))
        } catch {
            LogCenter.info(L("TikTok : page vidéo illisible en direct, relecture dans la WebView cachée.",
                             "TikTok: video page unreadable directly, re-reading it in the hidden WebView."))
            var fallbackError = error
            var resolved: TikTokWeb.TikTokVideoDetail?
            for attempt in cascade.dropFirst() where resolved == nil {
                guard let data = await TikTokVideoPageReader().read(ref.url, desktopUserAgent: attempt.desktop) else {
                    LogCenter.info(L(attempt.desktop ? "TikTok : WebView desktop sans JSON d'hydratation, essai suivant."
                                                     : "TikTok : WebView mobile sans JSON d'hydratation, essai suivant.",
                                     attempt.desktop ? "TikTok: desktop WebView without hydration JSON, trying next."
                                                     : "TikTok: mobile WebView without hydration JSON, trying next."))
                    continue
                }
                do {
                    resolved = try TikTokWeb.parseVideoDetail(String(decoding: data, as: UTF8.self))
                    pageAgent = TikTokVideoResolution.mediaUserAgent(for: attempt)
                } catch {
                    // Un échec de parsing reste la meilleure erreur disponible
                    // (vidéo supprimée, fil tronqué) : le reporter de préférence
                    // à celui, plus générique, de la tentative directe.
                    fallbackError = error
                    LogCenter.info(L("TikTok : JSON d'hydratation de la WebView illisible, essai suivant.",
                                     "TikTok: hydration JSON from the WebView unreadable, trying next."))
                }
            }
            guard let fallback = resolved else { throw fallbackError }
            detail = fallback
        }
        await TikTokSession.shared.recordAPIAcceptance(true)
        LogCenter.info(L("TikTok : vidéo \(detail.id) résolue.", "TikTok: video \(detail.id) resolved."))

        // Dossier global partagé par tous les liens unitaires : le compte de
        // l'auteur passe au début du titre du média, sans lui le fichier
        // serait impossible à rattacher à un compte sur le Drive.
        let mediaTitle = [detail.author ?? "", detail.text].filter { !$0.isEmpty }.joined(separator: " - ")
        let postPage = TikTokAPI.postPageURL(author: detail.author, postID: detail.id)
        var posts: [Post] = []
        var mediaOverrides: [String: [Media]] = [:]
        var mediaHeadersByMedia: [String: [String: String]] = [:]
        var mediaMirrorsByMedia: [String: [URL]] = [:]
        var mediaExtensions: [String: String] = [:]
        for media in detail.media where !savedIDs.contains(media.storageKey) {
            let id = media.storageKey
            mediaOverrides[id] = [.direct(media.url)]
            // Anti-hotlink : `Referer` sur la page de la publication, UA du
            // client qui a obtenu l'URL (`pageAgent`) — la même règle que
            // `runTikTok`.
            mediaHeadersByMedia[id] = postPage.map { TikTokAPI.mediaHeaders(referer: $0, browserAgent: pageAgent) }
                ?? TikTokAPI.mediaHeaders(browserAgent: pageAgent)
            mediaMirrorsByMedia[id] = media.mirrors
            if media.kind == .video { mediaExtensions[id] = "mp4" }
            posts.append(Post(id: id, title: mediaTitle, html: "",
                              publishedAt: detail.publishedAt,
                              link: postPage?.absoluteString))
        }
        let downloads = try await prepareDownloads(posts, folder: folder,
            seenMedia: &seenMedia, usedFilenames: &usedFilenames,
            // Métadonnées (sidecar et tags binaires) : le vrai pseudo du compte
            // plutôt que la clé de collection partagée `ttv/videos`.
            author: detail.author.flatMap { $0.isEmpty ? nil : $0 } ?? canonical,
            mediaOverrides: mediaOverrides,
            mediaHeaders: mediaHeadersByMedia, mediaMirrors: mediaMirrorsByMedia,
            mediaExtensions: mediaExtensions)
        beginTransferUnit(total: downloads.count)
        try await executeDownloads(downloads, &preparedCount)

        if let index = collections.firstIndex(where: { $0.id == canonical }) {
            collections[index].lastRun = Date()
            saveCollections()
        }
        recordLastRunCount(canonical)
        LogCenter.info(L("TikTok : vidéo lue, \(preparedCount) média préparé.",
                         "TikTok: video read, \(preparedCount) media prepared."))
        if failed > 0 {
            status = ""
            let kept = (try? CollectionFiles.scan(folder).files.count) ?? files.count
            errorMessage = L("La vidéo TikTok n'a pas pu être transférée.\n\(kept) médias conservés.",
                             "The TikTok video could not be transferred.\n\(kept) media files kept.")
            return
        }
        status = count == 0 ? L("Vidéo déjà présente", "Video already saved")
                            : L("\(count) média(s) TikTok téléchargé(s)", "\(count) TikTok media downloaded")
    }

    /// Parcours des publications d'un compte TikTok.
    ///
    /// Le curseur est conservé uniquement pendant un parcours incomplet.
    /// Après la fin, le parcours suivant revient aux publications récentes.
    /// Les clés `tkm-…` / `tkv-…` évitent de retélécharger les fichiers présents.
    private func runTikTok(username: String, canonical: String, folder: URL,
                           seenMedia: inout Set<Media>, usedFilenames: inout Set<String>,
                           preparedCount: inout Int) async throws -> Bool {
        guard await TikTokSession.shared.hasSession else { throw TikTokError.loginRequired }
        status = L("Résolution du compte TikTok…", "Resolving TikTok account…")
        let profileURL = TikTokAPI.profileURL(username: username)
        let headers = TikTokAPI.headers(referer: profileURL)
        let profile = try TikTokWeb.parseProfile(try await network.data(profileURL, headers: headers))
        await TikTokSession.shared.recordAPIAcceptance(true)
        LogCenter.info(L("TikTok : compte \(username) résolu.", "TikTok: account \(username) resolved."))

        // Clés déjà sur disque : une clé média suffit, sans dépendre du titre
        // ni du post qui l'a publié.
        var savedIDs = Set(try CollectionFiles.scan(folder).files.compactMap {
            FilenamePolicy.tikTokMediaID(inFileName: $0.lastPathComponent)
        })
        if let remote = activeRemoteIndex {
            savedIDs.formUnion(remote.tikTokMediaIDs)
        }
        // Le curseur paginé appartient désormais au JavaScript de TikTok dans
        // la WebView cachée : la reprise par curseur stocké n'a plus de prise
        // dessus, et le dédoublonnage par clé média évite tout retéléchargement.
        UserDefaults.standard.removeObject(forKey: "tikTokResume.\(canonical)")
        var scanned = Set<String>()
        var scannedPages = 0
        var idle = 0
        var caughtUp = false
        var desktopFailed = false
        var desktopCursor = 0
        var webUnavailable = false
        var qualityTally: [String: Int] = [:]
        var paginator: TikTokWebPaginator?
        defer {
            paginator?.close()
            tikTokWebFetch = nil
            tikTokWebDownload = nil
        }

        // Première page gratuite : le HTML du profil embarque les publications
        // les plus récentes. Elles partent d'abord, même si la pagination web
        // refusait ensuite la suite.
        var embedded = profile.posts

        for _ in 0..<100 {
            try Task.checkCancellation()
            try checkStorageQuota(folder: folder, canonical: canonical)
            let page: TikTokMediaPage
            let pageMediaHeaders: [String: String]
            if !embedded.isEmpty {
                page = TikTokMediaPage(posts: embedded, nextCursor: nil, hasMore: true)
                embedded = []
                pageMediaHeaders = TikTokAPI.mediaHeaders()
            } else if !desktopFailed {
                // Tentative desktop : URLSession avec un contexte Chrome
                // Windows minimal, sans msToken périmé. Si TikTok refuse
                // (signature X-Bogus exigée), bascule définitive vers la
                // WebView qui laisse le JavaScript de TikTok signer.
                scannedPages += 1
                status = L("Recherche des médias TikTok… page \(scannedPages)", "Searching TikTok media… page \(scannedPages)")
                do {
                    let desktopURL = TikTokAPI.desktopItemListURL(secUid: profile.secUid, cursor: desktopCursor)
                    let desktopHeaders = TikTokAPI.headers(referer: TikTokAPI.profileURL(username: username),
                                                           browserAgent: TikTokAPI.desktopUserAgent)
                    page = try TikTokWeb.parseItemList(try await network.data(desktopURL, headers: desktopHeaders))
                    desktopCursor = Int(page.nextCursor ?? "") ?? (desktopCursor + page.posts.count)
                    pageMediaHeaders = TikTokAPI.mediaHeaders(browserAgent: TikTokAPI.desktopUserAgent)
                } catch {
                    desktopFailed = true
                    LogCenter.info(L("TikTok : pagination desktop refusée (\(error.localizedDescription)), bascule vers la WebView.",
                                     "TikTok: desktop pagination refused (\(error.localizedDescription)), falling back to the web view."))
                    continue
                }
            } else {
                if paginator == nil, !webUnavailable {
                    let web = TikTokWebPaginator()
                    if await web.start(username: username) {
                        paginator = web
                        // Les médias des pages web se téléchargent depuis la
                        // page si le direct est refusé.
                        tikTokWebFetch = { url in await web.fetchMedia(url) }
                        tikTokWebDownload = { url in await web.browserDownload(url) }
                    } else {
                        webUnavailable = true
                    }
                }
                guard let paginator else {
                    // Ni desktop ni WebView : seule la première page est lue.
                    if scannedPages == 1 {
                        LogCenter.info(L("TikTok : pagination web indisponible, seule la première page du profil a été lue.",
                                         "TikTok: web pagination unavailable, only the profile's first page was read."))
                    }
                    caughtUp = true
                    break
                }
                scannedPages += 1
                status = L("Recherche des médias TikTok… page \(scannedPages)", "Searching TikTok media… page \(scannedPages)")
                guard let data = await paginator.nextPage() else {
                    // La page ne charge plus rien : fin du fil atteinte, sauf
                    // si TikTok a refusé chaque liste paginée par un corps
                    // vide — là, c'est une vérification qu'il exige.
                    if paginator.sawOnlyEmptyItemLists {
                        throw TikTokError.verificationRequired
                    }
                    if scannedPages == 1 {
                        LogCenter.info(L("TikTok : pagination web indisponible, seule la première page du profil a été lue.",
                                         "TikTok: web pagination unavailable, only the profile's first page was read."))
                    }
                    caughtUp = true
                    break
                }
                page = try TikTokWeb.parseItemList(data)
                // Les URL de cette page ont été servies à la WebView : le CDN
                // n'accepte que l'UA exact du client qui les a obtenues.
                pageMediaHeaders = TikTokAPI.mediaHeaders(browserAgent: paginator.pageUserAgent)
                LogCenter.info(L("TikTok : page \(scannedPages), \(page.posts.count) posts avec média.", "TikTok: page \(scannedPages), \(page.posts.count) posts with media."))
            }
            var fresh: [TikTokPost] = []
            for post in page.posts where scanned.insert(post.id).inserted {
                // Un média déjà enregistré ne vaut pas une seconde page à
                // relire pour lui : le post entier est écarté si tous ses
                // médias sont là.
                let missing = post.media.filter { !savedIDs.contains($0.storageKey) }
                guard !missing.isEmpty else { continue }
                fresh.append(TikTokPost(id: post.id, text: post.text, publishedAt: post.publishedAt, media: missing))
            }
            // Rien de nouveau sur cette page : elle compte comme « rattrapée ».
            // Un média en échec reste `missing`, donc sa page est toujours
            // considérée comme nouvelle et se voit retenter.
            if fresh.isEmpty {
                idle += 1
            } else {
                var mediaOverrides: [String: [Media]] = [:]
                var mediaHeadersByMedia: [String: [String: String]] = [:]
                var mediaMirrorsByMedia: [String: [URL]] = [:]
                var mediaExtensions: [String: String] = [:]
                var posts: [Post] = []
                for post in fresh {
                    for media in post.media {
                        // L'identifiant du média entre dans le nom de fichier :
                        // c'est lui que `FilenamePolicy.tikTokMediaID` relit au
                        // lancement suivant pour ne pas retélécharger.
                        // `storageKey` est la forme canonique, écrite à côté de
                        // sa lecture.
                        let id = media.storageKey
                        if let quality = media.quality { qualityTally[quality, default: 0] += 1 }
                        mediaOverrides[id] = [.direct(media.url)]
                        // Anti-hotlink : `yt-dlp` pose `Referer` sur l'adresse
                        // de la publication (`/@auteur/video/<id>`), pas sur la
                        // racine du site, et l'UA doit être celui du client qui
                        // a obtenu l'URL.
                        // `pageUserAgent` n'existe qu'une fois la WebView
                        // chargée : les pages lues par la voie desktop n'en
                        // ont pas, et retombent sur l'UA mobile par défaut.
                        let pageAgent = paginator?.pageUserAgent
                        mediaHeadersByMedia[id] = pageAgent.map {
                            TikTokAPI.mediaHeaders(
                                referer: TikTokAPI.postPageURL(author: username, postID: post.id),
                                browserAgent: $0)
                        } ?? pageMediaHeaders
                        mediaMirrorsByMedia[id] = media.mirrors
                        if media.kind == .video { mediaExtensions[id] = "mp4" }
                        posts.append(Post(id: id, title: post.text, html: "",
                                          publishedAt: post.publishedAt,
                                          link: "https://www.tiktok.com/@\(username)/video/\(post.id)"))
                    }
                }
                let downloads = try await prepareDownloads(posts, folder: folder,
                    seenMedia: &seenMedia, usedFilenames: &usedFilenames,
                    author: canonical, mediaOverrides: mediaOverrides,
                    mediaHeaders: mediaHeadersByMedia, mediaMirrors: mediaMirrorsByMedia,
                    mediaExtensions: mediaExtensions)
                if downloads.isEmpty {
                    idle += 1
                } else {
                    // La barre suit la page : TikTok n'annonce aucun total global
                    // et le parcours en découvre en continu, donc une unité de
                    // nombre connu est la seule progression exacte possible.
                    beginTransferUnit(total: downloads.count)
                    try await executeDownloads(downloads, &preparedCount)
                    idle = 0
                }
                if !qualityTally.isEmpty {
                    let summary = qualityTally.sorted { $0.key < $1.key }
                        .map { "\($0.key) ×\($0.value)" }.joined(separator: ", ")
                    LogCenter.info(L("TikTok : variantes vidéo \(summary).", "TikTok: video variants \(summary)."))
                    qualityTally.removeAll()
                }
            }
            try Task.checkCancellation()
            // Deux pages sans nouveauté : le compte est rattrapé, même si
            // TikTok annonce encore des pages (doublons inter-pages).
            if idle >= 2 || !page.hasMore {
                caughtUp = true
                break
            }
        }
        guard caughtUp else { return false }

        if let index = collections.firstIndex(where: { $0.id == canonical }) {
            collections[index].lastRun = Date()
            saveCollections()
        }
        recordLastRunCount(canonical)
        LogCenter.info(L("TikTok : \(scannedPages) pages, \(preparedCount) médias préparés.", "TikTok: \(scannedPages) pages, \(preparedCount) media prepared."))
        if failed > 0 {
            status = ""
            let kept = (try? CollectionFiles.scan(folder).files.count) ?? files.count
            errorMessage = L("\(failed) médias TikTok inaccessibles ou non enregistrés.\n\(kept) médias conservés.",
                             "\(failed) TikTok media unavailable or unsaved.\n\(kept) media files kept.")
            return true
        }
        status = count == 0 ? L("Aucun nouveau média TikTok accessible", "No new accessible TikTok media")
                            : L("\(count) médias TikTok téléchargés", "\(count) TikTok media downloaded")
        return true
    }

    /// Identification déterministe du compte connecté : la page d'accueil
    /// desktop est chargée sur la session, l'avatar de l'en-tête est cliqué
    /// (navigation vers `/@pseudo`), le pseudo est lu dans le chemin de la
    /// page, puis une navigation complète vers ce profil sert le JSON
    /// d'hydratation d'où vient le `secUid`. Rien ici ne dépend d'un libellé
    /// d'interface ni du premier lien `@` d'un fil — celui-là désigne un
    /// créateur du fil, pas le compte connecté.
    private static func resolveTikTokOwnAccount(_ paginator: TikTokWebPaginator) async -> (username: String, profile: TikTokWeb.Profile)? {
        // Source primaire : la route `passport`, celle que le site appelle
        // lui-même. Le DOM n'est qu'un repli — et son premier lien `/@` est un
        // créateur du fil, pas le compte connecté.
        guard let account = await paginator.account() else {
            guard let name = await paginator.ownUsername() else {
                LogCenter.info(L("TikTok : compte connecté introuvable (passport muet, aucun chemin /@ dans la page).",
                                 "TikTok: signed-in account not found (passport silent, no /@ path on the page)."))
                return nil
            }
            LogCenter.info(L("TikTok : compte \(name) lu dans la page (source de repli, non vérifiée par passport).",
                             "TikTok: account \(name) read from the page (fallback source, unverified by passport)."))
            return await loadTikTokProfile(paginator: paginator, username: name)
        }
        if !account.secUid.isEmpty {
            // Le `secUid` vient de la même réponse : inutile d'ouvrir le profil.
            return (account.username, TikTokWeb.Profile(secUid: account.secUid, posts: []))
        }
        return await loadTikTokProfile(paginator: paginator, username: account.username)
    }

    /// Navigation vers le profil d'un compte déjà identifié, pour y lire le
    /// `secUid` quand la route `passport` ne l'a pas fourni.
    private static func loadTikTokProfile(paginator: TikTokWebPaginator,
                                          username: String) async -> (username: String, profile: TikTokWeb.Profile)? {
        // Navigation complète imposée : après une navigation interne du site,
        // le script d'hydratation de la page resterait celui de l'accueil.
        guard await paginator.navigate(TikTokAPI.profileURL(username: username)) else {
            LogCenter.info(L("TikTok : navigation vers le profil du compte connect\u{00e9} \u{00e9}chou\u{00e9}e.",
                             "TikTok: navigation to the signed-in account profile failed."))
            return nil
        }
        guard let json = await paginator.profileJSON(),
              let profile = try? TikTokWeb.parseProfileData(json),
              !profile.secUid.isEmpty else {
            LogCenter.info(L("TikTok : l'hydratation de la page profil n'a pas livr\u{00e9} le secUid.",
                             "TikTok: the profile page hydration did not deliver the secUid."))
            return nil
        }
        return (username, profile)
    }

    /// Fil paginé des sauvegardés par appels API signés dans la page TikTok :
    /// « toutes les publications enregistrées » (`/api/user/collect/item_list/`,
    /// clé `secUid`) ou « un dossier » (`/api/collection/item_list/`, clé
    /// `collectionId`). Le corps est un fil `itemList` ordinaire, lu par le
    /// parseur unique ; le curseur de chaque réponse enchaîne la suivante.
    /// Un corps vide (refus silencieux) ou une enveloppe d'erreur sans liste
    /// arrête le fil ; `pagesServed` distingue une voie refusée d'entrée (0)
    /// d'un fil réellement lu.
    private final class TikTokSignedSavedFeed {
        private let paginator: TikTokWebPaginator
        private let makeURL: (String) -> URL
        /// Forme minimale du même appel (paramètres exacts de `yt-dlp`),
        /// seulement pour un dossier : `collect/item_list` n'en a pas besoin.
        private let minimalURL: ((String) -> URL)?
        /// Dossier visé, pour le diagnostic.
        private let collectionID: String?
        private var triedMinimal = false
        private var cursor = ""
        private var hasMore = true
        private var pending: Data?
        private(set) var pagesServed = 0

        init(paginator: TikTokWebPaginator, secUid: String? = nil, collectionId: String? = nil) {
            self.paginator = paginator
            if let collectionId {
                self.collectionID = collectionId
                makeURL = { TikTokAPI.collectionItemListURL(collectionId: collectionId, cursor: $0) }
                minimalURL = { TikTokAPI.minimalCollectionItemListURL(collectionId: collectionId, cursor: $0) }
            } else {
                self.collectionID = nil
                makeURL = { TikTokAPI.collectItemListURL(secUid: secUid ?? "", cursor: $0) }
                minimalURL = nil
            }
        }

        /// Première page, lue à l'avance : son succès décide de la voie (signée
        /// ici, page Enregistrés en repli sinon).
        func prime() async -> Bool {
            pending = await fetchPage()
            return pending != nil
        }

        /// Page suivante, première incluse. `nil` = fin du fil ou refus.
        func nextPage() async -> Data? {
            if let ready = pending {
                pending = nil
                return ready
            }
            guard hasMore, pagesServed < 200 else { return nil }
            return await fetchPage()
        }

        private func fetchPage() async -> Data? {
            guard let response = await paginator.signedFetch(makeURL(cursor)) else {
                LogCenter.info(L("TikTok : appel signé sans réponse (page fermée ou délai dépassé).",
                                 "TikTok: signed call returned nothing (page closed or timed out)."))
                hasMore = false
                return nil
            }
            // Un corps vide sur HTTP 200 est le refus discret de TikTok. Le
            // signataire absent en est la cause la plus fréquente : le dire
            // ici évite de chercher une session morte là où la signature
            // manquait.
            guard response.status == 200, !response.body.isEmpty,
                  response.body.contains("itemList") || response.body.contains("hasMore"),
                  let data = response.body.data(using: .utf8),
                  let page = try? TikTokWeb.parseItemList(data) else {
                if pagesServed == 0 {
                    if response.signer.isEmpty {
                        LogCenter.err(L("TikTok : signataire introuvable dans la page — l'API refuse sans signature (HTTP \(response.status), \(response.body.utf8.count) octets). Aucune consigne de reconnexion ne corrigera cela : c'est le site qui a changé.",
                                         "TikTok: signer missing from the page — the API refuses unsigned calls (HTTP \(response.status), \(response.body.utf8.count) bytes). Signing in again will not fix this: the site itself changed."))
                    } else {
                        LogCenter.info(L("TikTok : première page signée par \(response.signer) mais refusée (HTTP \(response.status), \(response.body.utf8.count) octets).",
                                         "TikTok: first page signed by \(response.signer) was refused (HTTP \(response.status), \(response.body.utf8.count) bytes)."))
                    }
                }
                if pagesServed > 0 {
                    LogCenter.info(L("TikTok : fil des sauvegardés interrompu après \(pagesServed) page(s).",
                                     "TikTok: saved feed interrupted after \(pagesServed) page(s)."))
                }
                hasMore = false
                return nil
            }
            // Dossier vide : la requête de contexte complet est acceptée mais
            // répond une liste vide (235 octets constatés, pour un dossier
            // rempli). La forme minimale de `yt-dlp` est tentée une fois — la
            // seule différence est le jeu de paramètres.
            if page.posts.isEmpty, pagesServed == 0 {
                LogCenter.info(L("TikTok : dossier \(collectionID ?? "-") sans publication — corps reçu : \(Self.peek(data))",
                                 "TikTok: folder \(collectionID ?? "-") has no post — body received: \(Self.peek(data))"))
                if !triedMinimal, let minimalURL {
                    triedMinimal = true
                    LogCenter.info(L("TikTok : nouvel essai avec la requête minimale (aid, collectionId, count, cursor, sourceType).",
                                     "TikTok: retrying with the minimal query (aid, collectionId, count, cursor, sourceType)."))
                    if let alt = await load(minimalURL(cursor)) {
                        if alt.page.posts.isEmpty {
                            LogCenter.info(L("TikTok : la requête minimale répond aussi une liste vide.",
                                             "TikTok: the minimal query also returns an empty list."))
                        } else {
                            LogCenter.info(L("TikTok : la requête minimale a livré \(alt.page.posts.count) publication(s).",
                                             "TikTok: the minimal query delivered \(alt.page.posts.count) post(s)."))
                            pagesServed += 1
                            cursor = alt.page.nextCursor ?? ""
                            hasMore = alt.page.hasMore && !cursor.isEmpty
                            return alt.data
                        }
                    }
                }
            }
            pagesServed += 1
            cursor = page.nextCursor ?? ""
            hasMore = page.hasMore && !cursor.isEmpty
            return data
        }

        /// Appel signé et analyse d'une page, sans toucher au curseur.
        private func load(_ url: URL) async -> (page: TikTokMediaPage, data: Data)? {
            guard let response = await paginator.signedFetch(url),
                  response.status == 200, !response.body.isEmpty,
                  let data = response.body.data(using: .utf8),
                  let page = try? TikTokWeb.parseItemList(data) else { return nil }
            return (page, data)
        }

        /// Début du corps reçu, borné : un dossier vide tient en quelques
        /// dizaines d'octets, et le journal n'a pas à porter davantage. Aucun
        /// secret n'y figure — c'est la liste des publications du compte.
        private static func peek(_ data: Data, limit: Int = 240) -> String {
            let text = String(decoding: data.prefix(limit), as: UTF8.self)
            return data.count > limit ? text + "…" : text
        }
    }

    /// Ouverture des Enregistres TikTok : pas de route directe sur le site
    /// desktop. La WebView charge la page d'accueil connectee (client desktop),
    /// ouvre le menu du profil et recolte son lien `saved`/`favorites` ; a
    /// defaut, la page profil du compte connecte sert d'entree et son onglet
    /// Favorites est clique - c'est la que vivent les Enregistres.
    /// Renvoie false si le lien reste introuvable ou si la navigation echoue.
    private static func openTikTokSavedPage(paginator: TikTokWebPaginator) async -> Bool {
        guard await paginator.start(url: URL(string: "https://www.tiktok.com/")!, desktopUserAgent: true) else { return false }
        guard let saved = await paginator.savedPageURL() else { return false }
        LogCenter.info(L("TikTok web : ouverture \(saved.absoluteString).", "TikTok web: opening \(saved.absoluteString)."))
        guard await paginator.navigate(saved) else { return false }
        let direct = saved.path.contains("saved") || saved.path.contains("favorites") || saved.path.contains("bookmarks")
        if !direct {
            if let clicked = await paginator.clickNamed([
                "Favorites", L("Favoris", "Favorites")]) {
                LogCenter.info(L("TikTok : onglet \u{ab} \(clicked) \u{bb} du profil ouvert.", "TikTok: profile tab \u{201c}\(clicked)\u{201d} opened."))
            } else {
                LogCenter.info(L("TikTok : aucun onglet Favorites visible sur le profil \u{2014} tentative sans lui.", "TikTok: no Favorites tab visible on the profile \u{2014} trying without it."))
            }
        }
        return true
    }

    /// Parcours des sauvegardés TikTok du compte connecté (`ts/`) : soit
    /// toutes les publications enregistrées, soit un dossier de favoris choisi
    /// dans le sélecteur. Voie primaire : appels API signés par la page
    /// (`collect/item_list`, `collection/item_list`). Repli : la page
    /// Sauvegardés pilote elle-même la pagination et les réponses capturées
    /// par le paginateur sont des fils `itemList`/`hasMore`/`cursor`
    /// identiques à ceux des profils, lus par le même parseur.
    private func runTikTokSaved(canonical: String, folder: URL,
                                choice: TikTokSavedCollection?,
                                seenMedia: inout Set<Media>, usedFilenames: inout Set<String>,
                                preparedCount: inout Int) async throws {
        guard await TikTokSession.shared.hasSession else { throw TikTokError.loginRequired }
        // Clés déjà sur disque : dédoublonnage par clé média, comme tt/.
        var savedIDs = Set(try CollectionFiles.scan(folder).files.compactMap {
            FilenamePolicy.tikTokMediaID(inFileName: $0.lastPathComponent)
        })
        if let remote = activeRemoteIndex {
            savedIDs.formUnion(remote.tikTokMediaIDs)
        }
        var scanned = Set<String>()
        var scannedPages = 0
        var idle = 0
        var qualityTally: [String: Int] = [:]
        let paginator = TikTokWebPaginator()
        defer {
            paginator.close()
            tikTokWebFetch = nil
            tikTokWebDownload = nil
        }
        status = L("Ouverture de la page Sauvegard\u{00e9}s TikTok\u{2026}", "Opening the TikTok Saved page\u{2026}")
        guard await paginator.start(url: TikTokWebNavigation.loginURL, desktopUserAgent: true) else {
            throw NetworkError.invalid(L(
                "Page TikTok injoignable : la session est peut-\u{00ea}tre expir\u{00e9}e \u{2014} reconnecte-toi dans les R\u{00e9}glages puis relance.",
                "TikTok page unreachable: the session may have expired \u{2014} sign in again in Settings, then relaunch."))
        }
        // Repli CDN : une URL playAddr refus\u{00e9}e en direct par la session
        // native (403 anti-hotlink) est re-tent\u{00e9}e depuis la page, qui porte
        // les cookies et le referer attendus par le CDN.
        tikTokWebFetch = { url in await paginator.fetchMedia(url) }
        tikTokWebDownload = { url in await paginator.browserDownload(url) }
        let account = await Self.resolveTikTokOwnAccount(paginator)
        var resolvedAuthor = tikTokSavedAccount ?? ""
        if let account {
            resolvedAuthor = account.username
            tikTokSavedAccount = account.username
        }
        var signedFeed: TikTokSignedSavedFeed?
        if let account {
            // Voie sign\u{00e9}e : les publications enregistr\u{00e9}es (`collect/item_list`)
            // ou celles d'un dossier (`collection/item_list`) sont servies par
            // des appels que la page signe elle-m\u{00ea}me.
            if let choice {
                signedFeed = TikTokSignedSavedFeed(paginator: paginator, collectionId: choice.id)
            } else {
                signedFeed = TikTokSignedSavedFeed(paginator: paginator, secUid: account.profile.secUid)
            }
            if let feed = signedFeed, await feed.prime() {
                if let choice {
                    LogCenter.info(L("TikTok : dossier \u{ab} \(choice.name) \u{bb} lu par la voie sign\u{00e9}e.",
                                     "TikTok: folder \u{201c}\(choice.name)\u{201d} read via the signed route."))
                } else {
                    LogCenter.info(L("TikTok : publications enregistr\u{00e9}es lues par la voie sign\u{00e9}e.",
                                     "TikTok: saved posts read via the signed route."))
                }
            } else {
                signedFeed = nil
            }
        }
        if signedFeed == nil {
            LogCenter.info(L("TikTok : voie sign\u{00e9}e refus\u{00e9}e \u{2014} repli sur la page Sauvegard\u{00e9}s.",
                             "TikTok: signed route refused \u{2014} falling back to the Saved page."))
            // La route directe `/saved` renvoie 404 : la page est atteinte par
            // le lien r\u{00e9}colt\u{00e9} dans le menu du profil du site desktop.
            guard await Self.openTikTokSavedPage(paginator: paginator) else {
                throw NetworkError.invalid(L(
                    "Page Sauvegard\u{00e9}s TikTok injoignable : le site n\u{2019}expose pas de lien \u{ab} Enregistr\u{00e9}s \u{bb} atteignable depuis le menu du profil \u{2014} consulte le journal (lignes \u{ab} TikTok web : \u{bb}).",
                    "TikTok Saved page unreachable: the site exposes no saved link from the profile menu \u{2014} check the log (\u{201c}TikTok web:\u{201d} lines)."))
            }
            if resolvedAuthor.isEmpty, let name = paginator.pageUsername { resolvedAuthor = name }
            if let choice {
                status = L("Ouverture du dossier \u{ab} \(choice.name) \u{bb}\u{2026}", "Opening folder \u{201c}\(choice.name)\u{201d}\u{2026}")
                // Les dossiers vivent dans le sous-onglet Collections des
                // Enregistr\u{00e9}s : l'ouvrir avant de chercher le dossier lui-m\u{00ea}me.
                if let clicked2 = await paginator.clickNamed([
                    "Collections", L("Collections", "Collections")]) {
                    LogCenter.info(L("TikTok : onglet \u{ab} \(clicked2) \u{bb} ouvert avant le dossier.",
                                     "TikTok: \u{201c}\(clicked2)\u{201d} tab opened before the folder."))
                }
                guard await paginator.openCollection(name: choice.name) else {
                    throw NetworkError.invalid(L("Dossier \u{ab} \(choice.name) \u{bb} introuvable dans la page Sauvegard\u{00e9}s : l\u{2019}interface de TikTok a peut-\u{00ea}tre chang\u{00e9}.",
                                                 "Folder \u{201c}\(choice.name)\u{201d} not found on the Saved page: TikTok\u{2019}s interface may have changed."))
                }
                LogCenter.info(L("TikTok : dossier \u{ab} \(choice.name) \u{bb} ouvert.", "TikTok: folder \u{201c}\(choice.name)\u{201d} opened."))
            }
        }
        for _ in 0..<100 {
            try Task.checkCancellation()
            try checkStorageQuota(folder: folder, canonical: canonical)
            scannedPages += 1
            status = L("Recherche des sauvegardés TikTok… page \(scannedPages)", "Searching TikTok saved posts… page \(scannedPages)")
            // Un `nil` au premier tour peut être une page encore muette :
            // ouvrir l'onglet Favorites/Collections par un clic simulé
            // avant de conclure ; aux tours suivants, `nil` est la fin du fil.
            // Les items globaux passent par `/collect/item_list`, ceux d\u{2019}un
            // dossier par `/collection/item_list` : filtrer pour ne pas capter
            // les `item_list` du fil de recommandations.
            let itemRoute = choice == nil ? "/collect/item_list" : "/collection/item_list"
            var maybeData: Data?
            if let signedFeed {
                // Voie sign\u{00e9}e : un `nil` marque la fin du fil \u{2014} le repli a
                // d\u{00e9}j\u{00e0} eu lieu avant la boucle, sortir sans erreur.
                maybeData = await signedFeed.nextPage()
            } else {
                maybeData = await paginator.nextPage(matching: itemRoute)
                // Un `nil` au premier tour peut \u{00eatre} une page encore muette :
                // ouvrir l'onglet Favorites/Collections par un clic simul\u{00e9}
                // avant de conclure.
                if maybeData == nil, scannedPages == 1 {
                    if let clicked = await paginator.clickNamed([
                        "Favorites", "All favorites", "Collections",
                        L("Favoris", "Favorites"), L("Collections", "Collections")]) {
                        LogCenter.info(L("TikTok : onglet \u{ab} \(clicked) \u{bb} ouvert, relance de la recherche.",
                                         "TikTok: \u{201c}\(clicked)\u{201d} tab opened, retrying the search."))
                        maybeData = await paginator.nextPage(matching: itemRoute)
                    }
                }
            }
            guard let data = maybeData else {
                if signedFeed == nil, paginator.sawOnlyEmptyItemLists { throw TikTokError.verificationRequired }
                if signedFeed == nil, scannedPages == 1 {
                    status = ""
                    throw NetworkError.invalid(L("La page Sauvegardés TikTok n’a chargé aucune publication : ouvre la session TikTok dans les Réglages, vérifie que ce compte a des publications enregistrées, puis relance. Le journal liste les routes vues par la page.", "The TikTok Saved page loaded no posts: open the TikTok session in Settings, check that this account has saved posts, then relaunch. The log lists the routes the page saw."))
                }
                break
            }
            let page = try TikTokWeb.parseItemList(data)
            let pageMediaHeaders = TikTokAPI.mediaHeaders(browserAgent: paginator.pageUserAgent)
            LogCenter.info(L("TikTok : page \(scannedPages), \(page.posts.count) sauvegardé(s) avec média.", "TikTok: page \(scannedPages), \(page.posts.count) saved posts with media."))
            var fresh: [TikTokPost] = []
            for post in page.posts where scanned.insert(post.id).inserted {
                let missing = post.media.filter { !savedIDs.contains($0.storageKey) }
                guard !missing.isEmpty else { continue }
                fresh.append(TikTokPost(id: post.id, text: post.text, publishedAt: post.publishedAt, media: missing))
            }
            if fresh.isEmpty {
                idle += 1
            } else {
                var mediaOverrides: [String: [Media]] = [:]
                var mediaHeadersByMedia: [String: [String: String]] = [:]
                var mediaMirrorsByMedia: [String: [URL]] = [:]
                var mediaExtensions: [String: String] = [:]
                var posts: [Post] = []
                for post in fresh {
                    for media in post.media {
                        let id = media.storageKey
                        if let quality = media.quality { qualityTally[quality, default: 0] += 1 }
                        mediaOverrides[id] = [.direct(media.url)]
                        // Même règle que pour `tt/` : `Referer` de la
                        // publication, UA du client qui a servi la liste.
                        mediaHeadersByMedia[id] = TikTokAPI.mediaHeaders(
                            referer: TikTokAPI.postPageURL(author: resolvedAuthor, postID: post.id),
                            browserAgent: paginator.pageUserAgent)
                        mediaMirrorsByMedia[id] = media.mirrors
                        if media.kind == .video { mediaExtensions[id] = "mp4" }
                        posts.append(Post(id: id, title: post.text, html: "",
                                          publishedAt: post.publishedAt,
                                          link: "https://www.tiktok.com/"))
                    }
                }
                let downloads = try await prepareDownloads(posts, folder: folder,
                    seenMedia: &seenMedia, usedFilenames: &usedFilenames,
                    author: canonical, mediaOverrides: mediaOverrides,
                    mediaHeaders: mediaHeadersByMedia, mediaMirrors: mediaMirrorsByMedia,
                    mediaExtensions: mediaExtensions)
                if downloads.isEmpty {
                    idle += 1
                } else {
                    beginTransferUnit(total: downloads.count)
                    try await executeDownloads(downloads, &preparedCount)
                    idle = 0
                }
                if !qualityTally.isEmpty {
                    let summary = qualityTally.sorted { $0.key < $1.key }
                        .map { "\($0.key) ×\($0.value)" }.joined(separator: ", ")
                    LogCenter.info(L("TikTok : variantes vidéo \(summary).", "TikTok: video variants \(summary)."))
                    qualityTally.removeAll()
                }
            }
            try Task.checkCancellation()
            if idle >= 2 || !page.hasMore { break }
        }
        if let index = collections.firstIndex(where: { $0.id == canonical }) {
            collections[index].lastRun = Date()
            saveCollections()
        }
        recordLastRunCount(canonical)
        LogCenter.info(L("TikTok : \(scannedPages) page(s) de sauvegardés, \(preparedCount) médias préparés.", "TikTok: \(scannedPages) saved-posts page(s), \(preparedCount) media prepared."))
        if failed > 0 {
            status = ""
            let kept = (try? CollectionFiles.scan(folder).files.count) ?? files.count
            errorMessage = L("\(failed) médias TikTok inaccessibles ou non enregistrés.\n\(kept) médias conservés.",
                             "\(failed) TikTok media unavailable or unsaved.\n\(kept) media files kept.")
            return
        }
        status = count == 0 ? L("Aucun nouveau média TikTok accessible", "No new accessible TikTok media")
                            : L("\(count) médias TikTok téléchargés", "\(count) TikTok media downloaded")
    }

    /// Parcours des publications publiques d'un compte Instagram. L'API
    /// anonyme historique (`api/v1`) est fermée : le parcours lit la page du
    /// profil pour y prendre ses jetons d'API, puis interroge le point GraphQL
    /// du site (`api/graphql`, publications paginées par curseur). Quand
    /// Instagram oppose son quota anonyme, le rendu SEO de la page sert de
    /// repli (douze dernières publications, images seules, sans pagination).
    private func runInstagram(username: String, canonical: String, folder: URL,
                              seenMedia: inout Set<Media>, usedFilenames: inout Set<String>,
                              preparedCount: inout Int) async throws -> Bool {
        status = L("Résolution du compte Instagram…", "Resolving Instagram account…")
        let pageURL = InstagramAPI.profilePageURL(username: username)
        // Session Instagram facultative : sans elle, l'API GraphQL ne rend
        // qu'un quota anonyme et aucune URL de vidéo.
        let sessionCookies = await InstagramSession.shared.cookieHeader(for: pageURL)
        let pageHTML: (data: Data, headers: [String: String])
        do {
            pageHTML = try await network.dataAndHeaders(pageURL, headers: InstagramAPI.pageHeaders(referer: pageURL, sessionCookies: sessionCookies))
        } catch NetworkError.refused(let code) where code == 404 || code == 401 {
            throw InstagramError.unknownAccount
        } catch NetworkError.refused(let code) where code == 403 || code == 429 {
            throw InstagramError.loginRequired
        }
        guard let tokens = InstagramAPI.tokens(inHTML: pageHTML.data, cookies: pageHTML.headers["set-cookie"]) else {
            throw InstagramError.invalidResponse
        }
        LogCenter.info(L("Instagram : page du compte \(username) lue.", "Instagram: page for account \(username) read."))
        // `doc_id` et variables Relay sont lus dans les paquets de la page :
        // Instagram les change sans prévenir, et une liste figée fait répondre
        // `missing_required_variable_value` (plus aucune vidéo).
        let relay = await instagramRelayOperation(pageHTML: pageHTML.data, referer: pageURL)

        // Clés déjà sur disque : une clé média suffit, sans dépendre du titre
        // ni du post qui l'a publiée.
        var savedIDs = Set(try CollectionFiles.scan(folder).files.compactMap {
            FilenamePolicy.instagramMediaID(inFileName: $0.lastPathComponent)
        })
        if let remote = activeRemoteIndex {
            savedIDs.formUnion(remote.instagramMediaIDs)
        }
        var scanned = Set<String>()
        var seenKeys = Set<String>()
        var scannedPages = 0
        var idle = 0
        var caughtUp = false
        var degraded = false
        var cursor: String?

        var page: InstagramPage
        do {
            page = try await instagramPostsPage(tokens: tokens, username: username, referer: pageURL,
                                                cursor: nil, sessionCookies: sessionCookies,
                                                relay: relay)
            if sessionCookies != nil { await InstagramSession.shared.recordAPIAcceptance(true) }
        } catch InstagramError.rateLimited, InstagramError.invalidResponse {
            // Requête connectée refusée : la route REST du profil rend le même
            // contenu en JSON, vidéos comprises, et ne demande pas de jeton CSRF.
            if sessionCookies != nil,
               let profile = try? await instagramProfileInfo(username: username, referer: pageURL,
                                                             sessionCookies: sessionCookies) {
                LogCenter.info(L("Instagram : API GraphQL refusée, profil lu par la route REST (une page, vidéos comprises).",
                                 "Instagram: GraphQL API refused, profile read through the REST route (one page, videos included)."))
                await InstagramSession.shared.recordAPIAcceptance(true)
                page = profile
            } else {
                if sessionCookies != nil { await InstagramSession.shared.recordAPIAcceptance(false) }
                LogCenter.err(L("Instagram : API GraphQL indisponible, repli sur le rendu SEO (douze dernières publications, images seules).",
                                "Instagram: anonymous quota reached, falling back to the SEO render (twelve latest posts, images only)."))
                page = try InstagramWeb.parseCrawlerPage(try await network.data(pageURL,
                                                                               headers: InstagramAPI.crawlerHeaders()))
                if sessionCookies == nil {
                    LogCenter.info(L("Instagram : connecte une session dans les Réglages pour obtenir les vidéos.",
                                     "Instagram: sign in from Settings to get videos."))
                }
                degraded = true
            }
        }

        while scannedPages < 100 {
            try Task.checkCancellation()
            try checkStorageQuota(folder: folder, canonical: canonical)
            scannedPages += 1
            var fresh: [InstagramPost] = []
            for post in page.posts where scanned.insert(post.id).inserted {
                // Le profil et le fil paginé exposent le même média sous des
                // formats et parfois des URL différentes : la clé numérique
                // seule est fiable entre les deux.
                let missing = post.media.filter { seenKeys.insert($0.storageKey).inserted && !savedIDs.contains($0.storageKey) }
                guard !missing.isEmpty else { continue }
                fresh.append(InstagramPost(id: post.id, code: post.code, text: post.text, publishedAt: post.publishedAt, media: missing))
            }
            // Rien de nouveau sur cette page : elle compte comme « rattrapée ».
            // Un média en échec reste `missing`, donc sa page est toujours
            // considérée comme nouvelle et se voit retenter.
            if fresh.isEmpty {
                idle += 1
            } else {
                var mediaOverrides: [String: [Media]] = [:]
                var mediaHeadersByMedia: [String: [String: String]] = [:]
                var mediaExtensions: [String: String] = [:]
                var posts: [Post] = []
                for post in fresh {
                    for media in post.media {
                        let id = media.storageKey
                        mediaOverrides[id] = [.direct(media.url)]
                        // Anti-hotlink : le CDN exige le Referer du profil et
                        // l'UA navigateur.
                        mediaHeadersByMedia[id] = InstagramAPI.mediaHeaders(referer: pageURL)
                        if media.isVideo { mediaExtensions[id] = "mp4" }
                        posts.append(Post(id: id, title: post.text, html: "",
                                          publishedAt: post.publishedAt,
                                          link: post.code.map { "https://www.instagram.com/p/\($0)/" }))
                    }
                }
                let downloads = try await prepareDownloads(posts, folder: folder,
                    seenMedia: &seenMedia, usedFilenames: &usedFilenames,
                    author: canonical, mediaOverrides: mediaOverrides,
                    mediaHeaders: mediaHeadersByMedia, mediaExtensions: mediaExtensions)
                if downloads.isEmpty {
                    idle += 1
                } else {
                    beginTransferUnit(total: downloads.count)
                    try await executeDownloads(downloads, &preparedCount)
                    idle = 0
                }
            }
            try Task.checkCancellation()
            // Deux pages sans nouveautés : le compte est rattrapé, même si
            // Instagram annonce encore des pages (doublons inter-pages). Le
            // rendu SEO n'a pas de suite : une seule page suffit.
            if idle >= 2 || !page.hasMore || degraded || page.nextCursor == nil {
                caughtUp = true
                break
            }
            cursor = page.nextCursor
            status = L("Recherche des médias Instagram… page \(scannedPages + 1)", "Searching Instagram media… page \(scannedPages + 1)")
            do {
                page = try await instagramPostsPage(tokens: tokens, username: username, referer: pageURL,
                                                    cursor: cursor, sessionCookies: sessionCookies,
                                                    relay: relay)
            } catch InstagramError.rateLimited {
                // Quota atteint en cours de parcours : ce qui est déjà
                // téléchargé reste en place, le parcours est incomplet.
                LogCenter.err(L("Instagram : quota anonyme atteint à la page \(scannedPages + 1).", "Instagram: anonymous quota reached at page \(scannedPages + 1)."))
                return false
            } catch NetworkError.refused(let code) where code == 401 || code == 403 || code == 429 {
                // Mur de connexion en cours de parcours : ce qui est déjà
                // téléchargé reste en place, le parcours est incomplet.
                LogCenter.err(L("Instagram : fil interrompu par un refus HTTP \(code) à la page \(scannedPages + 1).", "Instagram: feed interrupted by HTTP \(code) refusal at page \(scannedPages + 1)."))
                return false
            }
        }
        guard caughtUp else { return false }

        if let index = collections.firstIndex(where: { $0.id == canonical }) {
            collections[index].lastRun = Date()
            saveCollections()
        }
        recordLastRunCount(canonical)
        LogCenter.info(L("Instagram : \(scannedPages) pages, \(preparedCount) médias préparés.", "Instagram: \(scannedPages) pages, \(preparedCount) media prepared."))
        if failed > 0 {
            status = ""
            let kept = (try? CollectionFiles.scan(folder).files.count) ?? files.count
            errorMessage = L("\(failed) médias Instagram inaccessibles ou non enregistrés.\n\(kept) médias conservés.",
                             "\(failed) Instagram media unavailable or unsaved.\n\(kept) media files kept.")
            return true
        }
        status = count == 0 ? L("Aucun nouveau média Instagram accessible", "No new accessible Instagram media")
                            : L("\(count) médias Instagram téléchargés", "\(count) Instagram media downloaded")
        return true
    }

    /// Une page de publications Instagram par le point GraphQL du site : le
    /// corps porte les jetons de la page et le curseur, la réponse est lue par
    /// `InstagramWeb.parseTimeline`.
    /// Une page de profil par la route REST du site : JSON connecté, avec
    /// `video_url` sur les vidéos. Sans pagination.
    private func instagramProfileInfo(username: String, referer: URL, sessionCookies: String?) async throws -> InstagramPage {
        let data = try await network.data(InstagramAPI.profileInfoURL(username: username),
                                          headers: InstagramAPI.profileInfoHeaders(referer: referer,
                                                                                  sessionCookies: sessionCookies))
        return try InstagramWeb.parseProfileInfo(data)
    }

    private func instagramPostsPage(tokens: InstagramAPI.Tokens, username: String,
                                    referer: URL, cursor: String?, sessionCookies: String?,
                                    relay: InstagramRelayOperation?) async throws -> InstagramPage {
        let body = InstagramAPI.postsRequestBody(tokens: tokens, username: username, cursor: cursor,
                                                 operation: relay)
        let data = try await network.data(InstagramAPI.postsURL,
                                          headers: InstagramAPI.graphqlHeaders(tokens: tokens, referer: referer,
                                                                               sessionCookies: sessionCookies),
                                          body: body)
        do {
            return try InstagramWeb.parseTimeline(data)
        } catch {
            // Le motif exact du refus (quota, variable, coquille HTML) reste
            // lisible dans le journal, sans jeton ni cookie.
            let detail = LogDiagnostics.sanitize(String(decoding: data.prefix(300), as: UTF8.self))
            LogCenter.err(L("Instagram : réponse GraphQL refusée : \(detail)", "Instagram: GraphQL response refused: \(detail)"))
            throw error
        }
    }

    /// `doc_id` et variables Relay de la requête des publications, lus dans
    /// les paquets JavaScript servis avec la page du profil. Instagram les
    /// change avec son interface : les figer fait répondre
    /// `missing_required_variable_value`, donc plus aucune vidéo. La lecture
    /// s'arrête dès que les deux informations sont trouvées ; un échec laisse
    /// la requête sur ses valeurs par défaut plutôt que d'arrêter le parcours.
    private func instagramRelayOperation(pageHTML: Data, referer: URL) async -> InstagramRelayOperation? {
        // La lecture coûte plusieurs paquets : elle est réutilisée le temps
        // d'une session, ces valeurs ne changeant pas d'un profil à l'autre.
        if let cached = Self.instagramRelayCache,
           Date().timeIntervalSince(cached.date) < Self.instagramRelayCacheLifetime {
            return cached.operation
        }
        let urls = InstagramRelay.scriptURLs(inHTML: pageHTML)
        guard !urls.isEmpty else {
            LogCenter.info(L("Instagram : aucun paquet de page à lire, requête d'API par défaut.",
                             "Instagram: no page bundle to read, default API request."))
            return nil
        }
        var docID: String?
        var params: [String] = []
        // Les paquets utiles sont servis tôt dans la page ; au-delà, la lecture
        // coûterait plus qu'elle ne rapporte.
        for url in urls.prefix(40) {
            if Task.isCancelled { break }
            guard let data = try? await network.data(url, headers: InstagramAPI.scriptHeaders(referer: referer)) else { continue }
            let script = String(decoding: data, as: UTF8.self)
            if docID == nil { docID = InstagramRelay.docID(in: script) }
            if params.isEmpty { params = InstagramRelay.relayParams(in: script) }
            if docID != nil, !params.isEmpty { break }
        }
        guard let docID, !docID.isEmpty else {
            LogCenter.err(L("Instagram : requête de publications introuvable dans les paquets de la page (interface renommée ?).",
                            "Instagram: posts query not found in the page bundles (interface renamed?)."))
            return nil
        }
        LogCenter.info(L("Instagram : requête \(InstagramRelay.operationName) lue (\(docID)), \(params.count) variables Relay.",
                         "Instagram: \(InstagramRelay.operationName) read (\(docID)), \(params.count) Relay variables."))
        let operation = InstagramRelayOperation(docID: docID, relayParams: params)
        Self.instagramRelayCache = (operation, Date())
        return operation
    }

    private static func cursorKey(_ canonical: String) -> String { "resumeCursor.\(canonical)" }
    private static func xFetishVideoResumeKey(_ canonical: String) -> String { "xFetishVideoResume.\(canonical)" }
    private static func visitedKey(_ canonical: String) -> String { "visitedPosts.\(canonical)" }
    /// Curseur de la phase nouveautés : position jusqu'à laquelle les pages ont
    /// été parcourues, pour reprendre là où une session interrompue s'est arrêtée.
    private static func frontierKey(_ canonical: String) -> String { "newPostsFrontier.\(canonical)" }

    /// Marque-page persisté par collection : curseur de la dernière page
    /// traitée + posts déjà vus (borné). `cursor: nil` efface la reprise
    /// tout en gardant l'historique pour la détection des nouveautés.
    private static func persistResumeState(canonical: String, cursor: String?, visited: [String]) {
        let defaults = UserDefaults.standard
        if let cursor { defaults.set(cursor, forKey: cursorKey(canonical)) }
        else { defaults.removeObject(forKey: cursorKey(canonical)) }
        defaults.set(Array(visited.suffix(10_000)), forKey: visitedKey(canonical))
    }

    /// Distinct de la reprise : la phase 2 n'y touche pas, seule la phase
    /// nouveautés avance ce curseur, et `nil` signifie « plus rien à sauter ».
    private static func persistFrontier(_ canonical: String, _ frontier: String?) {
        let key = frontierKey(canonical)
        if let frontier { UserDefaults.standard.set(frontier, forKey: key) }
        else { UserDefaults.standard.removeObject(forKey: key) }
    }

    private func fetchPosts(source: FeedSource, privateFeed: SavedFeed?, after: String?) async throws -> [Post] {
        if let privateFeed {
            return try await network.savedPosts(privateFeed, after: after)
        }
        let url = source.feedURL(sort: subSort, after: after)
        do {
            let body = try await network.data(url)
            // Reddit sert des listings JSON depuis la coupure des flux RSS
            // (13/11/2026) ; les autres sources restent en Atom.
            if url.path.hasSuffix(".json") { return try RedditListing.parse(body) }
            return try FeedParser.parse(body)
        } catch NetworkError.refused(let code) where code == 401 || code == 403 {
            // Le `.json` des subreddits est coupé chez Reddit (403 même depuis
            // Safari connecté, alors que la page HTML charge). Lire le listing
            // HTML avant de conclure à une panne de session.
            if code == 403, case .subreddit(let name) = source {
                do {
                    let htmlURL = RedditHTMLListing.url(subreddit: name, sort: subSort, after: after)
                    LogCenter.info(L("Listing JSON refusé : lecture du listing HTML \(LogDiagnostics.requestSummary(htmlURL))…",
                                     "JSON listing refused: reading the HTML listing \(LogDiagnostics.requestSummary(htmlURL))…"))
                    let body = try await network.data(htmlURL)
                    let posts = try RedditHTMLListing.parse(body)
                    LogCenter.net(L("Listing HTML : \(posts.count) posts.",
                                    "HTML listing: \(posts.count) posts."))
                    return posts
                } catch {
                    LogCenter.err(L("Listing HTML indisponible : \(error.localizedDescription)",
                                    "HTML listing unavailable: \(error.localizedDescription)"))
                }
            }
            // Un 401, ou un 403 sans session, signifie « connecte-toi ». Un 403
            // avec session est un refus de Reddit : dire « connecte-toi » serait
            // faux puisque u/ et ♥ passent avec la même session.
            if code == 401 || !RedditSession.shared.hasSession {
                throw FeedError.loginRequired
            }
            throw NetworkError.invalid(L("Reddit refuse ce listing (HTTP \(code)) : la session est détectée mais ni le JSON ni le HTML n'ont été servis. Réessaie plus tard ou vérifie la connexion dans les Réglages.",
                                         "Reddit refused this listing (HTTP \(code)): the session is detected but neither JSON nor HTML was served. Try again later or check the connection in Settings."))
        }
    }

    private static func validPageCursor(_ id: String, privateFeed: SavedFeed?) -> Bool {
        id.hasPrefix("t3_") || (privateFeed != nil && id.hasPrefix("t1_"))
    }

    /// Parcours d'un compte RedGifs (`order=new`, 80 par page, max 100 pages
    /// côté API). Les IDs déjà vus sont sautés, les nouveaux passent par le
    /// chemin HD-d'abord existant. Retourne `false` si les 100 pages sont
    /// consommées sans atteindre la fin (relance pour continuer).
    private func runRedgifsUser(username: String, canonical: String, folder: URL,
                                seenMedia: inout Set<Media>, usedFilenames: inout Set<String>,
                                preparedCount: inout Int) async throws -> Bool {
        try await runRedgifsList(label: username, canonical: canonical, folder: folder,
                                 seenMedia: &seenMedia, usedFilenames: &usedFilenames,
                                 preparedCount: &preparedCount) { page in
            try await self.fetchRedgifsUserPage(username: username, page: page)
        }
    }

    /// Tag ou mot-clé : même pagination que la recherche de compte, seule la
    /// route diffère. Le parcours est partagé pour que les deux ne puissent pas
    /// diverger sur la reprise ou le dédoublonnage.
    private func runRedgifsTag(tag: String, canonical: String, folder: URL,
                               seenMedia: inout Set<Media>, usedFilenames: inout Set<String>,
                               preparedCount: inout Int) async throws -> Bool {
        try await runRedgifsList(label: "#\(tag)", canonical: canonical, folder: folder,
                                 seenMedia: &seenMedia, usedFilenames: &usedFilenames,
                                 preparedCount: &preparedCount) { page in
            try await self.fetchRedgifsSearchPage(tag: tag, page: page)
        }
    }

    /// Parcours commun aux listes RedGifs (compte ou tag).
    private func runRedgifsList(label: String, canonical: String, folder: URL,
                                seenMedia: inout Set<Media>, usedFilenames: inout Set<String>,
                                preparedCount: inout Int,
                                fetch: (Int) async throws -> RedgifsUserSearchResponse) async throws -> Bool {
        var orderedVisited = UserDefaults.standard.stringArray(forKey: Self.visitedKey(canonical)) ?? []
        var visited = Set(orderedVisited)
        var seenPages = Set<[String]>()
        var remoteCaughtUpIdlePages = 0
        for page in 1...100 {
            try Task.checkCancellation()
            try checkStorageQuota(folder: folder, canonical: canonical)
            status = L("Recherche RedGifs… page \(page)", "Searching RedGifs… page \(page)")
            LogCenter.net(L("RedGifs \(label) : page \(page) demandée…", "RedGifs \(label): page \(page) requested…"))
            let response = try await fetch(page)
            let ids = response.gifs.map(\.id)
            LogCenter.net(L("RedGifs \(label) : page \(page) reçue, \(ids.count) médias.", "RedGifs \(label): page \(page) received, \(ids.count) media."))
            if ids.isEmpty { return true }
            guard seenPages.insert(ids).inserted else { return true }
            let fresh = ids.filter { !visited.contains($0) }
            if !fresh.isEmpty {
                let (downloads, pageSkipped) = prepareRedgifsDownloadsWithStats(fresh, folder: folder,
                    seenMedia: &seenMedia, usedFilenames: &usedFilenames, author: canonical)
                if activeRemoteIndex != nil {
                    if !downloads.isEmpty {
                        remoteCaughtUpIdlePages = 0
                    } else if pageSkipped > 0 {
                        remoteCaughtUpIdlePages += 1
                    }
                }
                LogCenter.info(L("RedGifs page \(page) : \(downloads.count) nouveaux médias à prendre.", "RedGifs page \(page): \(downloads.count) new media to fetch."))
                try await executeDownloads(downloads, &preparedCount)
            }
            for id in ids where visited.insert(id).inserted { orderedVisited.append(id) }
            Self.persistResumeState(canonical: canonical, cursor: nil, visited: orderedVisited)
            if (activeRemoteIndex != nil && remoteCaughtUpIdlePages >= 2) || page >= max(1, response.pages) {
                return true
            }
        }
        return false
    }

    private func fetchRedgifsUserPage(username: String, page: Int) async throws -> RedgifsUserSearchResponse {
        let bearer = try await redgifsToken()
        do {
            let data = try await network.data(
                RedgifsAPI.userSearchURL(username: username, page: page),
                bearer: bearer, headers: RedgifsAPI.headers(id: username))
            return try JSONDecoder().decode(RedgifsUserSearchResponse.self, from: data)
        } catch NetworkError.refused(let code) where code == 401 {
            token = nil
            let bearer = try await redgifsToken()
            let data = try await network.data(
                RedgifsAPI.userSearchURL(username: username, page: page),
                bearer: bearer, headers: RedgifsAPI.headers(id: username))
            return try JSONDecoder().decode(RedgifsUserSearchResponse.self, from: data)
        } catch NetworkError.refused(let code) where code == 404 {
            throw NetworkError.invalid(L("Compte RedGifs introuvable : \(username).", "RedGifs account not found: \(username)."))
        }
    }

    /// Page de recherche par tag. Même décodage que la recherche de compte :
    /// seule l'adresse diffère, la forme de la réponse est identique.
    private func fetchRedgifsSearchPage(tag: String, page: Int) async throws -> RedgifsUserSearchResponse {
        let bearer = try await redgifsToken()
        do {
            let data = try await network.data(
                RedgifsAPI.searchURL(text: tag, page: page),
                bearer: bearer, headers: RedgifsAPI.headers(id: tag))
            return try JSONDecoder().decode(RedgifsUserSearchResponse.self, from: data)
        } catch NetworkError.refused(let code) where code == 401 {
            token = nil
            let bearer = try await redgifsToken()
            let data = try await network.data(
                RedgifsAPI.searchURL(text: tag, page: page),
                bearer: bearer, headers: RedgifsAPI.headers(id: tag))
            return try JSONDecoder().decode(RedgifsUserSearchResponse.self, from: data)
        } catch NetworkError.refused(let code) where code == 404 {
            throw NetworkError.invalid(L("Aucun contenu RedGifs pour « \(tag) ».", "No RedGifs content for “\(tag)”."))
        }
    }

    /// Nommage `IDcourt` stable (titres API non exploités), dédoublonnage par
    /// `Media` et migration des anciens fichiers nommés par empreinte,
    /// comme `prepareDownloads`.
    private func prepareRedgifsDownloads(_ ids: [String], folder: URL,
                                         seenMedia: inout Set<Media>,
                                         usedFilenames: inout Set<String>,
                                         author: String) -> [Download] {
        prepareRedgifsDownloadsWithStats(ids, folder: folder,
                                         seenMedia: &seenMedia,
                                         usedFilenames: &usedFilenames,
                                         author: author).downloads
    }

    private func prepareRedgifsDownloadsWithStats(_ ids: [String], folder: URL,
                                                  seenMedia: inout Set<Media>,
                                                  usedFilenames: inout Set<String>,
                                                  author: String) -> (downloads: [Download], skippedExisting: Int) {
        var downloads: [Download] = []
        var renamedExisting = false
        var skippedExisting = 0
        var skippedSeen = 0
        var skippedFilter = 0
        let filter = downloadFilter
        let remote = activeRemoteIndex
        for id in ids {
            let item = Media.redgifs(id.lowercased())
            guard seenMedia.insert(item).inserted else { skippedSeen += 1; continue }
            if filter.isActive, !filter.allows(kind: .gif, title: "", publishedAt: nil) {
                skippedFilter += 1
                continue
            }
            let stem = FilenamePolicy.downloadStem(title: "", postID: id)
            var filename = "\(stem).mp4"
            if !usedFilenames.insert(filename.lowercased()).inserted {
                var duplicate = 2
                filename = "\(stem)-\(duplicate).mp4"
                while !usedFilenames.insert(filename.lowercased()).inserted {
                    duplicate += 1
                    filename = "\(stem)-\(duplicate).mp4"
                }
            }
            let destination = folder.appendingPathComponent(filename)
            let digest = SHA256.hash(data: Data(item.key.utf8)).map { String(format: "%02x", $0) }.joined()
            let legacyDestination = folder.appendingPathComponent(digest).appendingPathExtension("mp4")
            let isOnRemote = remote?.containsLocalFile(filename) == true || remote?.contains(.redgifs(id: id)) == true
            if fm.fileExists(atPath: destination.path) || isOnRemote {
                skippedExisting += 1
                if fm.fileExists(atPath: legacyDestination.path) {
                    try? fm.removeItem(at: legacyDestination)
                    renamedExisting = true
                }
            } else if fm.fileExists(atPath: legacyDestination.path) {
                try? fm.moveItem(at: legacyDestination, to: destination)
                MediaMetadata.move(from: legacyDestination, to: destination)
                renamedExisting = true
            } else {
                downloads.append(Download(media: item, destination: destination,
                    postDate: nil, author: author,
                    postLink: "https://www.redgifs.com/users/\(author.split(separator: "/").last.map(String.init) ?? "")", headers: nil))
            }
        }
        if skippedExisting > 0 || skippedSeen > 0 || skippedFilter > 0 {
            LogCenter.info(L("Déjà là : \(skippedExisting) fichiers, \(skippedSeen) médias déjà vus, \(skippedFilter) écartés par les filtres.", "Already here: \(skippedExisting) files, \(skippedSeen) media seen, \(skippedFilter) filtered out."))
        }
        if renamedExisting { reload() }
        return (downloads, skippedExisting)
    }

    private func executeDownloads(_ downloads: [Download], _ preparedCount: inout Int) async throws {
        preparedCount += downloads.count
        status = ""
        if downloads.isEmpty { return }
        // `discovered` compte ce que le parcours a repéré, pas ce qu'il a
        // enregistré : sans cela le dénominateur resterait égal au numérateur
        // et aucune barre n'aurait de sens. Les fichiers déjà présents sont
        // exclus car `downloads` ne contient que les médias à transférer.
        discovered += downloads.count
        LogCenter.net(L("Transfert de \(downloads.count) médias (max \(sessionLimit) à la fois)…", "Transferring \(downloads.count) media (max \(sessionLimit) at once)…"))
        try await ConcurrentDownloads.run(downloads, limit: sessionLimit) { item in
            // Un média terminé, réussi ou non, fait avancer la barre. L'appel
            // est attendu avant toute autre étape : aucun reliquat ne peut
            // ainsi arriver après le début de l'unité suivante.
            do {
                try await self.saveIgnoringInaccessible(item)
            } catch {
                await self.recordTransferredItem()
                throw error
            }
            await self.recordTransferredItem()
        }
        LogCenter.net(L("Transfert du lot terminé.", "Batch transfer done."))
    }

    /// Variante sans compteur : un lot lancé en tâche de fond ne peut pas
    /// capturer une référence `inout`, le parcours X cumule lui-même les
    /// fichiers préparés.
    private func executeDownloads(_ downloads: [Download]) async throws {
        var prepared = 0
        try await executeDownloads(downloads, &prepared)
    }

    private func beginTransferUnit(total: Int) {
        transferUnit = total > 0 ? TransferUnit(done: 0, total: total) : nil
    }

    /// Plafond d'espace disque, vérifié avant un parcours. Lève une erreur qui
    /// n'est pas une panne : la session s'arrête proprement et les fichiers
    /// terminés restent en place.
    private func checkStorageQuota(folder: URL, canonical: String) throws {
        guard storageQuota.isActive else { return }
        let used = (activeUser == canonical && reloadTask == nil)
            ? totalBytes
            : ((try? CollectionFiles.scan(folder).totalBytes) ?? totalBytes)
        guard storageQuota.isReached(currentBytes: used) else { return }
        storageLimitReached = true
        LogCenter.info(L("Plafond d’espace atteint (\(ByteCountFormatter.string(fromByteCount: used, countStyle: .file)) sur \(ByteCountFormatter.string(fromByteCount: storageQuota.bytes, countStyle: .file))) : parcours arrêté.",
                         "Storage limit reached (\(ByteCountFormatter.string(fromByteCount: used, countStyle: .file)) of \(ByteCountFormatter.string(fromByteCount: storageQuota.bytes, countStyle: .file))): scan stopped."))
        throw NetworkError.invalid(L("Plafond d’espace atteint : \(ByteCountFormatter.string(fromByteCount: used, countStyle: .file)) utilisés. Augmente la limite dans les Réglages ou supprime des médias.",
                                     "Storage limit reached: \(ByteCountFormatter.string(fromByteCount: used, countStyle: .file)) used. Raise the limit in Settings or delete media."))
    }

    private func recordTransferredItem() {
        guard var unit = transferUnit else { return }
        unit.done = min(unit.done + 1, unit.total)
        transferUnit = unit
    }

    private func recordVideoProgress(_ id: String, received: Int64, total: Int64) {
        // Late callbacks from a cancelled or completed attempt must not update a new unit.
        guard total > 0, var unit = transferUnit, unit.inFlight[id] != nil else { return }
        unit.inFlight[id] = min(1, Double(received) / Double(total))
        transferUnit = unit
    }

    /// Posts Reddit collés dans le champ : seuls ces posts sont lus, sans
    /// parcourir de flux. Le JSON du post fournit son titre, sa date et ses
    /// médias — la même route que la résolution des galeries, qui expose aussi
    /// les crossposts et les vidéos `v.redd.it`.
    private func runRedditSelection(_ target: RedditPostRef.Target, canonical: String,
                                    folder: URL, seenMedia: inout Set<Media>,
                                    usedFilenames: inout Set<String>,
                                    preparedCount: inout Int) async throws {
        var prepared = 0
        for post in target.posts {
            try Task.checkCancellation()
            status = L("Post \(post.id.dropFirst(3))…", "Post \(post.id.dropFirst(3))…")
            guard let url = RedditPostRef.jsonURL(for: post) else { continue }
            let data: Data
            do {
                data = try await network.data(url)
            } catch {
                // Un post supprimé ne doit pas annuler la sélection entière.
                if case NetworkError.refused(let code) = error, code == 404 || code == 410 {
                    LogCenter.info(L("Post introuvable, ignoré : \(post.id).", "Post not found, skipped: \(post.id)"))
                    failed += 1
                    continue
                }
                throw error
            }
            let resolved = try RedditPostRef.parsePost(data, fallback: post)
            guard !resolved.media.isEmpty else {
                LogCenter.info(L("Post sans média pris en charge, ignoré : \(post.id).", "Post without supported media, skipped: \(post.id)"))
                continue
            }
            let downloads = try await prepareDownloads(
                [Post(id: resolved.id, title: resolved.title, html: "",
                      publishedAt: resolved.publishedAt, link: resolved.url.absoluteString)],
                folder: folder, seenMedia: &seenMedia, usedFilenames: &usedFilenames,
                author: canonical, mediaOverrides: [resolved.id: resolved.media])
            prepared += downloads.count
            beginTransferUnit(total: downloads.count)
            try await executeDownloads(downloads, &preparedCount)
        }
        LogCenter.info(L("Posts collés : \(target.posts.count) lus, \(prepared) médias à prendre.", "Pasted posts: \(target.posts.count) read, \(prepared) media to fetch."))
        if let index = collections.firstIndex(where: { $0.id == canonical }) {
            collections[index].lastRun = Date()
            saveCollections()
        }
        recordLastRunCount(canonical)
        if failed > 0 {
            let kept = (try? CollectionFiles.scan(folder).files.count) ?? files.count
            errorMessage = L("\(failed) posts introuvables ou sans média.\n\(kept) médias conservés.",
                             "\(failed) posts missing or without media.\n\(kept) media files kept.")
            return
        }
        status = count == 0 ? L("Aucun nouveau média accessible", "No new accessible media")
                            : L("\(count) médias téléchargés", "\(count) media downloaded")
    }

    /// Keeps naming, deduplication and legacy migration identical across feed pages.
    /// Les posts galerie (lien `/gallery/` sans média direct) sont résolus via    /// le JSON du post, comme la prévisualisation : images `i.redd.it` et
    /// vidéos `v.redd.it` (DASH). Un échec galerie ignore juste ce post, sauf
    /// un refus HTTP 429 qui arrête la session comme n'importe quel autre.
    private func prepareDownloads(_ posts: [Post], folder: URL,
                                   seenMedia: inout Set<Media>,
                                   usedFilenames: inout Set<String>,
                                   author: String = "",
                                   mediaOverrides: [String: [Media]] = [:],
                                   mediaHeaders: [String: [String: String]] = [:],
                                   mediaMirrors: [String: [URL]] = [:],
                                   mediaExtensions: [String: String] = [:],
                                   xFetishVideos: [String: XFetishVideos.Video] = [:],
                                   xMegaDriveVideos: [String: (video: XMegaDriveVideos.Video, resolved: XMegaDriveVideos.ResolvedVideo)] = [:]) async throws -> [Download] {
        try await prepareDownloadsWithStats(
            posts,
            folder: folder,
            seenMedia: &seenMedia,
            usedFilenames: &usedFilenames,
            author: author,
            mediaOverrides: mediaOverrides,
            mediaHeaders: mediaHeaders,
            mediaMirrors: mediaMirrors,
            mediaExtensions: mediaExtensions,
            xFetishVideos: xFetishVideos,
            xMegaDriveVideos: xMegaDriveVideos
        ).downloads
    }

    private func prepareDownloadsWithStats(_ posts: [Post], folder: URL,
                                            seenMedia: inout Set<Media>,
                                            usedFilenames: inout Set<String>,
                                            author: String = "",
                                            mediaOverrides: [String: [Media]] = [:],
                                            mediaHeaders: [String: [String: String]] = [:],
                                            mediaMirrors: [String: [URL]] = [:],
                                            mediaExtensions: [String: String] = [:],
                                            xFetishVideos: [String: XFetishVideos.Video] = [:],
                                            xMegaDriveVideos: [String: (video: XMegaDriveVideos.Video, resolved: XMegaDriveVideos.ResolvedVideo)] = [:]) async throws -> (downloads: [Download], skippedExisting: Int) {
        let remote = activeRemoteIndex
        var galleryLists: [String: [Media]] = [:]
        var skippedRemoteGalleryPostIDs = Set<String>()
        // Le listing JSON porte déjà gallery_data/media_metadata : la galerie
        // est résolue sans réseau (Post.galleryMedia) ; l'appel
        // /comments/<id>.json n'est fait que quand le listing ne le porte pas.
        let candidates = posts.filter { post in
            guard mediaOverrides[post.id] == nil,
                  post.galleryMedia == nil,
                  MediaExtractor.extract(post.html).isEmpty,
                  GalleryFeed.linked(post.html)
            else { return false }
            if let remote, remote.contains(.redditPost(id: post.id, title: post.title)) {
                skippedRemoteGalleryPostIDs.insert(post.id)
                return false
            }
            return true
        }
        if !candidates.isEmpty {
            // Borné au même plafond que les transferts : une page de 100 posts
            // galerie lançait auparavant 100 requêtes simultanées vers
            // reddit.com, très au-delà du réglage affiché et du budget serveur.
            let limit = max(1, sessionLimit)
            try await withThrowingTaskGroup(of: (String, [Media]).self) { group in
                var next = 0
                func enqueue(until target: Int) {
                    while next < min(target, candidates.count) {
                        let post = candidates[next]
                        next += 1
                        group.addTask {
                            let list = try await GalleryFeed.resolve {
                                try await self.previewGalleryMedia(feedID: post.id, galleryID: GalleryFeed.linkedID(post.html))
                            }
                            return (post.id, list)
                        }
                    }
                }
                enqueue(until: limit)
                for try await (id, list) in group {
                    galleryLists[id] = list
                    enqueue(until: next + 1)
                }
            }
            try Task.checkCancellation()
        }
        var downloads: [Download] = []
        var renamedExisting = false
        var skippedExisting = skippedRemoteGalleryPostIDs.count
        var skippedSeen = 0
        var skippedFilter = 0
        let filter = downloadFilter
        if !candidates.isEmpty {
            let resolved = galleryLists.values.reduce(0) { $0 + $1.count }
            LogCenter.info(L("Galeries : \(candidates.count) à résoudre, \(resolved) médias trouvés.", "Galleries: \(candidates.count) to resolve, \(resolved) media found."))
        }
        for post in posts {
            if skippedRemoteGalleryPostIDs.contains(post.id) { continue }
            var media = mediaOverrides[post.id] ?? MediaExtractor.extract(post.html)
            if media.isEmpty {
                media = post.galleryMedia ?? galleryLists[post.id] ?? []
            }
            for (index, item) in media.enumerated() {
                guard seenMedia.insert(item).inserted else { skippedSeen += 1; continue }
                // Filtres appliqués avant toute mise en file : un média écarté
                // n'est jamais demandé au réseau. Le post reste « vu », sinon un
                // filtre exigeant ferait relire tout le flux à chaque lancement.
                if filter.isActive {
                    let isDirectVideoPage = xFetishVideos[post.id] != nil || xMegaDriveVideos[post.id] != nil
                    let kind = Self.mediaKind(for: item, xFetishVideo: isDirectVideoPage)
                    guard filter.allows(kind: kind, title: post.title, publishedAt: post.publishedAt) else {
                        skippedFilter += 1
                        continue
                    }
                }
                let ext: String
                // Une URL de média X porte son format dans le chemin pour les vidéos, mais
                // `pbs.twimg.com/media/<id>.jpg` peut être servie en `png` ou
                // `webp` : le chemin reste donc la seule source fiable ici, et
                // une extension vide se replie sur `jpg`.
                if xFetishVideos[post.id] != nil || xMegaDriveVideos[post.id] != nil { ext = "mp4" }
                // Une URL vidéo TikTok ne porte pas son format dans le chemin :
                // la nature du média décide, sinon l'extension retomberait sur
                // `jpg` pour une vidéo.
                else if let forced = mediaExtensions[post.id] { ext = forced }
                else if case .direct(let url) = item {
                    let path = url.pathExtension.lowercased()
                    ext = path.isEmpty ? "jpg" : path
                } else { ext = "mp4" }

                let position: Int? = media.count > 1 ? index + 1 : nil
                let stem = FilenamePolicy.downloadStem(title: post.title, postID: post.id, position: position)
                var filename = "\(stem).\(ext)"
                if !usedFilenames.insert(filename.lowercased()).inserted {
                    var duplicate = 2
                    filename = "\(stem)-\(duplicate).\(ext)"
                    while !usedFilenames.insert(filename.lowercased()).inserted {
                        duplicate += 1
                        filename = "\(stem)-\(duplicate).\(ext)"
                    }
                }

                let destination = folder.appendingPathComponent(filename)
                let digest = SHA256.hash(data: Data(item.key.utf8)).map { String(format: "%02x", $0) }.joined()
                let legacyDestination = folder.appendingPathComponent(digest).appendingPathExtension(ext)
                let singleRedditPostID = (media.count == 1 && mediaOverrides[post.id] == nil && xFetishVideos[post.id] == nil && xMegaDriveVideos[post.id] == nil) ? post.id : nil
                let isOnRemote = remote?.containsCandidateFile(
                    fileName: filename,
                    redditSinglePostID: singleRedditPostID,
                    redditSinglePostTitle: post.title
                ) == true

                if fm.fileExists(atPath: destination.path) || isOnRemote {
                    skippedExisting += 1
                    if fm.fileExists(atPath: legacyDestination.path) {
                        try? fm.removeItem(at: legacyDestination)
                        renamedExisting = true
                    }
                } else if fm.fileExists(atPath: legacyDestination.path) {
                    try? fm.moveItem(at: legacyDestination, to: destination)
                    MediaMetadata.move(from: legacyDestination, to: destination)
                    renamedExisting = true
                } else {
                    let postLink = BinaryMetadata.postLink(postID: post.id, link: post.link)
                    // Les parcours qui surchargent les médias (TikTok,
                    // Instagram) cléfient leurs tables par l'identifiant de
                    // publication, qui est ici l'identifiant de post : la
                    // recherche par URL ne trouvait rien et les en-têtes
                    // anti-hotlink (UA, Referer) n'étaient jamais attachés.
                    let xmdEntry = xMegaDriveVideos[post.id]
                    downloads.append(Download(media: item, destination: destination, postDate: post.publishedAt, author: author, postLink: postLink, headers: mediaHeaders[post.id], xFetishVideo: xFetishVideos[post.id], xMegaDriveVideo: xmdEntry?.video, xMegaDriveResolved: xmdEntry?.resolved, mirrors: mediaMirrors[post.id] ?? []))
                }
            }
        }
        if skippedExisting > 0 || skippedSeen > 0 || skippedFilter > 0 {
            LogCenter.info(L("Déjà là : \(skippedExisting) fichiers, \(skippedSeen) médias déjà vus, \(skippedFilter) écartés par les filtres.", "Already here: \(skippedExisting) files, \(skippedSeen) media seen, \(skippedFilter) filtered out."))
        }
        if renamedExisting { reload() }
        return (downloads, skippedExisting)
    }

    /// Nature d'un média candidat, pour les filtres. Une vidéo Reddit ou
    /// X-Fetish est une vidéo ; un GIF animé X arrive en `.mp4` et compte comme
    /// vidéo, faute d'information contraire dans le flux.
    private static func mediaKind(for media: Media, xFetishVideo: Bool) -> DownloadFilter.MediaKind {
        if xFetishVideo { return .video }
        switch media {
        case .redditVideo: return .video
        case .redgifs: return .gif
        case .direct(let url):
            let ext = url.pathExtension.lowercased()
            if ["mp4", "mov", "m4v"].contains(ext) { return .video }
            if ext == "gif" { return .gif }
            return .image
        }
    }

    /// Relance bornée sur erreur transitoire (réseau mobile instable) :
    /// 3 essais max, backoff 2s/4s. Le 429 est exclu : il est déjà converti en
    /// `NetworkError.limited` par `Network.check` et n'est jamais réessayé.
    /// La règle elle-même est testée dans `RetryPolicy`.
    private func saveWithRetry(_ item: Download) async throws {
        var attempt = 0
        while true {
            do {
                return try await save(item)
            } catch {
                guard RetryPolicy.shouldRetry(error, attempt: attempt) else { throw error }
                attempt += 1
                LogCenter.net(L("Réseau instable, nouvel essai \(attempt)/2 pour \(item.destination.lastPathComponent)…", "Unstable network, retry \(attempt)/2 for \(item.destination.lastPathComponent)…"))
                try await Task.sleep(for: RetryPolicy.delay(forAttempt: attempt))
            }
        }
    }

    /// Un média supprimé ou inaccessible (ex. HTTP 404 ou 403 vidéo après
    /// renouvellement) ne doit pas annuler tout le parcours : on le
    /// comptabilise et on continue avec les autres. Seules l'annulation, les
    /// erreurs de flux RSS et un HTTP 429 restent fatales.
    private func saveIgnoringInaccessible(_ item: Download) async throws {
        do {
            let saved = try await DownloadFailurePolicy.attempt {
                do { try await self.saveWithRetry(item) }
                catch {
                    if !Task.isCancelled && !DownloadFailurePolicy.isCancellation(error) && !DownloadFailurePolicy.isTransient(error) {
                        LogCenter.net("\(item.destination.lastPathComponent) : \(error.localizedDescription)")
                    }
                    throw error
                }
            }
            if !saved {
                failed += 1
                LogCenter.info(L("Média inaccessible, ignoré : \(item.destination.lastPathComponent).", "Inaccessible media, skipped: \(item.destination.lastPathComponent)."))
                recordFailure(item)
                // Une rafale de refus CDN veut dire session morte : lever
                // l'erreur arrête le lot avant 200 requêtes vouées au 403.
                if tikTokCDNRefusals >= Self.tikTokCDNRefusalLimit {
                    tikTokCDNRefusals = 0
                    throw TikTokError.cdnRefused
                }
            }
        } catch {
            if !Task.isCancelled && !DownloadFailurePolicy.isCancellation(error) {
                LogCenter.err("\(item.destination.lastPathComponent) : \(error.localizedDescription)")
            }
            throw error
        }
    }

    /// Un refus CDN ne compte vers la garde du lot que pendant un parcours
    /// TikTok (`webFetch` branché) : l'échec d'une autre source dans un autre
    /// contexte n'interrompt pas un lot TikTok.
    private func tikTokCatchCDNRefusal() {
        guard tikTokWebFetch != nil else { return }
        tikTokCDNRefusals += 1
    }

    /// Code de refus à retenir pour un média TikTok en échec, ou `nil` quand
    /// l'erreur ne relève pas des replis TikTok (source étrangère, annulation,
    /// quota).
    ///
    /// Deux formes comptent : un refus HTTP franc (`NetworkError.refused`,
    /// 400/401/403) et une réponse qui n'est pas un média
    /// (`NetworkError.invalid`) — c'est le cas d'une URL `www.tiktok.com/…`
    /// morte qui répond du HTML, et celui d'un nœud qui sert une page d'erreur
    /// avec un code 200. Sans cette seconde forme, le repli WebView n'était
    /// jamais atteint.
    private static func tikTokRefusalCode(_ error: Error, media url: URL) -> Int? {
        // Hote non TikTok : la question ne se pose pas (Reddit, RedGIFs…).
        guard TikTokWeb.isMediaHost(url) else { return nil }
        if DownloadFailurePolicy.isCancellation(error) { return nil }
        if case NetworkError.limited = error { return nil }
        if case NetworkError.refused(let code) = error {
            return (code == 400 || code == 401 || code == 403) ? code : nil
        }
        if case NetworkError.invalid = error { return 403 }
        return nil
    }

    /// Ajoute un média en échec au journal persistant. L'échec était muet :
    /// compté « ignoré » puis oublié, et le média marqué vu n'était jamais
    /// réévalué. Le journal le garde visible et retentable en un geste.
    private func recordFailure(_ item: Download) {
        guard let canonical = currentCanonical, let folder = currentFolder else { return }
        let sourceURL: String?
        if item.xFetishVideo != nil || item.xMegaDriveVideo != nil {
            sourceURL = nil
        } else if case .direct(let url) = item.media {
            sourceURL = url.absoluteString
        } else {
            sourceURL = nil
        }
        FailureJournal.shared.record(FailureEntry(
            collectionID: canonical,
            folderName: folder.lastPathComponent,
            filename: item.destination.lastPathComponent,
            sourceURL: sourceURL,
            headers: item.headers,
            author: item.author,
            error: L("Média inaccessible ou non enregistré", "Media unavailable or unsaved")))
    }

    /// Nouvel essai manuel depuis le journal : l'adresse directe est
    /// redemandée telle quelle, avec les en-têtes d'origine, vers le même
    /// dossier et le même nom de fichier. Une réussite retire l'entrée du
    /// journal ; un nouvel échec rafraîchit sa date.
    func retryFailures(_ entries: [FailureEntry]) {
        guard !running, !entries.isEmpty else { return }
        let retryable = entries.filter { $0.sourceURL != nil }
        let others = entries.filter { $0.sourceURL == nil }
        if !others.isEmpty {
            LogCenter.info(L("\(others.count) échecs sans adresse directe : relance leur collection pour les retenter.",
                             "\(others.count) failures without a direct address: rescan their collection to retry them."))
        }
        guard !retryable.isEmpty else { return }
        running = true
        stopping = false
        status = L("Nouvel essai : \(retryable.count) médias…", "Retrying: \(retryable.count) media…")
        task = Task {
            defer { running = false; stopping = false; task = nil }
            var resolved: [UUID] = []
            var fresh = 0
            for entry in retryable {
                if Task.isCancelled { break }
                guard let raw = entry.sourceURL, let url = URL(string: raw), url.scheme == "https" else { continue }
                let folder = root.appendingPathComponent(entry.folderName, isDirectory: true)
                let destination = folder.appendingPathComponent(entry.filename)
                guard !fm.fileExists(atPath: destination.path) else {
                    resolved.append(entry.id)
                    continue
                }
                do {
                    let temporary = try await network.download(url, headers: entry.headers)
                    do {
                        try Task.checkCancellation()
                    } catch {
                        try? fm.removeItem(at: temporary)
                        throw error
                    }
                    let author = entry.author
                    try await Task.detached(priority: .utility) {
                        let fm = FileManager.default
                        defer { try? fm.removeItem(at: temporary) }
                        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
                        try fm.moveItem(at: temporary, to: destination)
                        MediaMetadata(downloadedAt: Date(), postDate: nil, author: author.isEmpty ? nil : author, postLink: nil).save(for: destination)
                    }.value
                    resolved.append(entry.id)
                    fresh += 1
                    LogCenter.info(L("Nouvel essai réussi : \(entry.filename).", "Retry succeeded: \(entry.filename)."))
                } catch {
                    if DownloadFailurePolicy.isCancellation(error) { break }
                    LogCenter.err(L("Nouvel essai échoué : \(entry.filename) : \(error.localizedDescription).", "Retry failed: \(entry.filename): \(error.localizedDescription)."))
                    FailureJournal.shared.record(FailureEntry(
                        collectionID: entry.collectionID,
                        folderName: entry.folderName,
                        filename: entry.filename,
                        sourceURL: entry.sourceURL,
                        headers: entry.headers,
                        author: entry.author,
                        error: error.localizedDescription))
                }
            }
            FailureJournal.shared.remove(ids: resolved)
            count += fresh
            status = Task.isCancelled
                ? L("Arrêté", "Stopped")
                : fresh == 0
                    ? L("Aucun échec réparé", "No failure repaired")
                    : L("\(fresh) médias récupérés", "\(fresh) media recovered")
            if fresh > 0 { reload() }
        }
    }

    private func save(_ item: Download) async throws {
        try Task.checkCancellation()
        active += 1
        defer { active -= 1 }
        let progressID = UUID().uuidString
        defer { transferUnit?.inFlight.removeValue(forKey: progressID) }
        let temporary: URL
        let metadataEmbedded: Bool
        if let video = item.xFetishVideo {
            transferUnit?.inFlight[progressID] = 0
            // Anti-hotlink : le stockage exige le Referer de la page vidéo.
            let headers = XFetishAPI.headers(referer: video.url, accept: XFetishAPI.videoAccept)
            temporary = try await XFetishVideos.download(video, page: { url in
                try await self.network.data(url, headers: headers)
            }, transfer: { url, attempt in
                // Premier essai avec les morceaux choisis, second essai propre
                // en connexion unique avec une URL fraîche.
                let segments = attempt == 0 ? self.sessionSegments : 1
                return try await self.network.downloadXFetishVideo(url, segments: segments, headers: headers,
                    progress: { received, total in
                        Task { @MainActor in self.recordVideoProgress(progressID, received: received, total: total) }
                    })
            })
            metadataEmbedded = false
        } else if let video = item.xMegaDriveVideo {
            transferUnit?.inFlight[progressID] = 0
            let pageHeaders = XMegaDriveAPI.headers(referer: video.url, accept: "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8")
            let videoHeaders = XMegaDriveAPI.headers(referer: video.url, accept: XMegaDriveAPI.videoAccept)
            let downloaded = try await XMegaDriveVideos.download(video, initial: item.xMegaDriveResolved, page: { url in
                try await self.network.data(url, headers: pageHeaders)
            }, transfer: { url, attempt in
                let segments = attempt == 0 ? self.sessionSegments : 1
                return try await self.network.downloadXMegaDriveVideo(url, segments: segments, headers: videoHeaders,
                    progress: { received, total in
                        Task { @MainActor in self.recordVideoProgress(progressID, received: received, total: total) }
                    })
            })
            temporary = downloaded.file
            metadataEmbedded = false
        } else {
            let resolved = try await resolveAndDownload(
                item.media, headers: item.headers, mirrors: item.mirrors,
                author: item.author, postLink: item.postLink)
            temporary = resolved.url
            metadataEmbedded = resolved.metadataEmbedded
        }
        defer { try? fm.removeItem(at: temporary) }
        try Task.checkCancellation()
        if downloadFilter.minimumBytes > 0 {
            let tempBytes = Int64((try? temporary.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0)
            if tempBytes > 0, tempBytes < downloadFilter.minimumBytes {
                LogCenter.info(L("Ignoré (< taille min) : \(item.destination.lastPathComponent).", "Skipped (< min size): \(item.destination.lastPathComponent)."))
                return
            }
        }
        let destination = item.destination
        let postDate = item.postDate
        let author = item.author
        let postLink = item.postLink
        let (size, fileDate, searchEntry) = try await Task.detached(priority: .utility) { () -> (Int64, Date?, String?) in
            let fm = FileManager.default
            try fm.moveItem(at: temporary, to: destination)
            if !metadataEmbedded {
                // Étiquette binaire visible Windows (Auteurs/Commentaires) : fail-safe,
                // jamais de token privé, GIF/WebP ignorés. Ne fait jamais échouer le save.
                await Self.embedBinaryMetadata(at: destination, author: author, postLink: postLink)
            }
            // Tri par date du post dans Fichiers/Photos : le fichier porte la
            // date du post (la date de téléchargement reste dans le sidecar).
            // Reposée après l'injection car la réécriture peut la réinitialiser.
            if let postDate {
                try? fm.setAttributes([.creationDate: postDate, .modificationDate: postDate], ofItemAtPath: destination.path)
            }
            let metadata = MediaMetadata(downloadedAt: Date(), postDate: postDate, author: author.isEmpty ? nil : author, postLink: postLink)
            metadata.save(for: destination)
            let parts = [metadata.author, metadata.postLink].compactMap { $0 }
            let searchEntry = parts.isEmpty ? nil : parts.joined(separator: " ").lowercased()
            // Une seule lecture des attributs, réutilisée pour le total et pour la
            // table de tri : `files.insert` seul laisserait le tri par date ou par
            // taille sans entrée pour ce fichier.
            let attributes = try? destination.resourceValues(forKeys: [.fileSizeKey, .creationDateKey])
            let size = Int64(attributes?.fileSize ?? 0)
            return (size, attributes?.creationDate, searchEntry)
        }.value
        try Task.checkCancellation()
        let resolvedDate = postDate ?? fileDate
        files.insert(destination, at: 0)
        totalBytes += size
        fileSizes[destination] = size
        if let resolvedDate { fileDates[destination] = resolvedDate }
        if let searchEntry { searchIndex[destination] = searchEntry }
        if reloadTask != nil {
            pendingSavedDuringReload.append((url: destination, size: size, date: resolvedDate ?? Date(), searchEntry: searchEntry))
        }
        scheduleGalleryOrderingDuringRun()
        count += 1
        LogCenter.info(L("Gardé : \(destination.lastPathComponent) (\(count)/\(discovered)).", "Kept: \(destination.lastPathComponent) (\(count)/\(discovered))."))
    }

    /// Injection binaire fail-safe : JPG/PNG via EXIF sans recompression,
    /// MP4/MOV via Passthrough. Retourne toujours, ne throw jamais.
    /// nonisolated : gros travail fichier hors Main pour ne pas geler l'écran (décision Jev A).
    nonisolated private static func embedBinaryMetadata(at url: URL, author: String, postLink: String?) async {
        guard BinaryMetadata.supportsExtension(url.pathExtension) else { return }
        if Task.isCancelled { return }
        let payload = BinaryMetadata.payload(author: author, postLink: postLink)
        guard !payload.author.isEmpty || payload.comment != nil else { return }
        let ext = url.pathExtension.lowercased()
        if ["jpg", "jpeg", "png"].contains(ext) {
            tagImage(at: url, author: payload.author, comment: payload.comment)
        } else if ["mp4", "mov", "m4v"].contains(ext) {
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
            guard size <= 200_000_000 else { return }
            await tagMovie(at: url, author: payload.author, comment: payload.comment)
        }
    }

    nonisolated private static func tagImage(at url: URL, author: String, comment: String?) {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let type = CGImageSourceGetType(source) else { return }
        let metadata = CGImageMetadataCreateMutable()
        if !author.isEmpty,
           let tag = CGImageMetadataTagCreate(kCGImageMetadataNamespaceTIFF, kCGImageMetadataPrefixTIFF, kCGImagePropertyTIFFArtist, .string, author as CFString) {
            CGImageMetadataSetTagWithPath(metadata, nil, "tiff:Artist" as CFString, tag)
        }
        if let comment, !comment.isEmpty,
           let tag = CGImageMetadataTagCreate(kCGImageMetadataNamespaceExif, kCGImageMetadataPrefixExif, kCGImagePropertyExifUserComment, .string, comment as CFString) {
            CGImageMetadataSetTagWithPath(metadata, nil, "exif:UserComment" as CFString, tag)
        }
        let options: [String: Any] = [
            kCGImageDestinationMetadata as String: metadata,
            kCGImageDestinationMergeMetadata as String: true
        ]
        let ext = url.pathExtension.isEmpty ? "jpg" : url.pathExtension
        let temp = url.deletingLastPathComponent()
            .appendingPathComponent("." + UUID().uuidString)
            .appendingPathExtension(ext)
        let written: Bool = {
            guard let destination = CGImageDestinationCreateWithURL(temp as CFURL, type, 1, nil) else { return false }
            var error: Unmanaged<CFError>?
            let ok = withUnsafeMutablePointer(to: &error) { ptr in
                CGImageDestinationCopyImageSource(destination, source, options as CFDictionary, ptr)
            }
            return ok
        }()
        guard written else {
            try? FileManager.default.removeItem(at: temp)
            return
        }
        do {
            try MediaFileReplacement.replace(url, with: temp)
        } catch {
            try? FileManager.default.removeItem(at: temp)
        }
    }

    nonisolated private static func movieMetadataItems(author: String, comment: String?) -> [AVMetadataItem] {
        var items: [AVMetadataItem] = []
        if !author.isEmpty {
            let artist = AVMutableMetadataItem()
            artist.identifier = .commonIdentifierArtist
            artist.value = String(author.prefix(256)) as NSString
            items.append(artist.copy() as! AVMetadataItem)
        }
        if let comment, !comment.isEmpty {
            let value = String(comment.prefix(2048)) as NSString
            let description = AVMutableMetadataItem()
            description.identifier = .commonIdentifierDescription
            description.value = value
            items.append(description.copy() as! AVMetadataItem)
            let userComment = AVMutableMetadataItem()
            userComment.identifier = .iTunesMetadataUserComment
            userComment.value = value
            items.append(userComment.copy() as! AVMetadataItem)
        }
        return items
    }

    nonisolated private static func tagMovie(at url: URL, author: String, comment: String?) async {
        let items = movieMetadataItems(author: author, comment: comment)
        guard !items.isEmpty else { return }
        let asset = AVURLAsset(url: url)
        guard let export = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetPassthrough) else { return }
        let ext = url.pathExtension.lowercased()
        export.outputFileType = ext == "mov" ? .mov : .mp4
        let temp = url.deletingLastPathComponent().appendingPathComponent("." + UUID().uuidString).appendingPathExtension(ext.isEmpty ? "mp4" : ext)
        export.outputURL = temp
        export.metadata = items
        await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                export.exportAsynchronously { continuation.resume() }
            }
        } onCancel: {
            export.cancelExport()
        }
        guard export.status == .completed else { try? FileManager.default.removeItem(at: temp); return }
        if Task.isCancelled { try? FileManager.default.removeItem(at: temp); return }
        do {
            try MediaFileReplacement.replace(url, with: temp)
        } catch {
            try? FileManager.default.removeItem(at: temp)
        }
    }

    private func redgifsToken() async throws -> String {
        if let token, Date().timeIntervalSince(tokenDate) < 1800 { return token }
        // Décision Jev A bug 11 : si la tâche précédente a été annulée (Stop),
        // on l'oublie et on recrée proprement au lieu de rejouer l'annulation.
        if let existing = tokenTask {
            do {
                return try await existing.value
            } catch is CancellationError {
                tokenTask = nil
            } catch {
                throw error
            }
        }
        let request = Task { @MainActor in
            struct Auth: Decodable { let token: String }
            let data = try await network.data(URL(string: "https://api.redgifs.com/v2/auth/temporary")!)
            return try JSONDecoder().decode(Auth.self, from: data).token
        }
        tokenTask = request
        do {
            let result = try await request.value
            token = result; tokenDate = Date()
            tokenTask = nil
            return result
        } catch {
            if request.isCancelled { tokenTask = nil }
            else { tokenTask = nil }
            throw error
        }
    }
    private func downloadRedgifs(id: String) async throws -> URL {
        let shortID = String(id.prefix(12))
        LogCenter.net(L("RedGIFs : fiche \(shortID)…", "RedGIFs: entry \(shortID)…"))
        let bearer = try await redgifsToken()
        struct Response: Decodable { struct Gif: Decodable { struct URLs: Decodable { let hd: URL?; let sd: URL? }; let urls: URLs }; let gif: Gif }
        let data = try await network.data(RedgifsAPI.gifURL(id: id), bearer: bearer, headers: RedgifsAPI.headers(id: id))
        let urls = try JSONDecoder().decode(Response.self, from: data).gif.urls
        LogCenter.net(L("RedGIFs \(shortID) : HD \(urls.hd != nil ? "oui" : "non"), SD \(urls.sd != nil ? "oui" : "non").", "RedGIFs \(shortID): HD \(urls.hd != nil ? "yes" : "no"), SD \(urls.sd != nil ? "yes" : "no")."))
        let candidates = QualityPolicy.redgifsCandidates(hd: urls.hd, sd: urls.sd)
            .filter { url in
                guard let host = url.host else { return false }
                return host == "redgifs.com" || host.hasSuffix(".redgifs.com")
            }
            .map { url in (label: url.path.lowercased().contains("-mobile") ? "SD" : "HD", url: url) }
        guard !candidates.isEmpty else {
            throw NetworkError.invalid(L("Média RedGIFs indisponible.", "RedGIFs media unavailable."))
        }
        return try await OrderedFallback.first(candidates) { candidate in
            LogCenter.net(L("RedGIFs \(shortID) : essai \(candidate.label)…", "RedGIFs \(shortID): trying \(candidate.label)…"))
            return try await self.network.download(candidate.url, headers: RedgifsAPI.headers(id: id))
        }
    }
    private func resolveAndDownload(_ media: Media, headers: [String: String]? = nil,
                                    mirrors: [URL] = [],
                                    author: String = "",
                                    postLink: String? = nil) async throws -> (url: URL, metadataEmbedded: Bool) {
        switch media {
        case .direct(let url):
            LogCenter.net(L("Direct : \(url.host ?? "serveur")…", "Direct: \(url.host ?? "server")…"))
            do {
                let saved = try await network.download(url, headers: headers)
                tikTokCDNRefusals = 0
                return (saved, false)
            } catch {
                // Repli général sur refus 403/404, quelle que soit la source :
                // d'abord les miroirs déclarés pour ce post (ex. source
                // `preview.redd.it` full-res d'un post Reddit), puis la
                // réécriture d'hôte `i.redd.it` → `preview.redd.it` (depuis
                // novembre 2026, i.redd.it répond 404 aux non-navigateurs).
                let genericRefusal: Bool = {
                    if case NetworkError.refused(let code) = error { return code == 403 || code == 404 }
                    return false
                }()
                if genericRefusal || Self.tikTokRefusalCode(error, media: url) != nil {
                    for candidate in mirrors + RedditCDN.fallbacks(for: url) where candidate != url {
                        LogCenter.net(L("Miroir \(candidate.host ?? "CDN")…", "Mirror \(candidate.host ?? "CDN")…"))
                        do {
                            let saved = try await network.download(candidate, headers: headers)
                            tikTokCDNRefusals = 0
                            return (saved, false)
                        } catch { continue }
                    }
                }
                // Toute défaillance d'un média TikTok passe par les replis. Le
                // refus CDN (403) n'est pas le seul cas : une URL morte
                // (`www.tiktok.com/aweme/v1/play/` répond du HTML) échoue en
                // `NetworkError.invalid`, et ce cas sortait auparavant de ce
                // `catch` sans jamais tenter la WebView — c'est précisément ce
                // qui masquait le repli dans le journal. Les sources autres que
                // TikTok gardent leur erreur d'origine.
                guard let code = Self.tikTokRefusalCode(error, media: url) else { throw error }
                // Repli TikTok : le CDN refuse le client URLSession mais sert
                // la même URL au vrai navigateur — d'abord le fetch de la page,
                // puis une navigation complète (WKDownload) conduite par WebKit
                // lui-même : cookies, UA et en-têtes Sec-Fetch du lecteur.
                if let webFetch = tikTokWebFetch {
                    LogCenter.net(L("TikTok : direct refusé (HTTP \(code)), essai depuis la page TikTok…",
                                   "TikTok: direct refused (HTTP \(code)), trying from the TikTok page…"))
                    if let data = await webFetch(url), !data.isEmpty {
                        let temporary = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
                        try data.write(to: temporary)
                        tikTokCDNRefusals = 0
                        return (temporary, false)
                    }
                }
                if let browserDownload = tikTokWebDownload {
                    LogCenter.net(L("TikTok : essai par navigation dans la WebView…",
                                    "TikTok: trying a download through the WebView…"))
                    if let data = await browserDownload(url), !data.isEmpty {
                        let temporary = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
                        try data.write(to: temporary)
                        tikTokCDNRefusals = 0
                        return (temporary, false)
                    }
                }
                tikTokCatchCDNRefusal()
                throw NetworkError.refused(code)
            }
        case .redgifs(let id):
            do {
                return (try await downloadRedgifs(id: id), false)
            } catch NetworkError.refused(let code) where code == 401 {
                // Token expiré entre le cache et l'appel : un seul refresh + nouvel essai.
                LogCenter.net(L("RedGIFs : session expirée, nouvel essai…", "RedGIFs: session expired, retrying…"))
                token = nil
                return (try await downloadRedgifs(id: id), false)
            }
        case .redditVideo(let base):
            LogCenter.net(L("Vidéo Reddit : manifeste \(base.host ?? "serveur")…", "Reddit video: manifest \(base.host ?? "server")…"))
            let manifest = base.appendingPathComponent("DASHPlaylist.mpd")
            let tracks = try DASHParser.parse(try await network.data(manifest), relativeTo: manifest)
            guard tracks.video.host == base.host, tracks.audio == nil || tracks.audio?.host == base.host else { throw NetworkError.invalid(L("Manifest vidéo inattendu.", "Unexpected video manifest.")) }
            let video = try await network.download(tracks.video)
            guard let audioURL = tracks.audio else {
                LogCenter.info(L("Vidéo sans piste son, gardée telle quelle.", "Video without audio track, kept as is."))
                return (video, false)
            }
            defer { try? fm.removeItem(at: video) }
            LogCenter.net(L("Vidéo + son : assemblage…", "Video + audio: merging…"))
            let audio = try await network.download(audioURL)
            defer { try? fm.removeItem(at: audio) }
            let merged = try await merge(video: video, audio: audio)
            return (merged, false)
        }
    }
    nonisolated private func merge(video: URL, audio: URL) async throws -> URL {
        let fm = FileManager.default
        let composition = AVMutableComposition()
        let v = AVURLAsset(url: video), a = AVURLAsset(url: audio)
        guard let sourceV = try await v.loadTracks(withMediaType: .video).first,
              let sourceA = try await a.loadTracks(withMediaType: .audio).first,
              let targetV = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid),
              let targetA = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) else { throw NetworkError.invalid(L("Pistes vidéo/audio illisibles.", "Unable to read video/audio tracks.")) }
        let durationV = try await v.load(.duration), durationA = try await a.load(.duration)
        try targetV.insertTimeRange(CMTimeRange(start: .zero, duration: durationV), of: sourceV, at: .zero)
        try targetA.insertTimeRange(CMTimeRange(start: .zero, duration: CMTimeMinimum(durationV, durationA)), of: sourceA, at: .zero)
        targetV.preferredTransform = try await sourceV.load(.preferredTransform)
        let output = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension("mp4")
        guard let export = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetPassthrough) else { throw NetworkError.invalid(L("Assemblage vidéo indisponible.", "Video merging unavailable.")) }
        export.outputURL = output; export.outputFileType = .mp4
        await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in export.exportAsynchronously { continuation.resume() } }
        } onCancel: {
            export.cancelExport()
        }
        guard export.status == .completed else { try? fm.removeItem(at: output); throw export.error ?? NetworkError.invalid(L("Échec de l’assemblage vidéo.", "Video merging failed.")) }
        if Task.isCancelled { try? fm.removeItem(at: output); throw CancellationError() }
        return output
    }

    // MARK: - Sonde de fraîcheur kDrive vs site source

    /// Noms des fichiers actuellement stockés sur l'appareil pour le dossier
    /// local d'une collection (`CollectionFiles.scan` hors fil principal).
    func localFileNames(forFolderName folderName: String) async -> [String] {
        let urls = await localFileURLs(forFolderName: folderName)
        return urls.map(\.lastPathComponent)
    }

    /// URLs des fichiers médias actuellement stockés localement pour une collection.
    func localFileURLs(forFolderName folderName: String) async -> [URL] {
        let folder = root.appendingPathComponent(folderName, isDirectory: true)
        return await Task.detached(priority: .utility) {
            (try? CollectionFiles.scan(folder).files) ?? []
        }.value
    }

    /// Lit uniquement la première page (tête du flux) d'une source pour
    /// comparer ses médias récents au contenu du dossier sur kDrive, sans
    /// télécharger aucun fichier ni modifier les points de reprise.
    func probeSourceHeadItems(for source: FeedSource) async throws -> [KDriveSourceItem] {
        try Task.checkCancellation()
        switch source {
        case .user, .subreddit:
            let posts = try await fetchPosts(source: source, privateFeed: nil, after: nil)
            return KDriveSourceItem.fromRedditPosts(posts)

        case .saved(let username):
            let feed = username.isEmpty
                ? try await network.savedFeed()
                : try await network.savedFeed(username: username)
            let posts = try await fetchPosts(source: .saved(feed.username), privateFeed: feed, after: nil)
            return KDriveSourceItem.fromRedditPosts(posts)

        case .redditPosts(let target):
            return target.posts.map { .redditPost(id: $0.id, title: "") }

        case .xMegaDrive:
            return []

        case .redgifsUser(let username):
            let response = try await fetchRedgifsUserPage(username: username, page: 1)
            return KDriveSourceItem.fromRedgifsIDs(response.gifs.map(\.id))

        case .redgifsTag(let tag):
            let response = try await fetchRedgifsSearchPage(tag: tag, page: 1)
            return KDriveSourceItem.fromRedgifsIDs(response.gifs.map(\.id))

        case .redgifsGif(let id):
            return KDriveSourceItem.fromRedgifsIDs([id])

        case .twitterUser(let username):
            guard await XSession.shared.hasSession else { throw XTwitterError.loginRequired }
            let userID = try await fetchXUserID(username: username)
            let data = try await fetchXMediaPage(userID: userID, cursor: nil)
            let page = try XTwitterMedia.parseMediaPage(data)
            return KDriveSourceItem.fromXPosts(page.posts)

        case .twitterSaved(let account):
            guard await XSession.shared.hasSession else { throw XTwitterError.loginRequired }
            // Les signets appartiennent à la session courante : ne pas comparer
            // le dossier d'un ancien compte avec les signets du nouveau.
            if let current = await XSession.shared.userID(), current != account { return [] }
            let page = try await fetchXBookmarksPage(cursor: nil)
            return KDriveSourceItem.fromXPosts(page.posts)

        case .tiktokUser(let username):
            guard await TikTokSession.shared.hasSession else { throw TikTokError.loginRequired }
            let profileURL = TikTokAPI.profileURL(username: username)
            let headers = TikTokAPI.headers(referer: profileURL)
            let profile = try TikTokWeb.parseProfile(try await network.data(profileURL, headers: headers))
            if !profile.posts.isEmpty {
                return KDriveSourceItem.fromTikTokPosts(profile.posts)
            }
            let desktopURL = TikTokAPI.desktopItemListURL(secUid: profile.secUid, cursor: 0)
            let desktopHeaders = TikTokAPI.headers(referer: profileURL, browserAgent: TikTokAPI.desktopUserAgent)
            if let data = try? await network.data(desktopURL, headers: desktopHeaders),
               let page = try? TikTokWeb.parseItemList(data),
               !page.posts.isEmpty {
                return KDriveSourceItem.fromTikTokPosts(page.posts)
            }
            let paginator = TikTokWebPaginator()
            defer { paginator.close() }
            guard await paginator.start(username: username),
                  let data = await paginator.nextPage() else {
                return []
            }
            let page = try TikTokWeb.parseItemList(data)
            return KDriveSourceItem.fromTikTokPosts(page.posts)

        case .tiktokVideo(let ref):
            if let postID = ref.postID {
                return [.tikTokMedia(storageKey: "tkv-\(postID)", title: "")]
            }
            return []

        case .tiktokSaved:
            guard await TikTokSession.shared.hasSession else { throw TikTokError.loginRequired }
            return []

        case .instagramUser(let username):
            let pageURL = InstagramAPI.profilePageURL(username: username)
            let sessionCookies = await InstagramSession.shared.cookieHeader(for: pageURL)
            let pageHTML: (data: Data, headers: [String: String])
            do {
                pageHTML = try await network.dataAndHeaders(
                    pageURL,
                    headers: InstagramAPI.pageHeaders(referer: pageURL, sessionCookies: sessionCookies)
                )
            } catch NetworkError.refused(let code) where code == 404 || code == 401 {
                throw InstagramError.unknownAccount
            } catch NetworkError.refused(let code) where code == 403 || code == 429 {
                throw InstagramError.loginRequired
            }
            guard let tokens = InstagramAPI.tokens(inHTML: pageHTML.data, cookies: pageHTML.headers["set-cookie"]) else {
                throw InstagramError.invalidResponse
            }
            let relay = await instagramRelayOperation(pageHTML: pageHTML.data, referer: pageURL)
            let page: InstagramPage
            do {
                page = try await instagramPostsPage(
                    tokens: tokens,
                    username: username,
                    referer: pageURL,
                    cursor: nil,
                    sessionCookies: sessionCookies,
                    relay: relay
                )
            } catch InstagramError.rateLimited, InstagramError.invalidResponse {
                if sessionCookies != nil,
                   let profile = try? await instagramProfileInfo(
                       username: username,
                       referer: pageURL,
                       sessionCookies: sessionCookies
                   ) {
                    page = profile
                } else {
                    page = try InstagramWeb.parseCrawlerPage(
                        try await network.data(pageURL, headers: InstagramAPI.crawlerHeaders())
                    )
                }
            }
            return KDriveSourceItem.fromInstagramPosts(page.posts)

        case .xFetish(let target):
            if !target.videos.isEmpty || !target.albums.isEmpty {
                return KDriveSourceItem.fromXFetish(albums: target.albums, videos: target.videos)
            }
            guard let modelName = target.model else { return [] }
            var albums: [XFetishAlbums.Album] = []
            var videos: [XFetishVideos.Video] = []
            if xFetishMediaKind.includesImages {
                let data = try await network.data(XFetishAlbums.listingURL(model: modelName, page: 1))
                albums = try XFetishAlbums.parseListing(data, model: modelName, page: 1).albums
            }
            if xFetishMediaKind.includesVideos {
                let data = try await network.data(XFetishVideos.listingURL(model: modelName, page: 1))
                videos = try XFetishVideos.parseListing(data, model: modelName, page: 1).videos
            }
            return KDriveSourceItem.fromXFetish(albums: albums, videos: videos)
        }
    }
}
