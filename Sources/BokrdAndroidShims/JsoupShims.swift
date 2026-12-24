import Foundation
import SwiftSoup
import BokrdDexVM
import BokrdExtensionAPI

public enum JsoupBridge {
    public static func parse(html: String, baseUri: String = "") throws -> DexValue {
        do {
            let doc = try SwiftSoup.parse(html, baseUri)
            return .object(DexNativeObject(className: "Lorg/jsoup/nodes/Document;", payload: doc))
        } catch {
            throw ExtensionError.parseError("Jsoup parse failed: \(error.localizedDescription)")
        }
    }

    public static func parseBodyFragment(html: String, baseUri: String = "") throws -> DexValue {
        do {
            let doc = try SwiftSoup.parseBodyFragment(html, baseUri)
            return .object(DexNativeObject(className: "Lorg/jsoup/nodes/Document;", payload: doc))
        } catch {
            throw ExtensionError.parseError("Jsoup parseBodyFragment failed: \(error.localizedDescription)")
        }
    }

    public static func invokeVirtual(target: DexObject, methodName: String, args: [DexValue]) throws -> DexValue? {
        guard let native = target as? DexNativeObject else { return nil }

        if let element = native.payload as? Element {
            switch methodName {
            case "select":
                let query = args.first?.asString ?? ""
                let els = try element.select(query)
                return .object(DexNativeObject(className: "Lorg/jsoup/select/Elements;", payload: els))
            case "selectFirst":
                let query = args.first?.asString ?? ""
                guard let first = try element.select(query).first() else { return .object(nil) }
                return .object(DexNativeObject(className: "Lorg/jsoup/nodes/Element;", payload: first))
            case "text":
                return .string(try element.text())
            case "ownText":
                return .string(element.ownText())
            case "wholeText":
                return .string(try element.text())
            case "data":
                return .string(element.data())
            case "attr":
                let key = args.first?.asString ?? ""
                return .string(try element.attr(key))
            case "absUrl":
                let key = args.first?.asString ?? ""
                return .string(try element.absUrl(key))
            case "hasAttr":
                let key = args.first?.asString ?? ""
                return .bool(element.hasAttr(key))
            case "html":
                return .string(try element.html())
            case "outerHtml":
                return .string(try element.outerHtml())
            case "className":
                return .string(try element.className())
            case "hasClass":
                let cls = args.first?.asString ?? ""
                return .bool(element.hasClass(cls))
            case "tagName", "normalName":
                return .string(element.tagName())
            case "parent":
                guard let p = element.parent() else { return .object(nil) }
                return .object(DexNativeObject(className: "Lorg/jsoup/nodes/Element;", payload: p))
            case "children":
                return .object(DexNativeObject(className: "Lorg/jsoup/select/Elements;", payload: element.children()))
            case "nextElementSibling":
                guard let sib = try element.nextElementSibling() else { return .object(nil) }
                return .object(DexNativeObject(className: "Lorg/jsoup/nodes/Element;", payload: sib))
            case "previousElementSibling":
                guard let sib = try element.previousElementSibling() else { return .object(nil) }
                return .object(DexNativeObject(className: "Lorg/jsoup/nodes/Element;", payload: sib))
            case "clone":
                return .object(DexNativeObject(className: native.className, payload: element.copy()))
            case "remove":
                try? element.remove()
                return .void
            case "after":
                if let html = args.first?.asString { _ = try? element.after(html) }
                return .object(native)
            case "removeAttr":
                if let key = args.first?.asString { _ = try? element.removeAttr(key) }
                return .object(native)
            case "hasText":
                return .bool(element.hasText())
            case "isBlock":
                return .bool(element.isBlock())
            case "parents":
                return .object(DexNativeObject(className: "Lorg/jsoup/select/Elements;", payload: element.parents()))
            case "childNodes":
                let list: [DexValue] = element.getChildNodes().map { node in
                    if let el = node as? Element {
                        return .object(DexNativeObject(className: "Lorg/jsoup/nodes/Element;", payload: el))
                    }
                    return .object(DexNativeObject(className: "Lorg/jsoup/nodes/Node;", payload: node))
                }
                return .object(DexNativeObject(className: "Ljava/util/ArrayList;", payload: list))
            case "nextSibling":
                guard let sib = element.nextSibling() else { return .object(nil) }
                if let el = sib as? Element {
                    return .object(DexNativeObject(className: "Lorg/jsoup/nodes/Element;", payload: el))
                }
                return .object(DexNativeObject(className: "Lorg/jsoup/nodes/Node;", payload: sib))
            case "replaceWith", "unwrap":
                return .object(native)
            default:
                return nil
            }
        }

        if let elements = native.payload as? Elements {
            switch methodName {
            case "first":
                guard let first = elements.first() else { return .object(nil) }
                return .object(DexNativeObject(className: "Lorg/jsoup/nodes/Element;", payload: first))
            case "last":
                guard let last = elements.last() else { return .object(nil) }
                return .object(DexNativeObject(className: "Lorg/jsoup/nodes/Element;", payload: last))
            case "size":
                return .int(Int32(elements.size()))
            case "isEmpty":
                return .bool(elements.isEmpty())
            case "text":
                return .string(try elements.text())
            case "eachText":
                let list = elements.array().compactMap { try? DexValue.string($0.text()) }
                return .object(DexNativeObject(className: "Ljava/util/ArrayList;", payload: list))
            case "eachAttr":
                let key = args.first?.asString ?? ""
                let list = elements.array().compactMap { try? DexValue.string($0.attr(key)) }
                return .object(DexNativeObject(className: "Ljava/util/ArrayList;", payload: list))
            case "attr":
                let key = args.first?.asString ?? ""
                return .string(try elements.attr(key))
            case "select":
                let query = args.first?.asString ?? ""
                return .object(DexNativeObject(className: "Lorg/jsoup/select/Elements;", payload: try elements.select(query)))
            case "get":
                let idx = Int(args.first?.asInt ?? 0)
                guard idx >= 0, idx < elements.size() else { return .object(nil) }
                return .object(DexNativeObject(className: "Lorg/jsoup/nodes/Element;", payload: elements.get(idx)))
            case "iterator":
                let wrapped: [DexValue] = elements.array().map {
                    .object(DexNativeObject(className: "Lorg/jsoup/nodes/Element;", payload: $0))
                }
                return .object(DexNativeObject(className: "Ljava/util/Iterator;", payload: DexListIterator(items: wrapped)))
            case "remove":
                _ = try? elements.remove()
                return .object(native)
            default:
                return nil
            }
        }

        return nil
    }
}
