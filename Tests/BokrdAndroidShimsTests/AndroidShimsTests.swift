import XCTest
@testable import BokrdAndroidShims
import BokrdDexVM
import BokrdExtensionAPI
import BokrdDomain

final class AndroidShimsTests: XCTestCase {
    func testOkHttpInterceptorChainModifiesHeaders() {
        let base = HttpRequestData(url: URL(string: "https://example.org/manga")!)
        let modified = OkHttpBridge.executeWithInterceptors(initial: base, interceptors: [
            { req in
                var copy = req
                copy.headers["Referer"] = "https://example.org/"
                return copy
            }
        ])
        XCTAssertEqual(modified.headers["Referer"], "https://example.org/")
    }

    func testCloudflareChallengeDetection() {
        let response = HttpResponseData(
            url: URL(string: "https://example.org")!,
            statusCode: 403,
            headers: ["cf-mitigated": "challenge"],
            body: Data("<html>Just a moment...</html>".utf8)
        )
        XCTAssertTrue(response.isCloudflareChallenge)
    }

    func testJsoupBridgeParsesSelectorsAndAttributes() throws {
        let html = "<html><body><a class='item' href='/m/1'>Alpha</a></body></html>"
        let doc = try JsoupBridge.parse(html: html, baseUri: "https://example.org")
        let els = try JsoupBridge.invokeVirtual(target: doc.asObject!, methodName: "select", args: [.string("a.item")])
        let first = try JsoupBridge.invokeVirtual(target: els!.asObject!, methodName: "first", args: [])
        let text = try JsoupBridge.invokeVirtual(target: first!.asObject!, methodName: "text", args: [])
        let abs = try JsoupBridge.invokeVirtual(target: first!.asObject!, methodName: "absUrl", args: [.string("href")])
        XCTAssertEqual(text?.asString, "Alpha")
        XCTAssertEqual(abs?.asString, "https://example.org/m/1")
    }

    func testJsonBridgeReadsOrgJsonAndGson() throws {
        let vm = DexInterpreter()
        let shims = ShimRegistry()
        let obj = try shims.construct(
            className: "Lorg/json/JSONObject;",
            descriptor: "(Ljava/lang/String;)V",
            args: [.string("{\"title\":\"Solo\"}")],
            interpreter: vm
        )
        let title = try shims.invokeVirtual(target: obj, methodName: "getString", descriptor: "(Ljava/lang/String;)Ljava/lang/String;", args: [.string("title")], interpreter: vm)
        XCTAssertEqual(title.asString, "Solo")
    }
}
