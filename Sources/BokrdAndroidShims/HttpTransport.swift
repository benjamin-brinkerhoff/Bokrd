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

private final class HttpBlockingResultBox: @unchecked Sendable {
    var result: Result<HttpResponseData, Error>?
}

public extension HttpTransport {
    func executeBlocking(request: HttpRequestData, sourceId: Int64) throws -> HttpResponseData {
        if let urlTransport = self as? URLSessionHttpTransport {
            return try urlTransport.executeDataTaskBlocking(request: request, sourceId: sourceId)
        }
        let box = HttpBlockingResultBox()
        let semaphore = DispatchSemaphore(value: 0)
        Task.detached {
            do {
                let response = try await self.execute(request: request, sourceId: sourceId)
                box.result = .success(response)
            } catch {
                box.result = .failure(error)
            }
            semaphore.signal()
        }
        semaphore.wait()
        switch box.result {
        case .success(let response):
            return response
        case .failure(let error):
            throw error
        case .none:
            throw ExtensionError.networkError(nil, "Blocking HTTP request terminated without a result")
        }
    }
}

public final class URLSessionHttpTransport: HttpTransport, @unchecked Sendable {
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    private func makeURLRequest(from request: HttpRequestData) -> URLRequest {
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
        return urlRequest
    }

    private func buildResponse(data: Data, rawResponse: URLResponse, request: HttpRequestData, sourceId: Int64) throws -> HttpResponseData {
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

    public func execute(request: HttpRequestData, sourceId: Int64) async throws -> HttpResponseData {
        let urlRequest = makeURLRequest(from: request)
        let (data, rawResponse) = try await session.data(for: urlRequest)
        return try buildResponse(data: data, rawResponse: rawResponse, request: request, sourceId: sourceId)
    }

    func executeDataTaskBlocking(request: HttpRequestData, sourceId: Int64) throws -> HttpResponseData {
        let urlRequest = makeURLRequest(from: request)
        final class ResultBox: @unchecked Sendable {
            var data: Data?
            var response: URLResponse?
            var error: Error?
        }
        let box = ResultBox()
        let semaphore = DispatchSemaphore(value: 0)
        let task = session.dataTask(with: urlRequest) { data, response, error in
            box.data = data
            box.response = response
            box.error = error
            semaphore.signal()
        }
        task.resume()
        semaphore.wait()
        if let error = box.error {
            throw error
        }
        guard let data = box.data, let rawResponse = box.response else {
            throw ExtensionError.networkError(nil, "Empty response for \(request.url.absoluteString)")
        }
        return try buildResponse(data: data, rawResponse: rawResponse, request: request, sourceId: sourceId)
    }
}
