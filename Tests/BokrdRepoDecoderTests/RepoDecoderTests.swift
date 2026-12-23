import XCTest
@testable import BokrdRepoDecoder
import BokrdExtensionAPI

final class RepoDecoderTests: XCTestCase {
    func testDecodesMangaIndexMinJsonAndResolvesApkURL() throws {
        let json = """
        [
          {
            "name": "Tachiyomi: Example",
            "pkg": "eu.kanade.tachiyomi.extension.en.example",
            "apk": "tachiyomi-en.example-v1.4.2.apk",
            "lang": "en",
            "code": 2,
            "version": "1.4.2",
            "nsfw": 1,
            "sources": [
              { "name": "Example", "lang": "en", "id": "123456", "baseUrl": "https://example.org" }
            ]
          }
        ]
        """.data(using: .utf8)!

        let repoURL = URL(string: "https://repo.example.com/index.min.json")!
        let entries = try MangaRepoDecoder.decode(data: json, repoBaseURL: repoURL)
        XCTAssertEqual(entries.count, 1)
        XCTAssertEqual(entries[0].pkg, "eu.kanade.tachiyomi.extension.en.example")
        XCTAssertTrue(entries[0].isNsfw)
        XCTAssertEqual(
            entries[0].apkDownloadUrl?.absoluteString,
            "https://repo.example.com/apk/tachiyomi-en.example-v1.4.2.apk"
        )
    }

    func testDecodesLNReaderV3FlatArrayAndResolvesPluginURL() throws {
        let json = """
        [
          {
            "id": "royalroad",
            "name": "Royal Road",
            "site": "https://www.royalroad.com",
            "lang": "English",
            "version": "2.1.0",
            "url": "https://plugins.example.com/en/royalroad.js",
            "iconUrl": "https://plugins.example.com/icons/royalroad.png"
          }
        ]
        """.data(using: .utf8)!

        let repoURL = URL(string: "https://plugins.example.com/plugins.min.json")!
        let entries = try NovelRepoDecoder.decode(data: json, repoBaseURL: repoURL)
        XCTAssertEqual(entries.count, 1)
        XCTAssertEqual(entries[0].id, "royalroad")
        XCTAssertEqual(entries[0].resolvedPluginUrl?.absoluteString, "https://plugins.example.com/en/royalroad.js")
    }

    func testDecodesLNReaderV3GroupedByLanguage() throws {
        let json = """
        {
          "English": [
            {
              "id": "sample",
              "name": "Sample",
              "site": "https://sample.test",
              "lang": "English",
              "version": "1.0.0",
              "url": "en/sample.js"
            }
          ]
        }
        """.data(using: .utf8)!

        let repoURL = URL(string: "https://plugins.example.com/plugins.min.json")!
        let entries = try NovelRepoDecoder.decode(data: json, repoBaseURL: repoURL)
        XCTAssertEqual(entries.count, 1)
        XCTAssertEqual(entries[0].resolvedPluginUrl?.absoluteString, "https://plugins.example.com/en/sample.js")
    }

    func testRejectsMalformedMangaJSONWithParseError() {
        let bad = "{not-json".data(using: .utf8)!
        XCTAssertThrowsError(
            try MangaRepoDecoder.decode(data: bad, repoBaseURL: URL(string: "https://example.com/index.min.json")!)
        ) { error in
            guard case ExtensionError.parseError = error else {
                return XCTFail("Expected ExtensionError.parseError, got \(error)")
            }
        }
    }
}
