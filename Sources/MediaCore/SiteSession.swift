import Foundation

/// Les sites dont les cookies de session sont sauvegardés sur le serveur.
/// Le filtre de domaine garantit qu'aucun cookie de CDN ou d'un autre site
/// n'est archivé, même si le magasin WebKit en contient.
public enum SiteSession: String, CaseIterable, Sendable {
    case reddit
    case x
    case tiktok
    case instagram

    public func accepte(domain: String) -> Bool {
        let brut = domain.lowercased()
        let base = brut.hasPrefix(".") ? String(brut.dropFirst()) : brut
        switch self {
        case .reddit:
            return base == "reddit.com" || base.hasSuffix(".reddit.com")
        case .x:
            return base == "x.com" || base.hasSuffix(".x.com")
                || base == "twitter.com" || base.hasSuffix(".twitter.com")
        case .tiktok:
            return base == "tiktok.com" || base.hasSuffix(".tiktok.com")
        case .instagram:
            return base == "instagram.com" || base.hasSuffix(".instagram.com")
        }
    }
}
