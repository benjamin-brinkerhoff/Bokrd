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

public final class OkHttpClientState: @unchecked Sendable {
    public var interceptors: [DexObject] = []

    public init() {}
}

public enum OkHttpBridge {
    public static func executeWithInterceptors(
        initial: HttpRequestData,
        interceptors: [(HttpRequestData) -> HttpRequestData]
    ) -> HttpRequestData {
        interceptors.reduce(initial) { current, interceptor in
            interceptor(current)
        }
    }

    public static func invokeVirtual(target: DexObject, methodName: String, args: [DexValue]) -> DexValue? {
        guard let native = target as? DexNativeObject else { return nil }

        if let builder = native.payload as? OkHttpRequestBuilder {
            switch methodName {
            case "url":
                builder.urlString = args.first?.asString ?? ""
                return .object(native)
            case "header", "addHeader":
                if args.count >= 2, let k = args[0].asString, let v = args[1].asString {
                    builder.headers[k] = v
                }
                return .object(native)
            case "headers":
                if let map = (args.first?.asObject as? DexNativeObject)?.payload as? [String: String] {
                    for (k, v) in map { builder.headers[k] = v }
                }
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
                return .string(req.url.absoluteString)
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

        if let resp = native.payload as? HttpResponseData {
            switch methodName {
            case "code": return .int(Int32(resp.statusCode))
            case "isSuccessful": return .bool(resp.isSuccessful)
            case "body":
                return .object(DexNativeObject(className: "Lokhttp3/ResponseBody;", payload: resp))
            case "header":
                let key = args.first?.asString ?? ""
                return .string(resp.headers[key])
            default:
                return nil
            }
        }

        if target.className == "Lokhttp3/ResponseBody;", let resp = native.payload as? HttpResponseData {
            if methodName == "string" {
                return .string(resp.bodyString)
            }
        }

        if let client = native.payload as? OkHttpClientState {
            switch methodName {
            case "addInterceptor":
                if let obj = args.first?.asObject { client.interceptors.append(obj) }
                return .object(native)
            case "build":
                return .object(native)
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
