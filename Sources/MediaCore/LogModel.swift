import Foundation

public enum LogLevel: String, CaseIterable, Identifiable, Sendable {
    case info, reseau, kdrive, erreur
    public var id: String { rawValue }
    public var label: String {
        switch self {
        case .info: return L("Infos", "Info")
        case .reseau: return L("Réseau", "Network")
        case .kdrive: return "kDrive"
        case .erreur: return L("Erreurs", "Errors")
        }
    }
    public var icon: String {
        switch self {
        case .info: return "info.circle.fill"
        case .reseau: return "network"
        case .kdrive: return "icloud.fill"
        case .erreur: return "exclamationmark.triangle.fill"
        }
    }
}

public struct LogEntry: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let date: Date
    public let level: LogLevel
    public let message: String

    public init(id: UUID = UUID(), date: Date, level: LogLevel, message: String) {
        self.id = id
        self.date = date
        self.level = level
        self.message = message
    }
}

public struct LogLevelCounts: Equatable, Sendable {
    public let total: Int
    public let byLevel: [LogLevel: Int]

    public func count(for level: LogLevel) -> Int {
        byLevel[level] ?? 0
    }
}

/// Filtres et comptages purs du journal : testables sans SwiftUI ni UIKit.
public enum LogFilter {
    public static func filter(
        _ entries: [LogEntry],
        level: LogLevel?,
        search: String,
        newestFirst: Bool = false
    ) -> [LogEntry] {
        let needle = search.trimmingCharacters(in: .whitespacesAndNewlines)
        let matches = entries.filter { entry in
            if let level, entry.level != level { return false }
            if needle.isEmpty { return true }
            return entry.message.localizedCaseInsensitiveContains(needle)
        }
        return newestFirst ? matches.reversed() : matches
    }

    public static func counts(
        _ entries: [LogEntry],
        search: String
    ) -> LogLevelCounts {
        let needle = search.trimmingCharacters(in: .whitespacesAndNewlines)
        var counts: [LogLevel: Int] = [:]
        var total = 0
        for entry in entries {
            if !needle.isEmpty, !entry.message.localizedCaseInsensitiveContains(needle) {
                continue
            }
            total += 1
            counts[entry.level, default: 0] += 1
        }
        return LogLevelCounts(total: total, byLevel: counts)
    }
}
