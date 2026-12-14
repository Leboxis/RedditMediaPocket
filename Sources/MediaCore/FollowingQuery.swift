import Foundation

/// Filtre rapide de l'écran Suivis. Il ne décide que de ce qui est **affiché** :
/// ni le téléchargement, ni les coches ne s'appuient dessus.
public enum FollowingFilter: String, CaseIterable, Identifiable, Sendable {
    case all
    case notMarked
    case neverRun
    case notOnKDrive

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .all:
            return L("Tous les comptes", "All accounts")
        case .notMarked:
            return L("Sans la coche « déjà téléchargé »", "Without the “already downloaded” mark")
        case .neverRun:
            return L("Jamais lancés", "Never run")
        case .notOnKDrive:
            return L("Absents de kDrive", "Not on kDrive")
        }
    }

    public var systemImage: String {
        switch self {
        case .all:
            return "line.3.horizontal.decrease.circle"
        case .notMarked:
            return "circle"
        case .neverRun:
            return "hourglass"
        case .notOnKDrive:
            return "icloud.slash"
        }
    }

    /// `isOnKDrive` vaut `nil` quand kDrive n'est pas configuré : le filtre
    /// « absents de kDrive » ne peut alors rien trier et laisse la liste intacte
    /// plutôt que de la vider par un `false` de convention.
    public func apply(
        _ names: [String],
        isMarked: (String) -> Bool,
        hasRun: (String) -> Bool,
        isOnKDrive: ((String) -> Bool)?
    ) -> [String] {
        switch self {
        case .all:
            return names
        case .notMarked:
            return names.filter { !isMarked($0) }
        case .neverRun:
            return names.filter { !hasRun($0) }
        case .notOnKDrive:
            guard let isOnKDrive else { return names }
            return names.filter { !isOnKDrive($0) }
        }
    }
}

/// Recherche et filtre de l'écran Suivis, appliqués avant le tri.
public struct FollowingQuery: Equatable, Sendable {
    public var text: String
    public var filter: FollowingFilter

    public init(text: String = "", filter: FollowingFilter = .all) {
        self.text = text
        self.filter = filter
    }

    public var isActive: Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || filter != .all
    }

    public func apply(
        _ names: [String],
        isMarked: (String) -> Bool = { _ in false },
        hasRun: (String) -> Bool = { _ in false },
        isOnKDrive: ((String) -> Bool)? = nil
    ) -> [String] {
        let retenus = filter.apply(names, isMarked: isMarked, hasRun: hasRun, isOnKDrive: isOnKDrive)
        let recherche = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !recherche.isEmpty else { return retenus }
        return retenus.filter { name in
            name.range(of: recherche, options: [.caseInsensitive, .diacriticInsensitive]) != nil
        }
    }
}
