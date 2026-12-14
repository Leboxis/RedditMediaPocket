import Foundation
import XCTest
@testable import MediaCore

final class XTwitterAccountTests: XCTestCase {
    private func erreur(_ json: String) -> XTwitterError? {
        do {
            _ = try XTwitterAccount.parse(Data(json.utf8))
            return nil
        } catch {
            return error as? XTwitterError
        }
    }

    func testParseComptePublic() throws {
        let json = #"""
        {"data":{"user":{"result":{"__typename":"User","rest_id":"1234567890",
        "legacy":{"screen_name":"NASA","protected":false}}}}}
        """#

        let compte = try XTwitterAccount.parse(Data(json.utf8))

        XCTAssertEqual(compte.id, "1234567890")
        XCTAssertEqual(compte.username, "NASA")
        XCTAssertFalse(compte.isProtected)
    }

    func testParseCompteProtege() throws {
        let json = #"""
        {"data":{"user":{"result":{"__typename":"User","rest_id":"42",
        "legacy":{"screen_name":"privé","protected":true}}}}}
        """#

        let compte = try XTwitterAccount.parse(Data(json.utf8))

        XCTAssertEqual(compte.id, "42")
        XCTAssertTrue(compte.isProtected)
    }

    /// X sert un objet sans `legacy` pour un compte suspendu ou inexistant.
    func testCompteIndisponible() {
        let json = #"""
        {"data":{"user":{"result":{"__typename":"UserUnavailable","message":"Suspended"}}}}
        """#

        if case .some(.unknownAccount) = erreur(json) {} else {
            XCTFail("attendu unknownAccount, obtenu \(String(describing: erreur(json)))")
        }
    }

    /// Une réponse sans enveloppe `data.user.result` n'est pas un compte
    /// absent : c'est une réponse illisible, à distinguer pour le message.
    func testReponseIllisible() {
        if case .some(.verificationFailed) = erreur("<html>captcha</html>") {} else {
            XCTFail("attendu verificationFailed, obtenu \(String(describing: erreur("<html>captcha</html>")))")
        }
    }
}
