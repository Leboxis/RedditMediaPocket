import Foundation

/// Ordre d'affichage des comptes dans l'onglet Suivis.
public enum FollowingSortOrder: String, CaseIterable, Identifiable, Sendable {
    case kDriveFirst
    case alphabetical

    public static let defaultsKey = "following.sortOrder"
    public static let defaultOrder: FollowingSortOrder = .kDriveFirst

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .kDriveFirst:
            return L("Présents sur kDrive d'abord", "On kDrive first")
        case .alphabetical:
            return L("Ordre alphabétique (A–Z)", "Alphabetical (A–Z)")
        }
    }

    public var systemImage: String {
        switch self {
        case .kDriveFirst:
            return "icloud.fill"
        case .alphabetical:
            return "textformat.abc"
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
    public func sorted(_ names: [String], isOnKDrive: (String) -> Bool) -> [String] {
        switch self {
        case .alphabetical:
            return names.sorted {
                $0.localizedCaseInsensitiveCompare($1) == .orderedAscending
            }
        case .kDriveFirst:
            let groups = Self.partition(names, isOnKDrive: isOnKDrive)
            return groups.onKDrive + groups.others
        }
    }
}
