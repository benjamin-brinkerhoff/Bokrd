import Foundation
import BokrdDexVM

public final class OkHttpRequestBuilder: @unchecked Sendable {
    public var urlString: String = ""
    public var method: String = "GET"
    public var headers: [String: String] = [:]
    public var body: Data?

    public func build() -> HttpRequestData {
        HttpRequestData(
            url: URL(string: urlString) ?? URL(string: "about:blank")!,
            method: method,
            headers: headers,
            body: body
        )
    }
}

public final class OkHttpUrlBuilder: @unchecked Sendable {
    public var components: URLComponents

    public init(urlString: String) {
        self.components = URLComponents(string: urlString) ?? URLComponents()
    }

    public func addPathSegment(_ segment: String) {
        var path = components.path
        if path.isEmpty || !path.hasSuffix("/") { path.append("/") }
        path.append(segment.trimmingCharacters(in: CharacterSet(charactersIn: "/")))
        components.path = path
    }

    public func addPathSegments(_ segments: String) {
        for seg in segments.split(separator: "/") where !seg.isEmpty {
            addPathSegment(String(seg))
        }
    }

    public func addQueryParameter(name: String, value: String?) {
        guard let value else { return }
        var items = components.queryItems ?? []
        items.append(URLQueryItem(name: name, value: value))
        components.queryItems = items
    }

    public func setQueryParameter(name: String, value: String?) {
        var items = (components.queryItems ?? []).filter { $0.name != name }
        items.append(URLQueryItem(name: name, value: value))
        components.queryItems = items
    }

    public func buildString() -> String {
        components.url?.absoluteString ?? components.string ?? ""
    }
}

public final class OkHttpClientState: @unchecked Sendable {
    public var interceptors: [DexObject] = []

    public init(interceptors: [DexObject] = []) {
        self.interceptors = interceptors
    }

    public static func defaultNetworkClient() -> OkHttpClientState {
        OkHttpClientState(interceptors: [
            DexClassInstance(className: "Leu/kanade/tachiyomi/network/interceptor/UncaughtExceptionInterceptor;"),
            DexClassInstance(className: "Leu/kanade/tachiyomi/network/interceptor/UserAgentInterceptor;"),
            DexClassInstance(className: "Leu/kanade/tachiyomi/network/interceptor/CloudflareInterceptor;")
        ])
    }
}

public final class OkHttpCallData: @unchecked Sendable {
    public let request: HttpRequestData
    public let transport: HttpTransport
    public let sourceId: Int64
    public var isExecuted: Bool = false
    public var isCanceled: Bool = false

    public init(request: HttpRequestData, transport: HttpTransport, sourceId: Int64) {
        self.request = request
        self.transport = transport
        self.sourceId = sourceId
    }
}

public enum OkHttpBridge {
    private static let summaryLock = NSLock()
    private static var _lastExchangeSummary: String = ""
    public static var lastExchangeSummary: String {
        summaryLock.withLock { _lastExchangeSummary }
    }
    public static func recordExchange(url: URL, status: Int, bytes: Int) {
        summaryLock.withLock {
            _lastExchangeSummary = "\(url.absoluteString) -> HTTP \(status) (\(bytes)B)"
        }
    }

    public static func executeWithInterceptors(
        initial: HttpRequestData,
        interceptors: [(HttpRequestData) -> HttpRequestData]
    ) -> HttpRequestData {
        interceptors.reduce(initial) { current, interceptor in
            interceptor(current)
        }
    }

    public static func invokeVirtual(
        target: DexObject,
        methodName: String,
        args: [DexValue],
        transport: HttpTransport? = nil,
        sourceId: Int64 = 0,
        interpreter: DexInterpreter? = nil
    ) throws -> DexValue? {
        guard let native = target as? DexNativeObject else {
            // Even if an OkHttpClient was constructed as a generic DexClassInstance, handle newCall/newBuilder.
            if target.className == "Lokhttp3/OkHttpClient;" {
                if methodName == "newCall",
                   let reqObj = args.first?.asObject as? DexNativeObject,
                   let req = reqObj.payload as? HttpRequestData,
                   let transport
                {
                    let call = OkHttpCallData(request: req, transport: transport, sourceId: sourceId)
                    return .object(DexNativeObject(className: "Lokhttp3/Call;", payload: call))
                }
                if methodName == "newBuilder" {
                    return .object(DexNativeObject(className: "Lokhttp3/OkHttpClient$Builder;", payload: OkHttpClientState()))
                }
            }
            return nil
        }

        if target.className == "Lokhttp3/HttpUrl$Companion;" {
            switch methodName {
            case "get", "parse":
                if let urlStr = args.first?.asString, !urlStr.isEmpty {
                    return .object(DexNativeObject(className: "Lokhttp3/HttpUrl;", payload: urlStr))
                }
                return .object(nil)
            case "defaultPort":
                let scheme = args.first?.asString?.lowercased() ?? "https"
                return .int(scheme == "https" ? 443 : (scheme == "http" ? 80 : -1))
            default:
                return nil
            }
        }

        if target.className == "Lokhttp3/HttpUrl;", let urlStr = native.payload as? String {
            let comps = URLComponents(string: urlStr)
            switch methodName {
            case "newBuilder":
                return .object(DexNativeObject(className: "Lokhttp3/HttpUrl$Builder;", payload: OkHttpUrlBuilder(urlString: urlStr)))
            case "toString":
                return .string(urlStr)
            case "encodedPath":
                return .string(comps?.path ?? "/")
            case "pathSegments":
                let segs = (comps?.path ?? "/").split(separator: "/").map { DexValue.string(String($0)) }
                return .object(DexNativeObject(className: "Ljava/util/ArrayList;", payload: segs))
            case "host":
                return .string(comps?.host ?? "")
            case "topPrivateDomain":
                let host = comps?.host ?? ""
                let parts = host.split(separator: ".")
                if parts.count >= 2 {
                    return .string(parts.suffix(2).joined(separator: "."))
                }
                return .string(host.isEmpty ? nil : host)
            case "scheme":
                return .string(comps?.scheme ?? "https")
            case "isHttps":
                return .bool((comps?.scheme ?? "").lowercased() == "https")
            case "port":
                if let p = comps?.port { return .int(Int32(p)) }
                return .int((comps?.scheme ?? "https").lowercased() == "https" ? 443 : 80)
            case "query":
                return .string(comps?.query)
            case "encodedQuery":
                return .string(comps?.percentEncodedQuery)
            case "fragment":
                return .string(comps?.fragment)
            case "resolve":
                let rel = args.first?.asString ?? ""
                if let base = URL(string: urlStr), let resolved = URL(string: rel, relativeTo: base)?.absoluteURL {
                    return .object(DexNativeObject(className: "Lokhttp3/HttpUrl;", payload: resolved.absoluteString))
                }
                return .object(nil)
            case "queryParameter":
                let key = args.first?.asString ?? ""
                return .string(comps?.queryItems?.first(where: { $0.name == key })?.value)
            default:
                return nil
            }
        }

        if let urlBuilder = native.payload as? OkHttpUrlBuilder {
            switch methodName {
            case "addPathSegment", "addEncodedPathSegment":
                if let seg = args.first?.asString { urlBuilder.addPathSegment(seg) }
                return .object(native)
            case "addPathSegments", "addEncodedPathSegments":
                if let segs = args.first?.asString { urlBuilder.addPathSegments(segs) }
                return .object(native)
            case "addQueryParameter", "addEncodedQueryParameter":
                if args.count >= 1, let name = args[0].asString {
                    urlBuilder.addQueryParameter(name: name, value: args.count > 1 ? args[1].asString : nil)
                }
                return .object(native)
            case "setQueryParameter", "setEncodedQueryParameter":
                if args.count >= 1, let name = args[0].asString {
                    urlBuilder.setQueryParameter(name: name, value: args.count > 1 ? args[1].asString : nil)
                }
                return .object(native)
            case "removeAllQueryParameters":
                if let name = args.first?.asString {
                    urlBuilder.components.queryItems = urlBuilder.components.queryItems?.filter { $0.name != name }
                }
                return .object(native)
            case "build":
                return .object(DexNativeObject(className: "Lokhttp3/HttpUrl;", payload: urlBuilder.buildString()))
            case "toString":
                return .string(urlBuilder.buildString())
            default:
                return .object(native)
            }
        }

        if target.className == "Lokhttp3/CacheControl$Builder;" {
            switch methodName {
            case "build":
                return .object(DexNativeObject(className: "Lokhttp3/CacheControl;", payload: "cache"))
            default:
                return .object(native)
            }
        }

        if target.className == "Lokhttp3/CacheControl;" {
            switch methodName {
            case "maxAgeSeconds": return .int(-1)
            case "toString": return .string("")
            default: return .object(native)
            }
        }

        if let headers = native.payload as? [String: String], target.className == "Lokhttp3/Headers;" {
            switch methodName {
            case "get":
                let k = args.first?.asString ?? ""
                return .string(headers[k] ?? headers.first { $0.key.caseInsensitiveCompare(k) == .orderedSame }?.value)
            case "size":
                return .int(Int32(headers.count))
            case "newBuilder":
                return .object(DexNativeObject(className: "Lokhttp3/Headers$Builder;", payload: headers))
            case "iterator":
                let pairs: [DexValue] = headers.map { k, v in
                    let p = DexClassInstance(className: "Lkotlin/Pair;")
                    p.fields["first"] = .string(k)
                    p.fields["second"] = .string(v)
                    return .object(p)
                }
                return .object(DexNativeObject(className: "Ljava/util/Iterator;", payload: DexListIterator(items: pairs)))
            default:
                return nil
            }
        }

        if target.className == "Lokhttp3/Response$Builder;", let resp = native.payload as? HttpResponseData {
            switch methodName {
            case "header", "addHeader", "removeHeader", "request", "code", "message", "body":
                return .object(native)
            case "build":
                return .object(DexNativeObject(className: "Lokhttp3/Response;", payload: resp))
            default:
                return .object(native)
            }
        }

        if let builder = native.payload as? OkHttpRequestBuilder {
            switch methodName {
            case "url":
                if let s = args.first?.asString {
                    builder.urlString = s
                } else if let urlObj = args.first?.asObject as? DexNativeObject,
                          let s = urlObj.payload as? String
                {
                    builder.urlString = s
                }
                return .object(native)
            case "header", "addHeader":
                if args.count >= 2, let k = args[0].asString, let v = args[1].asString {
                    builder.headers[k] = v
                }
                return .object(native)
            case "removeHeader":
                if let k = args.first?.asString {
                    builder.headers.removeValue(forKey: k)
                }
                return .object(native)
            case "headers":
                if let map = (args.first?.asObject as? DexNativeObject)?.payload as? [String: String] {
                    for (k, v) in map { builder.headers[k] = v }
                }
                return .object(native)
            case "cacheControl", "tag":
                return .object(native)
            case "get":
                builder.method = "GET"
                builder.body = nil
                return .object(native)
            case "post":
                builder.method = "POST"
                return .object(native)
            case "put":
                builder.method = "PUT"
                return .object(native)
            case "delete":
                builder.method = "DELETE"
                return .object(native)
            case "method":
                if let m = args.first?.asString { builder.method = m }
                return .object(native)
            case "build":
                return .object(DexNativeObject(className: "Lokhttp3/Request;", payload: builder.build()))
            default:
                return nil
            }
        }

        if let req = native.payload as? HttpRequestData {
            switch methodName {
            case "url":
                return .object(DexNativeObject(className: "Lokhttp3/HttpUrl;", payload: req.url.absoluteString))
            case "method":
                return .string(req.method)
            case "header":
                let key = args.first?.asString ?? ""
                return .string(req.headers[key])
            case "headers":
                return .object(DexNativeObject(className: "Lokhttp3/Headers;", payload: req.headers))
            case "cacheControl":
                return .object(DexNativeObject(className: "Lokhttp3/CacheControl;", payload: "cache"))
            case "newBuilder":
                let b = OkHttpRequestBuilder()
                b.urlString = req.url.absoluteString
                b.method = req.method
                b.headers = req.headers
                b.body = req.body
                return .object(DexNativeObject(className: "Lokhttp3/Request$Builder;", payload: b))
            default:
                return nil
            }
        }

        if let call = native.payload as? OkHttpCallData {
            switch methodName {
            case "request":
                return .object(DexNativeObject(className: "Lokhttp3/Request;", payload: call.request))
            case "cancel":
                call.isCanceled = true
                return .void
            case "isExecuted":
                return .bool(call.isExecuted)
            case "isCanceled":
                return .bool(call.isCanceled)
            case "execute":
                call.isExecuted = true
                let resp = try call.transport.executeBlocking(request: call.request, sourceId: call.sourceId)
                recordExchange(url: call.request.url, status: resp.statusCode, bytes: resp.body.count)
                return .object(DexNativeObject(className: "Lokhttp3/Response;", payload: resp))
            case "enqueue":
                call.isExecuted = true
                guard let callback = args.first?.asObject, let interpreter else {
                    return .void
                }
                do {
                    let resp = try call.transport.executeBlocking(request: call.request, sourceId: call.sourceId)
                    recordExchange(url: call.request.url, status: resp.statusCode, bytes: resp.body.count)
                    let respObj = DexNativeObject(className: "Lokhttp3/Response;", payload: resp)
                    _ = try interpreter.invoke(
                        target: callback,
                        className: callback.className,
                        methodName: "onResponse",
                        descriptor: "(Lokhttp3/Call;Lokhttp3/Response;)V",
                        args: [.object(native), .object(respObj)]
                    )
                } catch {
                    let errObj = DexNativeObject(className: "Ljava/io/IOException;", payload: error.localizedDescription)
                    _ = try? interpreter.invoke(
                        target: callback,
                        className: callback.className,
                        methodName: "onFailure",
                        descriptor: "(Lokhttp3/Call;Ljava/io/IOException;)V",
                        args: [.object(native), .object(errObj)]
                    )
                }
                return .void
            default:
                return nil
            }
        }

        if let resp = native.payload as? HttpResponseData, target.className == "Lokhttp3/Response;" {
            switch methodName {
            case "code": return .int(Int32(resp.statusCode))
            case "isSuccessful": return .bool(resp.isSuccessful)
            case "isRedirect": return .bool([301, 302, 303, 307, 308].contains(resp.statusCode))
            case "body":
                return .object(DexNativeObject(className: "Lokhttp3/ResponseBody;", payload: resp))
            case "header", "header$default":
                let key = args.first?.asString ?? ""
                let fallback = args.count > 1 ? args[1].asString : nil
                return .string(resp.headers[key] ?? resp.headers.first { $0.key.caseInsensitiveCompare(key) == .orderedSame }?.value ?? fallback)
            case "request":
                return .object(DexNativeObject(className: "Lokhttp3/Request;", payload: HttpRequestData(url: resp.url)))
            case "newBuilder":
                return .object(DexNativeObject(className: "Lokhttp3/Response$Builder;", payload: resp))
            case "close":
                return .void
            default:
                return nil
            }
        }

        if target.className == "Lokhttp3/ResponseBody;", let resp = native.payload as? HttpResponseData {
            switch methodName {
            case "string":
                return .string(resp.bodyString)
            case "source":
                return .object(DexNativeObject(className: "Lokio/BufferedSource;", payload: resp))
            case "byteStream":
                return .object(DexNativeObject(className: "Ljava/io/InputStream;", payload: resp.body))
            case "close":
                return .void
            default:
                return nil
            }
        }

        if let client = native.payload as? OkHttpClientState {
            switch methodName {
            case "addInterceptor", "addNetworkInterceptor",
                 "connectTimeout", "readTimeout", "writeTimeout", "callTimeout",
                 "followRedirects", "followSslRedirects", "cookieJar", "dns",
                 "cache", "retryOnConnectionFailure", "protocols":
                if methodName == "addInterceptor", let obj = args.first?.asObject {
                    client.interceptors.append(obj)
                }
                return .object(native)
            case "interceptors":
                let list: [DexValue] = client.interceptors.map { .object($0) }
                return .object(DexNativeObject(className: "Ljava/util/ArrayList;", payload: list))
            case "networkInterceptors":
                return .object(DexNativeObject(className: "Ljava/util/ArrayList;", payload: [DexValue]()))
            case "newBuilder":
                let copy = OkHttpClientState()
                copy.interceptors = client.interceptors
                return .object(DexNativeObject(className: "Lokhttp3/OkHttpClient$Builder;", payload: copy))
            case "build":
                return .object(DexNativeObject(className: "Lokhttp3/OkHttpClient;", payload: client))
            case "newCall":
                guard let reqObj = args.first?.asObject as? DexNativeObject,
                      let req = reqObj.payload as? HttpRequestData,
                      let transport
                else { return nil }
                let call = OkHttpCallData(request: req, transport: transport, sourceId: sourceId)
                return .object(DexNativeObject(className: "Lokhttp3/Call;", payload: call))
            default:
                return nil
            }
        }

        if var headers = native.payload as? [String: String], target.className == "Lokhttp3/Headers$Builder;" {
            switch methodName {
            case "add", "set":
                if args.count >= 2, let k = args[0].asString, let v = args[1].asString {
                    headers[k] = v
                    native.payload = headers
                }
                return .object(native)
            case "build":
                return .object(DexNativeObject(className: "Lokhttp3/Headers;", payload: headers))
            default:
                return nil
            }
        }

        return nil
    }
}
