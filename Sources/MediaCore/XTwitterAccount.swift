import Foundation

/// Compte X tel que `UserByScreenName` le décrit.
///
/// Il sert à vérifier un compte **au moment où il est ajouté aux suivis** :
/// l'identifiant stable et le pseudo d'origine évitent d'enregistrer une faute
/// de frappe, et la visibilité explique pourquoi un parcours ne produirait rien.
public struct XTwitterAccountInfo: Hashable, Sendable {
    /// Identifiant numérique du compte, celui qu'attend la route `/media`.
    public let id: String
    /// Pseudo tel que X l'écrit, quand la réponse le porte.
    public let username: String?
    /// Compte protégé : ses médias ne sont pas lisibles sans autorisation.
    public let isProtected: Bool

    public init(id: String, username: String?, isProtected: Bool) {
        self.id = id
        self.username = username
        self.isProtected = isProtected
    }
}

public enum XTwitterAccount {
    /// Lit la réponse `UserByScreenName`. Un compte suspendu, inexistant ou
    /// protégé arrive sans `legacy` exploitable : c'est `unknownAccount`, comme
    /// pour `XTwitterMedia.parseUser`.
    public static func parse(_ data: Data) throws -> XTwitterAccountInfo {
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let payload = root["data"] as? [String: Any],
              let user = payload["user"] as? [String: Any],
              let result = user["result"] as? [String: Any] else {
            throw XTwitterError.verificationFailed
        }
        if (result["__typename"] as? String) == "UserUnavailable" {
            throw XTwitterError.unknownAccount
        }
        let legacy = result["legacy"] as? [String: Any]
        let id = (result["rest_id"] as? String) ?? (legacy?["id_str"] as? String)
        guard let id, !id.isEmpty else { throw XTwitterError.unknownAccount }
        return XTwitterAccountInfo(
            id: id,
            username: (legacy?["screen_name"] as? String).flatMap { $0.isEmpty ? nil : $0 },
            isProtected: legacy?["protected"] as? Bool ?? false
        )
    }
}
