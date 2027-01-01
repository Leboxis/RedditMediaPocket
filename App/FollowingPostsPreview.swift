import SwiftUI
import MediaCore

/// Aperçu en lecture seule des médias récents d'un compte X ou TikTok suivi.
/// Rien n'est écrit dans la collection tant que le bouton de téléchargement
/// n'est pas utilisé.
struct FollowingPostsPreview: View {
    let pseudo: String
    let plateforme: PlateformeSuivi
    var model: Downloader
    let onDownloadAll: (String) -> Void

    @State private var posts: [FollowingPreviewPost]?
    @State private var errorMessage: String?
    @State private var loading = false
    @State private var retryCount = 0

    private var cible: String {
        plateforme == .tiktok ? "tt/\(pseudo)" : "tw/\(pseudo)"
    }

    var body: some View {
        VStack(spacing: 0) {
            if loading || (posts == nil && errorMessage == nil) {
                VStack(spacing: 10) {
                    ProgressView()
                    Text(L("Lecture des médias…", "Loading media…"))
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
                        Image(systemName: "tray")
                            .font(.largeTitle).foregroundStyle(DS.onSurfaceMuted)
                        Text(L("Aucun média public accessible (compte vide, protégé ou filtré par la plateforme).",
                               "No public media available (empty, protected or filtered by the platform)."))
                            .font(.footnote).foregroundStyle(DS.onSurfaceMuted)
                            .multilineTextAlignment(.center)
                    }
                    .padding(DS.space(6))
                } else {
                    List(posts) { post in
                        postRow(post)
                    }
                    .listStyle(.insetGrouped)
                }
            }
        }
        .navigationTitle("@\(pseudo)")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button {
                    onDownloadAll(cible)
                } label: {
                    Image(systemName: "arrow.down.circle.fill").font(.title3)
                }
                .disabled(model.running || KDriveBatchController.shared.isRunning)
                .accessibilityLabel(L("Tout télécharger", "Download all"))
            }
        }
        .errorAlert(errorMessage)
        .task(id: retryCount) {
            if posts == nil { await load() }
        }
    }

    private func postRow(_ post: FollowingPreviewPost) -> some View {
        let medias = post.media.map { Media.direct($0.url) }
        let mirrors = post.media.map(\.mirrors)
        return VStack(alignment: .leading, spacing: DS.space(2)) {
            ForEach(Array(post.media.enumerated()), id: \.element.id) { index, item in
                FollowingMediaCard(
                    mediaList: medias,
                    index: index,
                    gallery: false,
                    feedID: post.id,
                    galleryID: nil,
                    thumbnail: item.thumbnail,
                    model: model,
                    isVideoOverride: item.isVideo,
                    displayURL: item.isVideo ? nil : item.thumbnail,
                    headers: item.headers,
                    mirrors: mirrors
                )
            }
            if !post.text.isEmpty {
                Text(post.text)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(3)
            }
            HStack(spacing: DS.space(2)) {
                if let date = post.publishedAt {
                    Text(date.formatted(date: .abbreviated, time: .shortened))
                        .font(.caption2).foregroundStyle(DS.onSurfaceMuted)
                }
                Label(compteMedias(post), systemImage: post.videoCount > 0 ? "video" : "photo")
                    .font(.caption2).foregroundStyle(DS.accentEmphasis)
            }
        }
        .padding(.vertical, DS.space(1))
    }

    private func compteMedias(_ post: FollowingPreviewPost) -> String {
        var morceaux: [String] = []
        if post.videoCount == 1 {
            morceaux.append(L("1 vidéo", "1 video"))
        } else if post.videoCount > 1 {
            morceaux.append(L("\(post.videoCount) vidéos", "\(post.videoCount) videos"))
        }
        if post.imageCount == 1 {
            morceaux.append(L("1 image", "1 image"))
        } else if post.imageCount > 1 {
            morceaux.append(L("\(post.imageCount) images", "\(post.imageCount) images"))
        }
        return morceaux.joined(separator: " · ")
    }

    @MainActor private func load() async {
        loading = true
        defer { loading = false }
        errorMessage = nil
        do {
            let result = try await model.apercuFollowingPosts(pseudo: pseudo, plateforme: plateforme)
            try Task.checkCancellation()
            posts = result
        } catch {
            guard !Task.isCancelled, !(error is CancellationError) else { return }
            errorMessage = error.localizedDescription
        }
    }
}
