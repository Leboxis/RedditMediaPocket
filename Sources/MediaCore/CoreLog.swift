import Foundation

/// Niveau d'un message émis par `MediaCore`.
public enum CoreLogLevel: Sendable {
    case info
    case network
    case error
}

/// Relais de journalisation de `MediaCore`.
///
/// `MediaCore` ne connaît ni fichier de log, ni interface : il publie un message
/// et l'app hôte décide où il va (`LogCenter`). Sans relais installé, les
/// messages sont simplement ignorés — utile pour les tests et pour tout hôte
/// qui n'a pas de journal.
public enum CoreLog {
    /// Relais installé par l'app au lancement.
    public static var sink: (@Sendable (CoreLogLevel, String) -> Void)?

    public static func info(_ message: String) { sink?(.info, message) }
    public static func net(_ message: String) { sink?(.network, message) }
    public static func err(_ message: String) { sink?(.error, message) }
}
