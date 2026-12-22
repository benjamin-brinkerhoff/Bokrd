import XCTest
@testable import BokrdData
import BokrdDomain

final class DataLayerTests: XCTestCase {
    func testLibraryAndChapterRoundTrip() throws {
        let db = try DatabaseManager.inMemory()
        let lib = LibraryRepository(db: db)

        let item = MediaItem(
            id: "m1",
            sourceId: 42,
            mediaType: .manga,
            url: "/manga/1",
            title: "Example Manga",
            favorite: true
        )
        try lib.upsertMediaItem(item)
        let chapter = Chapter(id: "c1", mediaItemId: "m1", url: "/ch/1", name: "Chapter 1", chapterNumber: 1)
        try lib.upsertChapters([chapter])

        let fetched = try lib.fetchLibrary(mediaType: .manga)
        XCTAssertEqual(fetched.count, 1)
        XCTAssertEqual(fetched[0].title, "Example Manga")

        try lib.updateChapterProgress(chapterId: "c1", lastPageRead: 7, read: true)
        let updatedChapters = try lib.fetchChapters(mediaItemId: "m1")
        XCTAssertEqual(updatedChapters[0].lastPageRead, 7)
        XCTAssertTrue(updatedChapters[0].read)
    }

    func testSignatureChangeResetsTrustedWhilePreservingLibrary() throws {
        let db = try DatabaseManager.inMemory()
        let lib = LibraryRepository(db: db)
        let extRepo = ExtensionRepository(db: db)

        let item = MediaItem(
            id: "m2",
            sourceId: 99,
            mediaType: .manga,
            url: "/manga/2",
            title: "Keep Me",
            favorite: true
        )
        try lib.upsertMediaItem(item)

        let v1 = InstalledExtension(
            repoId: "r1",
            kind: .mangaApk,
            packageName: "eu.kanade.tachiyomi.extension.en.test",
            name: "Test",
            lang: "en",
            versionName: "1.0",
            versionCode: 1,
            signatureSha256: "AAA111",
            localPath: "/tmp/v1.apk",
            trusted: true
        )
        _ = try extRepo.upsertExtension(v1)
        try extRepo.setExtensionTrusted(packageName: v1.packageName, trusted: true)

        let v2 = InstalledExtension(
            repoId: "r1",
            kind: .mangaApk,
            packageName: "eu.kanade.tachiyomi.extension.en.test",
            name: "Test",
            lang: "en",
            versionName: "1.1",
            versionCode: 2,
            signatureSha256: "BBB222",
            localPath: "/tmp/v2.apk",
            trusted: true
        )
        let result = try extRepo.upsertExtension(v2)
        XCTAssertFalse(result.trusted, "Changing APK signature must reset trusted to false")

        let stillInLibrary = try lib.fetchLibrary()
        XCTAssertEqual(stillInLibrary.count, 1)
        XCTAssertEqual(stillInLibrary[0].title, "Keep Me")
    }

    func testBackupExportAndImportRoundTrip() throws {
        let sourceDB = try DatabaseManager.inMemory()
        let sourceLib = LibraryRepository(db: sourceDB)
        let sourceExt = ExtensionRepository(db: sourceDB)
        try sourceLib.upsertCategory(BokrdDomain.Category(id: "cat1", name: "Favorites", sortOrder: 0))
        try sourceLib.upsertMediaItem(MediaItem(id: "m3", sourceId: 1, mediaType: .novel, url: "/n/1", title: "Novel 1", favorite: true, categoryId: "cat1"))
        try sourceExt.upsertRepo(ExtensionRepo(id: "repo1", name: "My Repo", indexUrl: "https://example.com/plugins.min.json", kind: .novelJs))

        let json = try BackupService(library: sourceLib, extensions: sourceExt).exportJSON()

        let targetDB = try DatabaseManager.inMemory()
        let targetLib = LibraryRepository(db: targetDB)
        let targetExt = ExtensionRepository(db: targetDB)
        try BackupService(library: targetLib, extensions: targetExt).importJSON(json)

        XCTAssertEqual(try targetLib.fetchCategories().count, 1)
        XCTAssertEqual(try targetLib.fetchLibrary(mediaType: .novel).count, 1)
        XCTAssertEqual(try targetExt.fetchRepos(kind: .novelJs).count, 1)
    }
}
