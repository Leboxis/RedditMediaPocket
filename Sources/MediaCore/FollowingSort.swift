import Foundation

/// Ordre d'affichage des comptes dans l'onglet Suivis.
public enum FollowingSortOrder: String, CaseIterable, Identifiable, Sendable {
    case kDriveFirst
    case alphabetical
    case recentlyDownloaded

    public static let defaultsKey = "following.sortOrder"
    public static let defaultOrder: FollowingSortOrder = .kDriveFirst

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .kDriveFirst:
            return L("Présents sur kDrive d'abord", "On kDrive first")
        case .alphabetical:
            return L("Ordre alphabétique (A–Z)", "Alphabetical (A–Z)")
        case .recentlyDownloaded:
            return L("Téléchargés récemment", "Recently downloaded")
        }
    }

    public var systemImage: String {
        switch self {
        case .kDriveFirst:
            return "icloud.fill"
        case .alphabetical:
            return "textformat.abc"
        case .recentlyDownloaded:
            return "clock.arrow.circlepath"
        }
    }

    /// Sépare en une passe les comptes présents sur kDrive et les autres,
    /// chaque groupe trié par ordre alphabétique insensible à la casse.
    public static func partition(
        _ names: [String],
        isOnKDrive: (String) -> Bool
    ) -> (onKDrive: [String], others: [String]) {
        var present: [String] = []
        var absent: [String] = []
        present.reserveCapacity(names.count)
        absent.reserveCapacity(names.count)
        for name in names {
            if isOnKDrive(name) {
                present.append(name)
            } else {
                absent.append(name)
            }
        }
        let compare: (String, String) -> Bool = {
            $0.localizedCaseInsensitiveCompare($1) == .orderedAscending
        }
        present.sort(by: compare)
        absent.sort(by: compare)
        return (present, absent)
    }

    /// Trie une liste de pseudos selon l'ordre actif.
    /// - En mode `.kDriveFirst`, les comptes présents sur kDrive sont mis en avant,
    ///   chaque groupe étant trié par ordre alphabétique insensible à la casse.
    /// - En mode `.alphabetical`, tous les comptes sont triés de A à Z.
    /// - En mode `.recentlyDownloaded`, le dernier téléchargement le plus récent
    ///   passe en tête ; les comptes jamais lancés ferment la liste par ordre
    ///   alphabétique, faute de date à comparer.
    public func sorted(
        _ names: [String],
        isOnKDrive: (String) -> Bool,
        lastDownload: (String) -> Date? = { _ in nil }
    ) -> [String] {
        switch self {
        case .alphabetical:
            return names.sorted {
                $0.localizedCaseInsensitiveCompare($1) == .orderedAscending
            }
        case .kDriveFirst:
            let groups = Self.partition(names, isOnKDrive: isOnKDrive)
            return groups.onKDrive + groups.others
        case .recentlyDownloaded:
            var dates: [String: Date] = [:]
            dates.reserveCapacity(names.count)
            for name in names {
                if let date = lastDownload(name) { dates[name] = date }
            }
            return names.sorted { gauche, droite in
                if let gaucheDate = dates[gauche], let droiteDate = dates[droite] {
                    if gaucheDate != droiteDate { return gaucheDate > droiteDate }
                } else if dates[gauche] != nil {
                    return true
                } else if dates[droite] != nil {
                    return false
                }
                return gauche.localizedCaseInsensitiveCompare(droite) == .orderedAscending
            }
        }
    }
}
