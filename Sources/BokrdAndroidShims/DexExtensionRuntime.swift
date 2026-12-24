import Foundation
import BokrdDomain
import BokrdExtensionAPI
import BokrdDexVM

/// `ExtensionRuntime` implementation backed by `BokrdDexVM` (pure-interpreted Dalvik VM)
/// and `ShimRegistry` (native Swift/iOS shims). Requires zero JIT and no Android OS.
public final class DexExtensionRuntime: ExtensionRuntime, @unchecked Sendable {
    public let runtimeMode: ExtensionRuntimeMode = .standardInterpreter
    private let transport: HttpTransport
    private var loadedSources: [Int64: (meta: LoadedMangaSource, instance: DexObject, vm: DexInterpreter, shims: ShimRegistry)] = [:]
    private let lock = NSLock()

    public init(transport: HttpTransport = URLSessionHttpTransport()) {
        self.transport = transport
    }

    public func loadExtension(from apkURL: URL) async throws -> [LoadedMangaSource] {
        let archive = try ApkReader.read(apkURL: apkURL)
        if archive.hasNativeLibraries {
            let names = archive.nativeLibraryNames.joined(separator: ", ")
            throw ExtensionError.nativeLibraryRequired(names)
        }
        guard let rawExtClass = archive.manifest.extensionClass, !rawExtClass.isEmpty else {
            throw ExtensionError.malformedPackage("AndroidManifest.xml missing tachiyomi.extension.class metadata")
        }

        let resolvedClass = rawExtClass.hasPrefix(".")
            ? archive.manifest.packageName + rawExtClass
            : rawExtClass
        let descriptor = "L" + resolvedClass.replacingOccurrences(of: ".", with: "/") + ";"

        let vm = DexInterpreter()
        let shims = ShimRegistry(transport: transport)
        vm.registerBridge(shims)
        vm.load(dexFiles: archive.dexFiles)

        let rootInstance = try vm.instantiate(className: descriptor)
        let sourceObjects: [DexObject]
        if let listObj = (try? vm.invoke(
            target: rootInstance,
            className: descriptor,
            methodName: "getSources",
            descriptor: "()Ljava/util/List;",
            args: []
        ))?.asObject as? DexNativeObject,
           let values = listObj.payload as? [DexValue]
        {
            sourceObjects = values.compactMap { $0.asObject }
        } else {
            sourceObjects = [rootInstance]
        }

        var results: [LoadedMangaSource] = []
        for obj in sourceObjects {
            let name = (try? vm.invoke(target: obj, className: obj.className, methodName: "getName", descriptor: "()Ljava/lang/String;", args: []))?.asString ?? archive.manifest.packageName
            let lang = (try? vm.invoke(target: obj, className: obj.className, methodName: "getLang", descriptor: "()Ljava/lang/String;", args: []))?.asString ?? "en"
            let baseUrl = (try? vm.invoke(target: obj, className: obj.className, methodName: "getBaseUrl", descriptor: "()Ljava/lang/String;", args: []))?.asString ?? ""
            let supportsLatest = (try? vm.invoke(target: obj, className: obj.className, methodName: "getSupportsLatest", descriptor: "()Z", args: []))?.asBool ?? false

            let explicitId = (try? vm.invoke(target: obj, className: obj.className, methodName: "getId", descriptor: "()J", args: []))?.asLong ?? 0
            let sourceId = explicitId > 0 ? explicitId : SourceID.manga(name: name, lang: lang, versionId: 1)

            let meta = LoadedMangaSource(
                id: sourceId,
                name: name,
                lang: lang,
                baseUrl: baseUrl,
                supportsLatest: supportsLatest,
                isNsfw: archive.manifest.isNsfw,
                className: obj.className
            )
            lock.withLock {
                loadedSources[sourceId] = (meta, obj, vm, shims)
            }
            results.append(meta)
        }

        return results
    }

    public func popular(sourceId: Int64, page: Int) async throws -> MediaPage {
        try await executeCatalogueCall(
            sourceId: sourceId,
            requestMethod: "popularMangaRequest",
            requestDesc: "(I)Lokhttp3/Request;",
            parseMethod: "popularMangaParse",
            suspendMethod: "getPopularManga",
            suspendDesc: "(ILkotlin/coroutines/Continuation;)Ljava/lang/Object;",
            args: [.int(Int32(page))]
        )
    }

    public func latest(sourceId: Int64, page: Int) async throws -> MediaPage {
        try await executeCatalogueCall(
            sourceId: sourceId,
            requestMethod: "latestUpdatesRequest",
            requestDesc: "(I)Lokhttp3/Request;",
            parseMethod: "latestUpdatesParse",
            suspendMethod: "getLatestUpdates",
            suspendDesc: "(ILkotlin/coroutines/Continuation;)Ljava/lang/Object;",
            args: [.int(Int32(page))]
        )
    }

    public func search(sourceId: Int64, query: String, page: Int, filters: [SourceFilter]) async throws -> MediaPage {
        let filterList = DexClassInstance(className: "Leu/kanade/tachiyomi/source/model/FilterList;")
        return try await executeCatalogueCall(
            sourceId: sourceId,
            requestMethod: "searchMangaRequest",
            requestDesc: "(ILjava/lang/String;Leu/kanade/tachiyomi/source/model/FilterList;)Lokhttp3/Request;",
            parseMethod: "searchMangaParse",
            suspendMethod: "getSearchManga",
            suspendDesc: "(ILjava/lang/String;Leu/kanade/tachiyomi/source/model/FilterList;Lkotlin/coroutines/Continuation;)Ljava/lang/Object;",
            args: [.int(Int32(page)), .string(query), .object(filterList)]
        )
    }

    public func details(sourceId: Int64, item: MediaItem) async throws -> MediaItem {
        let entry = try requireSource(sourceId)
        entry.vm.resetBudget()
        entry.shims.currentSourceId = sourceId

        let sManga = makeSManga(from: item)
        let parsed: DexValue
        do {
            let reqVal = try entry.vm.invoke(
                target: entry.instance,
                className: entry.meta.className,
                methodName: "mangaDetailsRequest",
                descriptor: "(Leu/kanade/tachiyomi/source/model/SManga;)Lokhttp3/Request;",
                args: [.object(sManga)]
            )
            guard let req = (reqVal.asObject as? DexNativeObject)?.payload as? HttpRequestData else {
                throw ExtensionError.parseError("Source did not return a valid OkHttp Request for mangaDetailsRequest")
            }
            let response = try await transport.execute(request: req, sourceId: sourceId)
            parsed = try entry.vm.invoke(
                target: entry.instance,
                className: entry.meta.className,
                methodName: "mangaDetailsParse",
                descriptor: "(Lokhttp3/Response;)Leu/kanade/tachiyomi/source/model/SManga;",
                args: [.object(DexNativeObject(className: "Lokhttp3/Response;", payload: response))]
            )
        } catch ExtensionError.missingNativeClass(let missing) where missing.contains("mangaDetailsRequest") {
            let emptyChapters = DexNativeObject(className: "Ljava/util/ArrayList;", payload: [DexValue]())
            parsed = try await invokeSuspend(
                entry: entry,
                methodName: "getMangaUpdate",
                descriptor: "(Leu/kanade/tachiyomi/source/model/SManga;Ljava/util/List;ZZLkotlin/coroutines/Continuation;)Ljava/lang/Object;",
                args: [.object(sManga), .object(emptyChapters), .bool(true), .bool(false)]
            )
        }

        var copy = item
        let targetObj: DexClassInstance?
        if let pair = parsed.asObject as? DexClassInstance,
           let first = pair.fields["first"]?.asObject as? DexClassInstance
        {
            targetObj = first
        } else if let pair = parsed.asObject as? DexClassInstance,
                  let manga = pair.fields["manga"]?.asObject as? DexClassInstance
        {
            targetObj = manga
        } else {
            targetObj = parsed.asObject as? DexClassInstance
        }

        if let inst = targetObj {
            if let desc = inst.fields["description"]?.asString { copy.description = desc }
            if let author = inst.fields["author"]?.asString { copy.author = author }
            if let artist = inst.fields["artist"]?.asString { copy.artist = artist }
            if let thumb = inst.fields["thumbnail_url"]?.asString ?? inst.fields["thumbnailUrl"]?.asString {
                copy.thumbnailUrl = thumb
            }
            if let statusRaw = inst.fields["status"]?.asInt, let status = MediaStatus(rawValue: Int(statusRaw)) {
                copy.status = status
            }
        }
        copy.updatedAt = Date()
        return copy
    }

    public func chapters(sourceId: Int64, item: MediaItem) async throws -> [Chapter] {
        let entry = try requireSource(sourceId)
        entry.vm.resetBudget()
        entry.shims.currentSourceId = sourceId

        let sManga = makeSManga(from: item)
        let parsed: DexValue
        do {
            let reqVal = try entry.vm.invoke(
                target: entry.instance,
                className: entry.meta.className,
                methodName: "chapterListRequest",
                descriptor: "(Leu/kanade/tachiyomi/source/model/SManga;)Lokhttp3/Request;",
                args: [.object(sManga)]
            )
            guard let req = (reqVal.asObject as? DexNativeObject)?.payload as? HttpRequestData else {
                throw ExtensionError.parseError("Source did not return a valid OkHttp Request for chapterListRequest")
            }
            let response = try await transport.execute(request: req, sourceId: sourceId)
            parsed = try entry.vm.invoke(
                target: entry.instance,
                className: entry.meta.className,
                methodName: "chapterListParse",
                descriptor: "(Lokhttp3/Response;)Ljava/util/List;",
                args: [.object(DexNativeObject(className: "Lokhttp3/Response;", payload: response))]
            )
        } catch ExtensionError.missingNativeClass(let missing) where missing.contains("chapterListRequest") {
            let emptyChapters = DexNativeObject(className: "Ljava/util/ArrayList;", payload: [DexValue]())
            do {
                parsed = try await invokeSuspend(
                    entry: entry,
                    methodName: "getMangaUpdate",
                    descriptor: "(Leu/kanade/tachiyomi/source/model/SManga;Ljava/util/List;ZZLkotlin/coroutines/Continuation;)Ljava/lang/Object;",
                    args: [.object(sManga), .object(emptyChapters), .bool(false), .bool(true)]
                )
            } catch {
                let diag = "[http: \(OkHttpBridge.lastExchangeSummary) | jsonKeys: \(KotlinxSerializationBridge.lastDecodedKeys)]"
                throw ExtensionError.parseError("\(error.localizedDescription) \(diag)")
            }
        }

        let rawList: [DexValue]
        if let direct = (parsed.asObject as? DexNativeObject)?.payload as? [DexValue] {
            rawList = direct
        } else if let pair = parsed.asObject as? DexClassInstance,
                  let second = (pair.fields["second"]?.asObject as? DexNativeObject)?.payload as? [DexValue]
        {
            rawList = second
        } else if let inst = parsed.asObject as? DexClassInstance,
                  let chaps = (inst.fields["chapters"]?.asObject as? DexNativeObject)?.payload as? [DexValue]
        {
            rawList = chaps
        } else if let inst = parsed.asObject as? DexClassInstance,
                  let anyList = inst.fields.values.compactMap({ ($0.asObject as? DexNativeObject)?.payload as? [DexValue] }).first(where: { !$0.isEmpty })
        {
            rawList = anyList
        } else {
            let cls = parsed.asObject?.className ?? "nil"
            let fieldKeys = (parsed.asObject as? DexClassInstance).map { $0.fields.keys.sorted().joined(separator: ",") } ?? "none"
            let trace = entry.vm.formattedTrace()
            throw ExtensionError.parseError("Chapters returned \(cls) (fields: \(fieldKeys)) instead of chapter list. Trace: \(trace)")
        }

        let mapped = rawList.compactMap { val -> Chapter? in
            guard let inst = val.asObject as? DexClassInstance,
                  let url = inst.fields["url"]?.asString,
                  let name = inst.fields["name"]?.asString
            else { return nil }
            let num = inst.fields["chapter_number"]?.asDouble ?? -1
            let scanlator = inst.fields["scanlator"]?.asString
            return Chapter(
                id: "\(item.id)::\(url)",
                mediaItemId: item.id,
                url: url,
                name: name,
                chapterNumber: num,
                scanlator: scanlator
            )
        }
        return mapped.sorted { a, b in
            if a.chapterNumber >= 0 && b.chapterNumber >= 0 && a.chapterNumber != b.chapterNumber {
                return a.chapterNumber < b.chapterNumber
            }
            return a.name.localizedStandardCompare(b.name) == .orderedAscending
        }
    }

    public func pages(sourceId: Int64, chapter: Chapter) async throws -> [MangaPage] {
        let entry = try requireSource(sourceId)
        entry.vm.resetBudget()
        entry.shims.currentSourceId = sourceId

        let sChapter = DexClassInstance(className: "Leu/kanade/tachiyomi/source/model/SChapterImpl;")
        sChapter.fields["url"] = .string(chapter.url)
        sChapter.fields["name"] = .string(chapter.name)

        let parsed: DexValue
        do {
            let reqVal = try entry.vm.invoke(
                target: entry.instance,
                className: entry.meta.className,
                methodName: "pageListRequest",
                descriptor: "(Leu/kanade/tachiyomi/source/model/SChapter;)Lokhttp3/Request;",
                args: [.object(sChapter)]
            )
            guard let req = (reqVal.asObject as? DexNativeObject)?.payload as? HttpRequestData else {
                throw ExtensionError.parseError("Source did not return a valid OkHttp Request for pageListRequest")
            }
            let response = try await transport.execute(request: req, sourceId: sourceId)
            parsed = try entry.vm.invoke(
                target: entry.instance,
                className: entry.meta.className,
                methodName: "pageListParse",
                descriptor: "(Lokhttp3/Response;)Ljava/util/List;",
                args: [.object(DexNativeObject(className: "Lokhttp3/Response;", payload: response))]
            )
        } catch ExtensionError.missingNativeClass(let missing) where missing.contains("pageListRequest") {
            parsed = try await invokeSuspend(
                entry: entry,
                methodName: "getPageList",
                descriptor: "(Leu/kanade/tachiyomi/source/model/SChapter;Lkotlin/coroutines/Continuation;)Ljava/lang/Object;",
                args: [.object(sChapter)]
            )
        }
        guard let list = (parsed.asObject as? DexNativeObject)?.payload as? [DexValue] else {
            return []
        }
        return list.enumerated().compactMap { idx, val -> MangaPage? in
            guard let inst = val.asObject as? DexClassInstance else { return nil }
            let url = inst.fields["url"]?.asString ?? ""
            let imageUrl = inst.fields["imageUrl"]?.asString
            return MangaPage(index: idx, url: url, imageUrl: imageUrl)
        }
    }

    /// Fetches text/HTML content for a novel chapter from a DEX/APK novel extension (`getPageList` + `fetchPageText`).
    public func novelChapterText(sourceId: Int64, chapter: Chapter) async throws -> String {
        let entry = try requireSource(sourceId)
        entry.vm.resetBudget()
        entry.shims.currentSourceId = sourceId

        let sChapter = DexClassInstance(className: "Leu/kanade/tachiyomi/source/model/SChapterImpl;")
        sChapter.fields["url"] = .string(chapter.url)
        sChapter.fields["name"] = .string(chapter.name)

        let pageListVal = try await invokeSuspend(
            entry: entry,
            methodName: "getPageList",
            descriptor: "(Leu/kanade/tachiyomi/source/model/SChapter;Lkotlin/coroutines/Continuation;)Ljava/lang/Object;",
            args: [.object(sChapter)]
        )
        guard let list = (pageListVal.asObject as? DexNativeObject)?.payload as? [DexValue],
              let firstPage = list.first?.asObject
        else {
            throw ExtensionError.parseError("No page returned for novel chapter.")
        }

        let textVal = try await invokeSuspend(
            entry: entry,
            methodName: "fetchPageText",
            descriptor: "(Leu/kanade/tachiyomi/source/model/Page;Lkotlin/coroutines/Continuation;)Ljava/lang/Object;",
            args: [.object(firstPage)]
        )
        if let text = textVal.asString, !text.isEmpty {
            return text
        }
        let desc = textVal.asObject?.className ?? "nil"
        throw ExtensionError.parseError("fetchPageText returned \(desc). Trace: \(entry.vm.formattedTrace())")
    }

    private func executeCatalogueCall(
        sourceId: Int64,
        requestMethod: String,
        requestDesc: String,
        parseMethod: String,
        suspendMethod: String,
        suspendDesc: String,
        args: [DexValue]
    ) async throws -> MediaPage {
        let entry = try requireSource(sourceId)
        entry.vm.resetBudget()
        entry.shims.currentSourceId = sourceId

        let parsed: DexValue
        do {
            let reqVal = try entry.vm.invoke(
                target: entry.instance,
                className: entry.meta.className,
                methodName: requestMethod,
                descriptor: requestDesc,
                args: args
            )
            guard let req = (reqVal.asObject as? DexNativeObject)?.payload as? HttpRequestData else {
                throw ExtensionError.parseError("Source did not return a valid OkHttp Request for \(requestMethod)")
            }
            let response = try await transport.execute(request: req, sourceId: sourceId)
            parsed = try entry.vm.invoke(
                target: entry.instance,
                className: entry.meta.className,
                methodName: parseMethod,
                descriptor: "(Lokhttp3/Response;)Leu/kanade/tachiyomi/source/model/MangasPage;",
                args: [.object(DexNativeObject(className: "Lokhttp3/Response;", payload: response))]
            )
        } catch ExtensionError.missingNativeClass(let missing) where missing.contains(requestMethod) {
            parsed = try await invokeSuspend(
                entry: entry,
                methodName: suspendMethod,
                descriptor: suspendDesc,
                args: args
            )
        }
        guard let pageInst = parsed.asObject as? DexClassInstance else {
            let desc = (parsed.asObject as? DexNativeObject)?.payload as? String ?? String(describing: parsed.asObject?.className ?? "nil")
            let trace = entry.vm.formattedTrace()
            if desc == "COROUTINE_SUSPENDED" {
                throw ExtensionError.parseError("Extension suspended (COROUTINE_SUSPENDED). Trace: \(trace)")
            }
            throw ExtensionError.parseError("Unexpected result (\(desc)) instead of MangasPage. Trace: \(trace)")
        }
        let hasNext = pageInst.fields["hasNextPage"]?.asBool ?? false
        let rawList = (pageInst.fields["mangas"]?.asObject as? DexNativeObject)?.payload as? [DexValue] ?? []
        let items = rawList.compactMap { val -> MediaItem? in
            guard let inst = val.asObject as? DexClassInstance,
                  let url = inst.fields["url"]?.asString,
                  let title = inst.fields["title"]?.asString
            else { return nil }
            let thumb = inst.fields["thumbnail_url"]?.asString ?? inst.fields["thumbnailUrl"]?.asString
            return MediaItem(
                id: "\(sourceId)::\(url)",
                sourceId: sourceId,
                mediaType: .manga,
                url: url,
                title: title,
                thumbnailUrl: thumb
            )
        }
        return MediaPage(items: items, hasNextPage: hasNext)
    }

    private func invokeSuspend(
        entry: (meta: LoadedMangaSource, instance: DexObject, vm: DexInterpreter, shims: ShimRegistry),
        methodName: String,
        descriptor: String,
        args: [DexValue]
    ) async throws -> DexValue {
        // Run on a dedicated GCD queue so blocking OkHttp Call.execute/enqueue never starves Swift's cooperative pool.
        let continuation = DexClassInstance(className: "Lkotlin/coroutines/Continuation;")
        continuation.fields["result"] = .object(nil)
        let suspendResult: DexValue = try await withCheckedThrowingContinuation { cont in
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    let val = try entry.vm.invoke(
                        target: entry.instance,
                        className: entry.meta.className,
                        methodName: methodName,
                        descriptor: descriptor,
                        args: args + [.object(continuation)]
                    )
                    cont.resume(returning: val)
                } catch {
                    cont.resume(throwing: error)
                }
            }
        }
        if let desc = (suspendResult.asObject as? DexNativeObject)?.payload as? String,
           desc == "COROUTINE_SUSPENDED",
           let resumed = continuation.fields["result"],
           resumed.asObject != nil
        {
            return resumed
        }
        return suspendResult
    }

    private func requireSource(_ sourceId: Int64) throws -> (meta: LoadedMangaSource, instance: DexObject, vm: DexInterpreter, shims: ShimRegistry) {
        guard let entry = lock.withLock({ loadedSources[sourceId] }) else {
            throw ExtensionError.missingNativeClass("Source ID \(sourceId) is not loaded")
        }
        return entry
    }

    private func makeSManga(from item: MediaItem) -> DexClassInstance {
        let inst = DexClassInstance(className: "Leu/kanade/tachiyomi/source/model/SMangaImpl;")
        inst.fields["url"] = .string(item.url)
        inst.fields["title"] = .string(item.title)
        inst.fields["status"] = .int(Int32(item.status.rawValue))
        inst.fields["update_strategy"] = .object(DexNativeObject(className: "Leu/kanade/tachiyomi/source/model/UpdateStrategy;", payload: Int32(0)))
        if let thumb = item.thumbnailUrl { inst.fields["thumbnail_url"] = .string(thumb) }
        return inst
    }
}
