import XCTest
@testable import BokrdData

final class TachibkDecoderTests: XCTestCase {
    func testDecodesMinimalTachibkMangaAndNovel() throws {
        // Build BackupNovel (field 5): source=10 (field 1 varint), url="/n/1" (field 2), title="Dune" (field 3)
        let novelBytes: [UInt8] = [
            0x08, 0x0a,
            0x12, 0x04, 0x2f, 0x6e, 0x2f, 0x31,
            0x1a, 0x04, 0x44, 0x75, 0x6e, 0x65
        ]
        // Wrap in Backup field 5 (tag = (5 << 3) | 2 = 0x2a)
        var backupBytes: [UInt8] = [0x2a, UInt8(novelBytes.count)]
        backupBytes.append(contentsOf: novelBytes)

        let (payload, summary) = try TachibkBackupDecoder.decode(data: Data(backupBytes))
        XCTAssertEqual(summary.novelCount, 1)
        XCTAssertEqual(payload.mediaItems.count, 1)
        XCTAssertEqual(payload.mediaItems[0].title, "Dune")
        XCTAssertEqual(payload.mediaItems[0].mediaType, .novel)
    }
}
