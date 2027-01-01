import Foundation

public enum XMegaDriveVideoError: LocalizedError {
    case invalidLink, invalidPlayer

    public var errorDescription: String? {
        switch self {
        case .invalidLink:
            return L("Lien XMegaDrive invalide. Attendu : https://www.xmegadrive.com/videos/<nom>/",
                     "Invalid XMegaDrive link. Expected: https://www.xmegadrive.com/videos/<slug>/")
        case .invalidPlayer:
            return L("Page vidéo XMegaDrive illisible : aucun fichier vidéo n’y est publié.",
                     "XMegaDrive video page is unreadable: no video file is published on it.")
        }
    }
}

/// Lecteur des pages vidéo publiques de XMegaDrive (`/videos/<slug>/`).
/// Le lecteur `kt_player` publie dans `flashvars` plusieurs variantes
/// (`video_url`, `video_alt_url`, `video_alt_url2`, …) avec leur libellé de
/// définition (`480p`, `720p`, `1080p`, `4K`, …). Toutes les variantes valides
/// sont classées de la meilleure qualité à la plus basse afin de toujours
/// télécharger la meilleure qualité disponible.
public enum XMegaDriveVideos {
    public struct Video: Hashable, Sendable {
        public let slug: String
        public let title: String
        public let url: URL

        public init(slug: String, title: String, url: URL) {
            self.slug = slug
            self.title = title
            self.url = url
        }
    }

    public struct Target: Hashable, Sendable {
        public let videos: [Video]

        public init(videos: [Video]) { self.videos = videos }

        public var collectionName: String { "videos" }
    }

    public struct Candidate: Hashable, Sendable {
        public let url: URL
        public let quality: Int
        public let label: String
        public let isHD: Bool
        public let rank: Int

        public init(url: URL, quality: Int, label: String, isHD: Bool, rank: Int) {
            self.url = url
            self.quality = quality
            self.label = label
            self.isHD = isHD
            self.rank = rank
        }
    }

    public struct ResolvedVideo: Sendable {
        public let videoID: String
        public let title: String
        public let candidates: [Candidate]

        public init(videoID: String, title: String, candidates: [Candidate]) {
            self.videoID = videoID
            self.title = title
            self.candidates = candidates
        }

        public var bestURL: URL { candidates[0].url }
        public var bestLabel: String { candidates[0].label }
    }

    private static let slugRegex = try! NSRegularExpression(pattern: #"^[0-9A-Za-z_-]{1,300}$"#)
    private static let flashvarsBlockRegex = try! NSRegularExpression(
        pattern: #"(?s)\bvar\s+flashvars\s*=\s*\{(.*?)\}\s*;"#
    )
    /// Paires `cle: 'valeur'` ou `cle: "valeur"` (avec guillemets échappés).
    private static let flashvarEntryRegex = try! NSRegularExpression(
        pattern: #"['"]?([A-Za-z0-9_-]+)['"]?\s*:\s*(?:'((?:\\.|[^'\\])*)'|"((?:\\.|[^"\\])*)")"#
    )
    private static let signedRouteRegex = try! NSRegularExpression(
        pattern: #"^/get_file/\d+/[0-9a-f]{8,64}/\d+/\d+/([0-9]+(?:_[0-9A-Za-z._-]+)?\.mp4)/?$"#,
        options: [.caseInsensitive]
    )
    private static let altURLKeyRegex = try! NSRegularExpression(
        pattern: #"^video_alt_url(\d*)$"#
    )
    private static let heightWithPRegex = try! NSRegularExpression(
        pattern: #"(?i)(?:^|[^0-9])([0-9]{3,4})p(?:[^a-z0-9]|$)"#
    )
    private static let bareHeightRegex = try! NSRegularExpression(
        pattern: #"(?i)(?:^|[^0-9])(2160|1440|1080|720|540|480|360|240)(?:[^0-9]|$)"#
    )

    /// Analyse une adresse `https://www.xmegadrive.com/videos/<slug>/`
    /// (avec ou sans `www.`, schéma ou barre finale). Retourne `nil` pour
    /// toute autre forme ou domaine.
    public static func videoLink(_ raw: String) -> Video? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let candidate = trimmed.contains("://") ? trimmed : "https://" + trimmed
        guard let url = URL(string: candidate),
              let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http",
              let host = url.host?.lowercased(),
              host == "xmegadrive.com" || host == "www.xmegadrive.com" || host == "m.xmegadrive.com",
              url.user == nil, url.password == nil,
              url.port == nil || url.port == 443 || url.port == 80 else { return nil }
        let parts = url.pathComponents.filter { $0 != "/" }
        guard parts.count == 2, parts[0].lowercased() == "videos" else { return nil }
        let slug = parts[1]
        guard slugRegex.firstMatch(in: slug, range: NSRange(slug.startIndex..., in: slug)) != nil else {
            return nil
        }
        guard let canonical = URL(string: "https://www.xmegadrive.com/videos/\(slug)/") else {
            return nil
        }
        let title = slug.replacingOccurrences(of: "-", with: " ")
        return Video(slug: slug, title: title, url: canonical)
    }

    /// Une ou plusieurs adresses XMegaDrive séparées par espaces, retours à la
    /// ligne, virgules ou points-virgules, dédoublonnées par slug.
    public static func parseTarget(_ input: String) throws -> Target {
        let tokens = input.split { $0.isWhitespace || $0 == "," || $0 == ";" }.map(String.init)
        var videos: [Video] = []
        var seen = Set<String>()
        for token in tokens {
            guard let video = videoLink(token) else { continue }
            if seen.insert(video.slug.lowercased()).inserted {
                videos.append(video)
            }
        }
        guard !videos.isEmpty else { throw XMegaDriveVideoError.invalidLink }
        return Target(videos: videos)
    }

    /// Extrait `video_id`, `video_title` et toutes les variantes MP4 publiées
    /// par `flashvars`, triées de la meilleure qualité à la plus basse.
    public static func parsePlayer(_ data: Data, fallback: Video) throws -> ResolvedVideo {
        let html = String(decoding: data, as: UTF8.self)
        let scope = extractFlashvarsBlock(in: html) ?? html
        let vars = parseFlashvars(in: scope)
        let videoID = vars["video_id"].flatMap { id -> String? in
            let clean = id.trimmingCharacters(in: .whitespacesAndNewlines)
            return !clean.isEmpty && clean.utf8.allSatisfy({ $0 >= 48 && $0 <= 57 }) ? clean : nil
        }
        let rawTitle = vars["video_title"]?.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = (rawTitle?.isEmpty == false) ? rawTitle! : fallback.title

        var keys: [(key: String, rank: Int)] = []
        if vars["video_url"] != nil {
            keys.append(("video_url", 0))
        }
        for key in vars.keys {
            let nsKey = key as NSString
            guard let match = altURLKeyRegex.firstMatch(in: key, range: NSRange(location: 0, length: nsKey.length)) else {
                continue
            }
            let suffix = nsKey.substring(with: match.range(at: 1))
            let rank = suffix.isEmpty ? 1 : (Int(suffix) ?? 1)
            keys.append((key, rank))
        }

        var candidates: [Candidate] = []
        var seenURLs = Set<URL>()
        for entry in keys {
            // Certaines qualités supérieures redirigent vers une page de compte
            // (`video_alt_url2_redirect: '1'`) : les ignorer explicitement.
            if vars["\(entry.key)_redirect"] == "1" { continue }
            guard let rawURL = vars[entry.key],
                  let url = validatedMediaURL(rawURL, videoID: videoID) else { continue }
            guard seenURLs.insert(url).inserted else { continue }
            let label = vars["\(entry.key)_text"]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let isHD = vars["\(entry.key)_hd"] == "1"
            let quality = qualityScore(label: label, path: url.path)
            let displayLabel = label.isEmpty ? (quality > 0 ? "\(quality)p" : "MP4") : label
            candidates.append(Candidate(url: url, quality: quality, label: displayLabel, isHD: isHD, rank: entry.rank))
        }

        guard !candidates.isEmpty else {
            throw XMegaDriveVideoError.invalidPlayer
        }

        // Meilleure qualité d'abord : définition verticale, puis indicateur HD,
        // puis rang de variante (`video_alt_url2` > `video_alt_url` > `video_url`).
        candidates.sort { lhs, rhs in
            if lhs.quality != rhs.quality { return lhs.quality > rhs.quality }
            if lhs.isHD != rhs.isHD { return lhs.isHD && !rhs.isHD }
            return lhs.rank > rhs.rank
        }

        return ResolvedVideo(videoID: videoID ?? fallback.slug, title: title, candidates: candidates)
    }

    /// Score numérique de définition verticale (ex. `4K` → 2160, `1080p` → 1080,
    /// `720p` → 720, `480p` → 480) déduit du libellé et du suffixe du fichier.
    public static func qualityScore(label: String, path: String) -> Int {
        let filename = URL(fileURLWithPath: path).lastPathComponent
        let fileSuffix: String
        if let underscore = filename.firstIndex(of: "_") {
            fileSuffix = String(filename[filename.index(after: underscore)...])
        } else {
            fileSuffix = ""
        }
        return max(score(in: label, allowBareDigits: true),
                   score(in: fileSuffix, allowBareDigits: false))
    }

    /// Résout le lecteur puis télécharge la meilleure qualité disponible.
    /// Une variante morte (404/410) bascule sur la qualité immédiatement
    /// inférieure ; un HTTP 403 recharge une fois la page pour obtenir un
    /// jeton frais et retente en connexion unique (`attempt == 1`).
    public static func download(_ video: Video,
                                initial: ResolvedVideo? = nil,
                                page: (URL) async throws -> Data,
                                transfer: (URL, Int) async throws -> URL) async throws -> (file: URL, resolved: ResolvedVideo) {
        for attempt in 0...1 {
            try Task.checkCancellation()
            let resolved: ResolvedVideo
            if attempt == 0, let initial {
                resolved = initial
            } else {
                resolved = try parsePlayer(try await page(video.url), fallback: video)
            }
            try Task.checkCancellation()
            var lastError: Error?
            var needsRefresh = false
            for candidate in resolved.candidates {
                try Task.checkCancellation()
                do {
                    let file = try await transfer(candidate.url, attempt)
                    return (file, resolved)
                } catch {
                    try Task.checkCancellation()
                    if case NetworkError.refused(403) = error {
                        lastError = error
                        if attempt == 0 {
                            needsRefresh = true
                            break
                        }
                        continue
                    }
                    if case NetworkError.refused(let code) = error, code == 404 || code == 410 {
                        lastError = error
                        continue
                    }
                    throw error
                }
            }
            if needsRefresh && attempt == 0 {
                continue
            }
            throw lastError ?? XMegaDriveVideoError.invalidPlayer
        }
        throw NetworkError.refused(403)
    }

    // MARK: - Helpers privés

    private static func extractFlashvarsBlock(in html: String) -> String? {
        let ns = html as NSString
        guard let match = flashvarsBlockRegex.firstMatch(in: html, range: NSRange(location: 0, length: ns.length)) else {
            return nil
        }
        return ns.substring(with: match.range(at: 1))
    }

    private static func parseFlashvars(in block: String) -> [String: String] {
        let ns = block as NSString
        var result: [String: String] = [:]
        for match in flashvarEntryRegex.matches(in: block, range: NSRange(location: 0, length: ns.length)) {
            let key = ns.substring(with: match.range(at: 1)).lowercased()
            let valueRange = match.range(at: 2).location != NSNotFound ? match.range(at: 2) : match.range(at: 3)
            let raw = ns.substring(with: valueRange)
            result[key] = decodeJSString(raw)
        }
        return result
    }

    private static func decodeJSString(_ raw: String) -> String {
        let unescaped = raw
            .replacingOccurrences(of: "\\'", with: "'")
            .replacingOccurrences(of: "\\\"", with: "\"")
            .replacingOccurrences(of: "\\/", with: "/")
            .replacingOccurrences(of: "\\\\", with: "\\")
        return XFetishHTML.decoded(unescaped)
    }

    private static func validatedMediaURL(_ raw: String, videoID: String?) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.hasPrefix("function/") else { return nil }
        guard let url = URL(string: trimmed, relativeTo: XMegaDriveAPI.siteRoot)?.absoluteURL,
              url.scheme == "https",
              XMegaDriveAPI.isXMegaDrive(url),
              url.user == nil, url.password == nil,
              url.port == nil || url.port == 443 else { return nil }
        let path = url.path
        guard let route = signedRouteRegex.firstMatch(in: path, range: NSRange(path.startIndex..., in: path)) else {
            return nil
        }
        if let videoID {
            let filename = (path as NSString).substring(with: route.range(at: 1))
            guard filename == "\(videoID).mp4" || filename.hasPrefix("\(videoID)_") else {
                return nil
            }
        }
        return url
    }

    private static func score(in text: String, allowBareDigits: Bool) -> Int {
        guard !text.isEmpty else { return 0 }
        let lower = text.lowercased()
        let ns = lower as NSString
        let range = NSRange(location: 0, length: ns.length)
        if let match = heightWithPRegex.firstMatch(in: lower, range: range),
           let value = Int(ns.substring(with: match.range(at: 1))), value >= 144, value <= 4320 {
            return value
        }
        if allowBareDigits,
           let match = bareHeightRegex.firstMatch(in: lower, range: range),
           let value = Int(ns.substring(with: match.range(at: 1))) {
            return value
        }
        if lower.contains("4k") || lower.contains("uhd") { return 2160 }
        if lower.contains("2k") || lower.contains("qhd") { return 1440 }
        if lower.contains("full hd") || lower.contains("fhd") { return 1080 }
        if lower.contains("hd") { return 720 }
        if lower.contains("sd") || lower.contains("hq") { return 480 }
        if lower.contains("lq") { return 360 }
        return 0
    }
}
