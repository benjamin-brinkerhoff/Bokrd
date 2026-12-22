import Foundation
import BokrdExtensionAPI

public struct HttpRequestData: Sendable {
    public var url: URL
    public var method: String
    public var headers: [String: String]
    public var body: Data?

    public init(url: URL, method: String = "GET", headers: [String: String] = [:], body: Data? = nil) {
        self.url = url
        self.method = method
        self.headers = headers
        self.body = body
    }
}

public struct HttpResponseData: Sendable {
    public var url: URL
    public var statusCode: Int
    public var headers: [String: String]
    public var body: Data

    public init(url: URL, statusCode: Int, headers: [String: String] = [:], body: Data = Data()) {
        self.url = url
        self.statusCode = statusCode
        self.headers = headers
        self.body = body
    }

    public var bodyString: String {
        String(data: body, encoding: .utf8) ?? ""
    }

    public var isSuccessful: Bool {
        (200...299).contains(statusCode)
    }

    public var isCloudflareChallenge: Bool {
        guard statusCode == 403 || statusCode == 503 else { return false }
        let loweredHeaders = Dictionary(
            headers.map { ($0.key.lowercased(), $0.value.lowercased()) },
            uniquingKeysWith: { _, latest in latest }
        )
        if loweredHeaders["cf-mitigated"] == "challenge" {
            return true
        }
        let text = bodyString.lowercased()
        return text.contains("just a moment...") || text.contains("cf-browser-verification") || text.contains("challenges.cloudflare.com")
    }
}

public protocol HttpTransport: Sendable {
    func execute(request: HttpRequestData, sourceId: Int64) async throws -> HttpResponseData
}

public final class URLSessionHttpTransport: HttpTransport, @unchecked Sendable {
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func execute(request: HttpRequestData, sourceId: Int64) async throws -> HttpResponseData {
        var urlRequest = URLRequest(url: request.url)
        urlRequest.httpMethod = request.method
        urlRequest.httpBody = request.body
        for (key, value) in request.headers {
            urlRequest.setValue(value, forHTTPHeaderField: key)
        }
        if urlRequest.value(forHTTPHeaderField: "User-Agent") == nil {
            urlRequest.setValue(
                "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1",
                forHTTPHeaderField: "User-Agent"
            )
        }

        let (data, rawResponse) = try await session.data(for: urlRequest)
        guard let http = rawResponse as? HTTPURLResponse else {
            throw ExtensionError.networkError(nil, "Non-HTTP response for \(request.url.absoluteString)")
        }
        var headerMap: [String: String] = [:]
        for (key, value) in http.allHeaderFields {
            headerMap[String(describing: key)] = String(describing: value)
        }

        let response = HttpResponseData(
            url: http.url ?? request.url,
            statusCode: http.statusCode,
            headers: headerMap,
            body: data
        )

        if response.isCloudflareChallenge {
            throw ExtensionError.cloudflareRequired(url: response.url, sourceId: sourceId)
        }
        return response
    }
}
