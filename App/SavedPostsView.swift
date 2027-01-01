import SwiftUI
import Observation
import MediaCore
import UIKit
import ImageIO
import AVKit

/// Entrée légère du feed : construite de façon synchrone par simple parse
/// local du HTML (aucun accès réseau). L'original est résolu paresseusement
/// par chaque carte à son apparition (décision Jev C : hybride progressif).
struct SavedFeedEntry: Identifiable {
    let id: String
    let post: Post
    let media: Media?
    let thumbnail: URL?
    let isGallery: Bool
    let galleryID: String?
}

private func savedFeedEntries(from posts: [Post]) -> [SavedFeedEntry] {
    var entries: [SavedFeedEntry] = []
    for post in posts {
        let media = MediaExtractor.extract(post.html)
        let thumbnail = MediaExtractor.previewImage(post.html)
        if !media.isEmpty {
            for (index, m) in media.enumerated() {
                entries.append(SavedFeedEntry(id: "\(post.id)-\(index)", post: post, media: m, thumbnail: thumbnail, isGallery: false, galleryID: nil))
            }
        } else if GalleryFeed.linked(post.html) {
            entries.append(SavedFeedEntry(id: "\(post.id)-gallery", post: post, media: nil, thumbnail: thumbnail, isGallery: true, galleryID: GalleryFeed.linkedID(post.html)))
        }
    }
    return entries
}

/// Réserve de fichiers temporaires du feed : les originaux résolus sont
/// conservés pendant toute la durée du feed (retour arrière instantané,
/// sans retéléchargement) et purgés à la fermeture.
@MainActor @Observable
final class FeedTempBin {
    private(set) var urls: [URL] = []
    func add(_ urls: [URL]) {
        self.urls.append(contentsOf: urls)
        // Décision Jev A bug 12 : borne anti-explosion /tmp (50 derniers gardés).
        while self.urls.count > 50 {
            let old = self.urls.removeFirst()
            try? FileManager.default.removeItem(at: old)
        }
    }
    func clear() {
        for url in urls { try? FileManager.default.removeItem(at: url) }
        urls = []
    }
}

/// Vignette d'une entrée : direct non-vidéo sinon aperçu RSS.
private func feedThumbURL(for entry: SavedFeedEntry) -> URL? {
    if case .direct(let url)? = entry.media, !isVideo(url) { return url }
    return entry.thumbnail
}

/// Cache partagé des originaux préchargés (décision Jev B) : les URLs
/// temporaires résolues sont stockées par entry.id pour que FeedCard
/// réutilise le préchargement sans retélécharger. Les tâches en cours
/// sont dédupliquées : préchargement et carte attendent la même tâche.
@MainActor @Observable
final class FeedPreloadStore {
    @ObservationIgnored private var cache: [String: [URL]] = [:]
    @ObservationIgnored private var tasks: [String: Task<[URL], Error>] = [:]
    @ObservationIgnored private var model: Downloader?
    @ObservationIgnored private var bin: FeedTempBin?

    /// Le store porte model/bin pour que PagedFeed/FeedCard n'aient plus
    /// à observer Downloader (zéro re-rendu lié aux transferts réseau).
    /// Le store ne publie jamais : l'observer ne coûte aucun re-rendu.
    func configure(model: Downloader, bin: FeedTempBin) {
        self.model = model
        self.bin = bin
    }

    func cached(_ id: String) -> [URL]? {
        guard let hit = cache[id] else { return nil }
        if hit.allSatisfy({ FileManager.default.fileExists(atPath: $0.path) }) {
            return hit
        }
        cache.removeValue(forKey: id)
        return nil
    }

    func cancelAll() {
        for task in tasks.values { task.cancel() }
        tasks.removeAll()
        cache.removeAll()
    }

    func thumbData(_ url: URL) async throws -> Data {
        guard let model else { throw NetworkError.invalid(L("Média indisponible.", "Media unavailable.")) }
        return try await model.previewImageData(url)
    }

    func resolve(entry: SavedFeedEntry) async throws -> [URL] {
        guard let model, let bin else { throw NetworkError.invalid(L("Média indisponible.", "Media unavailable.")) }
        if let hit = cached(entry.id) { return hit }
        if let running = tasks[entry.id] { return try await running.value }
        let task = Task<[URL], Error> {
            let list: [Media]
            if let media = entry.media {
                list = [media]
            } else {
                list = try await model.previewGalleryMedia(feedID: entry.post.id, galleryID: entry.galleryID)
            }
            let slots = try await model.previewMediaList(list)
            let urls = slots.compactMap { $0 }
            guard !urls.isEmpty else { throw NetworkError.invalid(L("Média indisponible.", "Media unavailable.")) }
            return urls
        }
        tasks[entry.id] = task
        do {
            let urls = try await task.value
            guard !Task.isCancelled else {
                for url in urls { try? FileManager.default.removeItem(at: url) }
                tasks[entry.id] = nil
                throw CancellationError()
            }
            cache[entry.id] = urls
            bin.add(urls)
            tasks[entry.id] = nil
            return urls
        } catch {
            tasks[entry.id] = nil
            throw error
        }
    }

    /// Précharge les vignettes (cache NSCache) + originaux des entrées
    /// suivantes. Appelé à chaque changement de carte visible.
    func prefetchNext(entries: [SavedFeedEntry], visibleID: SavedFeedEntry.ID?, count: Int) async {
        guard let model, let visibleID, let current = entries.firstIndex(where: { $0.id == visibleID }) else { return }
        for offset in 1...count {
            if Task.isCancelled { return }
            let index = current + offset
            guard entries.indices.contains(index) else { return }
            let entry = entries[index]
            if cache[entry.id] != nil || tasks[entry.id] != nil { continue }
            if let thumbURL = feedThumbURL(for: entry) {
                _ = try? await model.previewImageData(thumbURL)
            }
            if Task.isCancelled { return }
            _ = try? await resolve(entry: entry)
        }
    }
}

struct SavedPostsView: View {
    var model: Downloader
    let onDownloadAll: (String) -> Void

    @State private var session = RedditSession.shared
    @Environment(\.dismiss) private var dismiss
    @State private var posts: [Post]?
    @State private var errorMessage: String?
    @State private var loading = false
    @State private var retryCount = 0
    @State private var showFeed = true



    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if !session.hasSession {
                    VStack(spacing: 12) {
                        Image(systemName: "bookmark.badge.questionmark")
                            .font(.largeTitle).foregroundStyle(DS.onSurfaceMuted)
                        Text(L("Connecte-toi à Reddit dans les Réglages pour voir tes posts sauvegardés.",
                               "Sign in to Reddit in Settings to see your saved posts."))
                            .font(.footnote).foregroundStyle(DS.onSurfaceMuted)
                            .multilineTextAlignment(.center)
                    }
                    .padding(DS.space(6))
                } else if loading || (posts == nil && errorMessage == nil) {
                    VStack(spacing: 10) {
                        ProgressView()
                        Text(L("Chargement des sauvegardés…", "Loading saved posts…"))
                            .font(.footnote).foregroundStyle(DS.onSurfaceMuted)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let errorMessage {
                    VStack(spacing: DS.space(3)) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.largeTitle).foregroundStyle(DS.error)
                        Text(errorMessage)
                            .font(.footnote)
                            .foregroundStyle(DS.onSurfaceMuted)
                            .multilineTextAlignment(.center)
                        Button(L("Réessayer", "Retry")) { retryCount += 1 }
                            .buttonStyle(DSPrimaryButtonStyle())
                    }
                    .padding(DS.space(6))
                } else if let posts {
                    if posts.isEmpty {
                        VStack(spacing: 10) {
                            Image(systemName: "bookmark.slash")
                                .font(.largeTitle).foregroundStyle(DS.onSurfaceMuted)
                            Text(L("Aucun post sauvegardé.",
                                   "No saved posts."))
                                .font(.footnote).foregroundStyle(DS.onSurfaceMuted)
                                .multilineTextAlignment(.center)
                        }
                        .padding(DS.space(6))
                    } else {
                        VStack(spacing: 0) {
                            savedCountBanner
                            if showFeed {
                                SavedFeedView(posts: posts, model: model)
                            } else {
                                List(posts) { post in
                                    SavedPostRow(post: post, model: model)
                                }
                                .listStyle(.insetGrouped)
                            }
                        }
                    }
                }
            }
            .navigationTitle(L("Sauvegardés", "Saved"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark.circle.fill").font(.title3)
                    }
                    .accessibilityLabel(L("Fermer", "Close"))
                }
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        showFeed.toggle()
                    } label: {
                        Image(systemName: showFeed ? "list.bullet" : "play.rectangle.on.rectangle.fill").font(.title3)
                    }
                    .disabled((posts ?? []).isEmpty)
                    .accessibilityLabel(showFeed
                        ? L("Vue liste", "List view")
                        : L("Vue défilement", "Feed view"))
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        onDownloadAll("saved")
                    } label: {
                        Image(systemName: "arrow.down.circle.fill").font(.title3)
                    }
                    .disabled(model.running || !session.hasSession)
                    .accessibilityLabel(L("Tout télécharger", "Download all"))
                }
            }
        }
        .tint(DS.accentEmphasis)
        .errorAlert(errorMessage)
        .task(id: "\(session.hasSession)-\(retryCount)") {
            if session.hasSession, posts == nil { await load() }
        }
    }

    @MainActor private func load() async {
        loading = true
        defer { loading = false }
        errorMessage = nil
        do {
            let result = try await model.previewSavedPosts()
            try Task.checkCancellation()
            posts = result
        } catch {
            guard !Task.isCancelled, !(error is CancellationError) else { return }
            errorMessage = error.localizedDescription
        }
    }

    @ViewBuilder private var savedCountBanner: some View {
        if let canonical = model.collections.first(where: { $0.isSaved })?.id,
           let snapshot = Downloader.savedMediaCount(for: canonical) {
            savedCountBannerText(snapshot)
        }
    }

    private func savedCountBannerText(_ snapshot: SavedMediaCount) -> some View {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .short
        return savedCountText(count: snapshot.count, date: snapshot.computedAt, formatter: formatter)
            .font(.caption)
            .foregroundStyle(DS.onSurfaceMuted)
            .frame(maxWidth: .infinity)
            .padding(.vertical, DS.space(2))
            .background(DS.surface)
    }

    private func savedCountText(count: Int, date: Date, formatter: RelativeDateTimeFormatter) -> Text {
        Text(L("\(count) médias · compté \(formatter.localizedString(for: date, relativeTo: Date()))",
               "\(count) media · counted \(formatter.localizedString(for: date, relativeTo: Date()))"))
    }
}

/// Feed plein écran à défilement vertical (décision Jev A) : paging natif
/// avec préchargement des 5 médias suivants. Les entrées sont affichées
/// immédiatement ; chaque carte résout son original en lazy.
struct SavedFeedView: View {
    let posts: [Post]
    var model: Downloader
    @State private var bin = FeedTempBin()
    @State private var preload = FeedPreloadStore()
    @State private var visibleID: SavedFeedEntry.ID?
    @State private var entries: [SavedFeedEntry] = []

    var body: some View {
        ZStack {
            DS.background.ignoresSafeArea()
            if entries.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "photo.on.rectangle.angled")
                        .font(.largeTitle.weight(.ultraLight)).foregroundStyle(DS.onSurface.opacity(0.4))
                    Text(L("Aucun média à afficher dans le feed.", "No media to show in the feed."))
                        .font(.footnote).foregroundStyle(DS.onSurface.opacity(0.6))
                        .multilineTextAlignment(.center)
                }
                .padding(DS.space(6))
            } else {
                PagedFeed(entries: entries, visibleID: $visibleID, preload: preload)
            }
        }
        .preferredColorScheme(.dark)
        .onDisappear {
            preload.cancelAll()
            bin.clear()
        }
        .task(id: posts.map(\.id)) {
            preload.configure(model: model, bin: bin)
            let fresh = savedFeedEntries(from: posts)
            entries = fresh
            // scrollPosition est la seule source de vérité : on cale
            // visibleID sur la première carte (ou on garde la position
            // si le post est toujours présent après refresh).
            if fresh.first(where: { $0.id == visibleID }) == nil {
                visibleID = fresh.first?.id
            }
        }
        .task(id: visibleID) {
            await preload.prefetchNext(entries: entries, visibleID: visibleID, count: 5)
        }
    }
}

private struct PagedFeed: View {
    let entries: [SavedFeedEntry]
    @Binding var visibleID: SavedFeedEntry.ID?
    var preload: FeedPreloadStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollView(.vertical) {
            LazyVStack(spacing: 0) {
                ForEach(entries) { entry in
                    FeedCard(entry: entry, isActive: entry.id == visibleID, preload: preload)
                        .equatable()
                        .containerRelativeFrame(.vertical)
                        .id(entry.id)
                        .scrollTransition(.animated(.smooth), axis: .vertical) { content, phase in
                            content
                                .scaleEffect(phase.isIdentity ? 1 : 0.97)
                                .opacity(phase.isIdentity ? 1 : 0.7)
                                .saturation(phase.isIdentity ? 1 : 0.9)
                        }
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $visibleID)
        .scrollIndicators(.hidden)
        .animation(reduceMotion ? nil : .smooth(duration: 0.28), value: visibleID)
        .ignoresSafeArea()
    }
}

/// Équatable sur (id, isActive) : avec des ids stables, SwiftUI saute
/// le re-rendu des cartes quand un ancêtre se réévalue (transferts
/// réseau) ; seul le scroll (isActive) ou une nouvelle entrée relance.
private struct FeedCard: View, Equatable {
    let entry: SavedFeedEntry
    let isActive: Bool
    var preload: FeedPreloadStore
    @State private var thumb: UIImage?
    @State private var full: UIImage?
    @State private var videoURL: URL?
    @State private var failed = false
    @State private var errorMessage: String?

    static func ==(lhs: FeedCard, rhs: FeedCard) -> Bool {
        lhs.entry.id == rhs.entry.id && lhs.isActive == rhs.isActive
    }

    private var thumbURL: URL? { feedThumbURL(for: entry) }

    /// Étape d'affichage : pilote le fondu entre vignette / HD / vidéo.
    private var stageKey: String { "\(thumb != nil)-\(full != nil)-\(videoURL != nil)-\(failed)" }

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            DS.background
            if let videoURL {
                AutoPlayVideo(url: videoURL, active: isActive)
                    .transition(.opacity.combined(with: .scale(0.98, anchor: .center)))
            } else if let full {
                Image(uiImage: full).resizable().scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .transition(.opacity.combined(with: .scale(0.98, anchor: .center)))
            } else if let thumb {
                ZStack {
                    Image(uiImage: thumb).resizable().scaledToFit()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    if !failed {
                        VStack(spacing: 8) {
                            Spacer()
                            ProgressView().tint(DS.onSurface)
                            Text(L("Chargement HD…", "Loading HD…"))
                                .font(.caption2).foregroundStyle(DS.onSurface.opacity(0.7))
                            Spacer()
                        }
                    }
                }
                .transition(.opacity)
            } else if failed {
                VStack(spacing: 8) {
                    Image(systemName: "photo").font(.largeTitle).foregroundStyle(DS.onSurface.opacity(0.4))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ProgressView().tint(DS.onSurface)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(entry.post.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(DS.onSurface)
                    .lineLimit(3)
                    .shadow(radius: 2)
                if let date = entry.post.publishedAt {
                    Text(date.formatted(date: .abbreviated, time: .shortened))
                        .font(.caption)
                        .foregroundStyle(DS.onSurface.opacity(0.7))
                        .shadow(radius: 1)
                }
            }
            .padding(DS.space(4))
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                LinearGradient(colors: [.clear, DS.background.opacity(0.6)], startPoint: .top, endPoint: .bottom)
                    .frame(height: 120),
                alignment: .bottom
            )
            .drawingGroup()
        }
        .clipped()
        .errorAlert(isActive ? errorMessage : nil, onDismiss: { errorMessage = nil })
        .animation(.smooth(duration: 0.25), value: stageKey)
        .task(id: entry.id) { await load() }
    }

    private func load() async {
        if let thumbURL {
            if let data = try? await preload.thumbData(thumbURL),
               !Task.isCancelled,
               let source = CGImageSourceCreateWithData(data as CFData, nil),
               let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 960
               ] as CFDictionary) {
                thumb = UIImage(cgImage: cg)
            }
        }
        guard !Task.isCancelled else { return }
        do {
            let urls = try await preload.resolve(entry: entry)
            guard !Task.isCancelled else { return }
            guard let url = urls.first else {
                throw NetworkError.invalid(L("Média indisponible sur le serveur.", "Media unavailable on the server."))
            }
            let isVid: Bool = {
                if let media = entry.media {
                    switch media {
                    case .redditVideo, .redgifs: return true
                    case .direct(let u): return isVideo(u)
                    }
                }
                return isVideo(url)
            }()
            if isVid {
                videoURL = url
            } else {
                let image = await Task.detached(priority: .userInitiated) { () -> UIImage? in
                    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                          let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                            kCGImageSourceCreateThumbnailFromImageAlways: true,
                            kCGImageSourceCreateThumbnailWithTransform: true,
                            kCGImageSourceThumbnailMaxPixelSize: 2048
                          ] as CFDictionary) else { return nil }
                    return UIImage(cgImage: cg)
                }.value
                guard !Task.isCancelled else { return }
                guard let image else {
                    throw NetworkError.invalid(L("Impossible de décoder cette image.", "Unable to decode this image."))
                }
                full = image
            }
        } catch {
            if !Task.isCancelled, !(error is CancellationError) {
                failed = true
                errorMessage = error.localizedDescription
            }
        }
    }
}

private struct AutoPlayVideo: UIViewControllerRepresentable {
    let url: URL
    let active: Bool

    func makeCoordinator() -> Coordinator { Coordinator(url: url) }

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let controller = AVPlayerViewController()
        controller.player = context.coordinator.player
        controller.showsPlaybackControls = true
        controller.videoGravity = .resizeAspectFill
        return controller
    }

    func updateUIViewController(_ controller: AVPlayerViewController, context: Context) {
        context.coordinator.setActive(active)
    }

    static func dismantleUIViewController(_ controller: AVPlayerViewController, coordinator: Coordinator) {
        coordinator.player.pause()
        coordinator.player.replaceCurrentItem(with: nil)
        controller.player = nil
    }

    final class Coordinator {
        let player: AVPlayer
        private var active = false
        private var observer: NSObjectProtocol?

        init(url: URL) {
            player = AVPlayer(url: url)
            player.actionAtItemEnd = .none
            observer = NotificationCenter.default.addObserver(
                forName: .AVPlayerItemDidPlayToEndTime,
                object: player.currentItem,
                queue: .main
            ) { [weak player] _ in
                player?.seek(to: .zero)
                player?.play()
            }
        }

        deinit {
            if let observer { NotificationCenter.default.removeObserver(observer) }
        }

        func setActive(_ value: Bool) {
            guard active != value else { return }
            active = value
            if value {
                player.play()
            } else {
                player.pause()
            }
        }
    }
}

private struct SavedPostRow: View {
    let post: Post
    var model: Downloader

    var body: some View {
        let media = MediaExtractor.extract(post.html)
        let thumbnail = MediaExtractor.previewImage(post.html)
        let gallery = media.isEmpty && GalleryFeed.linked(post.html)
        return VStack(alignment: .leading, spacing: 4) {
            if media.isEmpty {
                if gallery || thumbnail != nil {
                    SavedMediaCard(mediaList: [], index: 0, gallery: gallery,
                                   feedID: post.id, galleryID: GalleryFeed.linkedID(post.html),
                                   thumbnail: thumbnail, model: model)
                }
            } else {
                ForEach(Array(media.enumerated()), id: \.element) { index, _ in
                    SavedMediaCard(mediaList: media, index: index, gallery: false,
                                   feedID: post.id, galleryID: nil,
                                   thumbnail: thumbnail, model: model)
                }
            }
            Text(post.title).font(.subheadline.weight(.medium)).lineLimit(2)
            HStack(spacing: 8) {
                if let date = post.publishedAt {
                    Text(date.formatted(date: .abbreviated, time: .shortened))
                        .font(.caption2).foregroundStyle(DS.onSurfaceMuted)
                }
                if media.isEmpty {
                    if gallery {
                        Label(L("Galerie", "Gallery"), systemImage: "photo.stack")
                            .font(.caption2).foregroundStyle(DS.accentEmphasis)
                    } else {
                        Label(thumbnail == nil
                              ? L("Sans média pris en charge", "No supported media")
                              : L("Aperçu uniquement", "Preview only"), systemImage: "slash.circle")
                            .font(.caption2).foregroundStyle(DS.onSurfaceMuted)
                    }
                } else {
                    Label(L("\(media.count) média\(media.count > 1 ? "s" : "")",
                            "\(media.count) media file\(media.count > 1 ? "s" : "")"),
                          systemImage: media.contains(where: mediaIsVideo) ? "video" : "photo")
                        .font(.caption2).foregroundStyle(DS.accentEmphasis)
                }
            }
        }
        .padding(.vertical, DS.space(1))
    }

    private func mediaIsVideo(_ media: Media) -> Bool {
        switch media {
        case .redditVideo, .redgifs: return true
        case .direct(let url): return isVideo(url)
        }
    }
}

private struct SavedPreviewSelection: Identifiable {
    let urls: [URL]
    let selected: URL
    let id = UUID()
}

private struct SavedMediaCard: View {
    let mediaList: [Media]
    let index: Int
    let gallery: Bool
    let feedID: String
    let galleryID: String?
    let thumbnail: URL?
    var model: Downloader
    @State private var image: UIImage?
    @State private var imageLoaded = false
    @State private var opening = false
    @State private var openRequest = 0
    @State private var errorMessage: String?
    @State private var selection: SavedPreviewSelection?
    @State private var temporaryURLs: [URL] = []

    private var item: Media? {
        mediaList.indices.contains(index) ? mediaList[index] : nil
    }

    private var imageURL: URL? {
        if case .direct(let url)? = item, !isVideo(url) { return url }
        return thumbnail
    }

    private var video: Bool {
        switch item {
        case .redditVideo?, .redgifs?: return true
        case .direct(let url)?: return isVideo(url)
        case nil: return false
        }
    }

    private var openable: Bool { item != nil || gallery }

    var body: some View {
        VStack(spacing: 6) {
            if openable {
                Button {
                    opening = true
                    openRequest += 1
                } label: {
                    artwork
                }
                .buttonStyle(.plain)
                .disabled(opening)
                .accessibilityLabel(gallery && item == nil
                    ? L("Ouvrir la galerie", "Open gallery")
                    : video ? L("Lire la vidéo", "Play video") : L("Agrandir l'image", "Enlarge image"))
            } else {
                artwork
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(L("Aperçu uniquement", "Preview only"))
                    .accessibilityAddTraits(.isImage)
            }
        }
        .errorAlert(errorMessage)
        .task(id: imageURL) {
            image = nil
            imageLoaded = false
            defer { imageLoaded = true }
            guard let imageURL else { return }
            do {
                let decoded = try await model.previewThumbnail(imageURL)
                try Task.checkCancellation()
                image = decoded
            } catch {
            }
        }
        .task(id: openRequest) {
            guard openRequest > 0, opening, openable else { return }
            defer { opening = false }
            errorMessage = nil
            do {
                var list = mediaList
                if list.isEmpty, gallery {
                    list = try await model.previewGalleryMedia(feedID: feedID, galleryID: galleryID)
                }
                guard !list.isEmpty else {
                    throw NetworkError.invalid(L("Aucun média trouvé dans la galerie.", "No media found in the gallery."))
                }
                let slots = try await model.previewMediaList(list)
                // Décision Jev A bug 12 : si annulé entre la fin du téléchargement
                // et l'affichage, on jette tout de suite au lieu de perdre les fichiers.
                if Task.isCancelled {
                    for url in slots.compactMap({ $0 }) { try? FileManager.default.removeItem(at: url) }
                    throw CancellationError()
                }
                let urls = slots.compactMap { $0 }
                guard !urls.isEmpty else {
                    throw NetworkError.invalid(L("Média indisponible.", "Media unavailable."))
                }
                let before = slots.prefix(index).compactMap { $0 }.count
                let selected = (index < slots.count ? slots[index] : nil)
                    ?? urls[min(before, urls.count - 1)]
                temporaryURLs = urls
                selection = SavedPreviewSelection(urls: urls, selected: selected)
            } catch {
                clearTemporaryFiles()
                if !Task.isCancelled, !(error is CancellationError) { errorMessage = error.localizedDescription }
            }
        }
        .fullScreenCover(item: $selection, onDismiss: clearTemporaryFiles) { preview in
            MediaPreview(urls: preview.urls, selectedURL: preview.selected)
        }
        .onDisappear {
            if selection == nil { clearTemporaryFiles() }
        }
    }

    private var artwork: some View {
        ZStack {
            DS.surface
            if let image {
                Image(uiImage: image).resizable().scaledToFit()
            } else if !imageLoaded {
                ProgressView()
            } else {
                Label(L("Aperçu indisponible", "Preview unavailable"), systemImage: video ? "video" : "photo")
                    .font(.caption).foregroundStyle(DS.onSurfaceMuted)
            }
            if opening {
                ProgressView().padding(DS.space(3)).background(.regularMaterial, in: Circle())
            } else if video {
                Image(systemName: "play.circle.fill").font(.largeTitle)
                    .foregroundStyle(DS.onScrim)
                    .padding(DS.space(1))
                    .background(DS.scrim, in: Circle())
            }
        }
        .frame(maxWidth: .infinity).frame(height: 240)
        .clipped().contentShape(Rectangle())
    }

    private func clearTemporaryFiles() {
        for url in temporaryURLs { try? FileManager.default.removeItem(at: url) }
        temporaryURLs = []
    }
}
