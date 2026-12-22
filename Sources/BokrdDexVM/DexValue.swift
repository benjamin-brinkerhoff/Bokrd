import Foundation

public enum DexValue: Sendable {
    case void
    case int(Int32)
    case long(Int64)
    case float(Float)
    case double(Double)
    case object(DexObject?)

    public var asInt: Int32 {
        switch self {
        case .int(let v): return v
        case .long(let v): return Int32(truncatingIfNeeded: v)
        case .float(let v): return Int32(v)
        case .double(let v): return Int32(v)
        default: return 0
        }
    }

    public var asLong: Int64 {
        switch self {
        case .long(let v): return v
        case .int(let v): return Int64(v)
        default: return 0
        }
    }

    public var asFloat: Float {
        switch self {
        case .float(let v): return v
        case .int(let v): return Float(v)
        default: return 0
        }
    }

    public var asDouble: Double {
        switch self {
        case .double(let v): return v
        case .float(let v): return Double(v)
        case .long(let v): return Double(v)
        case .int(let v): return Double(v)
        default: return 0
        }
    }

    public var asObject: DexObject? {
        if case .object(let obj) = self { return obj }
        return nil
    }

    public var asString: String? {
        if let strObj = asObject as? DexNativeObject, let value = strObj.payload as? String {
            return value
        }
        return nil
    }

    public var isNull: Bool {
        if case .object(nil) = self { return true }
        return false
    }

    public var asBool: Bool {
        asInt != 0
    }

    public static func string(_ value: String?) -> DexValue {
        guard let value else { return .object(nil) }
        return .object(DexNativeObject(className: "Ljava/lang/String;", payload: value))
    }

    public static func bool(_ value: Bool) -> DexValue {
        .int(value ? 1 : 0)
    }
}

public protocol DexObject: AnyObject, @unchecked Sendable {
    var className: String { get }
}

public final class DexClassInstance: DexObject, @unchecked Sendable {
    public let className: String
    public var fields: [String: DexValue] = [:]

    public init(className: String) {
        self.className = className
    }
}

public final class DexNativeObject: DexObject, @unchecked Sendable {
    public let className: String
    public var payload: Any

    public init(className: String, payload: Any) {
        self.className = className
        self.payload = payload
    }
}

public final class DexArrayObject: DexObject, @unchecked Sendable {
    public let className: String
    public var elements: [DexValue]

    public init(className: String, count: Int) {
        self.className = className
        self.elements = Array(repeating: .int(0), count: max(0, count))
    }

    public init(className: String, elements: [DexValue]) {
        self.className = className
        self.elements = elements
    }
}
