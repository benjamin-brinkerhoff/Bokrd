import Foundation
import BokrdDexVM

public enum JsonBridge {
    public static func invokeVirtual(target: DexObject, methodName: String, args: [DexValue]) throws -> DexValue? {
        guard let native = target as? DexNativeObject else { return nil }

        // org.json.JSONObject
        if target.className == "Lorg/json/JSONObject;", let dict = native.payload as? [String: Any] {
            let key = args.first?.asString ?? ""
            switch methodName {
            case "getString", "optString":
                return .string((dict[key] as? String) ?? (args.count > 1 ? args[1].asString : ""))
            case "getInt", "optInt":
                return .int(Int32((dict[key] as? Int) ?? Int(args.count > 1 ? args[1].asInt : 0)))
            case "getBoolean", "optBoolean":
                return .bool((dict[key] as? Bool) ?? (args.count > 1 ? args[1].asBool : false))
            case "has":
                return .bool(dict[key] != nil)
            case "getJSONObject", "optJSONObject":
                guard let sub = dict[key] as? [String: Any] else { return .object(nil) }
                return .object(DexNativeObject(className: "Lorg/json/JSONObject;", payload: sub))
            case "getJSONArray", "optJSONArray":
                guard let arr = dict[key] as? [Any] else { return .object(nil) }
                return .object(DexNativeObject(className: "Lorg/json/JSONArray;", payload: arr))
            default:
                return nil
            }
        }

        // org.json.JSONArray
        if target.className == "Lorg/json/JSONArray;", let arr = native.payload as? [Any] {
            switch methodName {
            case "length":
                return .int(Int32(arr.count))
            case "getString", "optString":
                let idx = Int(args.first?.asInt ?? 0)
                return .string(idx >= 0 && idx < arr.count ? (arr[idx] as? String ?? "") : "")
            case "getJSONObject", "optJSONObject":
                let idx = Int(args.first?.asInt ?? 0)
                guard idx >= 0, idx < arr.count, let dict = arr[idx] as? [String: Any] else { return .object(nil) }
                return .object(DexNativeObject(className: "Lorg/json/JSONObject;", payload: dict))
            default:
                return nil
            }
        }

        // com.google.gson.JsonElement
        if target.className == "Lcom/google/gson/JsonElement;" {
            switch methodName {
            case "getAsJsonObject":
                guard let dict = native.payload as? [String: Any] else { return .object(nil) }
                return .object(DexNativeObject(className: "Lcom/google/gson/JsonObject;", payload: dict))
            case "getAsJsonArray":
                guard let arr = native.payload as? [Any] else { return .object(nil) }
                return .object(DexNativeObject(className: "Lcom/google/gson/JsonArray;", payload: arr))
            case "getAsString":
                return .string(String(describing: native.payload))
            case "getAsInt":
                return .int(Int32((native.payload as? Int) ?? 0))
            default:
                return nil
            }
        }

        // com.google.gson.JsonObject
        if target.className == "Lcom/google/gson/JsonObject;", let dict = native.payload as? [String: Any] {
            let key = args.first?.asString ?? ""
            switch methodName {
            case "get":
                guard let val = dict[key] else { return .object(nil) }
                return .object(DexNativeObject(className: "Lcom/google/gson/JsonElement;", payload: val))
            case "has":
                return .bool(dict[key] != nil)
            default:
                return nil
            }
        }

        // com.google.gson.JsonArray
        if target.className == "Lcom/google/gson/JsonArray;", let arr = native.payload as? [Any] {
            switch methodName {
            case "size":
                return .int(Int32(arr.count))
            case "get":
                let idx = Int(args.first?.asInt ?? 0)
                guard idx >= 0, idx < arr.count else { return .object(nil) }
                return .object(DexNativeObject(className: "Lcom/google/gson/JsonElement;", payload: arr[idx]))
            default:
                return nil
            }
        }

        return nil
    }
}
