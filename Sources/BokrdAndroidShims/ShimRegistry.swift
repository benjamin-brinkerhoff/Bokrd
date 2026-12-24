import Foundation
import BokrdDexVM
import BokrdExtensionAPI

/// Coordinates native Swift shims for Java, Kotlin, JSON, OkHttp, Jsoup, Android, Rx, and Tachiyomi source-api classes.
public final class ShimRegistry: NativeClassBridge, @unchecked Sendable {
    public static let coroutineSuspended = DexNativeObject(className: "Ljava/lang/Object;", payload: "COROUTINE_SUSPENDED")
    public let transport: HttpTransport
    public var currentSourceId: Int64 = 0

    public init(transport: HttpTransport = URLSessionHttpTransport()) {
        self.transport = transport
    }

    private static let handledPrefixes: [String] = [
        "Ljava/lang/",
        "Ljava/util/",
        "Ljava/net/",
        "Ljava/time/",
        "Ljava/text/",
        "Ljava/io/",
        "Ljava/nio/",
        "Ljavax/",
        "Lkotlin/",
        "Lkotlinx/",
        "Lorg/json/",
        "Lcom/google/gson/",
        "Lokhttp3/",
        "Lokio/",
        "Lorg/jsoup/",
        "Landroid/",
        "Lrx/",
        "Leu/kanade/tachiyomi/"
    ]

    public func handlesClass(_ descriptor: String) -> Bool {
        Self.handledPrefixes.contains { descriptor.hasPrefix($0) }
    }

    public func getStaticField(className: String, fieldName: String, descriptor: String) throws -> DexValue? {
        if className == "Lokhttp3/HttpUrl;", fieldName == "Companion" {
            return .object(DexNativeObject(className: "Lokhttp3/HttpUrl$Companion;", payload: "Companion"))
        }
        if className == "Leu/kanade/tachiyomi/source/model/SManga;", fieldName == "Companion" {
            return .object(DexNativeObject(className: "Leu/kanade/tachiyomi/source/model/SManga$Companion;", payload: "Companion"))
        }
        if className == "Leu/kanade/tachiyomi/source/model/SChapter;", fieldName == "Companion" {
            return .object(DexNativeObject(className: "Leu/kanade/tachiyomi/source/model/SChapter$Companion;", payload: "Companion"))
        }
        if className == "Leu/kanade/tachiyomi/source/model/UpdateStrategy;" {
            if fieldName == "ALWAYS_UPDATE" {
                return .object(DexNativeObject(className: className, payload: Int32(0)))
            }
            if fieldName == "ONLY_FETCH_ONCE" {
                return .object(DexNativeObject(className: className, payload: Int32(1)))
            }
        }
        if className == "Lkotlin/time/Instant;", fieldName == "Companion" {
            return .object(DexNativeObject(className: "Lkotlin/time/Instant$Companion;", payload: "Companion"))
        }
        if fieldName == "INSTANCE", className.hasPrefix("Lkotlinx/serialization/") {
            return .object(DexNativeObject(className: className, payload: className))
        }
        return nil
    }

    public func construct(className: String, descriptor: String, args: [DexValue], interpreter: DexInterpreter) throws -> DexObject {
        switch className {
        case "Lkotlinx/coroutines/CancellableContinuationImpl;":
            let cont = DexClassInstance(className: className)
            if let parent = args.first { cont.fields["delegate"] = parent }
            cont.fields["result"] = .object(nil)
            return cont
        case "Ljava/text/SimpleDateFormat;":
            let df = DateFormatter()
            if let pattern = args.first?.asString { df.dateFormat = pattern }
            df.locale = Locale(identifier: "en_US_POSIX")
            return DexNativeObject(className: className, payload: df)
        case "Ljava/lang/StringBuilder;", "Ljava/lang/StringBuffer;":
            let initial = args.first?.asString ?? ""
            return DexNativeObject(className: className, payload: initial)
        case "Ljava/util/ArrayList;", "Ljava/util/LinkedList;":
            return DexNativeObject(className: className, payload: [DexValue]())
        case "Ljava/util/HashMap;", "Ljava/util/LinkedHashMap;", "Ljava/util/concurrent/ConcurrentHashMap;":
            return DexNativeObject(className: className, payload: [String: DexValue]())
        case "Ljava/util/HashSet;":
            return DexNativeObject(className: className, payload: [String]())
        case "Lorg/json/JSONObject;":
            let raw = args.first?.asString ?? "{}"
            let dict = (try? JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String: Any]) ?? [:]
            return DexNativeObject(className: className, payload: dict)
        case "Lorg/json/JSONArray;":
            let raw = args.first?.asString ?? "[]"
            let arr = (try? JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [Any]) ?? []
            return DexNativeObject(className: className, payload: arr)
        case "Lokhttp3/Request$Builder;":
            return DexNativeObject(className: className, payload: OkHttpRequestBuilder())
        case "Lokhttp3/Headers$Builder;":
            return DexNativeObject(className: className, payload: [String: String]())
        case "Lokhttp3/FormBody$Builder;":
            return DexNativeObject(className: className, payload: [(String, String)]())
        case "Lokhttp3/OkHttpClient;", "Lokhttp3/OkHttpClient$Builder;":
            return DexNativeObject(className: className, payload: OkHttpClientState())
        case "Lokhttp3/CacheControl$Builder;":
            return DexNativeObject(className: className, payload: "cacheBuilder")
        case "Leu/kanade/tachiyomi/source/model/SMangaImpl;":
            return DexClassInstance(className: className)
        case "Leu/kanade/tachiyomi/source/model/SChapterImpl;":
            return DexClassInstance(className: className)
        case "Leu/kanade/tachiyomi/source/model/Page;":
            let inst = DexClassInstance(className: className)
            if args.count >= 1 { inst.fields["index"] = args[0] }
            if args.count >= 2 { inst.fields["url"] = args[1] }
            if args.count >= 3 { inst.fields["imageUrl"] = args[2] }
            return inst
        case "Leu/kanade/tachiyomi/source/model/MangasPage;":
            let inst = DexClassInstance(className: className)
            if args.count >= 1 { inst.fields["mangas"] = args[0] }
            if args.count >= 2 { inst.fields["hasNextPage"] = args[1] }
            return inst
        case "Leu/kanade/tachiyomi/source/model/SMangaUpdate;":
            let inst = DexClassInstance(className: className)
            if args.count >= 1 { inst.fields["manga"] = args[0] }
            if args.count >= 2 { inst.fields["chapters"] = args[1] }
            return inst
        case "Lkotlinx/serialization/internal/PluginGeneratedSerialDescriptor;":
            let name = args.first?.asString ?? ""
            let count = args.count > 2 ? Int(args[2].asInt) : 0
            return DexNativeObject(className: className, payload: KotlinxSerialDescriptor(serialName: name, expectedCount: count))
        case "Lkotlinx/serialization/internal/ArrayListSerializer;":
            let inst = DexClassInstance(className: className)
            if let elem = args.first { inst.fields["element"] = elem }
            return inst
        case "Lkotlin/Pair;":
            let inst = DexClassInstance(className: className)
            if args.count >= 1 { inst.fields["first"] = args[0] }
            if args.count >= 2 { inst.fields["second"] = args[1] }
            return inst
        case "Lkotlin/text/Regex;":
            return DexNativeObject(className: className, payload: args.first?.asString ?? "")
        case "Ljava/net/URI;":
            return DexNativeObject(className: className, payload: args.first?.asString ?? "")
        case "Lokhttp3/CompressionInterceptor;":
            return DexClassInstance(className: className)
        case "Lkotlinx/serialization/json/JsonObjectBuilder;":
            return DexNativeObject(className: className, payload: [String: Any]())
        case "Lkotlin/Triple;":
            let inst = DexClassInstance(className: className)
            if args.count >= 1 { inst.fields["first"] = args[0] }
            if args.count >= 2 { inst.fields["second"] = args[1] }
            if args.count >= 3 { inst.fields["third"] = args[2] }
            return inst
        case "Leu/kanade/tachiyomi/source/model/Filter$Select;":
            let inst = DexClassInstance(className: className)
            inst.fields["state"] = args.count >= 3 ? args[2] : .int(0)
            if args.count >= 2 { inst.fields["values"] = args[1] }
            return inst
        case "Leu/kanade/tachiyomi/source/model/FilterList;":
            return DexClassInstance(className: className)
        case "Leu/kanade/tachiyomi/network/HttpException;":
            let inst = DexClassInstance(className: className)
            if let code = args.first { inst.fields["code"] = code }
            return inst
        case "Ljava/lang/IllegalStateException;",
             "Ljava/lang/IllegalArgumentException;",
             "Ljava/lang/RuntimeException;",
             "Ljava/lang/Exception;",
             "Ljava/io/IOException;":
            let inst = DexClassInstance(className: className)
            if let msg = args.first { inst.fields["message"] = msg }
            return inst
        default:
            return DexClassInstance(className: className)
        }
    }

    public func invokeStatic(className: String, methodName: String, descriptor: String, args: [DexValue], interpreter: DexInterpreter) throws -> DexValue {
        switch (className, methodName) {
        case ("Ljava/time/format/DateTimeFormatter;", "ofPattern"):
            let df = DateFormatter()
            if let pattern = args.first?.asString { df.dateFormat = pattern }
            df.locale = Locale(identifier: "en_US_POSIX")
            return .object(DexNativeObject(className: "Ljava/time/format/DateTimeFormatter;", payload: df))

        case ("Leu/kanade/tachiyomi/source/model/UpdateStrategy;", "values"):
            let always = DexNativeObject(className: "Leu/kanade/tachiyomi/source/model/UpdateStrategy;", payload: Int32(0))
            let once = DexNativeObject(className: "Leu/kanade/tachiyomi/source/model/UpdateStrategy;", payload: Int32(1))
            return .object(DexArrayObject(
                className: "[Leu/kanade/tachiyomi/source/model/UpdateStrategy;",
                elements: [.object(always), .object(once)]
            ))

        case ("Lkotlin/jvm/internal/Intrinsics;", "checkNotNullParameter"),
             ("Lkotlin/jvm/internal/Intrinsics;", "checkNotNullExpressionValue"),
             ("Lkotlin/jvm/internal/Intrinsics;", "checkNotNull"):
            return .void

        case ("Lkotlin/jvm/internal/Intrinsics;", "areEqual"):
            guard args.count >= 2 else { return .bool(false) }
            if let sa = args[0].asString, let sb = args[1].asString {
                return .bool(sa == sb)
            }
            if case .object(let oa) = args[0], case .object(let ob) = args[1] {
                return .bool(oa === ob)
            }
            return .bool(args[0].asInt == args[1].asInt)

        case ("Lkotlin/coroutines/intrinsics/IntrinsicsKt;", "getCOROUTINE_SUSPENDED"),
             ("Lkotlin/coroutines/intrinsics/IntrinsicsKt__IntrinsicsKt;", "getCOROUTINE_SUSPENDED"):
            return .object(Self.coroutineSuspended)

        case ("Lkotlin/coroutines/intrinsics/IntrinsicsKt;", "intercepted"),
             ("Lkotlin/coroutines/intrinsics/IntrinsicsKt__IntrinsicsJvmKt;", "intercepted"):
            return args.first ?? .object(nil)

        case ("Lkotlin/ResultKt;", "throwOnFailure"):
            return .void

        case ("Lkotlinx/coroutines/CoroutineScopeKt;", "coroutineScope"):
            guard let block = args.first?.asObject else { return .object(nil) }
            let scope = DexClassInstance(className: "Lkotlinx/coroutines/CoroutineScope;")
            let cont = args.count > 1 ? args[1] : .object(DexClassInstance(className: "Lkotlin/coroutines/Continuation;"))
            return try interpreter.invoke(
                target: block,
                className: block.className,
                methodName: "invoke",
                descriptor: "(Ljava/lang/Object;Ljava/lang/Object;)Ljava/lang/Object;",
                args: [.object(scope), cont]
            )

        case ("Lkotlinx/coroutines/BuildersKt;", "async"),
             ("Lkotlinx/coroutines/BuildersKt;", "async$default"):
            let scope = args.first ?? .object(DexClassInstance(className: "Lkotlinx/coroutines/CoroutineScope;"))
            guard args.count >= 4, let block = args[3].asObject else {
                return .object(DexNativeObject(className: "Lkotlinx/coroutines/Deferred;", payload: DexDeferredValue(value: .object(nil))))
            }
            let cont = DexClassInstance(className: "Lkotlin/coroutines/Continuation;")
            cont.fields["result"] = .object(nil)
            let result = try interpreter.invoke(
                target: block,
                className: block.className,
                methodName: "invoke",
                descriptor: "(Ljava/lang/Object;Ljava/lang/Object;)Ljava/lang/Object;",
                args: [scope, .object(cont)]
            )
            let resolved: DexValue
            if let desc = (result.asObject as? DexNativeObject)?.payload as? String,
               desc == "COROUTINE_SUSPENDED",
               let resumed = cont.fields["result"],
               resumed.asObject != nil
            {
                resolved = resumed
            } else {
                resolved = result
            }
            return .object(DexNativeObject(className: "Lkotlinx/coroutines/Deferred;", payload: DexDeferredValue(value: resolved)))

        case ("Lkotlin/coroutines/jvm/internal/Boxing;", "boxBoolean"):
            return .object(DexNativeObject(className: "Ljava/lang/Boolean;", payload: NSNumber(value: args.first?.asBool ?? false)))

        case ("Lkotlin/coroutines/jvm/internal/Boxing;", "boxInt"):
            return .object(DexNativeObject(className: "Ljava/lang/Integer;", payload: NSNumber(value: args.first?.asInt ?? 0)))

        case ("Lkotlin/coroutines/jvm/internal/Boxing;", "boxLong"):
            return .object(DexNativeObject(className: "Ljava/lang/Long;", payload: NSNumber(value: args.first?.asLong ?? 0)))

        case ("Lkotlin/coroutines/jvm/internal/SpillingKt;", "nullOutSpilledVariable"):
            return args.first ?? .object(nil)

        case ("Lkotlin/io/CloseableKt;", "closeFinally"):
            return .void

        case ("Lkotlin/collections/SetsKt;", "emptySet"),
             ("Lkotlin/collections/SetsKt__SetsKt;", "emptySet"):
            return .object(DexNativeObject(className: "Ljava/util/HashSet;", payload: [String]()))

        case ("Lkotlin/LazyKt;", "lazy"),
             ("Lkotlin/LazyKt__LazyJVMKt;", "lazy"):
            let factory = args.count == 1 ? args[0].asObject : (args.count >= 2 ? args[1].asObject : nil)
            if let factory {
                return .object(DexNativeObject(className: "Lkotlin/Lazy;", payload: DexLazyValue(factory: factory)))
            }
            return .object(nil)

        case ("Lkotlin/collections/SetsKt;", "setOf"),
             ("Lkotlin/collections/SetsKt__SetsJVMKt;", "setOf"),
             ("Lkotlin/collections/SetsKt__SetsKt;", "setOf"):
            if let first = args.first?.asObject as? DexArrayObject {
                return .object(DexNativeObject(className: "Ljava/util/HashSet;", payload: first.elements.compactMap { $0.asString }))
            }
            return .object(DexNativeObject(className: "Ljava/util/HashSet;", payload: args.compactMap { $0.asString }))

        case ("Lkotlin/collections/MapsKt;", "createMapBuilder"),
             ("Lkotlin/collections/MapsKt__MapsJVMKt;", "createMapBuilder"):
            return .object(DexNativeObject(className: "Ljava/util/LinkedHashMap;", payload: [String: DexValue]()))

        case ("Lkotlin/collections/CollectionsKt;", "listOf"),
             ("Lkotlin/collections/CollectionsKt;", "mutableListOf"),
             ("Lkotlin/collections/CollectionsKt__CollectionsJVMKt;", "listOf"),
             ("Lkotlin/collections/CollectionsKt__CollectionsKt;", "listOf"),
             ("Lkotlin/collections/CollectionsKt__CollectionsKt;", "mutableListOf"):
            if let first = args.first?.asObject as? DexArrayObject {
                return .object(DexNativeObject(className: "Ljava/util/ArrayList;", payload: first.elements))
            }
            return .object(DexNativeObject(className: "Ljava/util/ArrayList;", payload: args))

        case ("Lkotlin/collections/CollectionsKt;", "listOfNotNull"),
             ("Lkotlin/collections/CollectionsKt__CollectionsKt;", "listOfNotNull"):
            let raw = (args.first?.asObject as? DexArrayObject)?.elements ?? args
            let filtered = raw.filter { !$0.isNull }
            return .object(DexNativeObject(className: "Ljava/util/ArrayList;", payload: filtered))

        case ("Lkotlin/collections/CollectionsKt;", "emptyList"),
             ("Lkotlin/collections/CollectionsKt;", "createListBuilder"),
             ("Lkotlin/collections/CollectionsKt__CollectionsJVMKt;", "createListBuilder"),
             ("Lkotlin/collections/CollectionsKt__CollectionsKt;", "emptyList"):
            return .object(DexNativeObject(className: "Ljava/util/ArrayList;", payload: [DexValue]()))

        case ("Lkotlin/collections/CollectionsKt;", "build"),
             ("Lkotlin/collections/CollectionsKt__CollectionsJVMKt;", "build"):
            return args.first ?? .object(DexNativeObject(className: "Ljava/util/ArrayList;", payload: [DexValue]()))

        case ("Lkotlin/collections/CollectionsKt;", "firstOrNull"),
             ("Lkotlin/collections/CollectionsKt___CollectionsKt;", "firstOrNull"):
            if let list = (args.first?.asObject as? DexNativeObject)?.payload as? [DexValue] {
                return list.first ?? .object(nil)
            }
            return .object(nil)

        case ("Lkotlin/collections/CollectionsKt;", "lastOrNull"),
             ("Lkotlin/collections/CollectionsKt;", "last"),
             ("Lkotlin/collections/CollectionsKt___CollectionsKt;", "lastOrNull"),
             ("Lkotlin/collections/CollectionsKt___CollectionsKt;", "last"):
            if let list = (args.first?.asObject as? DexNativeObject)?.payload as? [DexValue] {
                return list.last ?? .object(nil)
            }
            return .object(nil)

        case ("Lkotlin/collections/CollectionsKt;", "getOrNull"),
             ("Lkotlin/collections/CollectionsKt___CollectionsKt;", "getOrNull"):
            if let list = (args.first?.asObject as? DexNativeObject)?.payload as? [DexValue], args.count > 1 {
                let idx = Int(args[1].asInt)
                return (idx >= 0 && idx < list.count) ? list[idx] : .object(nil)
            }
            return .object(nil)

        case ("Lkotlin/collections/CollectionsKt;", "reversed"),
             ("Lkotlin/collections/CollectionsKt___CollectionsKt;", "reversed"):
            if let list = (args.first?.asObject as? DexNativeObject)?.payload as? [DexValue] {
                return .object(DexNativeObject(className: "Ljava/util/ArrayList;", payload: Array(list.reversed())))
            }
            return args.first ?? .object(DexNativeObject(className: "Ljava/util/ArrayList;", payload: [DexValue]()))

        case ("Lkotlin/collections/CollectionsKt;", "filterNotNull"),
             ("Lkotlin/collections/CollectionsKt___CollectionsKt;", "filterNotNull"):
            if let list = (args.first?.asObject as? DexNativeObject)?.payload as? [DexValue] {
                return .object(DexNativeObject(className: "Ljava/util/ArrayList;", payload: list.filter { !$0.isNull }))
            }
            return .object(DexNativeObject(className: "Ljava/util/ArrayList;", payload: [DexValue]()))

        case ("Lkotlin/collections/CollectionsKt;", "distinct"),
             ("Lkotlin/collections/CollectionsKt___CollectionsKt;", "distinct"):
            if let list = (args.first?.asObject as? DexNativeObject)?.payload as? [DexValue] {
                var seen = Set<String>()
                var out: [DexValue] = []
                for item in list {
                    if let s = item.asString {
                        if seen.insert(s).inserted { out.append(item) }
                    } else {
                        out.append(item)
                    }
                }
                return .object(DexNativeObject(className: "Ljava/util/ArrayList;", payload: out))
            }
            return .object(DexNativeObject(className: "Ljava/util/ArrayList;", payload: [DexValue]()))

        case ("Lkotlin/collections/CollectionsKt;", "takeLast"),
             ("Lkotlin/collections/CollectionsKt___CollectionsKt;", "takeLast"):
            if let list = (args.first?.asObject as? DexNativeObject)?.payload as? [DexValue], args.count > 1 {
                let n = max(0, Int(args[1].asInt))
                return .object(DexNativeObject(className: "Ljava/util/ArrayList;", payload: Array(list.suffix(n))))
            }
            return .object(DexNativeObject(className: "Ljava/util/ArrayList;", payload: [DexValue]()))

        case ("Lkotlin/collections/CollectionsKt;", "plus"),
             ("Lkotlin/collections/CollectionsKt___CollectionsKt;", "plus"):
            var out = ((args.first?.asObject as? DexNativeObject)?.payload as? [DexValue]) ?? []
            if args.count > 1 {
                if let more = (args[1].asObject as? DexNativeObject)?.payload as? [DexValue] {
                    out.append(contentsOf: more)
                } else {
                    out.append(args[1])
                }
            }
            return .object(DexNativeObject(className: "Ljava/util/ArrayList;", payload: out))

        case ("Lkotlin/collections/CollectionsKt;", "addAll"),
             ("Lkotlin/collections/CollectionsKt__MutableCollectionsKt;", "addAll"):
            if let native = args.first?.asObject as? DexNativeObject,
               var list = native.payload as? [DexValue],
               args.count > 1,
               let toAdd = (args[1].asObject as? DexNativeObject)?.payload as? [DexValue]
            {
                list.append(contentsOf: toAdd)
                native.payload = list
                return .bool(!toAdd.isEmpty)
            }
            return .bool(false)

        case ("Lkotlin/collections/CollectionsKt;", "flatten"),
             ("Lkotlin/collections/CollectionsKt__IterablesKt;", "flatten"):
            if let list = (args.first?.asObject as? DexNativeObject)?.payload as? [DexValue] {
                var out: [DexValue] = []
                for elem in list {
                    if let sub = (elem.asObject as? DexNativeObject)?.payload as? [DexValue] {
                        out.append(contentsOf: sub)
                    }
                }
                return .object(DexNativeObject(className: "Ljava/util/ArrayList;", payload: out))
            }
            return .object(DexNativeObject(className: "Ljava/util/ArrayList;", payload: [DexValue]()))

        case ("Lkotlin/collections/CollectionsKt;", "throwIndexOverflow"):
            return .void

        case ("Lkotlinx/serialization/builtins/BuiltinSerializersKt;", "getNullable"):
            return args.first ?? .object(nil)

        case ("Lkotlin/text/StringsKt;", "toFloatOrNull"),
             ("Lkotlin/text/StringsKt__StringNumberConversionsJVMKt;", "toFloatOrNull"):
            guard let s = args.first?.asString?.trimmingCharacters(in: .whitespacesAndNewlines),
                  let val = Float(s) else { return .object(nil) }
            return .object(DexNativeObject(className: "Ljava/lang/Float;", payload: NSNumber(value: val)))

        case ("Lkotlin/text/StringsKt;", "substringBefore"),
             ("Lkotlin/text/StringsKt;", "substringBefore$default"),
             ("Lkotlin/text/StringsKt__StringsKt;", "substringBefore"),
             ("Lkotlin/text/StringsKt__StringsKt;", "substringBefore$default"):
            let s = args.first?.asString ?? ""
            guard args.count > 1 else { return .string(s) }
            let delim = args[1].asString ?? (UnicodeScalar(Int(args[1].asInt)).map { String($0) } ?? "")
            if !delim.isEmpty, let range = s.range(of: delim) {
                return .string(String(s[..<range.lowerBound]))
            }
            return .string(s)

        case ("Lkotlin/text/StringsKt;", "substringAfter"),
             ("Lkotlin/text/StringsKt;", "substringAfter$default"),
             ("Lkotlin/text/StringsKt__StringsKt;", "substringAfter"),
             ("Lkotlin/text/StringsKt__StringsKt;", "substringAfter$default"):
            let s = args.first?.asString ?? ""
            guard args.count > 1 else { return .string(s) }
            let delim = args[1].asString ?? (UnicodeScalar(Int(args[1].asInt)).map { String($0) } ?? "")
            if !delim.isEmpty, let range = s.range(of: delim) {
                return .string(String(s[range.upperBound...]))
            }
            return .string(s)

        case ("Lkotlin/text/StringsKt;", "trimEnd"),
             ("Lkotlin/text/StringsKt__StringsKt;", "trimEnd"):
            let s = args.first?.asString ?? ""
            if let lastNonWS = s.lastIndex(where: { !$0.isWhitespace }) {
                return .string(String(s[...lastNonWS]))
            }
            return .string("")

        case ("Lkotlin/collections/CollectionsKt;", "collectionSizeOrDefault"),
             ("Lkotlin/collections/CollectionsKt__IterablesKt;", "collectionSizeOrDefault"):
            if let list = (args.first?.asObject as? DexNativeObject)?.payload as? [DexValue] {
                return .int(Int32(list.count))
            }
            return args.count > 1 ? args[1] : .int(10)

        case ("Lkotlin/collections/CollectionsKt;", "joinToString$default"),
             ("Lkotlin/collections/CollectionsKt___CollectionsKt;", "joinToString$default"):
            let sep = (args.count > 1 ? args[1].asString : nil) ?? ", "
            let transform = (args.count > 6) ? args[6].asObject : nil
            if let list = (args.first?.asObject as? DexNativeObject)?.payload as? [DexValue] {
                if let transform {
                    var rendered: [String] = []
                    for elem in list {
                        if let res = try? interpreter.invoke(
                            target: transform,
                            className: transform.className,
                            methodName: "invoke",
                            descriptor: "(Ljava/lang/Object;)Ljava/lang/Object;",
                            args: [elem]
                        ), let str = res.asString {
                            rendered.append(str)
                        } else if let fallback = elem.asString {
                            rendered.append(fallback)
                        }
                    }
                    return .string(rendered.joined(separator: sep))
                }
                return .string(list.compactMap { $0.asString }.joined(separator: sep))
            }
            if let strs = (args.first?.asObject as? DexNativeObject)?.payload as? [String] {
                return .string(strs.joined(separator: sep))
            }
            return .string("")

        case ("Lorg/jsoup/nodes/Entities;", "escape"):
            let raw = args.first?.asString ?? ""
            let escaped = raw
                .replacingOccurrences(of: "&", with: "&amp;")
                .replacingOccurrences(of: "<", with: "&lt;")
                .replacingOccurrences(of: ">", with: "&gt;")
                .replacingOccurrences(of: "\"", with: "&quot;")
            return .string(escaped)

        case ("Lkotlin/text/StringsKt;", "isBlank"),
             ("Lkotlin/text/StringsKt__StringsJVMKt;", "isBlank"):
            let s = args.first?.asString ?? ""
            return .bool(s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

        case ("Lkotlin/text/StringsKt;", "trim"),
             ("Lkotlin/text/StringsKt__StringsKt;", "trim"):
            let s = args.first?.asString ?? ""
            if args.count > 1, let arr = args[1].asObject as? DexArrayObject {
                let chars = arr.elements.compactMap { UnicodeScalar(Int($0.asInt)) }
                let set = CharacterSet(chars)
                return .string(s.trimmingCharacters(in: set))
            }
            return .string(s.trimmingCharacters(in: .whitespacesAndNewlines))

        case ("Lkotlin/text/StringsKt;", "substringAfterLast"),
             ("Lkotlin/text/StringsKt;", "substringAfterLast$default"),
             ("Lkotlin/text/StringsKt__StringsKt;", "substringAfterLast"),
             ("Lkotlin/text/StringsKt__StringsKt;", "substringAfterLast$default"):
            let s = args.first?.asString ?? ""
            guard args.count > 1 else { return .string(s) }
            let delim: String
            if let ds = args[1].asString {
                delim = ds
            } else if let scalar = UnicodeScalar(Int(args[1].asInt)) {
                delim = String(scalar)
            } else {
                delim = "/"
            }
            if let range = s.range(of: delim, options: .backwards) {
                return .string(String(s[range.upperBound...]))
            }
            return .string(s)

        case ("Lkotlin/collections/CollectionsKt;", "toSet"),
             ("Lkotlin/collections/CollectionsKt___CollectionsKt;", "toSet"):
            if let list = (args.first?.asObject as? DexNativeObject)?.payload as? [DexValue] {
                return .object(DexNativeObject(className: "Ljava/util/HashSet;", payload: list.compactMap { $0.asString }))
            }
            if let strs = (args.first?.asObject as? DexNativeObject)?.payload as? [String] {
                return .object(DexNativeObject(className: "Ljava/util/HashSet;", payload: strs))
            }
            return .object(DexNativeObject(className: "Ljava/util/HashSet;", payload: [String]()))

        case ("Lkotlin/collections/CollectionsKt;", "maxWithOrThrow"),
             ("Lkotlin/collections/CollectionsKt___CollectionsKt;", "maxWithOrThrow"):
            if let list = (args.first?.asObject as? DexNativeObject)?.payload as? [DexValue] {
                return list.first ?? .object(nil)
            }
            return .object(nil)

        case ("Lkotlin/collections/CollectionsKt;", "sortedWith"),
             ("Lkotlin/collections/CollectionsKt___CollectionsKt;", "sortedWith"):
            return args.first ?? .object(DexNativeObject(className: "Ljava/util/ArrayList;", payload: [DexValue]()))

        case ("Lkotlin/collections/MapsKt;", "mapCapacity"),
             ("Lkotlin/collections/MapsKt__MapsJVMKt;", "mapCapacity"):
            return .int(max(16, args.first?.asInt ?? 16))

        case ("Lkotlin/ranges/RangesKt;", "coerceAtLeast"),
             ("Lkotlin/ranges/RangesKt___RangesKt;", "coerceAtLeast"):
            let a = args.first?.asInt ?? 0
            let b = args.count > 1 ? args[1].asInt : 0
            return .int(max(a, b))

        case ("Lkotlin/TuplesKt;", "to"):
            let pair = DexClassInstance(className: "Lkotlin/Pair;")
            if args.count >= 1 { pair.fields["first"] = args[0] }
            if args.count >= 2 { pair.fields["second"] = args[1] }
            return .object(pair)

        case ("Ljava/lang/Float;", "valueOf"):
            return args.first ?? .float(0)

        case ("Lkotlin/text/StringsKt;", "removePrefix"),
             ("Lkotlin/text/StringsKt__StringsKt;", "removePrefix"):
            let s = args.first?.asString ?? ""
            let prefix = args.count > 1 ? (args[1].asString ?? "") : ""
            if s.hasPrefix(prefix) {
                return .string(String(s.dropFirst(prefix.count)))
            }
            return .string(s)

        case ("Lkotlin/text/StringsKt;", "startsWith$default"),
             ("Lkotlin/text/StringsKt__StringsJVMKt;", "startsWith$default"):
            let s = args.first?.asString ?? ""
            let prefix = args.count > 1 ? (args[1].asString ?? "") : ""
            let ignoreCase = args.count > 2 ? args[2].asBool : false
            if ignoreCase {
                return .bool(s.lowercased().hasPrefix(prefix.lowercased()))
            }
            return .bool(s.hasPrefix(prefix))

        case ("Lkotlin/collections/MapsKt;", "emptyMap"),
             ("Lkotlin/collections/MapsKt__MapsKt;", "emptyMap"):
            return .object(DexNativeObject(className: "Ljava/util/LinkedHashMap;", payload: [String: DexValue]()))

        case ("Lkotlin/text/StringsKt;", "split$default"),
             ("Lkotlin/text/StringsKt;", "split"),
             ("Lkotlin/text/StringsKt__StringsKt;", "split$default"),
             ("Lkotlin/text/StringsKt__StringsKt;", "split"):
            let s = args.first?.asString ?? ""
            var delims: [String] = []
            if args.count > 1, let arr = args[1].asObject as? DexArrayObject {
                delims = arr.elements.compactMap { $0.asString }
            } else if args.count > 1, let d = args[1].asString {
                delims = [d]
            }
            let parts: [String]
            if let delim = delims.first, !delim.isEmpty {
                parts = s.components(separatedBy: delim)
            } else {
                parts = [s]
            }
            return .object(DexNativeObject(className: "Ljava/util/ArrayList;", payload: parts.map { DexValue.string($0) }))

        case ("Lkotlin/text/StringsKt;", "contains$default"),
             ("Lkotlin/text/StringsKt;", "contains"),
             ("Lkotlin/text/StringsKt__StringsKt;", "contains$default"),
             ("Lkotlin/text/StringsKt__StringsKt;", "contains"):
            let s = args.first?.asString ?? ""
            let sub = args.count > 1 ? (args[1].asString ?? "") : ""
            let ignoreCase = args.count > 2 ? args[2].asBool : false
            if ignoreCase { return .bool(s.lowercased().contains(sub.lowercased())) }
            return .bool(s.contains(sub))

        case ("Lkotlin/text/StringsKt;", "equals"),
             ("Lkotlin/text/StringsKt__StringsJVMKt;", "equals"):
            let a = args.first?.asString
            let b = args.count > 1 ? args[1].asString : nil
            let ignoreCase = args.count > 2 ? args[2].asBool : false
            guard let a, let b else { return .bool(a == b) }
            return .bool(ignoreCase ? (a.caseInsensitiveCompare(b) == .orderedSame) : (a == b))

        case ("Lkotlin/text/StringsKt;", "indexOf$default"),
             ("Lkotlin/text/StringsKt__StringsKt;", "indexOf$default"):
            let s = args.first?.asString ?? ""
            let sub = args.count > 1 ? (args[1].asString ?? "") : ""
            guard let range = s.range(of: sub) else { return .int(-1) }
            return .int(Int32(s.distance(from: s.startIndex, to: range.lowerBound)))

        case ("Lkotlin/text/StringsKt;", "removeSuffix"),
             ("Lkotlin/text/StringsKt__StringsKt;", "removeSuffix"):
            let s = args.first?.asString ?? ""
            let suffix = args.count > 1 ? (args[1].asString ?? "") : ""
            if !suffix.isEmpty, s.hasSuffix(suffix) {
                return .string(String(s.dropLast(suffix.count)))
            }
            return .string(s)

        case ("Lkotlin/text/StringsKt;", "replace$default"),
             ("Lkotlin/text/StringsKt__StringsJVMKt;", "replace$default"):
            let s = args.first?.asString ?? ""
            let old = args.count > 1 ? (args[1].asString ?? "") : ""
            let new = args.count > 2 ? (args[2].asString ?? "") : ""
            let ignoreCase = args.count > 3 ? args[3].asBool : false
            return .string(s.replacingOccurrences(of: old, with: new, options: ignoreCase ? .caseInsensitive : []))

        case ("Lkotlin/text/StringsKt;", "toIntOrNull"),
             ("Lkotlin/text/StringsKt__StringNumberConversionsKt;", "toIntOrNull"):
            guard let s = args.first?.asString?.trimmingCharacters(in: .whitespacesAndNewlines),
                  let val = Int32(s) else { return .object(nil) }
            return .object(DexNativeObject(className: "Ljava/lang/Integer;", payload: NSNumber(value: val)))

        case ("Lkotlin/text/StringsKt;", "toLongOrNull"),
             ("Lkotlin/text/StringsKt__StringNumberConversionsKt;", "toLongOrNull"):
            guard let s = args.first?.asString?.trimmingCharacters(in: .whitespacesAndNewlines),
                  let val = Int64(s) else { return .object(nil) }
            return .object(DexNativeObject(className: "Ljava/lang/Long;", payload: NSNumber(value: val)))

        case ("Lkotlin/text/StringsKt;", "trimStart"),
             ("Lkotlin/text/StringsKt__StringsKt;", "trimStart"):
            let s = args.first?.asString ?? ""
            if let firstNonWS = s.firstIndex(where: { !$0.isWhitespace }) {
                return .string(String(s[firstNonWS...]))
            }
            return .string("")

        case ("Lkotlinx/serialization/json/JsonElementKt;", "getJsonPrimitive"):
            guard let obj = args.first?.asObject as? DexNativeObject else {
                return args.first ?? .object(nil)
            }
            return .object(DexNativeObject(className: "Lkotlinx/serialization/json/JsonPrimitive;", payload: obj.payload))

        case ("Lkotlinx/serialization/json/JsonElementKt;", "getJsonObject"):
            guard let obj = args.first?.asObject as? DexNativeObject else { return .object(nil) }
            return .object(DexNativeObject(className: "Lkotlinx/serialization/json/JsonObject;", payload: obj.payload))

        case ("Lkotlinx/serialization/json/JsonElementKt;", "getJsonArray"):
            guard let obj = args.first?.asObject as? DexNativeObject else { return .object(nil) }
            return .object(DexNativeObject(className: "Lkotlinx/serialization/json/JsonArray;", payload: obj.payload))

        case ("Lkotlinx/serialization/json/JsonElementKt;", "getContentOrNull"):
            guard let obj = args.first?.asObject as? DexNativeObject else { return .object(nil) }
            if let s = obj.payload as? String { return .string(s) }
            if let n = obj.payload as? NSNumber { return .string(n.stringValue) }
            return .object(nil)

        case ("Lkotlinx/serialization/json/JsonElementKt;", "getIntOrNull"):
            guard let obj = args.first?.asObject as? DexNativeObject else { return .object(nil) }
            if let n = obj.payload as? NSNumber {
                return .object(DexNativeObject(className: "Ljava/lang/Integer;", payload: NSNumber(value: n.int32Value)))
            }
            if let s = obj.payload as? String, let val = Int32(s) {
                return .object(DexNativeObject(className: "Ljava/lang/Integer;", payload: NSNumber(value: val)))
            }
            return .object(nil)

        case ("Lkotlinx/serialization/json/JsonElementKt;", "getBooleanOrNull"):
            guard let obj = args.first?.asObject as? DexNativeObject else { return .object(nil) }
            if let n = obj.payload as? NSNumber {
                return .object(DexNativeObject(className: "Ljava/lang/Boolean;", payload: NSNumber(value: n.boolValue)))
            }
            if let s = obj.payload as? String {
                if s.lowercased() == "true" { return .object(DexNativeObject(className: "Ljava/lang/Boolean;", payload: NSNumber(value: true))) }
                if s.lowercased() == "false" { return .object(DexNativeObject(className: "Ljava/lang/Boolean;", payload: NSNumber(value: false))) }
            }
            return .object(nil)

        case ("Lkotlinx/serialization/json/JsonElementKt;", "getLongOrNull"):
            guard let obj = args.first?.asObject as? DexNativeObject else {
                return .object(nil)
            }
            if let n = obj.payload as? NSNumber {
                return .object(DexNativeObject(className: "Ljava/lang/Long;", payload: n))
            }
            if let s = obj.payload as? String, let val = Int64(s) {
                return .object(DexNativeObject(className: "Ljava/lang/Long;", payload: NSNumber(value: val)))
            }
            return .object(nil)

        case ("Lkotlinx/serialization/json/okio/OkioStreamsKt;", "decodeFromBufferedSource"):
            if args.count >= 3,
               let srcObj = args[2].asObject as? DexNativeObject,
               let resp = srcObj.payload as? HttpResponseData
            {
                if let strategy = args[1].asObject {
                    return try KotlinxSerializationBridge.decodeFromJSONData(resp.body, strategy: strategy, interpreter: interpreter)
                }
                throw ExtensionError.parseError("HTTP \(resp.statusCode) (\(resp.body.count) bytes) received, but KSerializer strategy was nil.")
            }
            return .object(nil)

        case ("Lorg/jsoup/Jsoup;", "parse"):
            let html = args.first?.asString ?? ""
            let baseUri = args.count > 1 ? (args[1].asString ?? "") : ""
            return try JsoupBridge.parse(html: html, baseUri: baseUri)

        case ("Lorg/jsoup/Jsoup;", "parseBodyFragment"):
            let html = args.first?.asString ?? ""
            let baseUri = args.count > 1 ? (args[1].asString ?? "") : ""
            return try JsoupBridge.parseBodyFragment(html: html, baseUri: baseUri)

        case ("Lkotlinx/serialization/json/JsonKt;", "Json$default"):
            return .object(DexNativeObject(className: "Lkotlinx/serialization/json/Json;", payload: "Json"))

        case ("Lkotlinx/serialization/json/JsonElementKt;", "JsonPrimitive"):
            if let first = args.first {
                if let s = first.asString {
                    return .object(DexNativeObject(className: "Lkotlinx/serialization/json/JsonPrimitive;", payload: s))
                }
                if case .int(let v) = first {
                    return .object(DexNativeObject(className: "Lkotlinx/serialization/json/JsonPrimitive;", payload: NSNumber(value: v)))
                }
                if case .long(let v) = first {
                    return .object(DexNativeObject(className: "Lkotlinx/serialization/json/JsonPrimitive;", payload: NSNumber(value: v)))
                }
            }
            return .object(DexNativeObject(className: "Lkotlinx/serialization/json/JsonPrimitive;", payload: ""))

        case ("Lkotlinx/coroutines/Dispatchers;", "getIO"),
             ("Lkotlinx/coroutines/Dispatchers;", "getDefault"),
             ("Lkotlinx/coroutines/Dispatchers;", "getMain"):
            return .object(DexNativeObject(className: "Lkotlinx/coroutines/CoroutineDispatcher;", payload: methodName))

        case ("Ljava/time/ZoneId;", "systemDefault"):
            return .object(DexNativeObject(className: "Ljava/time/ZoneId;", payload: TimeZone.current.identifier))

        case ("Lkotlin/collections/CollectionsKt;", "toList"),
             ("Lkotlin/collections/CollectionsKt;", "toMutableList"),
             ("Lkotlin/collections/CollectionsKt___CollectionsKt;", "toList"),
             ("Lkotlin/collections/CollectionsKt___CollectionsKt;", "toMutableList"):
            if let list = (args.first?.asObject as? DexNativeObject)?.payload as? [DexValue] {
                return .object(DexNativeObject(className: "Ljava/util/ArrayList;", payload: list))
            }
            if let strs = (args.first?.asObject as? DexNativeObject)?.payload as? [String] {
                return .object(DexNativeObject(className: "Ljava/util/ArrayList;", payload: strs.map { DexValue.string($0) }))
            }
            return .object(DexNativeObject(className: "Ljava/util/ArrayList;", payload: [DexValue]()))

        case ("Lkotlin/collections/CollectionsKt;", "asReversed"),
             ("Lkotlin/collections/CollectionsKt___CollectionsKt;", "asReversed"):
            if let list = (args.first?.asObject as? DexNativeObject)?.payload as? [DexValue] {
                return .object(DexNativeObject(className: "Ljava/util/ArrayList;", payload: Array(list.reversed())))
            }
            return .object(DexNativeObject(className: "Ljava/util/ArrayList;", payload: [DexValue]()))

        case ("Lkotlin/collections/CollectionsKt;", "drop"),
             ("Lkotlin/collections/CollectionsKt___CollectionsKt;", "drop"):
            if let list = (args.first?.asObject as? DexNativeObject)?.payload as? [DexValue], args.count > 1 {
                let n = max(0, Int(args[1].asInt))
                return .object(DexNativeObject(className: "Ljava/util/ArrayList;", payload: Array(list.dropFirst(n))))
            }
            return .object(DexNativeObject(className: "Ljava/util/ArrayList;", payload: [DexValue]()))

        case ("Lkotlin/collections/CollectionsKt;", "take"),
             ("Lkotlin/collections/CollectionsKt___CollectionsKt;", "take"):
            if let list = (args.first?.asObject as? DexNativeObject)?.payload as? [DexValue], args.count > 1 {
                let n = max(0, Int(args[1].asInt))
                return .object(DexNativeObject(className: "Ljava/util/ArrayList;", payload: Array(list.prefix(n))))
            }
            return .object(DexNativeObject(className: "Ljava/util/ArrayList;", payload: [DexValue]()))

        case ("Lkotlin/collections/CollectionsKt;", "getLastIndex"),
             ("Lkotlin/collections/CollectionsKt__CollectionsKt;", "getLastIndex"):
            if let list = (args.first?.asObject as? DexNativeObject)?.payload as? [DexValue] {
                return .int(Int32(list.count - 1))
            }
            return .int(-1)

        case ("Lkotlin/collections/CollectionsKt;", "maxOrNull"),
             ("Lkotlin/collections/CollectionsKt___CollectionsKt;", "maxOrNull"):
            if let list = (args.first?.asObject as? DexNativeObject)?.payload as? [DexValue] {
                return list.max(by: { $0.asDouble < $1.asDouble }) ?? .object(nil)
            }
            return .object(nil)

        case ("Lkotlin/collections/MapsKt;", "mapOf"),
             ("Lkotlin/collections/MapsKt__MapsKt;", "mapOf"):
            var map: [String: DexValue] = [:]
            let pairs = (args.first?.asObject as? DexArrayObject)?.elements ?? args
            for pVal in pairs {
                if let pair = pVal.asObject as? DexClassInstance,
                   let k = pair.fields["first"]?.asString,
                   let v = pair.fields["second"]
                {
                    map[k] = v
                }
            }
            return .object(DexNativeObject(className: "Ljava/util/LinkedHashMap;", payload: map))

        case ("Lkotlin/text/StringsKt;", "endsWith$default"),
             ("Lkotlin/text/StringsKt;", "endsWith"),
             ("Lkotlin/text/StringsKt__StringsJVMKt;", "endsWith$default"),
             ("Lkotlin/text/StringsKt__StringsJVMKt;", "endsWith"):
            let s = args.first?.asString ?? ""
            let suffix = args.count > 1 ? (args[1].asString ?? "") : ""
            let ignoreCase = args.count > 2 ? args[2].asBool : false
            return .bool(ignoreCase ? s.lowercased().hasSuffix(suffix.lowercased()) : s.hasSuffix(suffix))

        case ("Lkotlin/text/StringsKt;", "lines"),
             ("Lkotlin/text/StringsKt__StringsKt;", "lines"):
            let s = args.first?.asString ?? ""
            let parts = s.components(separatedBy: .newlines).map { DexValue.string($0) }
            return .object(DexNativeObject(className: "Ljava/util/ArrayList;", payload: parts))

        case ("Lkotlin/text/StringsKt;", "repeat"),
             ("Lkotlin/text/StringsKt__StringsJVMKt;", "repeat"):
            let s = args.first?.asString ?? ""
            let n = max(0, min(1000, Int(args.count > 1 ? args[1].asInt : 0)))
            return .string(String(repeating: s, count: n))

        case ("Lkotlin/text/StringsKt;", "substringBeforeLast"),
             ("Lkotlin/text/StringsKt;", "substringBeforeLast$default"),
             ("Lkotlin/text/StringsKt__StringsKt;", "substringBeforeLast"),
             ("Lkotlin/text/StringsKt__StringsKt;", "substringBeforeLast$default"):
            let s = args.first?.asString ?? ""
            guard args.count > 1 else { return .string(s) }
            let delim = args[1].asString ?? (UnicodeScalar(Int(args[1].asInt)).map { String($0) } ?? "")
            if !delim.isEmpty, let range = s.range(of: delim, options: .backwards) {
                return .string(String(s[..<range.lowerBound]))
            }
            return .string(s)

        case ("Lkotlin/text/StringsKt;", "removeRange"),
             ("Lkotlin/text/StringsKt__StringsKt;", "removeRange"):
            var s = args.first?.asString ?? ""
            if args.count >= 3 {
                let start = max(0, min(s.count, Int(args[1].asInt)))
                let end = max(start, min(s.count, Int(args[2].asInt)))
                let i1 = s.index(s.startIndex, offsetBy: start)
                let i2 = s.index(s.startIndex, offsetBy: end)
                s.removeSubrange(i1..<i2)
            }
            return .string(s)

        case ("Lkotlin/text/CharsKt;", "isWhitespace"),
             ("Lkotlin/text/CharsKt__CharJVMKt;", "isWhitespace"):
            guard let scalar = UnicodeScalar(Int(args.first?.asInt ?? 0)) else { return .bool(false) }
            return .bool(Character(scalar).isWhitespace)

        case ("Lorg/jsoup/parser/Parser;", "unescapeEntities"):
            let s = args.first?.asString ?? ""
            return .string(
                s.replacingOccurrences(of: "&amp;", with: "&")
                    .replacingOccurrences(of: "&lt;", with: "<")
                    .replacingOccurrences(of: "&gt;", with: ">")
                    .replacingOccurrences(of: "&quot;", with: "\"")
                    .replacingOccurrences(of: "&#39;", with: "'")
                    .replacingOccurrences(of: "&apos;", with: "'")
                    .replacingOccurrences(of: "&nbsp;", with: " ")
            )

        case ("Lkotlin/collections/CollectionsKt;", "sorted"),
             ("Lkotlin/collections/CollectionsKt___CollectionsKt;", "sorted"):
            if let list = (args.first?.asObject as? DexNativeObject)?.payload as? [DexValue] {
                let sorted = list.sorted { a, b in
                    if let sa = a.asString, let sb = b.asString { return sa < sb }
                    return a.asDouble < b.asDouble
                }
                return .object(DexNativeObject(className: "Ljava/util/ArrayList;", payload: sorted))
            }
            return args.first ?? .object(DexNativeObject(className: "Ljava/util/ArrayList;", payload: [DexValue]()))

        case ("Lkotlin/collections/CollectionsKt;", "chunked"),
             ("Lkotlin/collections/CollectionsKt___CollectionsKt;", "chunked"):
            if let list = (args.first?.asObject as? DexNativeObject)?.payload as? [DexValue], args.count > 1 {
                let size = max(1, Int(args[1].asInt))
                var chunks: [DexValue] = []
                var idx = 0
                while idx < list.count {
                    let end = min(list.count, idx + size)
                    chunks.append(.object(DexNativeObject(className: "Ljava/util/ArrayList;", payload: Array(list[idx..<end]))))
                    idx = end
                }
                return .object(DexNativeObject(className: "Ljava/util/ArrayList;", payload: chunks))
            }
            return .object(DexNativeObject(className: "Ljava/util/ArrayList;", payload: [DexValue]()))

        case ("Lkotlin/collections/CollectionsKt;", "singleOrNull"),
             ("Lkotlin/collections/CollectionsKt___CollectionsKt;", "singleOrNull"):
            if let list = (args.first?.asObject as? DexNativeObject)?.payload as? [DexValue] {
                return list.count == 1 ? list[0] : .object(nil)
            }
            return .object(nil)

        case ("Lkotlin/collections/MapsKt;", "toMap"),
             ("Lkotlin/collections/MapsKt__MapsKt;", "toMap"):
            return args.first ?? .object(DexNativeObject(className: "Ljava/util/LinkedHashMap;", payload: [String: DexValue]()))

        case ("Ljava/time/ZoneId;", "of"):
            let id = args.first?.asString ?? TimeZone.current.identifier
            return .object(DexNativeObject(className: "Ljava/time/ZoneId;", payload: id))

        case ("Lkotlin/time/Duration;", "box-impl"):
            return .object(DexNativeObject(className: "Lkotlin/time/Duration;", payload: NSNumber(value: args.first?.asLong ?? 0)))

        case ("Lkotlin/time/Duration;", "unbox-impl"),
             ("Lkotlin/time/Duration;", "getInWholeMilliseconds-impl"),
             ("Lkotlin/time/Duration;", "getInWholeNanoseconds-impl"):
            return .long(args.first?.asLong ?? 0)

        case ("Lkotlin/time/Duration;", "equals-impl0"):
            return .bool((args.first?.asLong ?? 0) == (args.count > 1 ? args[1].asLong : 0))

        case ("Lkotlin/time/Duration;", "compareTo-LRDsOJo"):
            let a = args.first?.asLong ?? 0
            let b = args.count > 1 ? args[1].asLong : 0
            return .int(a < b ? -1 : (a > b ? 1 : 0))

        case ("Lkotlin/time/Duration;", "minus-LRDsOJo"):
            let a = args.first?.asLong ?? 0
            let b = args.count > 1 ? args[1].asLong : 0
            return .long(a &- b)

        case ("Lkotlinx/coroutines/AwaitKt;", "awaitAll"):
            if let list = (args.first?.asObject as? DexNativeObject)?.payload as? [DexValue] {
                let vals: [DexValue] = list.map { elem in
                    if let def = (elem.asObject as? DexNativeObject)?.payload as? DexDeferredValue {
                        return def.value
                    }
                    return elem
                }
                return .object(DexNativeObject(className: "Ljava/util/ArrayList;", payload: vals))
            }
            return .object(DexNativeObject(className: "Ljava/util/ArrayList;", payload: [DexValue]()))

        case ("Lkotlinx/coroutines/BuildersKt;", "launch$default"),
             ("Lkotlinx/coroutines/BuildersKt;", "launch"):
            return .object(DexClassInstance(className: "Lkotlinx/coroutines/Job;"))

        case ("Lkotlinx/coroutines/BuildersKt;", "withContext"):
            if args.count >= 2, let block = args[1].asObject {
                let scope = DexClassInstance(className: "Lkotlinx/coroutines/CoroutineScope;")
                let cont = args.count > 2 ? args[2] : .object(DexClassInstance(className: "Lkotlin/coroutines/Continuation;"))
                return try interpreter.invoke(
                    target: block,
                    className: block.className,
                    methodName: "invoke",
                    descriptor: "(Ljava/lang/Object;Ljava/lang/Object;)Ljava/lang/Object;",
                    args: [.object(scope), cont]
                )
            }
            return .object(nil)

        case ("Leu/kanade/tachiyomi/network/interceptor/RateLimitInterceptorKt;", "rateLimit"):
            return args.first ?? .object(nil)

        case ("Lkotlinx/serialization/internal/GeneratedSerializer$DefaultImpls;", "typeParametersSerializers"):
            return .object(DexArrayObject(className: "[Lkotlinx/serialization/KSerializer;", count: 0))

        case ("Lkotlinx/serialization/internal/PluginExceptionsKt;", "throwMissingFieldException"):
            let seen = args.first?.asInt ?? 0
            let req = args.count > 1 ? args[1].asInt : 0
            throw ExtensionError.parseError("kotlinx.serialization missing field (seen=\(seen), required=\(req))")

        case ("Lcom/google/gson/JsonParser;", "parseString"):
            let raw = args.first?.asString ?? "{}"
            let obj = try JSONSerialization.jsonObject(with: Data(raw.utf8))
            return .object(DexNativeObject(className: "Lcom/google/gson/JsonElement;", payload: obj))

        case ("Ljava/net/URLEncoder;", "encode"):
            let value = args.first?.asString ?? ""
            let encoded = value.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? value
            return .string(encoded)

        case ("Ljava/net/URLDecoder;", "decode"):
            let value = args.first?.asString ?? ""
            return .string(value.removingPercentEncoding ?? value)

        case ("Landroid/util/Base64;", "encodeToString"):
            if let str = args.first?.asString {
                return .string(Data(str.utf8).base64EncodedString())
            }
            return .string("")

        case ("Landroid/util/Base64;", "decode"):
            let encoded = args.first?.asString ?? ""
            let decoded = Data(base64Encoded: encoded).map { String(data: $0, encoding: .utf8) ?? "" } ?? ""
            return .string(decoded)

        case ("Landroid/net/Uri;", "parse"):
            let raw = args.first?.asString ?? ""
            return .object(DexNativeObject(className: "Landroid/net/Uri;", payload: URL(string: raw) as Any))

        case ("Leu/kanade/tachiyomi/network/RequestsKt;", "GET"),
             ("Leu/kanade/tachiyomi/network/RequestsKt;", "GET$default"):
            let urlStr = args.first?.asString ?? ""
            let headers = (args.count > 1 ? (args[1].asObject as? DexNativeObject)?.payload as? [String: String] : nil) ?? [:]
            return .object(DexNativeObject(className: "Lokhttp3/Request;", payload: HttpRequestData(url: URL(string: urlStr) ?? URL(string: "about:blank")!, method: "GET", headers: headers)))

        case ("Leu/kanade/tachiyomi/network/RequestsKt;", "POST"),
             ("Leu/kanade/tachiyomi/network/RequestsKt;", "POST$default"):
            let urlStr = args.first?.asString ?? ""
            let headers = (args.count > 1 ? (args[1].asObject as? DexNativeObject)?.payload as? [String: String] : nil) ?? [:]
            return .object(DexNativeObject(className: "Lokhttp3/Request;", payload: HttpRequestData(url: URL(string: urlStr) ?? URL(string: "about:blank")!, method: "POST", headers: headers)))

        case ("Leu/kanade/tachiyomi/network/OkHttpExtensionsKt;", "await"),
             ("Leu/kanade/tachiyomi/network/OkHttpExtensionsKt;", "await$default"),
             ("Leu/kanade/tachiyomi/network/OkHttpExtensionsKt;", "awaitSuccess"),
             ("Leu/kanade/tachiyomi/network/OkHttpExtensionsKt;", "awaitSuccess$default"):
            if let callObj = args.first?.asObject as? DexNativeObject,
               let call = callObj.payload as? OkHttpCallData
            {
                call.isExecuted = true
                let resp = try call.transport.executeBlocking(request: call.request, sourceId: call.sourceId)
                return .object(DexNativeObject(className: "Lokhttp3/Response;", payload: resp))
            }
            return .object(nil)

        case ("Lrx/Observable;", "just"):
            return args.first ?? .object(nil)

        case ("Ljava/lang/Integer;", "valueOf"):
            return args.first ?? .int(0)

        case ("Ljava/lang/Long;", "valueOf"):
            return args.first ?? .long(0)

        case ("Ljava/lang/String;", "valueOf"):
            guard let first = args.first else { return .string("null") }
            if let s = first.asString { return .string(s) }
            if case .int(let v) = first { return .string(String(v)) }
            if case .long(let v) = first { return .string(String(v)) }
            return .string("")

        case ("Landroid/util/Log;", "d"), ("Landroid/util/Log;", "e"), ("Landroid/util/Log;", "i"), ("Landroid/util/Log;", "w"):
            return .int(0)

        default:
            return .void
        }
    }

    public func invokeVirtual(target: DexObject, methodName: String, descriptor: String, args: [DexValue], interpreter: DexInterpreter) throws -> DexValue {
        // String operations
        if let native = target as? DexNativeObject, let str = native.payload as? String, target.className == "Ljava/lang/String;" {
            return StringBridge.invoke(str, methodName: methodName, args: args)
        }

        // StringBuilder / StringBuffer
        if let native = target as? DexNativeObject,
           (target.className == "Ljava/lang/StringBuilder;" || target.className == "Ljava/lang/StringBuffer;"),
           var buffer = native.payload as? String
        {
            if methodName == "append", let arg = args.first {
                switch arg {
                case .int(let v): buffer.append(String(v))
                case .long(let v): buffer.append(String(v))
                case .float(let v): buffer.append(String(v))
                case .double(let v): buffer.append(String(v))
                case .object(let obj):
                    if let s = (obj as? DexNativeObject)?.payload as? String {
                        buffer.append(s)
                    } else if let n = (obj as? DexNativeObject)?.payload as? NSNumber {
                        buffer.append(n.stringValue)
                    }
                case .void:
                    break
                }
                native.payload = buffer
                return .object(native)
            }
            if methodName == "toString" {
                return .string(buffer)
            }
        }

        if methodName == "ordinal", let native = target as? DexNativeObject, let ord = native.payload as? Int32 {
            return .int(ord)
        }

        if methodName == "getClass" {
            return .object(DexNativeObject(className: "Ljava/lang/Class;", payload: target.className))
        }

        if target.className == "Ljava/lang/Class;",
           let native = target as? DexNativeObject,
           let fullName = native.payload as? String
        {
            if methodName == "getSimpleName" {
                let simple = fullName.split(separator: "/").last.map { String($0).replacingOccurrences(of: ";", with: "") } ?? fullName
                return .string(simple.split(separator: "$").last.map(String.init) ?? simple)
            }
            if methodName == "getName" {
                return .string(fullName.trimmingCharacters(in: CharacterSet(charactersIn: "L;")).replacingOccurrences(of: "/", with: "."))
            }
        }

        if target.className == "Leu/kanade/tachiyomi/source/model/SManga$Companion;", methodName == "create" {
            return .object(DexClassInstance(className: "Leu/kanade/tachiyomi/source/model/SMangaImpl;"))
        }

        if target.className == "Leu/kanade/tachiyomi/source/model/SChapter$Companion;", methodName == "create" {
            return .object(DexClassInstance(className: "Leu/kanade/tachiyomi/source/model/SChapterImpl;"))
        }

        // kotlinx.coroutines.Deferred backed by DexDeferredValue
        if let native = target as? DexNativeObject, let deferred = native.payload as? DexDeferredValue {
            if methodName == "await" {
                return deferred.value
            }
            if methodName == "isCompleted" || methodName == "isActive" {
                return .bool(true)
            }
        }

        // kotlin.Lazy backed by DexLazyValue
        if let native = target as? DexNativeObject, let lazy = native.payload as? DexLazyValue, methodName == "getValue" {
            if let cached = lazy.cached {
                return cached
            }
            let computed = try interpreter.invoke(
                target: lazy.factory,
                className: lazy.factory.className,
                methodName: "invoke",
                descriptor: "()Ljava/lang/Object;",
                args: []
            )
            lazy.cached = computed
            return computed
        }

        // java.lang.Number boxing helpers
        if let native = target as? DexNativeObject, let num = native.payload as? NSNumber {
            switch methodName {
            case "intValue": return .int(num.int32Value)
            case "longValue": return .long(num.int64Value)
            case "floatValue": return .float(num.floatValue)
            case "doubleValue": return .double(num.doubleValue)
            case "booleanValue": return .bool(num.boolValue)
            case "shortValue": return .int(Int32(num.int16Value))
            case "byteValue": return .int(Int32(num.int8Value))
            default: break
            }
        }

        // Iterator over [DexValue]
        if let native = target as? DexNativeObject, let iter = native.payload as? DexListIterator {
            switch methodName {
            case "hasNext":
                return .bool(iter.index < iter.items.count)
            case "next":
                guard iter.index < iter.items.count else { return .object(nil) }
                let item = iter.items[iter.index]
                iter.index += 1
                return item
            default:
                break
            }
        }

        // HashSet / Set of Strings
        if let native = target as? DexNativeObject, var set = native.payload as? [String], target.className == "Ljava/util/HashSet;" {
            switch methodName {
            case "add":
                if let s = args.first?.asString, !set.contains(s) {
                    set.append(s)
                    native.payload = set
                }
                return .bool(true)
            case "size":
                return .int(Int32(set.count))
            case "isEmpty":
                return .bool(set.isEmpty)
            case "contains":
                let s = args.first?.asString ?? ""
                return .bool(set.contains(s))
            case "iterator":
                let iter = DexListIterator(items: set.map { .string($0) })
                return .object(DexNativeObject(className: "Ljava/util/Iterator;", payload: iter))
            default:
                break
            }
        }

        // ArrayList / LinkedList
        if let native = target as? DexNativeObject, var list = native.payload as? [DexValue] {
            switch methodName {
            case "add":
                if let item = args.first { list.append(item) }
                native.payload = list
                return .bool(true)
            case "get":
                let idx = Int(args.first?.asInt ?? 0)
                return (idx >= 0 && idx < list.count) ? list[idx] : .object(nil)
            case "size":
                return .int(Int32(list.count))
            case "isEmpty":
                return .bool(list.isEmpty)
            case "contains":
                guard let targetVal = args.first else { return .bool(false) }
                let found = list.contains { item in
                    if let sa = item.asString, let sb = targetVal.asString { return sa == sb }
                    if case .object(let oa) = item, case .object(let ob) = targetVal { return oa === ob }
                    return false
                }
                return .bool(found)
            case "remove":
                guard let targetVal = args.first else { return .bool(false) }
                if let idx = list.firstIndex(where: { item in
                    if let sa = item.asString, let sb = targetVal.asString { return sa == sb }
                    if case .object(let oa) = item, case .object(let ob) = targetVal { return oa === ob }
                    return false
                }) {
                    list.remove(at: idx)
                    native.payload = list
                    return .bool(true)
                }
                return .bool(false)
            case "iterator":
                let iter = DexListIterator(items: list)
                return .object(DexNativeObject(className: "Ljava/util/Iterator;", payload: iter))
            default:
                break
            }
        }

        // HashMap / LinkedHashMap / ConcurrentHashMap
        if let native = target as? DexNativeObject, var map = native.payload as? [String: DexValue] {
            let mapKey: (DexValue?) -> String? = { value in
                guard let value else { return nil }
                switch value {
                case .int(let v): return "i:\(v)"
                case .long(let v): return "l:\(v)"
                case .float(let v): return "f:\(v)"
                case .double(let v): return "d:\(v)"
                case .object(let obj):
                    guard let obj else { return nil }
                    if let s = (obj as? DexNativeObject)?.payload as? String { return s }
                    if let n = (obj as? DexNativeObject)?.payload as? NSNumber { return "n:\(n.stringValue)" }
                    return "obj:\(ObjectIdentifier(obj).hashValue)"
                case .void:
                    return nil
                }
            }
            switch methodName {
            case "put":
                if args.count >= 2, let key = mapKey(args[0]) {
                    map[key] = args[1]
                    native.payload = map
                    return args[1]
                }
                return .object(nil)
            case "putIfAbsent":
                if args.count >= 2, let key = mapKey(args[0]) {
                    if let existing = map[key] { return existing }
                    map[key] = args[1]
                    native.payload = map
                }
                return .object(nil)
            case "remove":
                if let key = mapKey(args.first) {
                    let removed = map.removeValue(forKey: key)
                    native.payload = map
                    return removed ?? .object(nil)
                }
                return .object(nil)
            case "get":
                if let key = mapKey(args.first) { return map[key] ?? .object(nil) }
                return .object(nil)
            case "containsKey":
                if let key = mapKey(args.first) { return .bool(map[key] != nil) }
                return .bool(false)
            case "size":
                return .int(Int32(map.count))
            case "entrySet":
                let entries: [DexValue] = map.map { k, v in
                    let entry = DexClassInstance(className: "Ljava/util/Map$Entry;")
                    entry.fields["key"] = .string(k)
                    entry.fields["value"] = v
                    return .object(entry)
                }
                return .object(DexNativeObject(className: "Ljava/util/ArrayList;", payload: entries))
            default:
                break
            }
        }

        // kotlin.time.Instant$Companion / Instant
        if target.className == "Lkotlin/time/Instant$Companion;", methodName == "parseOrNull" {
            guard let raw = args.first?.asString, !raw.isEmpty else { return .object(nil) }
            let isoFrac = ISO8601DateFormatter()
            isoFrac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            let isoPlain = ISO8601DateFormatter()
            isoPlain.formatOptions = [.withInternetDateTime]
            if let date = isoFrac.date(from: raw) ?? isoPlain.date(from: raw) {
                return .object(DexNativeObject(className: "Lkotlin/time/Instant;", payload: Int64(date.timeIntervalSince1970 * 1000)))
            }
            return .object(nil)
        }
        if let native = target as? DexNativeObject,
           target.className == "Lkotlin/time/Instant;",
           let ms = native.payload as? Int64,
           methodName == "toEpochMilliseconds"
        {
            return .long(ms)
        }

        // kotlin.Pair and java.util.Map$Entry field getters
        if let inst = target as? DexClassInstance {
            if target.className == "Lkotlin/Pair;" {
                if methodName == "getFirst" { return inst.fields["first"] ?? .object(nil) }
                if methodName == "getSecond" { return inst.fields["second"] ?? .object(nil) }
            }
            if target.className == "Ljava/util/Map$Entry;" {
                if methodName == "getKey" { return inst.fields["key"] ?? .object(nil) }
                if methodName == "getValue" { return inst.fields["value"] ?? .object(nil) }
            }
        }

        // kotlinx.serialization descriptor / Decoder / CompositeDecoder
        if let serResult = try KotlinxSerializationBridge.invokeVirtual(target: target, methodName: methodName, args: args, interpreter: interpreter) {
            return serResult
        }

        // kotlinx.serialization.json.JsonObject / JsonPrimitive / JsonElement
        if let native = target as? DexNativeObject,
           target.className == "Lkotlinx/serialization/json/JsonObject;" || target.className == "Lkotlinx/serialization/json/JsonElement;",
           let dict = native.payload as? [String: Any],
           methodName == "get",
           let key = args.first?.asString
        {
            guard let raw = dict[key], !(raw is NSNull) else { return .object(nil) }
            if raw is [String: Any] {
                return .object(DexNativeObject(className: "Lkotlinx/serialization/json/JsonObject;", payload: raw))
            }
            if raw is [Any] {
                return .object(DexNativeObject(className: "Lkotlinx/serialization/json/JsonArray;", payload: raw))
            }
            return .object(DexNativeObject(className: "Lkotlinx/serialization/json/JsonPrimitive;", payload: raw))
        }

        if let native = target as? DexNativeObject,
           target.className == "Lkotlinx/serialization/json/JsonPrimitive;" || target.className == "Lkotlinx/serialization/json/JsonElement;",
           methodName == "getContent"
        {
            if let s = native.payload as? String { return .string(s) }
            if let n = native.payload as? NSNumber { return .string(n.stringValue) }
            return .string("")
        }

        // kotlinx.serialization.json.Json.parseToJsonElement
        if target.className.hasPrefix("Lkotlinx/serialization/json/Json"),
           methodName == "parseToJsonElement",
           let rawStr = args.first?.asString,
           let data = rawStr.data(using: .utf8),
           let parsed = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
        {
            if parsed is [String: Any] {
                return .object(DexNativeObject(className: "Lkotlinx/serialization/json/JsonObject;", payload: parsed))
            }
            if parsed is [Any] {
                return .object(DexNativeObject(className: "Lkotlinx/serialization/json/JsonArray;", payload: parsed))
            }
            return .object(DexNativeObject(className: "Lkotlinx/serialization/json/JsonPrimitive;", payload: parsed))
        }

        // kotlinx.serialization.json.JsonArray.iterator()
        if let native = target as? DexNativeObject,
           target.className == "Lkotlinx/serialization/json/JsonArray;",
           let arr = native.payload as? [Any],
           methodName == "iterator"
        {
            let wrapped: [DexValue] = arr.map { elem in
                if elem is [String: Any] {
                    return .object(DexNativeObject(className: "Lkotlinx/serialization/json/JsonObject;", payload: elem))
                }
                if elem is [Any] {
                    return .object(DexNativeObject(className: "Lkotlinx/serialization/json/JsonArray;", payload: elem))
                }
                return .object(DexNativeObject(className: "Lkotlinx/serialization/json/JsonPrimitive;", payload: elem))
            }
            return .object(DexNativeObject(className: "Ljava/util/Iterator;", payload: DexListIterator(items: wrapped)))
        }

        // kotlin.text.MatchResult.getGroupValues()
        if let native = target as? DexNativeObject,
           target.className == "Lkotlin/text/MatchResult;",
           let groups = native.payload as? [String],
           methodName == "getGroupValues"
        {
            return .object(DexNativeObject(className: "Ljava/util/ArrayList;", payload: groups.map { DexValue.string($0) }))
        }

        // kotlin.text.Regex
        if let native = target as? DexNativeObject,
           target.className == "Lkotlin/text/Regex;",
           let pattern = native.payload as? String
        {
            if methodName == "replaceFirst",
               args.count >= 2,
               let input = args[0].asString,
               let replacement = args[1].asString
            {
                if let regex = try? NSRegularExpression(pattern: pattern),
                   let match = regex.firstMatch(in: input, range: NSRange(input.startIndex..., in: input))
                {
                    return .string(regex.stringByReplacingMatches(in: input, range: match.range, withTemplate: replacement))
                }
                return .string(input)
            }
            if methodName == "replace",
               args.count >= 2,
               let input = args[0].asString,
               let replacement = args[1].asString
            {
                if let regex = try? NSRegularExpression(pattern: pattern) {
                    return .string(regex.stringByReplacingMatches(in: input, range: NSRange(input.startIndex..., in: input), withTemplate: replacement))
                }
                return .string(input)
            }
            if methodName == "containsMatchIn", let input = args.first?.asString {
                guard let regex = try? NSRegularExpression(pattern: pattern) else { return .bool(false) }
                return .bool(regex.firstMatch(in: input, range: NSRange(input.startIndex..., in: input)) != nil)
            }
            if (methodName == "find" || methodName == "find$default"), let input = args.first?.asString {
                guard let regex = try? NSRegularExpression(pattern: pattern),
                      let match = regex.firstMatch(in: input, range: NSRange(input.startIndex..., in: input))
                else { return .object(nil) }
                let nsInput = input as NSString
                let groups = (0..<match.numberOfRanges).map { idx -> String in
                    let r = match.range(at: idx)
                    return r.location != NSNotFound ? nsInput.substring(with: r) : ""
                }
                return .object(DexNativeObject(className: "Lkotlin/text/MatchResult;", payload: groups))
            }
        }

        // JSONObject / JSONArray / Gson
        if let jsonResult = try JsonBridge.invokeVirtual(target: target, methodName: methodName, args: args) {
            return jsonResult
        }

        // Jsoup
        if let jsoupResult = try JsoupBridge.invokeVirtual(target: target, methodName: methodName, args: args) {
            return jsoupResult
        }

        // OkHttp
        if let okhttpResult = try OkHttpBridge.invokeVirtual(
            target: target,
            methodName: methodName,
            args: args,
            transport: transport,
            sourceId: currentSourceId,
            interpreter: interpreter
        ) {
            return okhttpResult
        }

        // SharedPreferences backed by namespaced UserDefaults
        if target.className == "Landroid/content/SharedPreferences;" {
            let suite = UserDefaults.standard
            let prefix = "bokrd.ext.\(currentSourceId)."
            switch methodName {
            case "getString":
                let key = args.first?.asString ?? ""
                let fallback = args.count > 1 ? args[1].asString : nil
                return .string(suite.string(forKey: prefix + key) ?? fallback)
            case "getBoolean":
                let key = args.first?.asString ?? ""
                let fallback = args.count > 1 ? args[1].asBool : false
                return .bool(suite.object(forKey: prefix + key) as? Bool ?? fallback)
            case "getStringSet":
                let key = args.first?.asString ?? ""
                if let saved = suite.stringArray(forKey: prefix + key) {
                    return .object(DexNativeObject(className: "Ljava/util/HashSet;", payload: saved))
                }
                return args.count > 1 ? args[1] : .object(DexNativeObject(className: "Ljava/util/HashSet;", payload: [String]()))
            default:
                break
            }
        }

        // kotlinx.coroutines.CancellableContinuationImpl / kotlin.coroutines.Continuation
        if (target.className == "Lkotlinx/coroutines/CancellableContinuationImpl;" || target.className == "Lkotlin/coroutines/Continuation;"),
           let cont = target as? DexClassInstance
        {
            switch methodName {
            case "initCancellability", "invokeOnCancellation":
                return .void
            case "resumeWith", "resume":
                if let val = args.first { cont.fields["result"] = val }
                return .void
            case "getResult":
                return cont.fields["result"] ?? .object(nil)
            case "isActive":
                return .bool(true)
            case "isCancelled":
                return .bool(false)
            default:
                return .void
            }
        }

        // java.net.URI
        if let native = target as? DexNativeObject,
           target.className == "Ljava/net/URI;",
           let raw = native.payload as? String
        {
            let comps = URLComponents(string: raw)
            switch methodName {
            case "getPath": return .string(comps?.path ?? "")
            case "getQuery": return .string(comps?.query)
            case "getFragment": return .string(comps?.fragment)
            case "getHost": return .string(comps?.host)
            case "getScheme": return .string(comps?.scheme)
            case "toString": return .string(raw)
            default: break
            }
        }

        // java.time.Instant
        if let native = target as? DexNativeObject,
           target.className == "Ljava/time/Instant;",
           methodName == "toEpochMilli"
        {
            if let date = native.payload as? Date {
                return .long(Int64(date.timeIntervalSince1970 * 1000))
            }
            if let ms = native.payload as? Int64 {
                return .long(ms)
            }
            return .long(0)
        }

        // kotlinx.serialization.json.Json.decodeFromString / decodeFromJsonElement / getSerializersModule
        if target.className.hasPrefix("Lkotlinx/serialization/json/Json") {
            if methodName == "getSerializersModule" {
                return .object(DexNativeObject(className: "Lkotlinx/serialization/modules/SerializersModule;", payload: "module"))
            }
            if methodName == "decodeFromString", args.count >= 2,
               let strategy = args[0].asObject,
               let jsonStr = args[1].asString,
               let data = jsonStr.data(using: .utf8)
            {
                return try KotlinxSerializationBridge.decodeFromJSONData(data, strategy: strategy, interpreter: interpreter)
            }
            if methodName == "decodeFromJsonElement", args.count >= 2,
               let strategy = args[0].asObject,
               let elemObj = args[1].asObject as? DexNativeObject
            {
                return try KotlinxSerializationBridge.decodeValue(raw: elemObj.payload, strategy: strategy, interpreter: interpreter)
            }
        }

        // kotlinx.serialization.json.JsonPrimitive.isString
        if let native = target as? DexNativeObject,
           target.className == "Lkotlinx/serialization/json/JsonPrimitive;",
           methodName == "isString"
        {
            return .bool(native.payload is String)
        }

        // kotlinx.serialization.json.JsonBuilder
        if target.className == "Lkotlinx/serialization/json/JsonBuilder;" {
            return .void
        }

        // kotlin.text.Regex.matches
        if let native = target as? DexNativeObject,
           target.className == "Lkotlin/text/Regex;",
           let pattern = native.payload as? String,
           methodName == "matches",
           let input = args.first?.asString
        {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { return .bool(false) }
            let range = NSRange(input.startIndex..., in: input)
            if let match = regex.firstMatch(in: input, range: range) {
                return .bool(match.range.location == 0 && match.range.length == range.length)
            }
            return .bool(false)
        }

        // Generic SManga/SChapter/Page getter/setter fallback on DexClassInstance
        if let inst = target as? DexClassInstance {
            if target.className == "Leu/kanade/tachiyomi/source/model/FilterList;" {
                if methodName == "iterator" {
                    let iter = DexListIterator(items: [])
                    return .object(DexNativeObject(className: "Ljava/util/Iterator;", payload: iter))
                }
                if methodName == "isEmpty" { return .bool(true) }
                if methodName == "size" { return .int(0) }
                if methodName == "getList" {
                    return .object(DexNativeObject(className: "Ljava/util/ArrayList;", payload: [DexValue]()))
                }
            }
            if methodName == "getNetwork" {
                if let existing = inst.fields["network"], existing.asObject != nil {
                    return existing
                }
                let helper = DexClassInstance(className: "Leu/kanade/tachiyomi/network/NetworkHelper;")
                inst.fields["network"] = .object(helper)
                return .object(helper)
            }
            if methodName == "getUpdate_strategy" {
                if let existing = inst.fields["update_strategy"], existing.asObject != nil {
                    return existing
                }
                let strategy = DexNativeObject(className: "Leu/kanade/tachiyomi/source/model/UpdateStrategy;", payload: Int32(0))
                inst.fields["update_strategy"] = .object(strategy)
                return .object(strategy)
            }
            if methodName == "getClient" {
                if let existing = inst.fields["client"] {
                    return existing
                }
                let client = DexNativeObject(className: "Lokhttp3/OkHttpClient;", payload: OkHttpClientState.defaultNetworkClient())
                inst.fields["client"] = .object(client)
                return .object(client)
            }
            if methodName.hasPrefix("set"), args.count >= 1 {
                let rawKey = String(methodName.dropFirst(3))
                let key = rawKey.prefix(1).lowercased() + rawKey.dropFirst()
                inst.fields[key] = args[0]
                return .void
            }
            if methodName.hasPrefix("get") {
                let rawKey = String(methodName.dropFirst(3))
                let key = rawKey.prefix(1).lowercased() + rawKey.dropFirst()
                return inst.fields[key] ?? .object(nil)
            }
        }

        return .void
    }
}

enum StringBridge {
    static func invoke(_ str: String, methodName: String, args: [DexValue]) -> DexValue {
        switch methodName {
        case "length": return .int(Int32(str.count))
        case "isEmpty": return .bool(str.isEmpty)
        case "trim": return .string(str.trimmingCharacters(in: .whitespacesAndNewlines))
        case "toLowerCase": return .string(str.lowercased())
        case "toUpperCase": return .string(str.uppercased())
        case "contains": return .bool(str.contains(args.first?.asString ?? ""))
        case "startsWith": return .bool(str.hasPrefix(args.first?.asString ?? ""))
        case "endsWith": return .bool(str.hasSuffix(args.first?.asString ?? ""))
        case "equals": return .bool(str == (args.first?.asString ?? ""))
        case "equalsIgnoreCase": return .bool(str.caseInsensitiveCompare(args.first?.asString ?? "") == .orderedSame)
        case "replace":
            let a = args.first?.asString ?? ""
            let b = args.count > 1 ? (args[1].asString ?? "") : ""
            return .string(str.replacingOccurrences(of: a, with: b))
        case "concat":
            return .string(str + (args.first?.asString ?? ""))
        case "substring":
            let start = max(0, Int(args.first?.asInt ?? 0))
            let end = args.count > 1 ? min(str.count, Int(args[1].asInt)) : str.count
            guard start <= end, start <= str.count else { return .string("") }
            let sIdx = str.index(str.startIndex, offsetBy: start)
            let eIdx = str.index(str.startIndex, offsetBy: end)
            return .string(String(str[sIdx..<eIdx]))
        case "toString": return .string(str)
        default: return .string(str)
        }
    }
}

final class DexListIterator: @unchecked Sendable {
    let items: [DexValue]
    var index: Int = 0

    init(items: [DexValue]) {
        self.items = items
    }
}

final class DexLazyValue: @unchecked Sendable {
    let factory: DexObject
    var cached: DexValue?

    init(factory: DexObject) {
        self.factory = factory
    }
}

final class DexDeferredValue: @unchecked Sendable {
    let value: DexValue

    init(value: DexValue) {
        self.value = value
    }
}
