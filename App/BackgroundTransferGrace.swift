import Foundation
import UIKit

/// Délai de grâce demandé à iOS quand l'app passe en arrière-plan pendant un
/// transfert.
///
/// Sans lui, la suspension coupe le parcours au milieu d'une écriture : le
/// fichier `.part` en cours et la reprise de pagination ne sont pas rangés
/// proprement. Le jeton ne prolonge rien au-delà de ce qu'iOS accorde, il donne
/// seulement à l'annulation coopérative le temps de finir.
@MainActor
final class BackgroundTransferGrace {
    static let shared = BackgroundTransferGrace()

    private var tache: UIBackgroundTaskIdentifier = .invalid

    private init() {}

    /// Demande le délai. Sans effet si une demande est déjà en cours.
    func begin(_ nom: String = "PocketTransferts") {
        guard tache == .invalid else { return }
        tache = UIApplication.shared.beginBackgroundTask(withName: nom) { [weak self] in
            self?.end()
        }
    }

    /// Rend le jeton dès que les transferts sont arrêtés, ou à l'expiration.
    func end() {
        guard tache != .invalid else { return }
        let identifiant = tache
        tache = .invalid
        UIApplication.shared.endBackgroundTask(identifiant)
    }
}
