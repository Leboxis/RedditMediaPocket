import Foundation

/// Un média d'aperçu : l'URL publiée par la plateforme, telle quelle. Rien
/// n'est téléchargé avant que l'utilisateur ne touche la vignette.
public struct FollowingPreviewMedia: Hashable, Identifiable, Sendable {
    public let id: String
    public let url: URL
    public let isVideo: Bool
    /// Vignette publiée pour une vidéo, affichée avant lecture. `nil` quand la
    /// plateforme n'en publie pas : la carte montre alors le bouton de lecture
    /// seul, sans annoncer un aperçu manquant.
    public let thumbnail: URL?

    public init(id: String, url: URL, isVideo: Bool, thumbnail: URL? = nil) {
        self.id = id
        self.url = url
        self.isVideo = isVideo
        self.thumbnail = thumbnail
    }
}

/// Une publication d'aperçu, réduite à ce que l'écran Suivis affiche : le
/// texte, la date et les médias déjà résolus dans leur meilleure qualité.
public struct FollowingPreviewPost: Identifiable, Hashable, Sendable {
    public let id: String
    public let text: String
    public let publishedAt: Date?
    public let media: [FollowingPreviewMedia]

    public init(id: String, text: String, publishedAt: Date?, media: [FollowingPreviewMedia]) {
        self.id = id
        self.text = text
        self.publishedAt = publishedAt
        self.media = media
    }

    public var videoCount: Int { media.filter(\.isVideo).count }
    public var imageCount: Int { media.count - videoCount }
}

public extension FollowingPreviewPost {
    /// Posts du fil `/media` d'un compte X. Un post sans média exploitable ne
    /// produit rien : le fil ne sert qu'aux médias.
    static func fromX(_ posts: [XPost]) -> [FollowingPreviewPost] {
        posts.compactMap { post in
            let medias = post.media.map {
                FollowingPreviewMedia(id: $0.id, url: $0.url, isVideo: $0.kind != .image,
                                      thumbnail: $0.thumbnail)
            }
            guard !medias.isEmpty else { return nil }
            return FollowingPreviewPost(id: post.id, text: post.text,
                                        publishedAt: post.publishedAt, media: medias)
        }
    }

    /// Publications d'un compte TikTok, dans l'ordre servi par la page profil
    /// ou par la première page de `item_list`.
    static func fromTikTok(_ posts: [TikTokPost]) -> [FollowingPreviewPost] {
        posts.compactMap { post in
            let medias = post.media.map {
                FollowingPreviewMedia(id: $0.id, url: $0.url, isVideo: $0.kind == .video,
                                      thumbnail: $0.thumbnail)
            }
            guard !medias.isEmpty else { return nil }
            return FollowingPreviewPost(id: post.id, text: post.text,
                                        publishedAt: post.publishedAt, media: medias)
        }
    }
}
