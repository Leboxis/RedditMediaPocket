import Foundation
import SwiftUI
import MediaCore

/// Coffre des secrets de l'app (tokens d'API saisis par l'utilisateur).
///
/// Les secrets vivent dans le Keychain, jamais dans `UserDefaults` : un plist
/// lisible par une sauvegarde, une extension ou un outil de diagnostic ne doit
/// pas contenir un jeton d'accès. La valeur est mise en cache en mémoire pour
/// que la lecture, faite à chaque frappe dans un champ, ne redemande pas le
/// Keychain à chaque rendu.
@Observable
final class SecretVault {
    static let shared = SecretVault()

    /// Service Keychain réservé aux secrets de l'app, distinct de la clé API.
    static let keychainService = "com.leboxis.RedditMediaPocket.secrets"

    private var values: [String: String] = [:]
    private var loaded: Set<String> = []

    /// Comptes connus de l'app, chargés au lancement : la première lecture dans
    /// une vue trouve alors la valeur en cache, sans rien charger pendant le rendu.
    static let comptesConnus = ["kDriveApiToken"]

    private init() {}

    /// Charge les comptes connus une fois, hors rendu.
    func prechauffer() {
        for compte in Self.comptesConnus {
            _ = value(for: compte)
        }
    }

    /// Valeur du compte, chargée paresseusement depuis le Keychain.
    /// Une valeur héritée de `UserDefaults` (versions précédentes) est reprise
    /// une seule fois puis effacée du plist.
    func value(for account: String) -> String {
        if loaded.contains(account), let cached = values[account] { return cached }
        let stored = KeychainStore.value(service: Self.keychainService, account: account) ?? ""
        let resolved = Self.reprendreDepuisLesReglagesOrdinaires(account: account, current: stored)
        values[account] = resolved
        loaded.insert(account)
        return resolved
    }

    /// Enregistre la valeur. Une chaîne vide supprime le secret.
    func set(_ newValue: String, for account: String) {
        values[account] = newValue
        loaded.insert(account)
        if newValue.isEmpty {
            try? KeychainStore.remove(service: Self.keychainService, account: account)
        } else {
            try? KeychainStore.store(newValue, service: Self.keychainService, account: account)
        }
        // Un secret ne reste jamais dans les réglages ordinaires, même si une
        // version précédente de l'app l'y avait laissé.
        UserDefaults.standard.removeObject(forKey: account)
    }

    /// Reprise unique : le token kDrive vivait dans `UserDefaults` avant cette version.
    private static func reprendreDepuisLesReglagesOrdinaires(account: String, current: String) -> String {
        let defaults = UserDefaults.standard
        guard let ancienne = defaults.string(forKey: account) else { return current }
        guard current.isEmpty, !ancienne.isEmpty else {
            defaults.removeObject(forKey: account)
            return current
        }
        if (try? KeychainStore.store(ancienne, service: keychainService, account: account)) != nil {
            defaults.removeObject(forKey: account)
        }
        return ancienne
    }
}

/// Remplacement de `@AppStorage` pour un secret : même usage (`$valeur` compris),
/// mais le stockage est le Keychain.
@propertyWrapper
struct SecretStorage: DynamicProperty {
    private let account: String

    init(wrappedValue: String, _ account: String) {
        _ = wrappedValue
        self.account = account
    }

    var wrappedValue: String {
        get { SecretVault.shared.value(for: account) }
        nonmutating set { SecretVault.shared.set(newValue, for: account) }
    }

    var projectedValue: Binding<String> {
        Binding(
            get: { SecretVault.shared.value(for: account) },
            set: { SecretVault.shared.set($0, for: account) }
        )
    }
}
