import XCTest
@testable import BokrdDomain

final class SourceIDTests: XCTestCase {
    func testMangaSourceIDMatchesCaseInsensitiveFormula() {
        let upper = SourceID.manga(name: "ExampleSource", lang: "en", versionId: 1)
        let lower = SourceID.manga(name: "examplesource", lang: "en", versionId: 1)
        XCTAssertEqual(upper, lower)
        XCTAssertGreaterThanOrEqual(upper, 0)
    }

    func testMangaSourceIDChangesWithVersionOrLanguage() {
        let v1 = SourceID.manga(name: "Example", lang: "en", versionId: 1)
        let v2 = SourceID.manga(name: "Example", lang: "en", versionId: 2)
        let ja = SourceID.manga(name: "Example", lang: "ja", versionId: 1)
        XCTAssertNotEqual(v1, v2)
        XCTAssertNotEqual(v1, ja)
    }

    func testNovelSourceIDIsDeterministicAndPositive() {
        let a = SourceID.novel(pluginId: "royalroad", lang: "English")
        let b = SourceID.novel(pluginId: "RoyalRoad", lang: "english")
        XCTAssertEqual(a, b)
        XCTAssertGreaterThanOrEqual(a, 0)
    }

    func testPureSwiftMD5MatchesRFC1321Vector() {
        let digest = SourceID.md5(Array("abc".utf8))
        let hex = digest.map { String(format: "%02x", $0) }.joined()
        XCTAssertEqual(hex, "900150983cd24fb0d6963f7d28e17f72")
    }
}
