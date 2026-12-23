import Foundation
import SwiftSoup

/// SwiftSoup-backed HTML selector helper exposed to LNReader v3 JS plugins as `cheerio`.
public enum CheerioShim {
    public struct NodeSnapshot: Codable, Sendable {
        public let text: String
        public let html: String
        public let attrs: [String: String]
    }

    public static func select(html: String, selector: String) -> [NodeSnapshot] {
        guard let doc = try? SwiftSoup.parse(html),
              let elements = try? doc.select(selector)
        else { return [] }

        return elements.array().map { el in
            var attrs: [String: String] = [:]
            if let attrList = el.getAttributes() {
                for attr in attrList {
                    attrs[attr.getKey()] = attr.getValue()
                }
            }
            return NodeSnapshot(
                text: (try? el.text()) ?? "",
                html: (try? el.html()) ?? "",
                attrs: attrs
            )
        }
    }

    public static func selectFirstText(html: String, selector: String) -> String {
        select(html: html, selector: selector).first?.text ?? ""
    }

    public static func selectFirstAttr(html: String, selector: String, attr: String) -> String {
        select(html: html, selector: selector).first?.attrs[attr] ?? ""
    }
}
