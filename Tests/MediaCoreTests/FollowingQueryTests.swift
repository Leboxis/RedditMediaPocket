import Foundation
import XCTest
@testable import MediaCore

final class FollowingQueryTests: XCTestCase {
    private let comptes = ["Alice", "bob", "Chloé", "dave"]

    func testFiltreTousNeRetireRien() {
        let retenus = FollowingFilter.all.apply(comptes, isMarked: { _ in true }, hasRun: { _ in true },
                                                isOnKDrive: { _ in true })
        XCTAssertEqual(retenus, comptes)
    }

    func testFiltreSansCocheGardeLesComptesNonMarques() {
        let marques: Set<String> = ["bob", "dave"]
        let retenus = FollowingFilter.notMarked.apply(
            comptes,
            isMarked: { marques.contains($0.lowercased()) },
            hasRun: { _ in true },
            isOnKDrive: nil
        )
        XCTAssertEqual(retenus, ["Alice", "Chloé"])
    }

    func testFiltreJamaisLancesGardeLesComptesSansTelechargement() {
        let lances: Set<String> = ["alice"]
        let retenus = FollowingFilter.neverRun.apply(
            comptes,
            isMarked: { _ in false },
            hasRun: { lances.contains($0.lowercased()) },
            isOnKDrive: nil
        )
        XCTAssertEqual(retenus, ["bob", "Chloé", "dave"])
    }

    /// Sans kDrive configuré, le filtre ne doit pas vider la liste : il n'a
    /// simplement rien à comparer.
    func testFiltreAbsentsDeKDriveSansKDriveLaisseLaListeIntacte() {
        let retenus = FollowingFilter.notOnKDrive.apply(comptes, isMarked: { _ in false },
                                                        hasRun: { _ in false }, isOnKDrive: nil)
        XCTAssertEqual(retenus, comptes)
    }

    func testFiltreAbsentsDeKDriveEcarteLesDossiersPresents() {
        let retenus = FollowingFilter.notOnKDrive.apply(
            comptes,
            isMarked: { _ in false },
            hasRun: { _ in false },
            isOnKDrive: { $0.lowercased() == "bob" }
        )
        XCTAssertEqual(retenus, ["Alice", "Chloé", "dave"])
    }

    func testRechercheIgnoreLaCasseEtLesAccents() {
        let retenus = FollowingQuery(text: "CHLOE").apply(comptes)
        XCTAssertEqual(retenus, ["Chloé"])
    }

    func testRechercheEtFiltreSeCombinent() {
        let marques: Set<String> = ["bob"]
        let retenus = FollowingQuery(text: "o", filter: .notMarked).apply(
            comptes,
            isMarked: { marques.contains($0.lowercased()) }
        )
        XCTAssertEqual(retenus, ["Chloé"])
    }

    func testRequeteVideNEstPasActive() {
        XCTAssertFalse(FollowingQuery().isActive)
        XCTAssertFalse(FollowingQuery(text: "   ").isActive)
        XCTAssertTrue(FollowingQuery(text: "a").isActive)
        XCTAssertTrue(FollowingQuery(filter: .neverRun).isActive)
    }
}
