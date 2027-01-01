import Foundation
import MediaCore
import Observation

/// Synchronise toutes les données non secrètes avec le Worker Cloudflare.
/// Les changements sont regroupés par un anti-rebond de 1,5 s pour éviter les envois en rafale.
@MainActor
@Observable
final class SyncService {
    static let shared = SyncService()

    private(set) var etat = L("Non synchronisé", "Not synced")
    private(set) var derniereSynchronisation: Date?

    private let client: ItemsAPIClientProtocol
    private var tacheAntiRebond: Task<Void, Never>?
    private var observateurs: [NSObjectProtocol] = []
    private var demarre = false
    private var restaurationRecente = false
    private var syncEnCours = false
    private var syncEnAttente = false

    init(client: ItemsAPIClientProtocol = ItemsAPIClient()) {
        self.client = client
    }

    /// À appeler au lancement : restaure d'abord, puis surveille les changements.
    func demarrer() async {
        guard !demarre else { return }
        demarre = true
        await restaurer()
        observerLesChangements()
    }

    private func observerLesChangements() {
        observateurs.append(
            NotificationCenter.default.addObserver(
                forName: .pocketDonneesDidChange, object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, !self.restaurationRecente else { return }
                    self.planifierSynchronisation()
                }
            }
        )
    }

    /// Programme un envoi groupé après une courte attente.
    func planifierSynchronisation() {
        guard !restaurationRecente else { return }
        tacheAntiRebond?.cancel()
        tacheAntiRebond = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            guard !Task.isCancelled else { return }
            await synchroniser()
        }
    }

    /// Envoie l'état fusionné au serveur (création au premier lancement, fusion + mise à jour ensuite).
    func synchroniser() async {
        if syncEnCours {
            syncEnAttente = true
            return
        }
        syncEnCours = true
        defer {
            syncEnCours = false
            if syncEnAttente {
                syncEnAttente = false
                Task { @MainActor in await self.synchroniser() }
            }
        }
        do {
            let page = try await client.list(type: TypeItem.suivi.rawValue, search: "suivis", page: 1, limit: 20)
            let existant = page.items.first(where: { $0.name == "suivis" })
            let local = PocketSnapshot.capturer()
            let aEnvoyer: PocketSnapshot
            if let existant, let donneesExistantes = existant.data {
                guard let octets = donneesExistantes.donneesJSON(),
                      let distant = try? JSONDecoder().decode(PocketSnapshot.self, from: octets) else {
                    etat = L("Format distant incompatible", "Incompatible remote format")
                    return
                }
                aEnvoyer = local.fusionner(avec: distant)
                restaurationRecente = true
                aEnvoyer.appliquer()
                restaurationRecente = false
                NotificationCenter.default.post(name: .pocketDonneesRestaurees, object: nil)
            } else {
                aEnvoyer = local
            }
            guard let donnees = aEnvoyer.jsonValue else {
                etat = L("Préparation impossible", "Preparation failed")
                return
            }
            let brouillon = ItemDraft(
                name: "suivis",
                type: TypeItem.suivi.rawValue,
                description: L("Comptes Reddit suivis et dates", "Followed Reddit accounts and dates"),
                data: donnees
            )
            if let existant {
                _ = try await client.update(id: existant.id, brouillon)
            } else {
                _ = try await client.create(brouillon)
            }
            etat = L("Synchronisé", "Synced")
            derniereSynchronisation = Date()
        } catch {
            etat = L("Erreur : \(error.localizedDescription)", "Error: \(error.localizedDescription)")
        }
    }

    /// Récupère la copie distante et la fusionne avec l'état local (utile après réinstallation).
    func restaurer() async {
        guard !syncEnCours else { return }
        tacheAntiRebond?.cancel()
        syncEnCours = true
        defer {
            syncEnCours = false
            if syncEnAttente {
                syncEnAttente = false
                Task { @MainActor in await self.synchroniser() }
            }
        }
        do {
            let page = try await client.list(type: TypeItem.suivi.rawValue, search: "suivis", page: 1, limit: 20)
            guard let element = page.items.first(where: { $0.name == "suivis" }),
                  let octets = element.data?.donneesJSON(),
                  let copie = try? JSONDecoder().decode(PocketSnapshot.self, from: octets) else {
                etat = L("Aucune sauvegarde distante", "No remote backup")
                return
            }
            let fusion = PocketSnapshot.capturer().fusionner(avec: copie)
            restaurationRecente = true
            fusion.appliquer()
            restaurationRecente = false
            etat = L("Données restaurées", "Data restored")
            derniereSynchronisation = Date()
            NotificationCenter.default.post(name: .pocketDonneesRestaurees, object: nil)
        } catch {
            etat = L("Restauration impossible", "Restore failed")
        }
    }
}
