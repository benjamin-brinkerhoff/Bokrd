import Foundation
import BokrdDexVM
import BokrdExtensionAPI

/// Minimal generic kotlinx.serialization descriptor used by Kotlin compiler-generated `KSerializer` classes.
public final class KotlinxSerialDescriptor: @unchecked Sendable {
    public let serialName: String
    public let expectedCount: Int
    public var elementNames: [String] = []
    public var elementOptional: [Bool] = []
    public var elementAliases: [[String]] = []

    public init(serialName: String, expectedCount: Int) {
        self.serialName = serialName
        self.expectedCount = expectedCount
    }

    public func addElement(name: String, isOptional: Bool) {
        elementNames.append(name)
        elementOptional.append(isOptional)
        elementAliases.append([])
    }

    public func addAliases(_ aliases: [String]) {
        guard !elementAliases.isEmpty, !aliases.isEmpty else { return }
        elementAliases[elementAliases.count - 1].append(contentsOf: aliases)
    }

    public func candidateNames(at index: Int) -> [String] {
        guard index >= 0, index < elementNames.count else { return [] }
        return [elementNames[index]] + elementAliases[index]
    }

    public func index(for name: String) -> Int? {
        if let direct = elementNames.firstIndex(of: name) { return direct }
        return elementAliases.firstIndex { $0.contains(name) }
    }
}

/// Generic JSON `Decoder` + `CompositeDecoder` bridging `JSONSerialization` values into DEX `@Serializable` DTOs.
public final class KotlinxJsonDecoder: @unchecked Sendable {
    public let value: Any
    public let isRoot: Bool
    public var elementCursor: Int = 0
    private var matchedIndices: [Int] = []
    private var initializedIndices: Bool = false

    public init(value: Any, isRoot: Bool = false) {
        self.value = value
        self.isRoot = isRoot
    }

    public func prepareIndices(for descriptor: KotlinxSerialDescriptor) {
        guard !initializedIndices else { return }
        initializedIndices = true
        if let dict = value as? [String: Any] {
            for idx in 0..<descriptor.elementNames.count {
                if descriptor.candidateNames(at: idx).contains(where: { name in
                    guard let val = dict[name] else { return false }
                    return !(val is NSNull)
                }) {
                    matchedIndices.append(idx)
                }
            }
        } else if let arr = value as? [Any] {
            matchedIndices = Array(0..<arr.count)
        }
    }

    public func nextIndex(for descriptor: KotlinxSerialDescriptor) -> Int {
        prepareIndices(for: descriptor)
        guard elementCursor < matchedIndices.count else { return -1 } // CompositeDecoder.DECODE_DONE
        let idx = matchedIndices[elementCursor]
        elementCursor += 1
        return idx
    }

    public func rawValue(descriptor: KotlinxSerialDescriptor, index: Int) -> Any? {
        if let dict = value as? [String: Any] {
            for name in descriptor.candidateNames(at: index) {
                if let raw = dict[name], !(raw is NSNull) {
                    return raw
                }
            }
            return nil
        }
        if let arr = value as? [Any] {
            guard index >= 0, index < arr.count else { return nil }
            let raw = arr[index]
            return raw is NSNull ? nil : raw
        }
        return nil
    }
}

public enum KotlinxSerializationBridge {
    private static let keysLock = NSLock()
    private static var _lastDecodedKeys: String = ""
    public static var lastDecodedKeys: String {
        keysLock.withLock { _lastDecodedKeys }
    }

    public static func decodeFromJSONData(
        _ data: Data,
        strategy: DexObject,
        interpreter: DexInterpreter
    ) throws -> DexValue {
        let jsonObject = try JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
        let keysDesc = (jsonObject as? [String: Any]).map { $0.keys.sorted().joined(separator: ",") } ?? "non-object"
        keysLock.withLock { _lastDecodedKeys = keysDesc }
        let decoder = DexNativeObject(
            className: "Lkotlinx/serialization/encoding/Decoder;",
            payload: KotlinxJsonDecoder(value: jsonObject, isRoot: true)
        )
        return try decodeValue(raw: jsonObject, strategy: strategy, decoderObj: decoder, interpreter: interpreter)
    }

    public static func decodeValue(
        raw: Any?,
        strategy: DexObject?,
        decoderObj: DexObject? = nil,
        interpreter: DexInterpreter
    ) throws -> DexValue {
        guard let raw, !(raw is NSNull) else { return .object(nil) }
        guard let strategy else { return wrapGeneric(raw) }

        let sName = strategy.className
        switch sName {
        case "Lkotlinx/serialization/internal/StringSerializer;":
            return .string(String(describing: raw))
        case "Lkotlinx/serialization/internal/IntSerializer;":
            return .int(Int32((raw as? NSNumber)?.int32Value ?? Int32(String(describing: raw)) ?? 0))
        case "Lkotlinx/serialization/internal/LongSerializer;":
            return .long((raw as? NSNumber)?.int64Value ?? Int64(String(describing: raw)) ?? 0)
        case "Lkotlinx/serialization/internal/FloatSerializer;":
            return .float((raw as? NSNumber)?.floatValue ?? Float(String(describing: raw)) ?? 0)
        case "Lkotlinx/serialization/internal/DoubleSerializer;":
            return .double((raw as? NSNumber)?.doubleValue ?? Double(String(describing: raw)) ?? 0)
        case "Lkotlinx/serialization/internal/BooleanSerializer;":
            return .bool((raw as? NSNumber)?.boolValue ?? false)
        case "Lkotlinx/serialization/json/JsonElementSerializer;",
             "Lkotlinx/serialization/json/JsonObjectSerializer;",
             "Lkotlinx/serialization/json/JsonArraySerializer;",
             "Lkotlinx/serialization/json/JsonPrimitiveSerializer;":
            let concreteClass: String
            if raw is [String: Any] {
                concreteClass = "Lkotlinx/serialization/json/JsonObject;"
            } else if raw is [Any] {
                concreteClass = "Lkotlinx/serialization/json/JsonArray;"
            } else {
                concreteClass = "Lkotlinx/serialization/json/JsonPrimitive;"
            }
            return .object(DexNativeObject(className: concreteClass, payload: raw))
        case "Lkotlinx/serialization/internal/ArrayListSerializer;":
            let elemSerializer = (strategy as? DexClassInstance)?.fields["element"]?.asObject
            guard let arr = raw as? [Any] else {
                return .object(DexNativeObject(className: "Ljava/util/ArrayList;", payload: [DexValue]()))
            }
            var decoded: [DexValue] = []
            for item in arr {
                let val = try decodeValue(raw: item, strategy: elemSerializer, interpreter: interpreter)
                decoded.append(val)
            }
            return .object(DexNativeObject(className: "Ljava/util/ArrayList;", payload: decoded))
        default:
            let dec = decoderObj ?? DexNativeObject(
                className: "Lkotlinx/serialization/encoding/Decoder;",
                payload: KotlinxJsonDecoder(value: raw)
            )
            return try interpreter.invoke(
                target: strategy,
                className: strategy.className,
                methodName: "deserialize",
                descriptor: "(Lkotlinx/serialization/encoding/Decoder;)Ljava/lang/Object;",
                args: [.object(dec)]
            )
        }
    }

    public static func wrapGeneric(_ raw: Any) -> DexValue {
        if let s = raw as? String { return .string(s) }
        if let n = raw as? NSNumber {
            if CFGetTypeID(n) == CFBooleanGetTypeID() { return .bool(n.boolValue) }
            return .int(n.int32Value)
        }
        if let arr = raw as? [Any] {
            return .object(DexNativeObject(className: "Ljava/util/ArrayList;", payload: arr.map { wrapGeneric($0) }))
        }
        if let dict = raw as? [String: Any] {
            var map: [String: DexValue] = [:]
            for (k, v) in dict { map[k] = wrapGeneric(v) }
            return .object(DexNativeObject(className: "Ljava/util/LinkedHashMap;", payload: map))
        }
        return .object(nil)
    }

    public static func invokeVirtual(
        target: DexObject,
        methodName: String,
        args: [DexValue],
        interpreter: DexInterpreter
    ) throws -> DexValue? {
        guard let native = target as? DexNativeObject else { return nil }

        if let desc = native.payload as? KotlinxSerialDescriptor {
            switch methodName {
            case "addElement":
                let name = args.first?.asString ?? ""
                let isOpt = args.count > 1 ? args[1].asBool : false
                desc.addElement(name: name, isOptional: isOpt)
                return .void
            case "pushAnnotation":
                if let ann = args.first?.asObject as? DexClassInstance {
                    var aliases: [String] = []
                    for val in ann.fields.values {
                        if let s = val.asString, !s.isEmpty {
                            aliases.append(s)
                        } else if let arr = val.asObject as? DexArrayObject {
                            aliases.append(contentsOf: arr.elements.compactMap { $0.asString })
                        } else if let strs = (val.asObject as? DexNativeObject)?.payload as? [String] {
                            aliases.append(contentsOf: strs)
                        }
                    }
                    desc.addAliases(aliases)
                }
                return .void
            case "getElementName":
                let idx = Int(args.first?.asInt ?? 0)
                return (idx >= 0 && idx < desc.elementNames.count) ? .string(desc.elementNames[idx]) : .string("")
            case "getElementsCount":
                return .int(Int32(max(desc.expectedCount, desc.elementNames.count)))
            case "getSerialName":
                return .string(desc.serialName)
            case "isElementOptional":
                let idx = Int(args.first?.asInt ?? 0)
                return .bool(idx >= 0 && idx < desc.elementOptional.count ? desc.elementOptional[idx] : false)
            default:
                return .void
            }
        }

        if let dec = native.payload as? KotlinxJsonDecoder {
            switch methodName {
            case "beginStructure":
                return .object(DexNativeObject(
                    className: "Lkotlinx/serialization/encoding/CompositeDecoder;",
                    payload: KotlinxJsonDecoder(value: dec.value)
                ))
            case "endStructure":
                return .void
            case "decodeSequentially":
                return .bool(false)
            case "decodeElementIndex":
                if let desc = (args.first?.asObject as? DexNativeObject)?.payload as? KotlinxSerialDescriptor {
                    return .int(Int32(dec.nextIndex(for: desc)))
                }
                return .int(-1)
            case "decodeStringElement":
                if let desc = (args.first?.asObject as? DexNativeObject)?.payload as? KotlinxSerialDescriptor,
                   args.count >= 2,
                   let raw = dec.rawValue(descriptor: desc, index: Int(args[1].asInt))
                {
                    return .string(String(describing: raw))
                }
                return .string("")
            case "decodeIntElement":
                if let desc = (args.first?.asObject as? DexNativeObject)?.payload as? KotlinxSerialDescriptor,
                   args.count >= 2,
                   let raw = dec.rawValue(descriptor: desc, index: Int(args[1].asInt))
                {
                    return .int((raw as? NSNumber)?.int32Value ?? Int32(String(describing: raw)) ?? 0)
                }
                return .int(0)
            case "decodeLongElement":
                if let desc = (args.first?.asObject as? DexNativeObject)?.payload as? KotlinxSerialDescriptor,
                   args.count >= 2,
                   let raw = dec.rawValue(descriptor: desc, index: Int(args[1].asInt))
                {
                    return .long((raw as? NSNumber)?.int64Value ?? Int64(String(describing: raw)) ?? 0)
                }
                return .long(0)
            case "decodeFloatElement":
                if let desc = (args.first?.asObject as? DexNativeObject)?.payload as? KotlinxSerialDescriptor,
                   args.count >= 2,
                   let raw = dec.rawValue(descriptor: desc, index: Int(args[1].asInt))
                {
                    return .float((raw as? NSNumber)?.floatValue ?? Float(String(describing: raw)) ?? 0)
                }
                return .float(0)
            case "decodeDoubleElement":
                if let desc = (args.first?.asObject as? DexNativeObject)?.payload as? KotlinxSerialDescriptor,
                   args.count >= 2,
                   let raw = dec.rawValue(descriptor: desc, index: Int(args[1].asInt))
                {
                    return .double((raw as? NSNumber)?.doubleValue ?? Double(String(describing: raw)) ?? 0)
                }
                return .double(0)
            case "decodeBooleanElement":
                if let desc = (args.first?.asObject as? DexNativeObject)?.payload as? KotlinxSerialDescriptor,
                   args.count >= 2,
                   let raw = dec.rawValue(descriptor: desc, index: Int(args[1].asInt))
                {
                    return .bool((raw as? NSNumber)?.boolValue ?? false)
                }
                return .bool(false)
            case "decodeSerializableElement", "decodeNullableSerializableElement":
                if let desc = (args.first?.asObject as? DexNativeObject)?.payload as? KotlinxSerialDescriptor,
                   args.count >= 3
                {
                    let raw = dec.rawValue(descriptor: desc, index: Int(args[1].asInt))
                    let strategy = args[2].asObject
                    return try decodeValue(raw: raw, strategy: strategy, interpreter: interpreter)
                }
                return .object(nil)
            case "decodeString":
                return .string(String(describing: dec.value))
            case "decodeInt":
                return .int((dec.value as? NSNumber)?.int32Value ?? Int32(String(describing: dec.value)) ?? 0)
            case "decodeLong":
                return .long((dec.value as? NSNumber)?.int64Value ?? Int64(String(describing: dec.value)) ?? 0)
            case "decodeFloat":
                return .float((dec.value as? NSNumber)?.floatValue ?? Float(String(describing: dec.value)) ?? 0)
            case "decodeDouble":
                return .double((dec.value as? NSNumber)?.doubleValue ?? Double(String(describing: dec.value)) ?? 0)
            case "decodeBoolean":
                return .bool((dec.value as? NSNumber)?.boolValue ?? false)
            case "decodeNotNullMark":
                return .bool(!(dec.value is NSNull))
            case "decodeNull":
                return .object(nil)
            case "decodeJsonElement":
                let concreteClass: String
                if dec.value is [String: Any] {
                    concreteClass = "Lkotlinx/serialization/json/JsonObject;"
                } else if dec.value is [Any] {
                    concreteClass = "Lkotlinx/serialization/json/JsonArray;"
                } else {
                    concreteClass = "Lkotlinx/serialization/json/JsonPrimitive;"
                }
                return .object(DexNativeObject(className: concreteClass, payload: dec.value))
            default:
                return nil
            }
        }

        return nil
    }
}
