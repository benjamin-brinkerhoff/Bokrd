import XCTest
@testable import BokrdRepoDecoder

final class ProtoStoreDecoderTests: XCTestCase {
    func testDecodesProto3JsonStoreFormat() throws {
        let json = """
        {
          "name": "NovelSourcery",
          "badgeLabel": "NS",
          "signingKey": "abc123",
          "extensionList": {
            "extensions": [
              {
                "name": "Example Novel",
                "packageName": "org.novelsourcery.en.example",
                "resources": {
                  "apkUrl": "apk/example.apk",
                  "iconUrl": "icon/example.png"
                },
                "extensionLib": "1.5",
                "versionCode": "12",
                "versionName": "1.2.0",
                "contentWarning": "CONTENT_WARNING_SAFE",
                "sources": [
                  { "id": "998877", "name": "Example Novel", "language": "en", "homeUrl": "https://example.org" }
                ]
              }
            ]
          }
        }
        """.data(using: .utf8)!

        let entries = try NovelRepoDecoder.decode(
            data: json,
            repoBaseURL: URL(string: "https://github.com/novelsourcery/extensions/raw/repo/index.json")!
        )
        XCTAssertEqual(entries.count, 1)
        XCTAssertEqual(entries[0].id, "org.novelsourcery.en.example")
        XCTAssertEqual(entries[0].lang, "en")
        XCTAssertEqual(entries[0].version, "1.2.0")
        XCTAssertEqual(entries[0].resolvedPluginUrl?.absoluteString, "https://github.com/novelsourcery/extensions/raw/repo/apk/example.apk")
    }

    func testDecodesRawProtobufNetworkExtensionStore() {
        // Minimal protobuf bytes for NetworkExtensionStore:
        // field 1 (name) = "NS"
        // field 101 (extensionList) -> field 1 (ext) -> field 1 (name)="Book", field 2 (pkg)="pkg.book"
        let extBytes: [UInt8] = [
            0x0a, 0x04, 0x42, 0x6f, 0x6f, 0x6b,
            0x12, 0x08, 0x70, 0x6b, 0x67, 0x2e, 0x62, 0x6f, 0x6f, 0x6b
        ]
        var listBytes: [UInt8] = [0x0a, UInt8(extBytes.count)]
        listBytes.append(contentsOf: extBytes)

        var storeBytes: [UInt8] = [0x0a, 0x02, 0x4e, 0x53]
        // tag 101 wire 2 = (101 << 3) | 2 = 810 -> varint [0xaa, 0x06]
        storeBytes.append(contentsOf: [0xaa, 0x06, UInt8(listBytes.count)])
        storeBytes.append(contentsOf: listBytes)

        let store = ProtoStoreDecoder.decode(Data(storeBytes))
        XCTAssertNotNil(store)
        XCTAssertEqual(store?.name, "NS")
        XCTAssertEqual(store?.extensions.count, 1)
        XCTAssertEqual(store?.extensions[0].packageName, "pkg.book")
        XCTAssertEqual(store?.extensions[0].name, "Book")
    }
}
