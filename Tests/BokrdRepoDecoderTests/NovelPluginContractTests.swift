import XCTest
@testable import BokrdNovelJS
import BokrdExtensionAPI

final class NovelPluginContractTests: XCTestCase {
    func testCheerioShimSelectsTextAndAttributes() {
        let html = "<div class='novel'><a href='/n/42'>Shadow Slave</a></div>"
        XCTAssertEqual(CheerioShim.selectFirstText(html: html, selector: "div.novel a"), "Shadow Slave")
        XCTAssertEqual(CheerioShim.selectFirstAttr(html: html, selector: "div.novel a", attr: "href"), "/n/42")
    }

    func testMapsMissingModuleExceptionToTypedError() {
        let err = NovelJSRuntime.mapJSException("Error: MISSING_MODULE:dayjs")
        XCTAssertEqual(err, .missingNativeModule("dayjs"))
    }
}
