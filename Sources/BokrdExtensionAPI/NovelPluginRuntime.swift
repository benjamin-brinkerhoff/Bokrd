import Foundation
import BokrdDomain

/// Runtime boundary for executing LNReader v3 JavaScript novel plugins.
public protocol NovelPluginRuntime: Sendable {
    func loadPlugin(from scriptURL: URL, metadata: LoadedNovelSource) async throws -> LoadedNovelSource
    func popular(sourceId: Int64, page: Int) async throws -> MediaPage
    func search(sourceId: Int64, query: String, page: Int) async throws -> MediaPage
    func details(sourceId: Int64, item: MediaItem) async throws -> MediaItem
    func chapters(sourceId: Int64, item: MediaItem) async throws -> [Chapter]
    func chapterContent(sourceId: Int64, chapter: Chapter) async throws -> String
}
