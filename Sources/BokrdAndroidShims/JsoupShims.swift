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
            default:
                return nil
            }
        }

        return nil
    }
}
