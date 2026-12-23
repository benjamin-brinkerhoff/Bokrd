import Foundation
import BokrdExtensionAPI

public struct DexFieldRef: Sendable {
    public let className: String
    public let name: String
    public let typeDescriptor: String
}

public struct DexMethodRef: Sendable {
    public let className: String
    public let name: String
    public let descriptor: String
    public let parameterCount: Int
    public let returnType: String
}

public struct DexTryCatchHandler: Sendable {
    public let typeDescriptor: String? // nil == catch-all
    public let handlerAddress: Int
}

public struct DexTryBlock: Sendable {
    public let startAddress: Int
    public let endAddress: Int // exclusive
    public let handlers: [DexTryCatchHandler]
}

public struct DexCodeItem: Sendable {
    public let registersSize: Int
    public let insSize: Int
    public let outsSize: Int
    public let instructions: [UInt16]
    public let tries: [DexTryBlock]
}

public struct DexEncodedMethod: Sendable {
    public let method: DexMethodRef
    public let accessFlags: UInt32
    public let code: DexCodeItem?
}

public struct DexEncodedField: Sendable {
    public let field: DexFieldRef
    public let accessFlags: UInt32
}

public struct DexClassDef: Sendable {
    public let className: String
    public let superClassName: String?
    public let interfaces: [String]
    public let accessFlags: UInt32
    public let staticFields: [DexEncodedField]
    public let instanceFields: [DexEncodedField]
    public let directMethods: [DexEncodedMethod]
    public let virtualMethods: [DexEncodedMethod]
}

public struct DexFile: Sendable {
    public let strings: [String]
    public let types: [String]
    public let fields: [DexFieldRef]
    public let methods: [DexMethodRef]
    public let classes: [String: DexClassDef]

    public static func parse(_ data: Data) throws -> DexFile {
        let reader = BinaryCursor(data: data)
        guard data.count >= 112 else {
            throw ExtensionError.malformedPackage("DEX file too small (\(data.count) bytes)")
        }

        // Magic: "dex\n035\0" .. "dex\n040\0"
        guard data[0] == 0x64, data[1] == 0x65, data[2] == 0x78, data[3] == 0x0a else {
            throw ExtensionError.malformedPackage("Invalid DEX magic header")
        }

        let stringIdsSize = Int(try reader.readUInt32(at: 0x38))
        let stringIdsOff = Int(try reader.readUInt32(at: 0x3c))
        let typeIdsSize = Int(try reader.readUInt32(at: 0x40))
        let typeIdsOff = Int(try reader.readUInt32(at: 0x44))
        let protoIdsSize = Int(try reader.readUInt32(at: 0x48))
        let protoIdsOff = Int(try reader.readUInt32(at: 0x4c))
        let fieldIdsSize = Int(try reader.readUInt32(at: 0x50))
        let fieldIdsOff = Int(try reader.readUInt32(at: 0x54))
        let methodIdsSize = Int(try reader.readUInt32(at: 0x58))
        let methodIdsOff = Int(try reader.readUInt32(at: 0x5c))
        let classDefsSize = Int(try reader.readUInt32(at: 0x60))
        let classDefsOff = Int(try reader.readUInt32(at: 0x64))

        let maxTableEntries = 200_000
        guard stringIdsSize <= maxTableEntries,
              typeIdsSize <= maxTableEntries,
              protoIdsSize <= maxTableEntries,
              fieldIdsSize <= maxTableEntries,
              methodIdsSize <= maxTableEntries,
              classDefsSize <= maxTableEntries
        else {
            throw ExtensionError.malformedPackage("DEX header table count exceeds safe limit")
        }

        // Strings
        var strings: [String] = []
        strings.reserveCapacity(stringIdsSize)
        for i in 0..<stringIdsSize {
            let strDataOff = Int(try reader.readUInt32(at: stringIdsOff + i * 4))
            var pos = strDataOff
            _ = try reader.readULEB128(at: &pos) // utf16 length
            strings.append(try reader.readCString(at: pos))
        }

        // Types
        var types: [String] = []
        types.reserveCapacity(typeIdsSize)
        for i in 0..<typeIdsSize {
            let descIdx = Int(try reader.readUInt32(at: typeIdsOff + i * 4))
            types.append(descIdx < strings.count ? strings[descIdx] : "")
        }

        // Protos
        struct ProtoInfo {
            let returnType: String
            let parameters: [String]
            var descriptor: String {
                "(\(parameters.joined()))\(returnType)"
            }
        }
        var protos: [ProtoInfo] = []
        protos.reserveCapacity(protoIdsSize)
        for i in 0..<protoIdsSize {
            let base = protoIdsOff + i * 12
            let retIdx = Int(try reader.readUInt32(at: base + 4))
            let paramsOff = Int(try reader.readUInt32(at: base + 8))
            var params: [String] = []
            if paramsOff != 0 {
                let count = Int(try reader.readUInt32(at: paramsOff))
                for p in 0..<count {
                    let typeIdx = Int(try reader.readUInt16(at: paramsOff + 4 + p * 2))
                    if typeIdx < types.count {
                        params.append(types[typeIdx])
                    }
                }
            }
            let returnType = retIdx < types.count ? types[retIdx] : "V"
            protos.append(ProtoInfo(returnType: returnType, parameters: params))
        }

        // Fields
        var fields: [DexFieldRef] = []
        fields.reserveCapacity(fieldIdsSize)
        for i in 0..<fieldIdsSize {
            let base = fieldIdsOff + i * 8
            let classIdx = Int(try reader.readUInt16(at: base))
            let typeIdx = Int(try reader.readUInt16(at: base + 2))
            let nameIdx = Int(try reader.readUInt32(at: base + 4))
            fields.append(DexFieldRef(
                className: classIdx < types.count ? types[classIdx] : "",
                name: nameIdx < strings.count ? strings[nameIdx] : "",
                typeDescriptor: typeIdx < types.count ? types[typeIdx] : ""
            ))
        }

        // Methods
        var methods: [DexMethodRef] = []
        methods.reserveCapacity(methodIdsSize)
        for i in 0..<methodIdsSize {
            let base = methodIdsOff + i * 8
            let classIdx = Int(try reader.readUInt16(at: base))
            let protoIdx = Int(try reader.readUInt16(at: base + 2))
            let nameIdx = Int(try reader.readUInt32(at: base + 4))
            let proto = protoIdx < protos.count ? protos[protoIdx] : ProtoInfo(returnType: "V", parameters: [])
            methods.append(DexMethodRef(
                className: classIdx < types.count ? types[classIdx] : "",
                name: nameIdx < strings.count ? strings[nameIdx] : "",
                descriptor: proto.descriptor,
                parameterCount: proto.parameters.count,
                returnType: proto.returnType
            ))
        }

        // Class defs
        var classes: [String: DexClassDef] = [:]
        for i in 0..<classDefsSize {
            let base = classDefsOff + i * 32
            let classIdx = Int(try reader.readUInt32(at: base))
            let accessFlags = try reader.readUInt32(at: base + 4)
            let superIdx = try reader.readUInt32(at: base + 8)
            let interfacesOff = Int(try reader.readUInt32(at: base + 12))
            let classDataOff = Int(try reader.readUInt32(at: base + 24))

            let className = classIdx < types.count ? types[classIdx] : ""
            let superName = (superIdx != 0xffff_ffff && Int(superIdx) < types.count) ? types[Int(superIdx)] : nil

            var interfaces: [String] = []
            if interfacesOff != 0 {
                let count = Int(try reader.readUInt32(at: interfacesOff))
                for j in 0..<count {
                    let tIdx = Int(try reader.readUInt16(at: interfacesOff + 4 + j * 2))
                    if tIdx < types.count {
                        interfaces.append(types[tIdx])
                    }
                }
            }

            var staticFields: [DexEncodedField] = []
            var instanceFields: [DexEncodedField] = []
            var directMethods: [DexEncodedMethod] = []
            var virtualMethods: [DexEncodedMethod] = []

            if classDataOff != 0 {
                var pos = classDataOff
                let staticFieldsSize = Int(try reader.readULEB128(at: &pos))
                let instanceFieldsSize = Int(try reader.readULEB128(at: &pos))
                let directMethodsSize = Int(try reader.readULEB128(at: &pos))
                let virtualMethodsSize = Int(try reader.readULEB128(at: &pos))

                var fieldIdx = 0
                for _ in 0..<staticFieldsSize {
                    fieldIdx += Int(try reader.readULEB128(at: &pos))
                    let flags = try reader.readULEB128(at: &pos)
                    if fieldIdx < fields.count {
                        staticFields.append(DexEncodedField(field: fields[fieldIdx], accessFlags: flags))
                    }
                }

                fieldIdx = 0
                for _ in 0..<instanceFieldsSize {
                    fieldIdx += Int(try reader.readULEB128(at: &pos))
                    let flags = try reader.readULEB128(at: &pos)
                    if fieldIdx < fields.count {
                        instanceFields.append(DexEncodedField(field: fields[fieldIdx], accessFlags: flags))
                    }
                }

                var methodIdx = 0
                for _ in 0..<directMethodsSize {
                    methodIdx += Int(try reader.readULEB128(at: &pos))
                    let flags = try reader.readULEB128(at: &pos)
                    let codeOff = Int(try reader.readULEB128(at: &pos))
                    if methodIdx < methods.count {
                        let code = codeOff != 0 ? try parseCodeItem(reader: reader, at: codeOff, types: types) : nil
                        directMethods.append(DexEncodedMethod(method: methods[methodIdx], accessFlags: flags, code: code))
                    }
                }

                methodIdx = 0
                for _ in 0..<virtualMethodsSize {
                    methodIdx += Int(try reader.readULEB128(at: &pos))
                    let flags = try reader.readULEB128(at: &pos)
                    let codeOff = Int(try reader.readULEB128(at: &pos))
                    if methodIdx < methods.count {
                        let code = codeOff != 0 ? try parseCodeItem(reader: reader, at: codeOff, types: types) : nil
                        virtualMethods.append(DexEncodedMethod(method: methods[methodIdx], accessFlags: flags, code: code))
                    }
                }
            }

            classes[className] = DexClassDef(
                className: className,
                superClassName: superName,
                interfaces: interfaces,
                accessFlags: accessFlags,
                staticFields: staticFields,
                instanceFields: instanceFields,
                directMethods: directMethods,
                virtualMethods: virtualMethods
            )
        }

        return DexFile(strings: strings, types: types, fields: fields, methods: methods, classes: classes)
    }

    private static func parseCodeItem(reader: BinaryCursor, at offset: Int, types: [String]) throws -> DexCodeItem {
        let registersSize = Int(try reader.readUInt16(at: offset))
        let insSize = Int(try reader.readUInt16(at: offset + 2))
        let outsSize = Int(try reader.readUInt16(at: offset + 4))
        let triesSize = Int(try reader.readUInt16(at: offset + 6))
        let insnsSize = Int(try reader.readUInt32(at: offset + 12))

        var insns: [UInt16] = []
        insns.reserveCapacity(insnsSize)
        let insnsStart = offset + 16
        for i in 0..<insnsSize {
            insns.append(try reader.readUInt16(at: insnsStart + i * 2))
        }

        var tries: [DexTryBlock] = []
        if triesSize > 0 {
            var tryStart = insnsStart + insnsSize * 2
            if insnsSize % 2 != 0 { tryStart += 2 }
            let handlersBase = tryStart + triesSize * 8
            for t in 0..<triesSize {
                let entryOff = tryStart + t * 8
                let startAddr = Int(try reader.readUInt32(at: entryOff))
                let insnCount = Int(try reader.readUInt16(at: entryOff + 4))
                let handlerOff = Int(try reader.readUInt16(at: entryOff + 6))

                var pos = handlersBase + handlerOff
                let encodedSize = try reader.readSLEB128(at: &pos)
                let pairCount = abs(Int(encodedSize))
                var handlers: [DexTryCatchHandler] = []
                for _ in 0..<pairCount {
                    let typeIdx = Int(try reader.readULEB128(at: &pos))
                    let addr = Int(try reader.readULEB128(at: &pos))
                    let typeName = typeIdx < types.count ? types[typeIdx] : nil
                    handlers.append(DexTryCatchHandler(typeDescriptor: typeName, handlerAddress: addr))
                }
                if encodedSize <= 0 {
                    let catchAllAddr = Int(try reader.readULEB128(at: &pos))
                    handlers.append(DexTryCatchHandler(typeDescriptor: nil, handlerAddress: catchAllAddr))
                }
                tries.append(DexTryBlock(startAddress: startAddr, endAddress: startAddr + insnCount, handlers: handlers))
            }
        }

        return DexCodeItem(registersSize: registersSize, insSize: insSize, outsSize: outsSize, instructions: insns, tries: tries)
    }
}

struct BinaryCursor {
    let data: Data

    func check(_ offset: Int, count: Int) throws {
        guard offset >= 0, count >= 0, offset <= data.count, count <= data.count - offset else {
            throw ExtensionError.malformedPackage("Out-of-bounds read at \(offset) (+\(count) of \(data.count))")
        }
    }

    func readUInt16(at offset: Int) throws -> UInt16 {
        try check(offset, count: 2)
        return UInt16(data[offset]) | (UInt16(data[offset + 1]) << 8)
    }

    func readUInt32(at offset: Int) throws -> UInt32 {
        try check(offset, count: 4)
        return UInt32(data[offset])
            | (UInt32(data[offset + 1]) << 8)
            | (UInt32(data[offset + 2]) << 16)
            | (UInt32(data[offset + 3]) << 24)
    }

    func readULEB128(at pos: inout Int) throws -> UInt32 {
        var result: UInt32 = 0
        var shift: UInt32 = 0
        while true {
            try check(pos, count: 1)
            let byte = data[pos]
            pos += 1
            result |= UInt32(byte & 0x7f) << shift
            if (byte & 0x80) == 0 { break }
            shift += 7
            if shift > 35 {
                throw ExtensionError.malformedPackage("ULEB128 overflow")
            }
        }
        return result
    }

    func readSLEB128(at pos: inout Int) throws -> Int32 {
        var result: Int32 = 0
        var shift: Int32 = 0
        var byte: UInt8 = 0
        repeat {
            try check(pos, count: 1)
            byte = data[pos]
            pos += 1
            result |= Int32(byte & 0x7f) << shift
            shift += 7
        } while (byte & 0x80) != 0 && shift < 35

        if shift < 32 && (byte & 0x40) != 0 {
            result |= -(1 << shift)
        }
        return result
    }

    func readCString(at offset: Int) throws -> String {
        guard offset >= 0, offset <= data.count else {
            throw ExtensionError.malformedPackage("CString offset out of bounds: \(offset)")
        }
        var end = offset
        while end < data.count && data[end] != 0 {
            end += 1
        }
        let slice = data[offset..<end]
        return String(decoding: slice, as: UTF8.self)
    }
}
