import Foundation

/// Ordres proposés par la galerie.
public enum GallerySort: String, CaseIterable, Sendable {
    case newest, oldest, largest, smallest, name

    public var label: String {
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
    public func sorted(_ files: [URL], dates: [URL: Date], sizes: [URL: Int64]) -> [URL] {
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
public enum GalleryKindFilter: String, CaseIterable, Sendable {
    case all, images, videos

    public var label: String {
        switch self {
        case .all: return L("Tout", "All")
        case .images: return L("Images", "Images")
        case .videos: return L("Vidéos", "Videos")
        }
    }

    public func allows(_ url: URL) -> Bool {
        let ext = url.pathExtension.lowercased()
        switch self {
        case .all: return true
        case .images: return ["jpg", "jpeg", "png", "gif", "webp"].contains(ext)
        case .videos: return ["mp4", "mov", "m4v"].contains(ext)
        }
    }
}

public enum GalleryIndex {
    /// Reconstruit l'index de recherche depuis les sidecars. Appelé par
    /// `reload()`, hors du chemin de rendu, avec un seul `JSONDecoder`.
    public static func build(_ files: [URL]) -> [URL: String] {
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
}
