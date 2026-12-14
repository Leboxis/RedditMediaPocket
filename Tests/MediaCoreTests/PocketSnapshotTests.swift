import Foundation
import XCTest
@testable import MediaCore

final class PocketSnapshotTests: XCTestCase {
    private var suiteName: String!
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        suiteName = "PocketSnapshotTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        suiteName = nil
        super.tearDown()
    }

    @MainActor
    func testCaptureEtRestaurationDesSuivisEtStatuts() throws {
        let telechargement = Date(timeIntervalSince1970: 1_760_000_000)
        let upload = Date(timeIntervalSince1970: 1_760_003_600)

        SuiviStore.enregistrerListe(["Alice", "Bob", "alice", "  ", "Charlie"], defaults: defaults, notifier: false)
        SuiviStore.enregistrer(
            ["alice": CompteSuiviEtat(marque: false, dernierTelechargement: telechargement, dernierUpload: upload)],
            defaults: defaults,
            notifier: false
        )
        let marquesData = try JSONEncoder().encode(["alice", "bob"])
        defaults.set(marquesData, forKey: SuiviStore.cleMarques)

        let capture = PocketSnapshot.capturer(defaults: defaults)
        XCTAssertEqual(capture.suivis, ["Alice", "Bob", "Charlie"])
        XCTAssertEqual(capture.comptes["alice"]?.marque, true)
        XCTAssertEqual(capture.comptes["alice"]?.dernierTelechargement, telechargement)
        XCTAssertEqual(capture.comptes["alice"]?.dernierUpload, upload)
        XCTAssertEqual(capture.comptes["bob"]?.marque, true)
        XCTAssertNil(capture.comptes["charlie"])

        // Restauration dans un stockage vierge (simulation après réinstallation sans session Reddit).
        let cibleSuite = "PocketSnapshotTests.cible.\(UUID().uuidString)"
        let cible = UserDefaults(suiteName: cibleSuite)!
        defer { cible.removePersistentDomain(forName: cibleSuite) }

        let octets = try XCTUnwrap(capture.jsonValue?.donneesJSON())
        let restaure = try JSONDecoder().decode(PocketSnapshot.self, from: octets)
        restaure.appliquer(defaults: cible)

        XCTAssertEqual(SuiviStore.pseudosConnus(defaults: cible), ["Alice", "Bob", "Charlie"])
        let etatsRestaures = SuiviStore.charger(defaults: cible)
        XCTAssertEqual(etatsRestaures["alice"]?.marque, true)
        XCTAssertEqual(etatsRestaures["alice"]?.dernierTelechargement, telechargement)
        XCTAssertEqual(etatsRestaures["alice"]?.dernierUpload, upload)
        let marquesRestaurees = try JSONDecoder().decode(
            [String].self,
            from: XCTUnwrap(cible.data(forKey: SuiviStore.cleMarques))
        )
        XCTAssertEqual(marquesRestaurees, ["alice", "bob"])
    }

    @MainActor
    func testCompatibiliteAncienneSauvegardeSansListeSuivis() throws {
        let ancienJSON = #"{"comptes":{"alice":{"marque":true},"zoe":{"marque":false}}}"#.data(using: .utf8)!
        let copie = try JSONDecoder().decode(PocketSnapshot.self, from: ancienJSON)

        XCTAssertTrue(copie.suivis.isEmpty)
        XCTAssertTrue(copie.suivisX.isEmpty)
        XCTAssertTrue(copie.comptesX.isEmpty)
        copie.appliquer(defaults: defaults)

        // Sans liste explicite, on retrouve quand même les comptes présents dans les statuts.
        XCTAssertEqual(SuiviStore.pseudosConnus(defaults: defaults), ["alice", "zoe"])
    }

    @MainActor
    func testSuivisXManuelsStatutsEtSynchronisation() throws {
        let telechargement = Date(timeIntervalSince1970: 1_760_010_000)
        let upload = Date(timeIntervalSince1970: 1_760_013_600)

        let ajoute1 = try SuiviStore.ajouterSuiviX("@Alice_X", defaults: defaults, notifier: false)
        let ajoute2 = try SuiviStore.ajouterSuiviX("https://x.com/BobX/media", defaults: defaults, notifier: false)
        // Doublon insensible à la casse ignoré.
        _ = try SuiviStore.ajouterSuiviX("alice_x", defaults: defaults, notifier: false)
        XCTAssertEqual(ajoute1, "Alice_X")
        XCTAssertEqual(ajoute2, "BobX")
        XCTAssertEqual(SuiviStore.chargerListe(plateforme: .x, defaults: defaults), ["Alice_X", "BobX"])

        XCTAssertThrowsError(try SuiviStore.ajouterSuiviX("pseudo invalide !", defaults: defaults, notifier: false))

        SuiviStore.enregistrer(
            ["alice_x": CompteSuiviEtat(marque: false, dernierTelechargement: telechargement, dernierUpload: upload)],
            plateforme: .x,
            defaults: defaults,
            notifier: false
        )
        SuiviStore.enregistrerMarques(["alice_x"], plateforme: .x, defaults: defaults, notifier: false)

        // Vérifie la reconnaissance des collections Reddit et X pour les uploads kDrive.
        let idReddit = SuiviStore.identifiantCollection("u/Alice")
        XCTAssertEqual(idReddit?.plateforme, .reddit)
        XCTAssertEqual(idReddit?.pseudo, "alice")
        let idX = SuiviStore.identifiantCollection("tw/Alice_X")
        XCTAssertEqual(idX?.plateforme, .x)
        XCTAssertEqual(idX?.pseudo, "alice_x")
        XCTAssertNil(SuiviStore.identifiantCollection("r/swift"))

        // Round-trip complet vers un stockage vierge.
        let capture = PocketSnapshot.capturer(defaults: defaults)
        XCTAssertEqual(capture.suivisX, ["Alice_X", "BobX"])
        XCTAssertEqual(capture.comptesX["alice_x"]?.marque, true)
        XCTAssertEqual(capture.comptesX["alice_x"]?.dernierTelechargement, telechargement)
        XCTAssertEqual(capture.comptesX["alice_x"]?.dernierUpload, upload)

        let cibleSuite = "PocketSnapshotTests.x.\(UUID().uuidString)"
        let cible = UserDefaults(suiteName: cibleSuite)!
        defer { cible.removePersistentDomain(forName: cibleSuite) }

        let octets = try XCTUnwrap(capture.jsonValue?.donneesJSON())
        let restaure = try JSONDecoder().decode(PocketSnapshot.self, from: octets)
        restaure.appliquer(defaults: cible)

        XCTAssertEqual(SuiviStore.pseudosConnus(plateforme: .x, defaults: cible), ["Alice_X", "BobX"])
        let etatsX = SuiviStore.charger(plateforme: .x, defaults: cible)
        XCTAssertEqual(etatsX["alice_x"]?.marque, true)
        XCTAssertEqual(etatsX["alice_x"]?.dernierTelechargement, telechargement)
        XCTAssertEqual(etatsX["alice_x"]?.dernierUpload, upload)
        XCTAssertEqual(SuiviStore.chargerMarques(plateforme: .x, defaults: cible), ["alice_x"])

        SuiviStore.supprimerSuiviX("bobx", defaults: cible, notifier: false)
        XCTAssertEqual(SuiviStore.chargerListe(plateforme: .x, defaults: cible), ["Alice_X"])
    }

    @MainActor
    func testRenommageSuiviXManuelConserveHistoriqueEtPlace() throws {
        try SuiviStore.ajouterSuiviX("@Alice_X", defaults: defaults, notifier: false)
        try SuiviStore.ajouterSuiviX("BobX", defaults: defaults, notifier: false)
        let telechargement = Date(timeIntervalSince1970: 1_760_030_000)
        SuiviStore.enregistrer(
            ["alice_x": CompteSuiviEtat(marque: true, dernierTelechargement: telechargement)],
            plateforme: .x, defaults: defaults, notifier: false
        )
        SuiviStore.enregistrerMarques(["alice_x"], plateforme: .x, defaults: defaults, notifier: false)

        let renomme = try SuiviStore.renommerSuiviManuel(
            "Alice_X",
            saisie: "https://x.com/NewAlice/media",
            plateforme: .x,
            defaults: defaults,
            notifier: false
        )
        XCTAssertEqual(renomme, "NewAlice")
        XCTAssertEqual(SuiviStore.chargerListe(plateforme: .x, defaults: defaults), ["NewAlice", "BobX"])

        let etats = SuiviStore.charger(plateforme: .x, defaults: defaults)
        XCTAssertNil(etats["alice_x"])
        XCTAssertEqual(etats["newalice"]?.dernierTelechargement, telechargement)
        XCTAssertEqual(etats["newalice"]?.marque, true)
        XCTAssertEqual(SuiviStore.chargerMarques(plateforme: .x, defaults: defaults), ["newalice"])

        // Un doublon d'une autre entrée est refusé sans modifier la liste.
        XCTAssertThrowsError(
            try SuiviStore.renommerSuiviManuel(
                "NewAlice", saisie: "bobx", plateforme: .x, defaults: defaults, notifier: false
            )
        )
        XCTAssertEqual(SuiviStore.chargerListe(plateforme: .x, defaults: defaults), ["NewAlice", "BobX"])
    }

    @MainActor
    func testRenommageSuiviManuelFusionneHistoriqueDejaPresent() throws {
        try SuiviStore.ajouterSuiviX("OldName", defaults: defaults, notifier: false)
        try SuiviStore.ajouterSuiviX("Source", defaults: defaults, notifier: false)
        let ancien = Date(timeIntervalSince1970: 1_760_040_000)
        let recent = Date(timeIntervalSince1970: 1_760_050_000)
        SuiviStore.enregistrer(
            ["oldname": CompteSuiviEtat(marque: true, dernierTelechargement: ancien),
             "source": CompteSuiviEtat(marque: false, dernierTelechargement: recent)],
            plateforme: .x, defaults: defaults, notifier: false
        )
        SuiviStore.enregistrerMarques(["oldname"], plateforme: .x, defaults: defaults, notifier: false)

        // Le pseudo cible n'est plus suivi mais son historique subsiste après suppression.
        SuiviStore.supprimerSuiviX("OldName", defaults: defaults, notifier: false)
        _ = try SuiviStore.renommerSuiviManuel(
            "Source", saisie: "OldName", plateforme: .x, defaults: defaults, notifier: false
        )

        let etat = SuiviStore.charger(plateforme: .x, defaults: defaults)["oldname"]
        XCTAssertEqual(etat?.marque, true)
        XCTAssertEqual(etat?.dernierTelechargement, recent)
        XCTAssertEqual(SuiviStore.chargerMarques(plateforme: .x, defaults: defaults), ["oldname"])
    }

    @MainActor
    func testRenommageSuiviTikTokManuelConserveHistorique() throws {
        try SuiviStore.ajouterSuiviTikTok("@Alice.TT", defaults: defaults, notifier: false)
        SuiviStore.enregistrer(
            ["alice.tt": CompteSuiviEtat(marque: true)],
            plateforme: .tiktok, defaults: defaults, notifier: false
        )
        SuiviStore.enregistrerMarques(["alice.tt"], plateforme: .tiktok, defaults: defaults, notifier: false)

        let renomme = try SuiviStore.renommerSuiviManuel(
            "Alice.TT",
            saisie: "https://www.tiktok.com/@New_Alice?lang=fr",
            plateforme: .tiktok,
            defaults: defaults,
            notifier: false
        )
        XCTAssertEqual(renomme, "New_Alice")
        XCTAssertEqual(SuiviStore.chargerListe(plateforme: .tiktok, defaults: defaults), ["New_Alice"])
        XCTAssertEqual(SuiviStore.chargerMarques(plateforme: .tiktok, defaults: defaults), ["new_alice"])
        XCTAssertEqual(SuiviStore.charger(plateforme: .tiktok, defaults: defaults)["new_alice"]?.marque, true)
    }

    @MainActor
    func testSuivisTikTokManuelsStatutsEtSynchronisation() throws {
        let telechargement = Date(timeIntervalSince1970: 1_760_020_000)
        let upload = Date(timeIntervalSince1970: 1_760_023_600)

        let ajoute1 = try SuiviStore.ajouterSuiviTikTok("@Alice.TT", defaults: defaults, notifier: false)
        let ajoute2 = try SuiviStore.ajouterSuiviTikTok("https://www.tiktok.com/@Bob_TT?lang=fr", defaults: defaults, notifier: false)
        // Doublon insensible à la casse ignoré.
        _ = try SuiviStore.ajouterSuiviTikTok("alice.tt", defaults: defaults, notifier: false)
        XCTAssertEqual(ajoute1, "Alice.TT")
        XCTAssertEqual(ajoute2, "Bob_TT")
        XCTAssertEqual(SuiviStore.chargerListe(plateforme: .tiktok, defaults: defaults), ["Alice.TT", "Bob_TT"])

        XCTAssertThrowsError(try SuiviStore.ajouterSuiviTikTok("pseudo invalide !", defaults: defaults, notifier: false))

        SuiviStore.enregistrer(
            ["alice.tt": CompteSuiviEtat(marque: false, dernierTelechargement: telechargement, dernierUpload: upload)],
            plateforme: .tiktok,
            defaults: defaults,
            notifier: false
        )
        SuiviStore.enregistrerMarques(["alice.tt"], plateforme: .tiktok, defaults: defaults, notifier: false)

        let idTikTok = SuiviStore.identifiantCollection("tt/Alice.TT")
        XCTAssertEqual(idTikTok?.plateforme, .tiktok)
        XCTAssertEqual(idTikTok?.pseudo, "alice.tt")

        let capture = PocketSnapshot.capturer(defaults: defaults)
        XCTAssertEqual(capture.suivisTikTok, ["Alice.TT", "Bob_TT"])
        XCTAssertEqual(capture.comptesTikTok["alice.tt"]?.marque, true)
        XCTAssertEqual(capture.comptesTikTok["alice.tt"]?.dernierTelechargement, telechargement)
        XCTAssertEqual(capture.comptesTikTok["alice.tt"]?.dernierUpload, upload)

        let cibleSuite = "PocketSnapshotTests.tiktok.\(UUID().uuidString)"
        let cible = UserDefaults(suiteName: cibleSuite)!
        defer { cible.removePersistentDomain(forName: cibleSuite) }

        let octets = try XCTUnwrap(capture.jsonValue?.donneesJSON())
        let restaure = try JSONDecoder().decode(PocketSnapshot.self, from: octets)
        restaure.appliquer(defaults: cible)

        XCTAssertEqual(SuiviStore.pseudosConnus(plateforme: .tiktok, defaults: cible), ["Alice.TT", "Bob_TT"])
        let etatsTT = SuiviStore.charger(plateforme: .tiktok, defaults: cible)
        XCTAssertEqual(etatsTT["alice.tt"]?.marque, true)
        XCTAssertEqual(etatsTT["alice.tt"]?.dernierTelechargement, telechargement)
        XCTAssertEqual(etatsTT["alice.tt"]?.dernierUpload, upload)
        XCTAssertEqual(SuiviStore.chargerMarques(plateforme: .tiktok, defaults: cible), ["alice.tt"])

        SuiviStore.supprimerSuiviTikTok("bob_tt", defaults: cible, notifier: false)
        XCTAssertEqual(SuiviStore.chargerListe(plateforme: .tiktok, defaults: cible), ["Alice.TT"])
    }

    /// Un compte Reddit ajouté à la main doit traverser la sauvegarde serveur,
    /// sinon une réinstallation le perdrait dès la première lecture d'amis.
    @MainActor
    func testSuivisRedditManuelsSontSynchronisesEtConserves() throws {
        _ = try SuiviStore.ajouterSuiviManuel("manuel1", plateforme: .reddit, defaults: defaults, notifier: false)
        SuiviStore.enregistrerListeDistante(["remote1"], plateforme: .reddit, defaults: defaults, notifier: false)

        let capture = PocketSnapshot.capturer(defaults: defaults)
        XCTAssertEqual(capture.suivis, ["remote1", "manuel1"])
        XCTAssertEqual(capture.suivisManuelsReddit, ["manuel1"])

        let cibleSuite = "PocketSnapshotTests.manuels.\(UUID().uuidString)"
        let cible = UserDefaults(suiteName: cibleSuite)!
        defer { cible.removePersistentDomain(forName: cibleSuite) }

        let octets = try XCTUnwrap(capture.jsonValue?.donneesJSON())
        let restaure = try JSONDecoder().decode(PocketSnapshot.self, from: octets)
        restaure.appliquer(defaults: cible)

        XCTAssertEqual(SuiviStore.chargerSuivisRedditManuels(defaults: cible), ["manuel1"])
        SuiviStore.enregistrerListeDistante(["remote2"], plateforme: .reddit, defaults: cible, notifier: false)
        XCTAssertEqual(SuiviStore.chargerListe(plateforme: .reddit, defaults: cible), ["remote2", "manuel1"])
    }

    @MainActor
    func testSuiviStoreCacheInvalidatesOnDirectStandardDefaultsWrite() throws {
        let defaults = UserDefaults.standard
        let previousData = defaults.data(forKey: SuiviStore.cleMarquesX)
        defer {
            if let previousData {
                defaults.set(previousData, forKey: SuiviStore.cleMarquesX)
            } else {
                defaults.removeObject(forKey: SuiviStore.cleMarquesX)
            }
            SuiviStore.invaliderCache()
        }

        defaults.removeObject(forKey: SuiviStore.cleMarquesX)
        SuiviStore.invaliderCache()
        XCTAssertEqual(SuiviStore.chargerMarques(plateforme: .x), [])

        let directData = try JSONEncoder().encode(["direct_user"])
        defaults.set(directData, forKey: SuiviStore.cleMarquesX)
        XCTAssertEqual(SuiviStore.chargerMarques(plateforme: .x), ["direct_user"])
    }

    @MainActor
    func testSuppressionDernierCompteNeLeFaitPasReapparaitre() throws {
        _ = try SuiviStore.ajouterSuiviX("Alice_X", defaults: defaults, notifier: false)
        _ = try SuiviStore.ajouterSuiviX("Bob_X", defaults: defaults, notifier: false)
        SuiviStore.enregistrer(
            ["alice_x": CompteSuiviEtat(marque: true, dernierTelechargement: Date()),
             "bob_x": CompteSuiviEtat(marque: true, dernierTelechargement: Date())],
            plateforme: .x, defaults: defaults, notifier: false
        )
        SuiviStore.enregistrerMarques(["alice_x", "bob_x"], plateforme: .x, defaults: defaults, notifier: false)

        SuiviStore.supprimerSuiviX("Alice_X", defaults: defaults, notifier: false)
        XCTAssertEqual(SuiviStore.pseudosConnus(plateforme: .x, defaults: defaults), ["Bob_X"])

        SuiviStore.supprimerSuiviX("Bob_X", defaults: defaults, notifier: false)
        XCTAssertEqual(SuiviStore.pseudosConnus(plateforme: .x, defaults: defaults), [])
    }

    @MainActor
    func testSuppressionAmiRedditResteMasqueeAuRafraichissement() throws {
        SuiviStore.enregistrerListeDistante(["friend1", "friend2"], plateforme: .reddit, defaults: defaults, notifier: false)
        SuiviStore.supprimerSuiviManuel("friend1", plateforme: .reddit, defaults: defaults, notifier: false)

        SuiviStore.enregistrerListeDistante(["friend1", "friend2"], plateforme: .reddit, defaults: defaults, notifier: false)
        XCTAssertEqual(SuiviStore.chargerListe(plateforme: .reddit, defaults: defaults), ["friend2"])

        // Un réajout manuel démasque le compte.
        _ = try SuiviStore.ajouterSuiviManuel("friend1", plateforme: .reddit, defaults: defaults, notifier: false)
        SuiviStore.enregistrerListeDistante(["friend1", "friend2"], plateforme: .reddit, defaults: defaults, notifier: false)
        XCTAssertEqual(SuiviStore.chargerListe(plateforme: .reddit, defaults: defaults), ["friend1", "friend2"])
    }

    @MainActor
    func testAncienneSauvegardeSansProvenanceNeffacePasManuelsReddit() throws {
        _ = try SuiviStore.ajouterSuiviManuel("manuel1", plateforme: .reddit, defaults: defaults, notifier: false)
        let ancienJSON = #"{"suivis":["remote1","manuel1"],"comptes":{}}"#.data(using: .utf8)!
        let ancien = try JSONDecoder().decode(PocketSnapshot.self, from: ancienJSON)
        ancien.appliquer(defaults: defaults)

        XCTAssertEqual(SuiviStore.chargerSuivisRedditManuels(defaults: defaults), ["manuel1"])
        SuiviStore.enregistrerListeDistante(["remote1"], plateforme: .reddit, defaults: defaults, notifier: false)
        XCTAssertEqual(SuiviStore.chargerListe(plateforme: .reddit, defaults: defaults), ["remote1", "manuel1"])
    }

    @MainActor
    func testRenommageRedditDeplaceLaProvenanceManuelle() throws {
        _ = try SuiviStore.ajouterSuiviManuel("ancien_u", plateforme: .reddit, defaults: defaults, notifier: false)
        _ = try SuiviStore.renommerSuiviManuel("ancien_u", saisie: "nouveau_u", plateforme: .reddit, defaults: defaults, notifier: false)

        XCTAssertEqual(SuiviStore.chargerSuivisRedditManuels(defaults: defaults), ["nouveau_u"])
        SuiviStore.enregistrerListeDistante(["remote1"], plateforme: .reddit, defaults: defaults, notifier: false)
        XCTAssertEqual(SuiviStore.chargerListe(plateforme: .reddit, defaults: defaults), ["remote1", "nouveau_u"])
    }

    @MainActor
    func testFusionSyncRespecteLesPierresTombalesEtReajouts() {
        let t1 = Date(timeIntervalSince1970: 1_760_100_000)
        let t2 = Date(timeIntervalSince1970: 1_760_100_100)
        let t3 = Date(timeIntervalSince1970: 1_760_100_200)

        // Appareil B a encore Alice_X et Bob_X ajoutés à t1.
        let localB = PocketSnapshot(
            suivisX: ["Alice_X", "Bob_X"],
            journalX: SuiviJournalSync(ajouts: ["alice_x": t1, "bob_x": t1])
        )
        // Appareil A a supprimé Alice_X à t2 et ajouté Carol_X à t2.
        let distantA = PocketSnapshot(
            suivisX: ["Bob_X", "Carol_X"],
            journalX: SuiviJournalSync(
                ajouts: ["bob_x": t1, "carol_x": t2],
                suppressions: ["alice_x": t2]
            )
        )

        let fusion1 = localB.fusionner(avec: distantA)
        XCTAssertEqual(fusion1.suivisX, ["Bob_X", "Carol_X"])

        // Si Appareil B réajoute Alice_X à t3 > t2, elle revient.
        let localBReajout = PocketSnapshot(
            suivisX: ["Bob_X", "Carol_X", "Alice_X"],
            journalX: SuiviJournalSync(ajouts: ["alice_x": t3, "bob_x": t1, "carol_x": t2])
        )
        let fusion2 = localBReajout.fusionner(avec: distantA)
        XCTAssertEqual(fusion2.suivisX, ["Bob_X", "Carol_X", "Alice_X"])
    }

    @MainActor
    func testFusionRespecteDecochageRecemmentHorodateMemeSansEntreeLocale() {
        let t1 = Date(timeIntervalSince1970: 1_760_200_000)
        let t2 = Date(timeIntervalSince1970: 1_760_200_100)

        let distant = PocketSnapshot(
            suivisX: ["Alice_X"],
            comptesX: ["alice_x": CompteSuiviEtat(marque: true)],
            journalX: SuiviJournalSync(etatsMaj: ["alice_x": t1])
        )
        let local = PocketSnapshot(
            suivisX: ["Alice_X"],
            comptesX: [:],
            journalX: SuiviJournalSync(etatsMaj: ["alice_x": t2])
        )

        let fusion = local.fusionner(avec: distant)
        XCTAssertEqual(fusion.comptesX["alice_x"]?.marque, false)
    }
}
