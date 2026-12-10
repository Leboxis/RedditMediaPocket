import Foundation
import XCTest
@testable import MediaCore

/// L'adresse du serveur Cloudflare est saisie par l'utilisateur : sa
/// normalisation décide où partent les comptes suivis et les cookies de session.
final class ServerConfigurationTests: XCTestCase {
    func testNormalizeAcceptsHTTPSAndAddsTrailingSlash() {
        XCTAssertEqual(
            ConfigurationAPI.normalize("https://exemple.workers.dev")?.absoluteString,
            "https://exemple.workers.dev/"
        )
    }

    func testNormalizeTrimsSpacesAndKeepsPath() {
        XCTAssertEqual(
            ConfigurationAPI.normalize("  https://exemple.fr/api  ")?.absoluteString,
            "https://exemple.fr/api/"
        )
    }

    func testNormalizeDropsQueryAndFragment() {
        XCTAssertEqual(
            ConfigurationAPI.normalize("https://exemple.fr/api?cle=1#ancre")?.absoluteString,
            "https://exemple.fr/api/"
        )
    }

    func testNormalizeRejectsPlainHTTP() {
        XCTAssertNil(ConfigurationAPI.normalize("http://exemple.fr/"))
    }

    func testNormalizeRejectsEmptyOrGarbage() {
        XCTAssertNil(ConfigurationAPI.normalize(""))
        XCTAssertNil(ConfigurationAPI.normalize("   "))
        XCTAssertNil(ConfigurationAPI.normalize("pas une adresse"))
    }

    func testNormalizeRejectsMissingHost() {
        XCTAssertNil(ConfigurationAPI.normalize("https:///api"))
    }

    func testDefaultAddressIsHTTPS() {
        XCTAssertEqual(
            ConfigurationAPI.normalize(ConfigurationAPI.defaultBaseURLString)?.scheme,
            "https"
        )
    }
}
