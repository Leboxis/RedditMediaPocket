import Foundation

public extension Notification.Name {
    static let pocketDonneesDidChange = Notification.Name("pocketDonneesDidChange")
    /// Envoyée quand une copie distante vient d'être appliquée, pour recharger l'interface.
    static let pocketDonneesRestaurees = Notification.Name("pocketDonneesRestaurees")
}

/// État d'un compte Reddit suivi, tel qu'il est gardé sur le serveur.
public struct CompteSuiviEtat: Codable, Sendable, Equatable {
    /// Vrai quand l'utilisateur a validé la petite coche « déjà téléchargé ».
    public var marque: Bool = false
    /// Fin du dernier parcours « Tout télécharger » réussi.
    public var dernierTelechargement: Date?
    /// Fin du dernier envoi kDrive réussi.
    public var dernierUpload: Date?

    public init(
        marque: Bool = false,
        dernierTelechargement: Date? = nil,
        dernierUpload: Date? = nil
    ) {
        self.marque = marque
        self.dernierTelechargement = dernierTelechargement
        self.dernierUpload = dernierUpload
    }
}

/// Ce qu'un ajout manuel a retenu, ignoré ou refusé. Les trois listes portent
/// les pseudos tels qu'ils ont été compris, dans l'ordre de la saisie.
public struct SuiviAjoutResultat: Sendable, Equatable {
    public var ajoutes: [String] = []
    public var dejaSuivis: [String] = []
    public var refuses: [String] = []

    public init(ajoutes: [String] = [], dejaSuivis: [String] = [], refuses: [String] = []) {
        self.ajoutes = ajoutes
        self.dejaSuivis = dejaSuivis
        self.refuses = refuses
    }

    public var isEmpty: Bool {
        ajoutes.isEmpty && dejaSuivis.isEmpty && refuses.isEmpty
    }
}

/// Résultat de la vérification d'un compte avant son ajout : le pseudo tel que
/// la plateforme l'écrit, et si l'app a réellement pu interroger la plateforme.
public struct SuiviResolution: Sendable, Equatable {
    public let pseudo: String
    public let verifie: Bool

    public init(pseudo: String, verifie: Bool) {
        self.pseudo = pseudo
        self.verifie = verifie
    }
}

/// Horodatages de synchronisation par pseudo (en minuscules) pour fusionner
/// deux appareils sans qu'une suppression ne ressuscite au prochain envoi.
public struct SuiviJournalSync: Codable, Sendable, Equatable {
    /// Dernière date d'ajout / présence confirmée de chaque pseudo.
    public var ajouts: [String: Date]
    /// Dernière date de suppression volontaire (pierre tombale) de chaque pseudo.
    public var suppressions: [String: Date]
    /// Dernière modification de l'état (coche / dates) de chaque pseudo.
    public var etatsMaj: [String: Date]

    public init(
        ajouts: [String: Date] = [:],
        suppressions: [String: Date] = [:],
        etatsMaj: [String: Date] = [:]
    ) {
        self.ajouts = ajouts
        self.suppressions = suppressions
        self.etatsMaj = etatsMaj
    }

    private enum CodingKeys: String, CodingKey {
        case ajouts, suppressions, etatsMaj
    }

    public init(from decoder: Decoder) throws {
        let conteneur = try decoder.container(keyedBy: CodingKeys.self)
        ajouts = try conteneur.decodeIfPresent([String: Date].self, forKey: .ajouts) ?? [:]
        suppressions = try conteneur.decodeIfPresent([String: Date].self, forKey: .suppressions) ?? [:]
        etatsMaj = try conteneur.decodeIfPresent([String: Date].self, forKey: .etatsMaj) ?? [:]
    }

    public var isEmpty: Bool {
        ajouts.isEmpty && suppressions.isEmpty && etatsMaj.isEmpty
    }

    public func fusionner(avec autre: SuiviJournalSync) -> SuiviJournalSync {
        func maxMerge(_ a: [String: Date], _ b: [String: Date]) -> [String: Date] {
            var resultat = a
            for (cle, date) in b {
                if let existant = resultat[cle] {
                    if date > existant { resultat[cle] = date }
                } else {
                    resultat[cle] = date
                }
            }
            return resultat
        }
        return SuiviJournalSync(
            ajouts: maxMerge(ajouts, autre.ajouts),
            suppressions: maxMerge(suppressions, autre.suppressions),
            etatsMaj: maxMerge(etatsMaj, autre.etatsMaj)
        )
    }

    public func estSupprime(_ pseudo: String) -> Bool {
        let cle = pseudo.lowercased()
        guard let suppression = suppressions[cle] else { return false }
        let ajout = ajouts[cle] ?? .distantPast
        return suppression >= ajout
    }
}

/// Plateforme d'un compte suivi dans l'écran Suivis et la synchro Cloudflare.
public enum PlateformeSuivi: String, CaseIterable, Identifiable, Sendable {
    case reddit
    case x
    case tiktok

    public var id: String { rawValue }
}

/// Stockage local des suivis (Reddit, X et TikTok) et de leurs états, séparé des coches historiques.
public enum SuiviStore {
    public static let cle = "following.etats"
    public static let cleListe = "following.liste"
    public static let cleMarques = "following.downloadedUsernames"
    public static let cleJournal = "following.journal"

    public static let cleEtatsX = "following.x.etats"
    public static let cleListeX = "following.x.liste"
    public static let cleMarquesX = "following.x.downloadedUsernames"
    public static let cleJournalX = "following.x.journal"

    public static let cleEtatsTikTok = "following.tiktok.etats"
    public static let cleListeTikTok = "following.tiktok.liste"
    public static let cleMarquesTikTok = "following.tiktok.downloadedUsernames"
    public static let cleJournalTikTok = "following.tiktok.journal"

    /// Comptes Reddit ajoutés à la main. La liste Reddit est servie par Reddit
    /// lui-même : sans cette provenance, un rechargement effacerait un compte
    /// suivi hors de la liste d'amis.
    public static let cleManuelsReddit = "following.reddit.manuels"

    /// Comptes Reddit supprimés localement par l'utilisateur afin qu'un
    /// rafraîchissement de `/prefs/friends/` ne les réintroduise pas.
    public static let cleMasquesReddit = "following.reddit.masques"

    private static func cleEtats(pour plateforme: PlateformeSuivi) -> String {
        switch plateforme {
        case .reddit: return cle
        case .x: return cleEtatsX
        case .tiktok: return cleEtatsTikTok
        }
    }

    private static func cleListe(pour plateforme: PlateformeSuivi) -> String {
        switch plateforme {
        case .reddit: return cleListe
        case .x: return cleListeX
        case .tiktok: return cleListeTikTok
        }
    }

    private static func cleMarques(pour plateforme: PlateformeSuivi) -> String {
        switch plateforme {
        case .reddit: return cleMarques
        case .x: return cleMarquesX
        case .tiktok: return cleMarquesTikTok
        }
    }

    private static func cleJournal(pour plateforme: PlateformeSuivi) -> String {
        switch plateforme {
        case .reddit: return cleJournal
        case .x: return cleJournalX
        case .tiktok: return cleJournalTikTok
        }
    }

    /// Cache mémoire des lectures `UserDefaults.standard` : la feuille
    /// « État kDrive » relit ces valeurs à chaque évaluation sans re-décoder le
    /// JSON à chaque fois. Invalidé sur chaque écriture `SuiviStore` et sur
    /// `UserDefaults.didChangeNotification` (ex. écriture directe `@AppStorage`).
    private static let cacheLock = NSLock()
    private static var cacheGeneration: UInt64 = 0
    private static var cacheObserverInstalled = false
    private static var listeCache: [PlateformeSuivi: [String]] = [:]
    private static var etatsCache: [PlateformeSuivi: [String: CompteSuiviEtat]] = [:]
    private static var marquesCache: [PlateformeSuivi: Set<String>] = [:]

    private static func installerObservateurSiBesoin() {
        cacheLock.lock()
        let dejaInstalle = cacheObserverInstalled
        if !dejaInstalle { cacheObserverInstalled = true }
        cacheLock.unlock()
        guard !dejaInstalle else { return }
        NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification,
            object: UserDefaults.standard,
            queue: nil
        ) { _ in
            viderCache()
        }
    }

    public static func invaliderCache() {
        viderCache()
    }

    private static func viderCache() {
        cacheLock.lock()
        defer { cacheLock.unlock() }
        cacheGeneration &+= 1
        listeCache.removeAll()
        etatsCache.removeAll()
        marquesCache.removeAll()
    }

    public static func charger(plateforme: PlateformeSuivi = .reddit, defaults: UserDefaults = .standard) -> [String: CompteSuiviEtat] {
        let estStandard = (defaults === UserDefaults.standard)
        var generationDepart: UInt64 = 0
        if estStandard {
            installerObservateurSiBesoin()
            cacheLock.lock()
            if let misEnCache = etatsCache[plateforme] {
                cacheLock.unlock()
                return misEnCache
            }
            generationDepart = cacheGeneration
            cacheLock.unlock()
        }
        let etats: [String: CompteSuiviEtat]
        if let donnees = defaults.data(forKey: cleEtats(pour: plateforme)),
           let decodes = try? JSONDecoder().decode([String: CompteSuiviEtat].self, from: donnees) {
            etats = decodes
        } else {
            etats = [:]
        }
        if estStandard {
            cacheLock.lock()
            if cacheGeneration == generationDepart {
                etatsCache[plateforme] = etats
            }
            cacheLock.unlock()
        }
        return etats
    }

    public static func chargerJournal(plateforme: PlateformeSuivi = .reddit, defaults: UserDefaults = .standard) -> SuiviJournalSync {
        guard let donnees = defaults.data(forKey: cleJournal(pour: plateforme)),
              let journal = try? JSONDecoder().decode(SuiviJournalSync.self, from: donnees) else {
            return SuiviJournalSync()
        }
        return journal
    }

    public static func enregistrerJournal(_ journal: SuiviJournalSync, plateforme: PlateformeSuivi = .reddit, defaults: UserDefaults = .standard) {
        guard let donnees = try? JSONEncoder().encode(journal) else { return }
        defaults.set(donnees, forKey: cleJournal(pour: plateforme))
    }

    private static func noterJournal(
        ajouts: [String] = [],
        suppressions: [String] = [],
        etatsMaj: [String] = [],
        plateforme: PlateformeSuivi,
        defaults: UserDefaults,
        date: Date = Date()
    ) {
        guard !ajouts.isEmpty || !suppressions.isEmpty || !etatsMaj.isEmpty else { return }
        var journal = chargerJournal(plateforme: plateforme, defaults: defaults)
        for pseudo in ajouts {
            let cle = pseudo.lowercased()
            guard !cle.isEmpty else { continue }
            journal.ajouts[cle] = date
        }
        for pseudo in suppressions {
            let cle = pseudo.lowercased()
            guard !cle.isEmpty else { continue }
            journal.suppressions[cle] = date
        }
        for pseudo in etatsMaj {
            let cle = pseudo.lowercased()
            guard !cle.isEmpty else { continue }
            journal.etatsMaj[cle] = date
        }
        enregistrerJournal(journal, plateforme: plateforme, defaults: defaults)
    }

    public static func enregistrer(_ etats: [String: CompteSuiviEtat], plateforme: PlateformeSuivi = .reddit, defaults: UserDefaults = .standard, notifier: Bool = true) {
        let precedents = charger(plateforme: plateforme, defaults: defaults)
        guard let donnees = try? JSONEncoder().encode(etats) else { return }
        defaults.set(donnees, forKey: cleEtats(pour: plateforme))
        if defaults === UserDefaults.standard { viderCache() }
        if notifier {
            let modifies = Set(precedents.keys).union(etats.keys).filter { precedents[$0]?.marque != etats[$0]?.marque }
            noterJournal(etatsMaj: Array(modifies), plateforme: plateforme, defaults: defaults)
            NotificationCenter.default.post(name: .pocketDonneesDidChange, object: nil)
        }
    }

    /// Nettoie et dédoublonne les pseudos sans casser leur casse d'origine ni leur ordre.
    public static func normaliserListe(_ pseudos: [String]) -> [String] {
        var vus = Set<String>()
        var resultat: [String] = []
        for brut in pseudos {
            let propre = brut.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !propre.isEmpty else { continue }
            guard vus.insert(propre.lowercased()).inserted else { continue }
            resultat.append(propre)
        }
        return resultat
    }

    /// Liste synchronisée des comptes suivis (casse d'origine conservée).
    public static func chargerListe(plateforme: PlateformeSuivi = .reddit, defaults: UserDefaults = .standard) -> [String] {
        let estStandard = (defaults === UserDefaults.standard)
        var generationDepart: UInt64 = 0
        if estStandard {
            installerObservateurSiBesoin()
            cacheLock.lock()
            if let misEnCache = listeCache[plateforme] {
                cacheLock.unlock()
                return misEnCache
            }
            generationDepart = cacheGeneration
            cacheLock.unlock()
        }
        let resultat: [String]
        if let donnees = defaults.data(forKey: cleListe(pour: plateforme)),
           let pseudos = try? JSONDecoder().decode([String].self, from: donnees) {
            resultat = normaliserListe(pseudos)
        } else {
            resultat = []
        }
        if estStandard {
            cacheLock.lock()
            if cacheGeneration == generationDepart {
                listeCache[plateforme] = resultat
            }
            cacheLock.unlock()
        }
        return resultat
    }

    /// Enregistre la liste complète des comptes suivis et déclenche la synchro si elle change.
    public static func enregistrerListe(_ pseudos: [String], plateforme: PlateformeSuivi = .reddit, defaults: UserDefaults = .standard, notifier: Bool = true) {
        let propre = normaliserListe(pseudos)
        let dejaEnregistre = defaults.object(forKey: cleListe(pour: plateforme)) != nil
        guard !dejaEnregistre || propre != chargerListe(plateforme: plateforme, defaults: defaults) else { return }
        guard let donnees = try? JSONEncoder().encode(propre) else { return }
        defaults.set(donnees, forKey: cleListe(pour: plateforme))
        if defaults === UserDefaults.standard { viderCache() }
        if notifier {
            NotificationCenter.default.post(name: .pocketDonneesDidChange, object: nil)
        }
    }

    /// Liste des comptes Reddit ajoutés à la main, hors de la liste d'amis.
    public static func chargerSuivisRedditManuels(defaults: UserDefaults = .standard) -> [String] {
        guard let donnees = defaults.data(forKey: cleManuelsReddit),
              let pseudos = try? JSONDecoder().decode([String].self, from: donnees) else { return [] }
        return normaliserListe(pseudos)
    }

    public static func enregistrerSuivisRedditManuels(_ pseudos: [String], defaults: UserDefaults = .standard, notifier: Bool = true) {
        let propre = normaliserListe(pseudos)
        let dejaEnregistre = defaults.object(forKey: cleManuelsReddit) != nil
        guard !dejaEnregistre || propre != chargerSuivisRedditManuels(defaults: defaults) else { return }
        guard let donnees = try? JSONEncoder().encode(propre) else { return }
        defaults.set(donnees, forKey: cleManuelsReddit)
        if notifier {
            NotificationCenter.default.post(name: .pocketDonneesDidChange, object: nil)
        }
    }

    /// Liste des comptes Reddit supprimés localement pour qu'un rafraîchissement
    /// de la liste d'amis ne les fasse pas réapparaître.
    public static func chargerSuivisRedditMasques(defaults: UserDefaults = .standard) -> [String] {
        guard let donnees = defaults.data(forKey: cleMasquesReddit),
              let pseudos = try? JSONDecoder().decode([String].self, from: donnees) else { return [] }
        return normaliserListe(pseudos)
    }

    public static func enregistrerSuivisRedditMasques(_ pseudos: [String], defaults: UserDefaults = .standard, notifier: Bool = true) {
        let propre = normaliserListe(pseudos)
        let dejaEnregistre = defaults.object(forKey: cleMasquesReddit) != nil
        guard !dejaEnregistre || propre != chargerSuivisRedditMasques(defaults: defaults) else { return }
        guard let donnees = try? JSONEncoder().encode(propre) else { return }
        defaults.set(donnees, forKey: cleMasquesReddit)
        if notifier {
            NotificationCenter.default.post(name: .pocketDonneesDidChange, object: nil)
        }
    }

    /// Ajoute les comptes ajoutés à la main à la liste servie par la plateforme,
    /// sans doublon et sans toucher à l'ordre de celle-ci.
    public static func fusionnerListes(_ distants: [String], manuels: [String]) -> [String] {
        var resultat = normaliserListe(distants)
        var cles = Set(resultat.map { $0.lowercased() })
        for manuel in normaliserListe(manuels) where cles.insert(manuel.lowercased()).inserted {
            resultat.append(manuel)
        }
        return resultat
    }

    /// Enregistre la liste telle que la plateforme la sert. Pour Reddit, les
    /// comptes ajoutés à la main sont conservés et ceux supprimés localement
    /// restent masqués même s'ils figurent toujours dans `/prefs/friends/`.
    public static func enregistrerListeDistante(
        _ pseudos: [String],
        plateforme: PlateformeSuivi = .reddit,
        defaults: UserDefaults = .standard,
        notifier: Bool = true
    ) {
        let distants = normaliserListe(pseudos)
        switch plateforme {
        case .reddit:
            let masques = Set(chargerSuivisRedditMasques(defaults: defaults).map { $0.lowercased() })
            let visibles = distants.filter { !masques.contains($0.lowercased()) }
            enregistrerListe(
                fusionnerListes(visibles, manuels: chargerSuivisRedditManuels(defaults: defaults)),
                plateforme: .reddit,
                defaults: defaults,
                notifier: notifier
            )
        case .x, .tiktok:
            enregistrerListe(distants, plateforme: plateforme, defaults: defaults, notifier: notifier)
        }
    }

    /// Ajoute manuellement un pseudo X (accepte `@pseudo`, `pseudo`, `tw/pseudo` ou une URL x.com).
    @discardableResult
    public static func ajouterSuiviX(_ saisie: String, defaults: UserDefaults = .standard, notifier: Bool = true) throws -> String {
        try ajouterSuiviManuel(saisie, plateforme: .x, defaults: defaults, notifier: notifier)
    }

    /// Ajoute manuellement un pseudo TikTok (accepte `@pseudo`, `pseudo`, `tt/pseudo` ou une URL tiktok.com/@pseudo).
    @discardableResult
    public static func ajouterSuiviTikTok(_ saisie: String, defaults: UserDefaults = .standard, notifier: Bool = true) throws -> String {
        try ajouterSuiviManuel(saisie, plateforme: .tiktok, defaults: defaults, notifier: notifier)
    }

    /// Valide une saisie et renvoie le pseudo tel que la plateforme l'écrit.
    public static func normaliserPseudo(_ saisie: String, plateforme: PlateformeSuivi) throws -> String {
        switch plateforme {
        case .x: return try XTwitterAPI.username(saisie)
        case .tiktok: return try TikTokAPI.username(saisie)
        case .reddit: return try MediaExtractor.username(saisie)
        }
    }

    /// Découpe une saisie multiple : retours à la ligne, virgules, points-virgules
    /// et espaces séparent les pseudos. Une adresse de profil collée reste d'un
    /// seul bloc, elle n'en contient aucun.
    public static func decouperSaisie(_ saisie: String) -> [String] {
        saisie.components(separatedBy: CharacterSet(charactersIn: " ,;\n\r\t"))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    /// Ajoute une ou plusieurs saisies d'un coup, sans s'arrêter au premier
    /// refus : l'appelant peut ainsi afficher ce qui est entré, ce qui existait
    /// déjà et ce qui n'a pas été compris.
    @discardableResult
    public static func ajouterSuivisManuels(
        _ saisie: String,
        plateforme: PlateformeSuivi,
        defaults: UserDefaults = .standard,
        notifier: Bool = true
    ) -> SuiviAjoutResultat {
        var liste = chargerListe(plateforme: plateforme, defaults: defaults)
        var cles = Set(liste.map { $0.lowercased() })
        var resultat = SuiviAjoutResultat()
        for brut in decouperSaisie(saisie) {
            guard let pseudo = try? normaliserPseudo(brut, plateforme: plateforme) else {
                resultat.refuses.append(brut)
                continue
            }
            guard cles.insert(pseudo.lowercased()).inserted else {
                resultat.dejaSuivis.append(pseudo)
                continue
            }
            liste.append(pseudo)
            resultat.ajoutes.append(pseudo)
        }
        guard !resultat.ajoutes.isEmpty else { return resultat }
        noterJournal(ajouts: resultat.ajoutes, plateforme: plateforme, defaults: defaults)
        enregistrerListe(liste, plateforme: plateforme, defaults: defaults, notifier: notifier)
        if plateforme == .reddit {
            let clesAjoutees = Set(resultat.ajoutes.map { $0.lowercased() })
            let masquesRestants = chargerSuivisRedditMasques(defaults: defaults)
                .filter { !clesAjoutees.contains($0.lowercased()) }
            enregistrerSuivisRedditMasques(masquesRestants, defaults: defaults, notifier: false)
            enregistrerSuivisRedditManuels(
                chargerSuivisRedditManuels(defaults: defaults) + resultat.ajoutes,
                defaults: defaults,
                notifier: notifier
            )
        }
        return resultat
    }

    /// Ajoute manuellement un pseudo X ou TikTok en validant son format.
    @discardableResult
    public static func ajouterSuiviManuel(_ saisie: String, plateforme: PlateformeSuivi, defaults: UserDefaults = .standard, notifier: Bool = true) throws -> String {
        let pseudo = try normaliserPseudo(saisie, plateforme: plateforme)
        ajouterSuivisManuels(pseudo, plateforme: plateforme, defaults: defaults, notifier: notifier)
        return pseudo
    }

    /// Retire un pseudo de la liste manuelle X (sans effacer son historique si jamais il est réajouté).
    public static func supprimerSuiviX(_ pseudo: String, defaults: UserDefaults = .standard, notifier: Bool = true) {
        supprimerSuiviManuel(pseudo, plateforme: .x, defaults: defaults, notifier: notifier)
    }

    /// Retire un pseudo de la liste manuelle TikTok.
    public static func supprimerSuiviTikTok(_ pseudo: String, defaults: UserDefaults = .standard, notifier: Bool = true) {
        supprimerSuiviManuel(pseudo, plateforme: .tiktok, defaults: defaults, notifier: notifier)
    }

    /// Retire un pseudo d'une liste de suivis et enregistre la pierre tombale de synchro.
    public static func supprimerSuiviManuel(_ pseudo: String, plateforme: PlateformeSuivi, defaults: UserDefaults = .standard, notifier: Bool = true) {
        let liste = chargerListe(plateforme: plateforme, defaults: defaults)
            .filter { $0.caseInsensitiveCompare(pseudo) != .orderedSame }
        noterJournal(suppressions: [pseudo], plateforme: plateforme, defaults: defaults)
        enregistrerListe(liste, plateforme: plateforme, defaults: defaults, notifier: notifier)
        guard plateforme == .reddit else { return }
        let manuels = chargerSuivisRedditManuels(defaults: defaults)
        let etaitManuel = manuels.contains { $0.caseInsensitiveCompare(pseudo) == .orderedSame }
        if etaitManuel {
            enregistrerSuivisRedditManuels(
                manuels.filter { $0.caseInsensitiveCompare(pseudo) != .orderedSame },
                defaults: defaults,
                notifier: notifier
            )
        }
        // Mémorise la suppression locale pour qu'un rechargement de `/prefs/friends/`
        // ne réintroduise pas le compte.
        enregistrerSuivisRedditMasques(
            chargerSuivisRedditMasques(defaults: defaults) + [pseudo.lowercased()],
            defaults: defaults,
            notifier: notifier
        )
    }

    /// Renomme un suivi manuel en gardant sa place dans la liste et
    /// en transférant son historique (statut et coche) sur le nouveau pseudo.
    @discardableResult
    public static func renommerSuiviManuel(
        _ pseudoActuel: String,
        saisie: String,
        plateforme: PlateformeSuivi,
        defaults: UserDefaults = .standard,
        notifier: Bool = true
    ) throws -> String {
        let nouveauPseudo = try normaliserPseudo(saisie, plateforme: plateforme)

        var liste = chargerListe(plateforme: plateforme, defaults: defaults)
        guard let index = liste.firstIndex(where: { $0.caseInsensitiveCompare(pseudoActuel) == .orderedSame }) else {
            throw NetworkError.invalid(L("Ce suivi n'existe plus.", "This follow no longer exists."))
        }
        if let doublon = liste.firstIndex(where: { $0.caseInsensitiveCompare(nouveauPseudo) == .orderedSame }),
           doublon != index {
            throw NetworkError.invalid(L("Ce compte est déjà suivi.", "This account is already followed."))
        }

        let ancienneCle = pseudoActuel.lowercased()
        let nouvelleCle = nouveauPseudo.lowercased()
        if ancienneCle != nouvelleCle {
            noterJournal(
                ajouts: [nouveauPseudo],
                suppressions: [pseudoActuel],
                etatsMaj: [nouveauPseudo],
                plateforme: plateforme,
                defaults: defaults
            )
            var etats = charger(plateforme: plateforme, defaults: defaults)
            if let etat = etats.removeValue(forKey: ancienneCle) {
                var fusion = etat
                // Un pseudo déjà supprimé peut encore avoir un historique : on le garde.
                if let existant = etats[nouvelleCle] {
                    fusion.marque = fusion.marque || existant.marque
                    fusion.dernierTelechargement = [fusion.dernierTelechargement, existant.dernierTelechargement]
                        .compactMap { $0 }.max()
                    fusion.dernierUpload = [fusion.dernierUpload, existant.dernierUpload]
                        .compactMap { $0 }.max()
                }
                etats[nouvelleCle] = fusion
                enregistrer(etats, plateforme: plateforme, defaults: defaults, notifier: notifier)
            }
            var marques = chargerMarques(plateforme: plateforme, defaults: defaults)
            if marques.remove(ancienneCle) != nil {
                marques.insert(nouvelleCle)
                enregistrerMarques(marques, plateforme: plateforme, defaults: defaults, notifier: notifier)
            }
        }
        if liste[index] != nouveauPseudo {
            liste[index] = nouveauPseudo
            enregistrerListe(liste, plateforme: plateforme, defaults: defaults, notifier: notifier)
        }
        if plateforme == .reddit {
            var manuels = chargerSuivisRedditManuels(defaults: defaults)
            if let idxManuel = manuels.firstIndex(where: { $0.caseInsensitiveCompare(pseudoActuel) == .orderedSame }) {
                manuels[idxManuel] = nouveauPseudo
                enregistrerSuivisRedditManuels(manuels, defaults: defaults, notifier: notifier)
            }
            let masques = chargerSuivisRedditMasques(defaults: defaults)
                .filter { $0.caseInsensitiveCompare(nouveauPseudo) != .orderedSame }
            enregistrerSuivisRedditMasques(masques, defaults: defaults, notifier: false)
        }
        return nouveauPseudo
    }

    /// Retourne les suivis connus hors connexion : la liste synchronisée dès qu'elle
    /// a déjà été enregistrée (même vide après suppression du dernier compte),
    /// sinon un repli sur les comptes ayant déjà un statut ou une coche (anciennes sauvegardes).
    public static func pseudosConnus(plateforme: PlateformeSuivi = .reddit, defaults: UserDefaults = .standard) -> [String] {
        if defaults.object(forKey: cleListe(pour: plateforme)) != nil {
            return chargerListe(plateforme: plateforme, defaults: defaults)
        }
        let etats = charger(plateforme: plateforme, defaults: defaults)
        let marques = chargerMarques(plateforme: plateforme, defaults: defaults)
        return Set(etats.keys).union(marques).sorted()
    }

    public static func chargerMarques(plateforme: PlateformeSuivi = .reddit, defaults: UserDefaults = .standard) -> Set<String> {
        let estStandard = (defaults === UserDefaults.standard)
        var generationDepart: UInt64 = 0
        if estStandard {
            installerObservateurSiBesoin()
            cacheLock.lock()
            if let misEnCache = marquesCache[plateforme] {
                cacheLock.unlock()
                return misEnCache
            }
            generationDepart = cacheGeneration
            cacheLock.unlock()
        }
        let donnees = defaults.data(forKey: cleMarques(pour: plateforme)) ?? Data()
        let marques = Set((try? JSONDecoder().decode([String].self, from: donnees)) ?? [])
        if estStandard {
            cacheLock.lock()
            if cacheGeneration == generationDepart {
                marquesCache[plateforme] = marques
            }
            cacheLock.unlock()
        }
        return marques
    }

    public static func enregistrerMarques(_ marques: Set<String>, plateforme: PlateformeSuivi = .reddit, defaults: UserDefaults = .standard, notifier: Bool = true) {
        let precedentes = chargerMarques(plateforme: plateforme, defaults: defaults)
        guard let donnees = try? JSONEncoder().encode(marques.sorted()) else { return }
        defaults.set(donnees, forKey: cleMarques(pour: plateforme))
        if defaults === UserDefaults.standard { viderCache() }
        if notifier {
            let modifies = precedentes.symmetricDifference(marques)
            noterJournal(etatsMaj: Array(modifies), plateforme: plateforme, defaults: defaults)
            NotificationCenter.default.post(name: .pocketDonneesDidChange, object: nil)
        }
    }

    /// Reconnaît les collections d'utilisateur Reddit (`u/pseudo`), X (`tw/pseudo`) et TikTok (`tt/pseudo`).
    public static func identifiantCollection(_ libelle: String) -> (plateforme: PlateformeSuivi, pseudo: String)? {
        if libelle.hasPrefix("u/") {
            let pseudo = String(libelle.dropFirst(2)).lowercased()
            return pseudo.isEmpty ? nil : (.reddit, pseudo)
        }
        if libelle.hasPrefix("tw/") {
            let pseudo = String(libelle.dropFirst(3)).lowercased()
            return pseudo.isEmpty ? nil : (.x, pseudo)
        }
        if libelle.hasPrefix("tt/") {
            let pseudo = String(libelle.dropFirst(3)).lowercased()
            return pseudo.isEmpty ? nil : (.tiktok, pseudo)
        }
        return nil
    }

    /// N'accepte que les collections d'utilisateur Reddit (`u/pseudo`).
    public static func pseudoReddit(_ libelle: String) -> String? {
        guard let id = identifiantCollection(libelle), id.plateforme == .reddit else { return nil }
        return id.pseudo
    }

    public static func noterTelechargement(pseudo: String, plateforme: PlateformeSuivi = .reddit, defaults: UserDefaults = .standard) {
        let clePseudo = pseudo.lowercased()
        guard !clePseudo.isEmpty else { return }
        var etats = charger(plateforme: plateforme, defaults: defaults)
        var etat = etats[clePseudo] ?? CompteSuiviEtat()
        etat.dernierTelechargement = Date()
        etats[clePseudo] = etat
        enregistrer(etats, plateforme: plateforme, defaults: defaults)
    }

    public static func noterUpload(pseudo: String, plateforme: PlateformeSuivi = .reddit, defaults: UserDefaults = .standard) {
        let clePseudo = pseudo.lowercased()
        guard !clePseudo.isEmpty else { return }
        var etats = charger(plateforme: plateforme, defaults: defaults)
        var etat = etats[clePseudo] ?? CompteSuiviEtat()
        etat.dernierUpload = Date()
        etats[clePseudo] = etat
        enregistrer(etats, plateforme: plateforme, defaults: defaults)
    }
}

/// La seule copie envoyée au serveur : tous les comptes suivis (Reddit, X et TikTok) et leurs statuts.
public struct PocketSnapshot: Codable, Sendable {
    /// Liste complète des comptes Reddit suivis (casse d'origine conservée).
    public var suivis: [String]
    /// Statut Reddit (coche, dernier téléchargement, dernier upload) indexé par pseudo en minuscules.
    public var comptes: [String: CompteSuiviEtat]
    /// Liste manuelle des comptes X suivis (casse d'origine conservée).
    public var suivisX: [String]
    /// Statut X (coche, dernier téléchargement, dernier upload) indexé par pseudo en minuscules.
    public var comptesX: [String: CompteSuiviEtat]
    /// Liste manuelle des comptes TikTok suivis (casse d'origine conservée).
    public var suivisTikTok: [String]
    /// Statut TikTok (coche, dernier téléchargement, dernier upload) indexé par pseudo en minuscules.
    public var comptesTikTok: [String: CompteSuiviEtat]
    /// Comptes Reddit ajoutés à la main, que la liste d'amis ne porte pas.
    public var suivisManuelsReddit: [String]
    /// Comptes Reddit supprimés localement, masqués lors des rafraîchissements.
    public var suivisMasquesReddit: [String]
    /// Horodatages et pierres tombales par plateforme pour la fusion multi-appareils.
    public var journalReddit: SuiviJournalSync
    public var journalX: SuiviJournalSync
    public var journalTikTok: SuiviJournalSync

    private var suivisPresent: Bool
    private var suivisXPresent: Bool
    private var suivisTikTokPresent: Bool
    private var suivisManuelsRedditPresent: Bool
    private var suivisMasquesRedditPresent: Bool

    private enum CodingKeys: String, CodingKey {
        case suivis, comptes, suivisX, comptesX, suivisTikTok, comptesTikTok
        case suivisManuelsReddit, suivisMasquesReddit
        case journalReddit, journalX, journalTikTok
    }

    public init(
        suivis: [String] = [],
        comptes: [String: CompteSuiviEtat] = [:],
        suivisX: [String] = [],
        comptesX: [String: CompteSuiviEtat] = [:],
        suivisTikTok: [String] = [],
        comptesTikTok: [String: CompteSuiviEtat] = [:],
        suivisManuelsReddit: [String] = [],
        suivisMasquesReddit: [String] = [],
        journalReddit: SuiviJournalSync = SuiviJournalSync(),
        journalX: SuiviJournalSync = SuiviJournalSync(),
        journalTikTok: SuiviJournalSync = SuiviJournalSync()
    ) {
        self.suivis = SuiviStore.normaliserListe(suivis)
        self.comptes = comptes
        self.suivisX = SuiviStore.normaliserListe(suivisX)
        self.comptesX = comptesX
        self.suivisTikTok = SuiviStore.normaliserListe(suivisTikTok)
        self.comptesTikTok = comptesTikTok
        self.suivisManuelsReddit = SuiviStore.normaliserListe(suivisManuelsReddit)
        self.suivisMasquesReddit = SuiviStore.normaliserListe(suivisMasquesReddit)
        self.journalReddit = journalReddit
        self.journalX = journalX
        self.journalTikTok = journalTikTok
        self.suivisPresent = true
        self.suivisXPresent = true
        self.suivisTikTokPresent = true
        self.suivisManuelsRedditPresent = true
        self.suivisMasquesRedditPresent = true
    }

    /// Tolère une ancienne copie qui ne contenait pas certains champs : un champ
    /// absent n'écrase pas la donnée locale lors de `appliquer()`.
    public init(from decoder: Decoder) throws {
        let conteneur = try decoder.container(keyedBy: CodingKeys.self)
        let bruts = try conteneur.decodeIfPresent([String].self, forKey: .suivis)
        suivisPresent = (bruts != nil)
        suivis = SuiviStore.normaliserListe(bruts ?? [])
        comptes = try conteneur.decodeIfPresent([String: CompteSuiviEtat].self, forKey: .comptes) ?? [:]
        let brutsX = try conteneur.decodeIfPresent([String].self, forKey: .suivisX)
        suivisXPresent = (brutsX != nil)
        suivisX = SuiviStore.normaliserListe(brutsX ?? [])
        comptesX = try conteneur.decodeIfPresent([String: CompteSuiviEtat].self, forKey: .comptesX) ?? [:]
        let brutsTikTok = try conteneur.decodeIfPresent([String].self, forKey: .suivisTikTok)
        suivisTikTokPresent = (brutsTikTok != nil)
        suivisTikTok = SuiviStore.normaliserListe(brutsTikTok ?? [])
        comptesTikTok = try conteneur.decodeIfPresent([String: CompteSuiviEtat].self, forKey: .comptesTikTok) ?? [:]
        let brutsManuels = try conteneur.decodeIfPresent([String].self, forKey: .suivisManuelsReddit)
        suivisManuelsRedditPresent = (brutsManuels != nil)
        suivisManuelsReddit = SuiviStore.normaliserListe(brutsManuels ?? [])
        let brutsMasques = try conteneur.decodeIfPresent([String].self, forKey: .suivisMasquesReddit)
        suivisMasquesRedditPresent = (brutsMasques != nil)
        suivisMasquesReddit = SuiviStore.normaliserListe(brutsMasques ?? [])
        journalReddit = try conteneur.decodeIfPresent(SuiviJournalSync.self, forKey: .journalReddit) ?? SuiviJournalSync()
        journalX = try conteneur.decodeIfPresent(SuiviJournalSync.self, forKey: .journalX) ?? SuiviJournalSync()
        journalTikTok = try conteneur.decodeIfPresent(SuiviJournalSync.self, forKey: .journalTikTok) ?? SuiviJournalSync()
    }

    private static func fusionnerEtats(plateforme: PlateformeSuivi, defaults: UserDefaults) -> [String: CompteSuiviEtat] {
        var etats = SuiviStore.charger(plateforme: plateforme, defaults: defaults)
        let marques = SuiviStore.chargerMarques(plateforme: plateforme, defaults: defaults)
        for (pseudo, etat) in etats {
            var copie = etat
            copie.marque = marques.contains(pseudo)
            etats[pseudo] = copie
        }
        for pseudo in marques where etats[pseudo] == nil {
            etats[pseudo] = CompteSuiviEtat(marque: true)
        }
        return etats
    }

    @MainActor
    public static func capturer(defaults: UserDefaults = .standard) -> PocketSnapshot {
        var snapshot = PocketSnapshot(
            suivis: SuiviStore.chargerListe(plateforme: .reddit, defaults: defaults),
            comptes: fusionnerEtats(plateforme: .reddit, defaults: defaults),
            suivisX: SuiviStore.chargerListe(plateforme: .x, defaults: defaults),
            comptesX: fusionnerEtats(plateforme: .x, defaults: defaults),
            suivisTikTok: SuiviStore.chargerListe(plateforme: .tiktok, defaults: defaults),
            comptesTikTok: fusionnerEtats(plateforme: .tiktok, defaults: defaults),
            suivisManuelsReddit: SuiviStore.chargerSuivisRedditManuels(defaults: defaults),
            suivisMasquesReddit: SuiviStore.chargerSuivisRedditMasques(defaults: defaults),
            journalReddit: SuiviStore.chargerJournal(plateforme: .reddit, defaults: defaults),
            journalX: SuiviStore.chargerJournal(plateforme: .x, defaults: defaults),
            journalTikTok: SuiviStore.chargerJournal(plateforme: .tiktok, defaults: defaults)
        )
        snapshot.suivisPresent = defaults.object(forKey: SuiviStore.cleListe) != nil
        snapshot.suivisXPresent = defaults.object(forKey: SuiviStore.cleListeX) != nil
        snapshot.suivisTikTokPresent = defaults.object(forKey: SuiviStore.cleListeTikTok) != nil
        snapshot.suivisManuelsRedditPresent = defaults.object(forKey: SuiviStore.cleManuelsReddit) != nil
        snapshot.suivisMasquesRedditPresent = defaults.object(forKey: SuiviStore.cleMasquesReddit) != nil
        return snapshot
    }

    /// Fusionne l'état local (`self`) avec une copie distante en respectant les
    /// horodatages et pierres tombales : une suppression plus récente que le
    /// dernier ajout ne ressuscite pas depuis un second appareil.
    public func fusionner(avec distant: PocketSnapshot) -> PocketSnapshot {
        func fusionnerListe(_ local: [String], _ remote: [String], journal: SuiviJournalSync) -> [String] {
            let union = SuiviStore.normaliserListe(local + remote)
            return union.filter { !journal.estSupprime($0) }
        }

        func fusionnerDicoEtats(
            _ local: [String: CompteSuiviEtat],
            _ remote: [String: CompteSuiviEtat],
            journalLocal: SuiviJournalSync,
            journalDistant: SuiviJournalSync
        ) -> [String: CompteSuiviEtat] {
            var resultat: [String: CompteSuiviEtat] = [:]
            for cle in Set(local.keys).union(remote.keys) {
                switch (local[cle], remote[cle]) {
                case let (l?, d?):
                    let dateL = journalLocal.etatsMaj[cle] ?? .distantPast
                    let dateD = journalDistant.etatsMaj[cle] ?? .distantPast
                    let marque: Bool
                    if dateL > dateD {
                        marque = l.marque
                    } else if dateD > dateL {
                        marque = d.marque
                    } else {
                        marque = l.marque || d.marque
                    }
                    resultat[cle] = CompteSuiviEtat(
                        marque: marque,
                        dernierTelechargement: [l.dernierTelechargement, d.dernierTelechargement].compactMap { $0 }.max(),
                        dernierUpload: [l.dernierUpload, d.dernierUpload].compactMap { $0 }.max()
                    )
                case let (l?, nil):
                    let dateL = journalLocal.etatsMaj[cle] ?? .distantPast
                    let dateD = journalDistant.etatsMaj[cle] ?? .distantPast
                    var copie = l
                    if dateD > dateL { copie.marque = false }
                    resultat[cle] = copie
                case let (nil, d?):
                    let dateL = journalLocal.etatsMaj[cle] ?? .distantPast
                    let dateD = journalDistant.etatsMaj[cle] ?? .distantPast
                    var copie = d
                    if dateL > dateD { copie.marque = false }
                    resultat[cle] = copie
                case (nil, nil):
                    break
                }
            }
            return resultat
        }

        let jReddit = journalReddit.fusionner(avec: distant.journalReddit)
        let jX = journalX.fusionner(avec: distant.journalX)
        let jTikTok = journalTikTok.fusionner(avec: distant.journalTikTok)

        let manuelsReddit: [String]
        if suivisManuelsRedditPresent && distant.suivisManuelsRedditPresent {
            manuelsReddit = fusionnerListe(suivisManuelsReddit, distant.suivisManuelsReddit, journal: jReddit)
        } else if distant.suivisManuelsRedditPresent {
            manuelsReddit = distant.suivisManuelsReddit.filter { !jReddit.estSupprime($0) }
        } else {
            manuelsReddit = suivisManuelsReddit.filter { !jReddit.estSupprime($0) }
        }

        let masquesReddit: [String]
        if suivisMasquesRedditPresent || distant.suivisMasquesRedditPresent {
            let unionMasques = SuiviStore.normaliserListe(suivisMasquesReddit + distant.suivisMasquesReddit)
            masquesReddit = unionMasques.filter { pseudo in
                let cle = pseudo.lowercased()
                let ajout = jReddit.ajouts[cle] ?? .distantPast
                let supp = jReddit.suppressions[cle] ?? .distantPast
                return ajout <= supp
            }
        } else {
            masquesReddit = []
        }

        var fusion = PocketSnapshot(
            suivis: fusionnerListe(suivis, distant.suivis, journal: jReddit),
            comptes: fusionnerDicoEtats(comptes, distant.comptes, journalLocal: journalReddit, journalDistant: distant.journalReddit),
            suivisX: fusionnerListe(suivisX, distant.suivisX, journal: jX),
            comptesX: fusionnerDicoEtats(comptesX, distant.comptesX, journalLocal: journalX, journalDistant: distant.journalX),
            suivisTikTok: fusionnerListe(suivisTikTok, distant.suivisTikTok, journal: jTikTok),
            comptesTikTok: fusionnerDicoEtats(comptesTikTok, distant.comptesTikTok, journalLocal: journalTikTok, journalDistant: distant.journalTikTok),
            suivisManuelsReddit: manuelsReddit,
            suivisMasquesReddit: masquesReddit,
            journalReddit: jReddit,
            journalX: jX,
            journalTikTok: jTikTok
        )
        fusion.suivisPresent = suivisPresent || distant.suivisPresent
        fusion.suivisXPresent = suivisXPresent || distant.suivisXPresent
        fusion.suivisTikTokPresent = suivisTikTokPresent || distant.suivisTikTokPresent
        fusion.suivisManuelsRedditPresent = suivisManuelsRedditPresent || distant.suivisManuelsRedditPresent
        fusion.suivisMasquesRedditPresent = suivisMasquesRedditPresent || distant.suivisMasquesRedditPresent
        return fusion
    }

    @MainActor
    public func appliquer(defaults: UserDefaults = .standard) {
        if suivisPresent {
            SuiviStore.enregistrerListe(suivis, plateforme: .reddit, defaults: defaults, notifier: false)
        }
        if suivisManuelsRedditPresent {
            SuiviStore.enregistrerSuivisRedditManuels(suivisManuelsReddit, defaults: defaults, notifier: false)
        }
        if suivisMasquesRedditPresent {
            SuiviStore.enregistrerSuivisRedditMasques(suivisMasquesReddit, defaults: defaults, notifier: false)
        }
        SuiviStore.enregistrerJournal(journalReddit, plateforme: .reddit, defaults: defaults)
        SuiviStore.enregistrer(comptes, plateforme: .reddit, defaults: defaults, notifier: false)
        SuiviStore.enregistrerMarques(
            Set(comptes.filter { $0.value.marque }.keys),
            plateforme: .reddit,
            defaults: defaults,
            notifier: false
        )

        if suivisXPresent {
            SuiviStore.enregistrerListe(suivisX, plateforme: .x, defaults: defaults, notifier: false)
        }
        SuiviStore.enregistrerJournal(journalX, plateforme: .x, defaults: defaults)
        SuiviStore.enregistrer(comptesX, plateforme: .x, defaults: defaults, notifier: false)
        SuiviStore.enregistrerMarques(
            Set(comptesX.filter { $0.value.marque }.keys),
            plateforme: .x,
            defaults: defaults,
            notifier: false
        )

        if suivisTikTokPresent {
            SuiviStore.enregistrerListe(suivisTikTok, plateforme: .tiktok, defaults: defaults, notifier: false)
        }
        SuiviStore.enregistrerJournal(journalTikTok, plateforme: .tiktok, defaults: defaults)
        SuiviStore.enregistrer(comptesTikTok, plateforme: .tiktok, defaults: defaults, notifier: false)
        SuiviStore.enregistrerMarques(
            Set(comptesTikTok.filter { $0.value.marque }.keys),
            plateforme: .tiktok,
            defaults: defaults,
            notifier: false
        )
    }

    /// Représentation JSON pour le champ `data` de l'élément envoyé au serveur.
    public var jsonValue: JSONValue? {
        guard let donnees = try? JSONEncoder().encode(self),
              let objet = try? JSONSerialization.jsonObject(with: donnees) else { return nil }
        return JSONValue.depuis(objet)
    }
}
