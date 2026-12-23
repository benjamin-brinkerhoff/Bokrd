import Foundation
import BokrdDomain
import BokrdExtensionAPI
import BokrdAndroidShims
#if canImport(JavaScriptCore)
import JavaScriptCore
#endif

/// `NovelPluginRuntime` host executing LNReader v3 CommonJS plugins inside isolated `JSContext` instances.
public final class NovelJSRuntime: NovelPluginRuntime, @unchecked Sendable {
    private let transport: HttpTransport
    private var plugins: [Int64: (meta: LoadedNovelSource, script: String)] = [:]
    private let lock = NSLock()

    public init(transport: HttpTransport = URLSessionHttpTransport()) {
        self.transport = transport
    }

    public func loadPlugin(from scriptURL: URL, metadata: LoadedNovelSource) async throws -> LoadedNovelSource {
        let script = try String(contentsOf: scriptURL, encoding: .utf8)
        lock.withLock {
            plugins[metadata.id] = (metadata, script)
        }
        return metadata
    }

    public func popular(sourceId: Int64, page: Int) async throws -> MediaPage {
        let json = try await callPlugin(sourceId: sourceId, expression: "plugin.popularNovels(\(page), { showLatestNovels: false, filters: {} })")
        let items = parseNovelList(json, sourceId: sourceId)
        return MediaPage(items: items, hasNextPage: !items.isEmpty)
    }

    public func search(sourceId: Int64, query: String, page: Int) async throws -> MediaPage {
        let escaped = escapeJSString(query)
        let json = try await callPlugin(sourceId: sourceId, expression: "plugin.searchNovels(\"\(escaped)\", \(page))")
        let items = parseNovelList(json, sourceId: sourceId)
        return MediaPage(items: items, hasNextPage: !items.isEmpty)
    }

    public func details(sourceId: Int64, item: MediaItem) async throws -> MediaItem {
        let escaped = escapeJSString(item.url)
        let json = try await callPlugin(sourceId: sourceId, expression: "plugin.parseNovel(\"\(escaped)\")")
        guard let data = json.data(using: .utf8),
              let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return item }
        var copy = item
        if let summary = dict["summary"] as? String { copy.description = summary }
        if let author = dict["author"] as? String { copy.author = author }
        if let cover = dict["cover"] as? String { copy.thumbnailUrl = cover }
        if let genres = dict["genres"] as? String {
            copy.genre = genres.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        }
        copy.updatedAt = Date()
        return copy
    }

    public func chapters(sourceId: Int64, item: MediaItem) async throws -> [Chapter] {
        let escaped = escapeJSString(item.url)
        let json = try await callPlugin(sourceId: sourceId, expression: "plugin.parseNovel(\"\(escaped)\")")
        guard let data = json.data(using: .utf8),
              let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let chapters = dict["chapters"] as? [[String: Any]]
        else { return [] }
        return chapters.enumerated().compactMap { idx, ch in
            guard let path = ch["path"] as? String, let name = ch["name"] as? String else { return nil }
            let num = (ch["chapterNumber"] as? Double) ?? Double(idx + 1)
            return Chapter(id: "\(item.id)::\(path)", mediaItemId: item.id, url: path, name: name, chapterNumber: num)
        }
    }

    public func chapterContent(sourceId: Int64, chapter: Chapter) async throws -> String {
        let escaped = escapeJSString(chapter.url)
        return try await callPlugin(sourceId: sourceId, expression: "plugin.parseChapter(\"\(escaped)\")", stringifyResult: false)
    }

    /// Classifies JS exception strings into typed `ExtensionError` cases.
    public static func mapJSException(_ message: String) -> ExtensionError {
        if let range = message.range(of: "MISSING_MODULE:") {
            let mod = String(message[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
            return .missingNativeModule(mod)
        }
        return .parseError("Novel plugin JS error: \(message)")
    }

    private func callPlugin(sourceId: Int64, expression: String, stringifyResult: Bool = true) async throws -> String {
        guard let entry = lock.withLock({ plugins[sourceId] }) else {
            throw ExtensionError.missingNativeModule("Novel plugin ID \(sourceId) is not loaded")
        }

        #if canImport(JavaScriptCore)
        return try await withCheckedThrowingContinuation { continuation in
            let queue = DispatchQueue(label: "com.bokrd.noveljs.\(sourceId)", qos: .userInitiated)
            queue.async {
                guard let context = JSContext() else {
                    continuation.resume(throwing: ExtensionError.parseError("Unable to create JavaScriptCore JSContext"))
                    return
                }

                var capturedError: ExtensionError?
                context.exceptionHandler = { _, exception in
                    if capturedError == nil {
                        capturedError = Self.mapJSException(exception?.toString() ?? "Unknown JS exception")
                    }
                }

                let cheerioBlock: @convention(block) (String, String) -> String = { html, selector in
                    let nodes = CheerioShim.select(html: html, selector: selector)
                    let data = (try? JSONEncoder().encode(nodes)) ?? Data("[]".utf8)
                    return String(data: data, encoding: .utf8) ?? "[]"
                }
                context.setObject(cheerioBlock, forKeyedSubscript: "__bokrdCheerioSelect" as NSString)

                let transport = self.transport
                let fetchBlock: @convention(block) (String, String, [String: Any]) -> String = { urlString, method, rawHeaders in
                    guard let url = URL(string: urlString) else { return "" }
                    var headers: [String: String] = [:]
                    for (k, v) in rawHeaders {
                        if let str = v as? String {
                            headers[k] = str
                        } else if !(v is NSNull) {
                            headers[k] = String(describing: v)
                        }
                    }
                    let semaphore = DispatchSemaphore(value: 0)
                    var result = ""
                    var fetchError: ExtensionError?
                    Task {
                        defer { semaphore.signal() }
                        do {
                            let resp = try await transport.execute(
                                request: HttpRequestData(url: url, method: method, headers: headers),
                                sourceId: sourceId
                            )
                            result = resp.bodyString
                        } catch let extErr as ExtensionError {
                            fetchError = extErr
                        } catch {
                            fetchError = .networkError(nil, error.localizedDescription)
                        }
                    }
                    semaphore.wait()
                    if let fetchError {
                        capturedError = fetchError
                    }
                    return result
                }
                context.setObject(fetchBlock, forKeyedSubscript: "__bokrdFetch" as NSString)

                context.evaluateScript(NovelJSBootstrap.source)
                if let err = capturedError {
                    continuation.resume(throwing: err)
                    return
                }

                context.evaluateScript(entry.script)
                if let err = capturedError {
                    continuation.resume(throwing: err)
                    return
                }

                let wrapper = stringifyResult
                    ? """
                      var __bokrdOut = "";
                      (function() {
                        var plugin = module.exports.default || module.exports;
                        var val = \(expression);
                        if (val && typeof val.then === "function") {
                          val.then(function(r) { __bokrdOut = JSON.stringify(r); });
                        } else {
                          __bokrdOut = JSON.stringify(val);
                        }
                      })();
                      """
                    : """
                      var __bokrdOut = "";
                      (function() {
                        var plugin = module.exports.default || module.exports;
                        var val = \(expression);
                        if (val && typeof val.then === "function") {
                          val.then(function(r) { __bokrdOut = String(r || ""); });
                        } else {
                          __bokrdOut = String(val || "");
                        }
                      })();
                      """

                // Evaluating the script first drains JSC's Promise microtask queue on exit.
                context.evaluateScript(wrapper)
                if let err = capturedError {
                    continuation.resume(throwing: err)
                    return
                }
                let output = context.objectForKeyedSubscript("__bokrdOut")?.toString() ?? ""
                continuation.resume(returning: output)
            }
        }
        #else
        throw ExtensionError.missingNativeModule("JavaScriptCore (unavailable on Linux)")
        #endif
    }

    private func parseNovelList(_ json: String, sourceId: Int64) -> [MediaItem] {
        guard let data = json.data(using: .utf8),
              let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]]
        else { return [] }
        return arr.compactMap { dict in
            guard let path = dict["path"] as? String, let name = dict["name"] as? String else { return nil }
            let cover = dict["cover"] as? String
            return MediaItem(
                id: "\(sourceId)::\(path)",
                sourceId: sourceId,
                mediaType: .novel,
                url: path,
                title: name,
                thumbnailUrl: cover
            )
        }
    }

    private func escapeJSString(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: "\\n")
            .replacingOccurrences(of: "\r", with: "\\r")
            .replacingOccurrences(of: "\u{2028}", with: "\\u2028")
            .replacingOccurrences(of: "\u{2029}", with: "\\u2029")
    }
}
