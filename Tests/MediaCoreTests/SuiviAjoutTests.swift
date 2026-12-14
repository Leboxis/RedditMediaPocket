import Foundation
import XCTest
@testable import MediaCore

final class SuiviAjoutTests: XCTestCase {
    private var suiteName: String!
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        suiteName = "SuiviAjoutTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        suiteName = nil
        super.tearDown()
    }

    func testDecoupageSepareLignesVirgulesPointVirgulesEtEspaces() {
        XCTAssertEqual(
            SuiviStore.decouperSaisie(" alice \n bob, carol ;dave\t\n"),
            ["alice", "bob", "carol", "dave"]
        )
    }

    func testAjoutParLotAcceptePseudosEtAdresses() {
        let resultat = SuiviStore.ajouterSuivisManuels(
            "@Alice_X\nhttps://x.com/BobX/media",
            plateforme: .x,
            defaults: defaults,
            notifier: false
        )

        XCTAssertEqual(resultat.ajoutes, ["Alice_X", "BobX"])
        XCTAssertTrue(resultat.dejaSuivis.isEmpty)
        XCTAssertTrue(resultat.refuses.isEmpty)
        XCTAssertEqual(SuiviStore.chargerListe(plateforme: .x, defaults: defaults), ["Alice_X", "BobX"])
    }

    func testAjoutParLotDistingueDoublonsEtRefus() {
        _ = try? SuiviStore.ajouterSuiviManuel("Alice_X", plateforme: .x, defaults: defaults, notifier: false)

        let resultat = SuiviStore.ajouterSuivisManuels(
            "alice_x bad!name",
            plateforme: .x,
            defaults: defaults,
            notifier: false
        )

        XCTAssertTrue(resultat.ajoutes.isEmpty)
        XCTAssertEqual(resultat.dejaSuivis, ["alice_x"])
        XCTAssertEqual(resultat.refuses, ["bad!name"])
        XCTAssertEqual(SuiviStore.chargerListe(plateforme: .x, defaults: defaults), ["Alice_X"])
    }

    func testAjoutParLotSansEntreeValideNeToucheRien() {
        let resultat = SuiviStore.ajouterSuivisManuels("!!!", plateforme: .tiktok,
                                                       defaults: defaults, notifier: false)

        XCTAssertTrue(resultat.ajoutes.isEmpty)
        XCTAssertEqual(resultat.refuses, ["!!!"])
        XCTAssertEqual(SuiviStore.chargerListe(plateforme: .tiktok, defaults: defaults), [])
        XCTAssertTrue(SuiviStore.chargerSuivisRedditManuels(defaults: defaults).isEmpty)
    }

    /// La liste Reddit vient de Reddit : un compte ajouté à la main doit
    /// survivre au rechargement de la liste d'amis.
    func testSuiviRedditManuelSurvitALaListeDistante() throws {
        let resultat = SuiviStore.ajouterSuivisManuels("manuel1 manuel2", plateforme: .reddit,
                                                       defaults: defaults, notifier: false)
        XCTAssertEqual(resultat.ajoutes, ["manuel1", "manuel2"])
        XCTAssertEqual(SuiviStore.chargerSuivisRedditManuels(defaults: defaults), ["manuel1", "manuel2"])

        SuiviStore.enregistrerListeDistante(["remote1"], plateforme: .reddit,
                                            defaults: defaults, notifier: false)
        XCTAssertEqual(
            SuiviStore.chargerListe(plateforme: .reddit, defaults: defaults),
            ["remote1", "manuel1", "manuel2"]
        )

        SuiviStore.enregistrerListeDistante(["remote1", "remote2"], plateforme: .reddit,
                                            defaults: defaults, notifier: false)
        XCTAssertEqual(
            SuiviStore.chargerListe(plateforme: .reddit, defaults: defaults),
            ["remote1", "remote2", "manuel1", "manuel2"]
        )
    }

    func testSuppressionRetireAussiLaProvenanceReddit() throws {
        _ = try SuiviStore.ajouterSuiviManuel("manuel1", plateforme: .reddit, defaults: defaults, notifier: false)
        _ = try SuiviStore.ajouterSuiviManuel("manuel2", plateforme: .reddit, defaults: defaults, notifier: false)

        SuiviStore.supprimerSuiviManuel("Manuel1", plateforme: .reddit, defaults: defaults, notifier: false)

        XCTAssertEqual(SuiviStore.chargerListe(plateforme: .reddit, defaults: defaults), ["manuel2"])
        XCTAssertEqual(SuiviStore.chargerSuivisRedditManuels(defaults: defaults), ["manuel2"])
    }

    func testFusionConserveLOrdreDistantEtEviteLesDoublons() {
        XCTAssertEqual(
            SuiviStore.fusionnerListes(["b", "a"], manuels: ["A", "c", "b"]),
            ["b", "a", "c"]
        )
    }
}
