import Foundation
import BokrdExtensionAPI

/// Pure-interpreted, register-based Dalvik/DEX bytecode interpreter.
///
/// Designed for headless manga extension APKs: no JIT, no UI/GL/Vulkan shims,
/// and enforces a per-call instruction budget to prevent runaway bytecode.
public final class DexInterpreter: @unchecked Sendable {
    public var instructionBudget: Int
    public var maxCallDepth: Int = 64
    private var callDepth: Int = 0
    private var dexFiles: [DexFile] = []
    private var classes: [String: DexClassDef] = [:]
    private var staticFields: [String: DexValue] = [:]
    private var initializedClasses: Set<String> = []
    private var bridges: [NativeClassBridge] = []
    private var instructionsExecuted: Int = 0
    public private(set) var firstCalls: [String] = []
    public private(set) var recentCalls: [String] = []

    public init(instructionBudget: Int = 500_000, maxCallDepth: Int = 64) {
        self.instructionBudget = instructionBudget
        self.maxCallDepth = maxCallDepth
    }

    public func registerBridge(_ bridge: NativeClassBridge) {
        bridges.append(bridge)
    }

    public func load(dexFiles: [DexFile]) {
        self.dexFiles.append(contentsOf: dexFiles)
        for dex in dexFiles {
            for (name, def) in dex.classes {
                classes[name] = def
            }
        }
    }

    public func classDef(for descriptor: String) -> DexClassDef? {
        classes[descriptor]
    }

    public func instantiate(className: String, constructorDescriptor: String = "()V", args: [DexValue] = []) throws -> DexObject {
        if let bridge = findBridge(for: className) {
            return try bridge.construct(className: className, descriptor: constructorDescriptor, args: args, interpreter: self)
        }
        try ensureClassInitialized(className)
        let instance = DexClassInstance(className: className)
        _ = try invokeMethod(
            className: className,
            methodName: "<init>",
            descriptor: constructorDescriptor,
            receiver: instance,
            args: args
        )
        return instance
    }

    public func resetBudget() {
        instructionsExecuted = 0
        callDepth = 0
        firstCalls.removeAll(keepingCapacity: true)
        recentCalls.removeAll(keepingCapacity: true)
    }

    public func invoke(
        target: DexObject?,
        className: String,
        methodName: String,
        descriptor: String,
        args: [DexValue]
    ) throws -> DexValue {
        if target == nil {
            try ensureClassInitialized(className)
        }
        return try invokeMethod(
            className: className,
            methodName: methodName,
            descriptor: descriptor,
            receiver: target,
            args: args
        )
    }

    private func findBridge(for className: String) -> NativeClassBridge? {
        bridges.first { $0.handlesClass(className) }
    }

    private func ensureClassInitialized(_ className: String) throws {
        guard !initializedClasses.contains(className) else { return }
        initializedClasses.insert(className)
        guard let cls = classes[className] else { return }
        if let clinit = cls.directMethods.first(where: { $0.method.name == "<clinit>" }),
           let code = clinit.code
        {
            _ = try execute(code: code, method: clinit.method, dex: findDex(for: className), args: [])
        }
    }

    private func findDex(for className: String) -> DexFile? {
        dexFiles.first { $0.classes[className] != nil }
    }

    private func resolveMethod(className: String, name: String, descriptor: String) -> (DexEncodedMethod, DexFile)? {
        var current: String? = className
        var hops = 0
        while let clsName = current, let cls = classes[clsName], hops < 32 {
            hops += 1
            if let method = (cls.directMethods + cls.virtualMethods).first(where: {
                $0.method.name == name && $0.method.descriptor == descriptor
            }), let dex = findDex(for: clsName) {
                return (method, dex)
            }
            current = cls.superClassName
        }
        return nil
    }

    private func invokeMethod(
        className: String,
        methodName: String,
        descriptor: String,
        receiver: DexObject?,
        args: [DexValue],
        useExactClass: Bool = false
    ) throws -> DexValue {
        let lookupClass = useExactClass ? className : (receiver?.className ?? className)

        let shortCls = lookupClass.split(separator: "/").last.map { String($0).replacingOccurrences(of: ";", with: "") } ?? lookupClass

        if let (encoded, dex) = resolveMethod(className: lookupClass, name: methodName, descriptor: descriptor),
           let code = encoded.code
        {
            recordCall("[dex] \(shortCls).\(methodName)")
            let fullArgs = receiver.map { [.object($0)] + args } ?? args
            return try execute(code: code, method: encoded.method, dex: dex, args: fullArgs)
        }

        if let bridge = findBridge(for: lookupClass) ?? findBridge(for: className) {
            recordCall("[shim] \(shortCls).\(methodName)")
            if let receiver {
                return try bridge.invokeVirtual(target: receiver, methodName: methodName, descriptor: descriptor, args: args, interpreter: self)
            }
            return try bridge.invokeStatic(className: className, methodName: methodName, descriptor: descriptor, args: args, interpreter: self)
        }

        recordCall("[miss] \(shortCls).\(methodName)")
        throw ExtensionError.missingNativeClass("\(lookupClass).\(methodName)\(descriptor)")
    }

    private func recordCall(_ entry: String) {
        if firstCalls.count < 40 {
            firstCalls.append(entry)
        }
        if recentCalls.count >= 32 {
            recentCalls.removeFirst(recentCalls.count - 31)
        }
        recentCalls.append(entry)
    }

    public func formattedTrace() -> String {
        if firstCalls.count < 40 || recentCalls.count < 32 {
            return firstCalls.joined(separator: " → ")
        }
        let head = firstCalls.joined(separator: " → ")
        let tail = recentCalls.suffix(20).joined(separator: " → ")
        return "START: \(head) | END: \(tail)"
    }

    private func execute(code: DexCodeItem, method: DexMethodRef, dex: DexFile?, args: [DexValue]) throws -> DexValue {
        callDepth += 1
        guard callDepth <= maxCallDepth else {
            callDepth -= 1
            throw ExtensionError.executionLimitExceeded(maxCallDepth)
        }
        defer { callDepth -= 1 }

        var regs = [DexValue](repeating: .int(0), count: max(1, min(code.registersSize, 4096)))
        let paramStart = max(0, regs.count - code.insSize)
        for (i, arg) in args.enumerated() where paramStart + i < regs.count {
            regs[paramStart + i] = arg
        }

        let insns = code.instructions
        var pc = 0
        var lastResult: DexValue = .void
        var pendingException: DexObject?

        func throwOrHandle(_ error: Error) throws {
            if let extErr = error as? ExtensionError {
                switch extErr {
                case .executionLimitExceeded, .cloudflareRequired, .unsupportedOpcode:
                    throw extErr
                default:
                    break
                }
            }
            let exObj = DexNativeObject(className: "Ljava/lang/Exception;", payload: error.localizedDescription)
            pendingException = exObj
            for tryBlock in code.tries where pc >= tryBlock.startAddress && pc < tryBlock.endAddress {
                if let handler = tryBlock.handlers.first {
                    pc = handler.handlerAddress
                    return
                }
            }
            throw error
        }

        func readInsn(_ index: Int) throws -> UInt16 {
            guard index >= 0, index < insns.count else {
                throw ExtensionError.malformedPackage("DEX instruction index \(index) out of bounds (\(insns.count))")
            }
            return insns[index]
        }

        func getReg(_ index: Int) throws -> DexValue {
            guard index >= 0, index < regs.count else {
                throw ExtensionError.malformedPackage("DEX register v\(index) out of bounds (\(regs.count))")
            }
            return regs[index]
        }

        func setReg(_ index: Int, _ value: DexValue) throws {
            guard index >= 0, index < regs.count else {
                throw ExtensionError.malformedPackage("DEX register v\(index) out of bounds (\(regs.count))")
            }
            regs[index] = value
        }

        func safeJump(_ delta: Int) throws {
            let next = pc + delta
            guard next >= 0, next <= insns.count else {
                throw ExtensionError.malformedPackage("DEX jump target \(next) out of bounds (\(insns.count))")
            }
            pc = next
        }

        while pc >= 0 && pc < insns.count {
            instructionsExecuted += 1
            if instructionsExecuted > instructionBudget {
                throw ExtensionError.executionLimitExceeded(instructionBudget)
            }

            let word = insns[pc]
            let opcode = UInt8(word & 0xff)
            let aa = Int((word >> 8) & 0xff)

            switch opcode {
            case 0x00: // nop
                pc += 1

            case 0x01, 0x04, 0x07: // move, move-wide, move-object (12x)
                let dst = aa & 0x0f
                let src = (aa >> 4) & 0x0f
                try setReg(dst, getReg(src))
                pc += 1

            case 0x02, 0x05, 0x08: // move/from16
                let src = Int(try readInsn(pc + 1))
                try setReg(aa, getReg(src))
                pc += 2

            case 0x0a, 0x0b, 0x0c: // move-result*
                try setReg(aa, lastResult)
                pc += 1

            case 0x0d: // move-exception
                try setReg(aa, .object(pendingException))
                pendingException = nil
                pc += 1

            case 0x0e: // return-void
                return .void

            case 0x0f, 0x10, 0x11: // return, return-wide, return-object
                return try getReg(aa)

            case 0x12: // const/4
                let dst = aa & 0x0f
                let signedNibble = Int32((aa >> 4) & 0x0f)
                let val = (signedNibble & 0x8) != 0 ? (signedNibble | ~0x0f) : signedNibble
                try setReg(dst, .int(val))
                pc += 1

            case 0x13: // const/16
                try setReg(aa, .int(Int32(Int16(bitPattern: try readInsn(pc + 1)))))
                pc += 2

            case 0x14: // const
                let raw = UInt32(try readInsn(pc + 1)) | (UInt32(try readInsn(pc + 2)) << 16)
                try setReg(aa, .int(Int32(bitPattern: raw)))
                pc += 3

            case 0x15: // const/high16
                let raw = UInt32(try readInsn(pc + 1)) << 16
                try setReg(aa, .int(Int32(bitPattern: raw)))
                pc += 2

            case 0x16: // const-wide/16
                try setReg(aa, .long(Int64(Int16(bitPattern: try readInsn(pc + 1)))))
                pc += 2

            case 0x17: // const-wide/32
                let raw = UInt32(try readInsn(pc + 1)) | (UInt32(try readInsn(pc + 2)) << 16)
                try setReg(aa, .long(Int64(Int32(bitPattern: raw))))
                pc += 3

            case 0x18: // const-wide
                let lo = UInt64(try readInsn(pc + 1)) | (UInt64(try readInsn(pc + 2)) << 16)
                let hi = UInt64(try readInsn(pc + 3)) | (UInt64(try readInsn(pc + 4)) << 16)
                try setReg(aa, .long(Int64(bitPattern: lo | (hi << 32))))
                pc += 5

            case 0x19: // const-wide/high16
                let hi = UInt64(try readInsn(pc + 1)) << 48
                try setReg(aa, .long(Int64(bitPattern: hi)))
                pc += 2

            case 0x1a: // const-string
                let strIdx = Int(try readInsn(pc + 1))
                let str = (dex != nil && strIdx < dex!.strings.count) ? dex!.strings[strIdx] : ""
                try setReg(aa, .string(str))
                pc += 2

            case 0x1b: // const-string/jumbo
                let strIdx = Int(UInt32(try readInsn(pc + 1)) | (UInt32(try readInsn(pc + 2)) << 16))
                let str = (dex != nil && strIdx < dex!.strings.count) ? dex!.strings[strIdx] : ""
                try setReg(aa, .string(str))
                pc += 3

            case 0x1c: // const-class
                let typeIdx = Int(try readInsn(pc + 1))
                let clsName = (dex != nil && typeIdx < dex!.types.count) ? dex!.types[typeIdx] : "Ljava/lang/Object;"
                try setReg(aa, .object(DexNativeObject(className: "Ljava/lang/Class;", payload: clsName)))
                pc += 2

            case 0x21: // array-length
                let dst = aa & 0x0f
                let src = (aa >> 4) & 0x0f
                if let arr = (try getReg(src)).asObject as? DexArrayObject {
                    try setReg(dst, .int(Int32(arr.elements.count)))
                } else {
                    try setReg(dst, .int(0))
                }
                pc += 1

            case 0x22: // new-instance
                let typeIdx = Int(try readInsn(pc + 1))
                let clsName = (dex != nil && typeIdx < dex!.types.count) ? dex!.types[typeIdx] : ""
                try setReg(aa, .object(DexClassInstance(className: clsName)))
                pc += 2

            case 0x23: // new-array
                let dst = aa & 0x0f
                let sizeReg = (aa >> 4) & 0x0f
                let typeIdx = Int(try readInsn(pc + 1))
                let clsName = (dex != nil && typeIdx < dex!.types.count) ? dex!.types[typeIdx] : "[Ljava/lang/Object;"
                let size = max(0, min(100_000, Int(try getReg(sizeReg).asInt)))
                try setReg(dst, .object(DexArrayObject(className: clsName, count: size)))
                pc += 2

            case 0x24: // filled-new-array (35c)
                let count = min(5, (aa >> 4) & 0x0f)
                let typeIdx = Int(try readInsn(pc + 1))
                let regWord = try readInsn(pc + 2)
                let regList = [
                    Int(regWord & 0x0f),
                    Int((regWord >> 4) & 0x0f),
                    Int((regWord >> 8) & 0x0f),
                    Int((regWord >> 12) & 0x0f),
                    aa & 0x0f
                ]
                let clsName = (dex != nil && typeIdx < dex!.types.count) ? dex!.types[typeIdx] : "[Ljava/lang/Object;"
                let elems = try (0..<count).map { try getReg(regList[$0]) }
                lastResult = .object(DexArrayObject(className: clsName, elements: elems))
                pc += 3

            case 0x25: // filled-new-array/range (3rc)
                let count = min(1024, aa)
                let typeIdx = Int(try readInsn(pc + 1))
                let firstReg = Int(try readInsn(pc + 2))
                let clsName = (dex != nil && typeIdx < dex!.types.count) ? dex!.types[typeIdx] : "[Ljava/lang/Object;"
                let elems = try (0..<count).map { try getReg(firstReg + $0) }
                lastResult = .object(DexArrayObject(className: clsName, elements: elems))
                pc += 3

            case 0x26: // fill-array-data (31t)
                pc += 3

            case 0x27: // throw
                let val = try getReg(aa)
                var msg = val.asString ?? val.asObject?.className ?? "DexException"
                if let inst = val.asObject as? DexClassInstance {
                    if let code = inst.fields["code"]?.asInt {
                        msg += " (HTTP \(code))"
                    }
                    if let detail = inst.fields["message"]?.asString, !detail.isEmpty {
                        msg += ": \(detail)"
                    }
                }
                if !msg.contains("| Trace:") {
                    let trace = formattedTrace()
                    if !trace.isEmpty {
                        msg += " | Trace: \(trace)"
                    }
                }
                try throwOrHandle(ExtensionError.parseError(msg))

            case 0x28: // goto
                try safeJump(Int(Int8(bitPattern: UInt8(aa))))

            case 0x29: // goto/16
                try safeJump(Int(Int16(bitPattern: try readInsn(pc + 1))))

            case 0x2a: // goto/32
                let raw = UInt32(try readInsn(pc + 1)) | (UInt32(try readInsn(pc + 2)) << 16)
                try safeJump(Int(Int32(bitPattern: raw)))

            case 0x2b: // packed-switch
                let key = (try getReg(aa)).asInt
                let rel = Int32(bitPattern: UInt32(try readInsn(pc + 1)) | (UInt32(try readInsn(pc + 2)) << 16))
                let tablePc = pc + Int(rel)
                if tablePc >= 0, tablePc + 3 < insns.count, insns[tablePc] == 0x0100 {
                    let size = Int(insns[tablePc + 1])
                    let firstKey = Int32(bitPattern: UInt32(insns[tablePc + 2]) | (UInt32(insns[tablePc + 3]) << 16))
                    let idx = Int(key &- firstKey)
                    if idx >= 0, idx < size, tablePc + 5 + idx * 2 < insns.count {
                        let base = tablePc + 4 + idx * 2
                        let targetRel = Int32(bitPattern: UInt32(insns[base]) | (UInt32(insns[base + 1]) << 16))
                        try safeJump(Int(targetRel))
                    } else {
                        pc += 3
                    }
                } else {
                    pc += 3
                }

            case 0x2c: // sparse-switch
                let key = (try getReg(aa)).asInt
                let rel = Int32(bitPattern: UInt32(try readInsn(pc + 1)) | (UInt32(try readInsn(pc + 2)) << 16))
                let tablePc = pc + Int(rel)
                if tablePc >= 0, tablePc + 1 < insns.count, insns[tablePc] == 0x0200 {
                    let size = Int(insns[tablePc + 1])
                    var matched: Int?
                    if size > 0, tablePc + 2 + size * 4 <= insns.count {
                        let keysStart = tablePc + 2
                        let targetsStart = keysStart + size * 2
                        for i in 0..<size {
                            let k = Int32(bitPattern: UInt32(insns[keysStart + i * 2]) | (UInt32(insns[keysStart + i * 2 + 1]) << 16))
                            if k == key {
                                let t = Int32(bitPattern: UInt32(insns[targetsStart + i * 2]) | (UInt32(insns[targetsStart + i * 2 + 1]) << 16))
                                matched = Int(t)
                                break
                            }
                        }
                    }
                    if let targetRel = matched {
                        try safeJump(targetRel)
                    } else {
                        pc += 3
                    }
                } else {
                    pc += 3
                }

            case 0x2d, 0x2e, 0x2f, 0x30, 0x31: // cmpl/cmpg float/double, cmp-long
                let w1 = try readInsn(pc + 1)
                let b = try getReg(Int(w1 & 0xff))
                let c = try getReg(Int((w1 >> 8) & 0xff))
                let cmp: Int32
                if opcode == 0x31 {
                    cmp = b.asLong < c.asLong ? -1 : (b.asLong > c.asLong ? 1 : 0)
                } else {
                    let bd = b.asDouble
                    let cd = c.asDouble
                    if bd.isNaN || cd.isNaN {
                        cmp = (opcode == 0x2e || opcode == 0x30) ? 1 : -1
                    } else {
                        cmp = bd < cd ? -1 : (bd > cd ? 1 : 0)
                    }
                }
                try setReg(aa, .int(cmp))
                pc += 2

            case 0x32, 0x33: // if-eq, if-ne (with real object identity semantics)
                let valA = try getReg(aa & 0x0f)
                let valB = try getReg((aa >> 4) & 0x0f)
                let offset = Int(Int16(bitPattern: try readInsn(pc + 1)))
                let areEqual: Bool
                switch (valA, valB) {
                case (.object(let oa), .object(let ob)):
                    areEqual = (oa === ob)
                case (.object(nil), _):
                    areEqual = (valB.asInt == 0)
                case (_, .object(nil)):
                    areEqual = (valA.asInt == 0)
                case (.object, _), (_, .object):
                    areEqual = false
                default:
                    areEqual = (valA.asInt == valB.asInt)
                }
                let cond = (opcode == 0x32) ? areEqual : !areEqual
                if cond { try safeJump(offset) } else { pc += 2 }

            case 0x34, 0x35, 0x36, 0x37: // if-lt..if-le
                let a = (try getReg(aa & 0x0f)).asInt
                let b = (try getReg((aa >> 4) & 0x0f)).asInt
                let offset = Int(Int16(bitPattern: try readInsn(pc + 1)))
                let cond: Bool
                switch opcode {
                case 0x34: cond = a < b
                case 0x35: cond = a >= b
                case 0x36: cond = a > b
                default:   cond = a <= b
                }
                if cond { try safeJump(offset) } else { pc += 2 }

            case 0x38, 0x39, 0x3a, 0x3b, 0x3c, 0x3d: // if-eqz..if-lez
                let val = try getReg(aa)
                let a = val.asInt
                let isZeroOrNull: Bool
                switch val {
                case .object(let obj): isZeroOrNull = (obj == nil)
                case .void: isZeroOrNull = true
                default: isZeroOrNull = (a == 0)
                }
                let offset = Int(Int16(bitPattern: try readInsn(pc + 1)))
                let cond: Bool
                switch opcode {
                case 0x38: cond = isZeroOrNull
                case 0x39: cond = !isZeroOrNull
                case 0x3a: cond = a < 0
                case 0x3b: cond = a >= 0
                case 0x3c: cond = a > 0
                default:   cond = a <= 0
                }
                if cond { try safeJump(offset) } else { pc += 2 }

            case 0x44, 0x45, 0x46, 0x47, 0x48, 0x49, 0x4a: // aget*
                let w1 = try readInsn(pc + 1)
                let arrReg = Int(w1 & 0xff)
                let idxReg = Int((w1 >> 8) & 0xff)
                if let arr = (try getReg(arrReg)).asObject as? DexArrayObject {
                    let i = Int((try getReg(idxReg)).asInt)
                    try setReg(aa, (i >= 0 && i < arr.elements.count) ? arr.elements[i] : .int(0))
                }
                pc += 2

            case 0x4b, 0x4c, 0x4d, 0x4e, 0x4f, 0x50, 0x51: // aput*
                let w1 = try readInsn(pc + 1)
                let arrReg = Int(w1 & 0xff)
                let idxReg = Int((w1 >> 8) & 0xff)
                if let arr = (try getReg(arrReg)).asObject as? DexArrayObject {
                    let i = Int((try getReg(idxReg)).asInt)
                    if i >= 0 && i < arr.elements.count {
                        arr.elements[i] = try getReg(aa)
                    }
                }
                pc += 2

            case 0x52, 0x53, 0x54, 0x55, 0x56, 0x57, 0x58: // iget*
                let dst = aa & 0x0f
                let objReg = (aa >> 4) & 0x0f
                let fieldIdx = Int(try readInsn(pc + 1))
                if let dex, fieldIdx < dex.fields.count, let inst = (try getReg(objReg)).asObject as? DexClassInstance {
                    let field = dex.fields[fieldIdx]
                    if let existing = inst.fields[field.name],
                       !(opcode == 0x54 && field.typeDescriptor == "Lokhttp3/OkHttpClient;" && existing.asObject == nil)
                    {
                        try setReg(dst, existing)
                    } else if opcode == 0x54,
                              field.typeDescriptor == "Lokhttp3/OkHttpClient;",
                              let bridge = findBridge(for: field.typeDescriptor),
                              let client = try? bridge.construct(className: field.typeDescriptor, descriptor: "()V", args: [], interpreter: self)
                    {
                        inst.fields[field.name] = .object(client)
                        try setReg(dst, .object(client))
                    } else {
                        let fallback: DexValue = (opcode == 0x54) ? .object(nil) : .int(0)
                        try setReg(dst, fallback)
                    }
                }
                pc += 2

            case 0x59, 0x5a, 0x5b, 0x5c, 0x5d, 0x5e, 0x5f: // iput*
                let src = aa & 0x0f
                let objReg = (aa >> 4) & 0x0f
                let fieldIdx = Int(try readInsn(pc + 1))
                if let dex, fieldIdx < dex.fields.count, let inst = (try getReg(objReg)).asObject as? DexClassInstance {
                    inst.fields[dex.fields[fieldIdx].name] = try getReg(src)
                }
                pc += 2

            case 0x60, 0x61, 0x62, 0x63, 0x64, 0x65, 0x66: // sget*
                let fieldIdx = Int(try readInsn(pc + 1))
                if let dex, fieldIdx < dex.fields.count {
                    let ref = dex.fields[fieldIdx]
                    if !initializedClasses.contains(ref.className) {
                        try? ensureClassInitialized(ref.className)
                    }
                    let key = "\(ref.className).\(ref.name)"
                    if let cached = staticFields[key],
                       !(opcode == 0x62 && ref.typeDescriptor == "Lokhttp3/OkHttpClient;" && cached.asObject == nil)
                    {
                        try setReg(aa, cached)
                    } else if let bridge = findBridge(for: ref.className),
                              let val = try bridge.getStaticField(className: ref.className, fieldName: ref.name, descriptor: ref.typeDescriptor)
                    {
                        try setReg(aa, val)
                    } else if opcode == 0x62,
                              ref.typeDescriptor == "Lokhttp3/OkHttpClient;",
                              let bridge = findBridge(for: ref.typeDescriptor),
                              let client = try? bridge.construct(className: ref.typeDescriptor, descriptor: "()V", args: [], interpreter: self)
                    {
                        let val: DexValue = .object(client)
                        staticFields[key] = val
                        try setReg(aa, val)
                    } else {
                        try setReg(aa, (opcode == 0x62) ? .object(nil) : .int(0))
                    }
                }
                pc += 2

            case 0x67, 0x68, 0x69, 0x6a, 0x6b, 0x6c, 0x6d: // sput*
                let fieldIdx = Int(try readInsn(pc + 1))
                if let dex, fieldIdx < dex.fields.count {
                    let ref = dex.fields[fieldIdx]
                    staticFields["\(ref.className).\(ref.name)"] = try getReg(aa)
                }
                pc += 2

            case 0x6e, 0x6f, 0x70, 0x71, 0x72: // invoke-virtual, super, direct, static, interface (35c)
                let argCount = (aa >> 4) & 0x0f
                let methodIdx = Int(try readInsn(pc + 1))
                let regWord = try readInsn(pc + 2)
                let regList = [
                    Int(regWord & 0x0f),
                    Int((regWord >> 4) & 0x0f),
                    Int((regWord >> 8) & 0x0f),
                    Int((regWord >> 12) & 0x0f),
                    aa & 0x0f
                ]
                if let dex, methodIdx < dex.methods.count, argCount <= 5 {
                    let ref = dex.methods[methodIdx]
                    let isStatic = opcode == 0x71
                    let allArgs = try (0..<argCount).map { try getReg(regList[$0]) }
                    do {
                        if isStatic {
                            try ensureClassInitialized(ref.className)
                            lastResult = try invokeMethod(className: ref.className, methodName: ref.name, descriptor: ref.descriptor, receiver: nil, args: allArgs)
                        } else if let receiver = allArgs.first?.asObject {
                            let callArgs = Array(allArgs.dropFirst())
                            let isExact = (opcode == 0x6f || opcode == 0x70)
                            if ref.name == "<init>",
                               receiver.className == ref.className,
                               let bridge = findBridge(for: ref.className),
                               !(receiver is DexNativeObject)
                            {
                                let constructed = try bridge.construct(className: ref.className, descriptor: ref.descriptor, args: callArgs, interpreter: self)
                                try setReg(regList[0], .object(constructed))
                                lastResult = .void
                            } else {
                                lastResult = try invokeMethod(
                                    className: ref.className,
                                    methodName: ref.name,
                                    descriptor: ref.descriptor,
                                    receiver: receiver,
                                    args: callArgs,
                                    useExactClass: isExact
                                )
                            }
                        } else if ref.className == "Lokhttp3/OkHttpClient;",
                                  ref.name == "newCall",
                                  let bridge = findBridge(for: ref.className),
                                  let client = try? bridge.construct(className: ref.className, descriptor: "()V", args: [], interpreter: self)
                        {
                            let callArgs = Array(allArgs.dropFirst())
                            let argDesc = callArgs.first?.asObject?.className.split(separator: "/").last.map { String($0).replacingOccurrences(of: ";", with: "") } ?? "nil"
                            recordCall("[shim+] OkHttpClient.newCall(\(argDesc))")
                            lastResult = try invokeMethod(
                                className: ref.className,
                                methodName: ref.name,
                                descriptor: ref.descriptor,
                                receiver: client,
                                args: callArgs,
                                useExactClass: false
                            )
                        } else {
                            let shortCls = ref.className.split(separator: "/").last.map { String($0).replacingOccurrences(of: ";", with: "") } ?? ref.className
                            recordCall("[null] \(shortCls).\(ref.name)")
                        }
                    } catch {
                        try throwOrHandle(error)
                        continue
                    }
                }
                pc += 3

            case 0x74, 0x75, 0x76, 0x77, 0x78: // invoke-*/range (3rc)
                let count = min(1024, aa)
                let methodIdx = Int(try readInsn(pc + 1))
                let firstReg = Int(try readInsn(pc + 2))
                if let dex, methodIdx < dex.methods.count {
                    let ref = dex.methods[methodIdx]
                    let isStatic = opcode == 0x77
                    let isExact = (opcode == 0x75 || opcode == 0x76)
                    let allArgs = try (0..<count).map { try getReg(firstReg + $0) }
                    do {
                        if isStatic {
                            try ensureClassInitialized(ref.className)
                            lastResult = try invokeMethod(className: ref.className, methodName: ref.name, descriptor: ref.descriptor, receiver: nil, args: allArgs)
                        } else if let receiver = allArgs.first?.asObject {
                            let callArgs = Array(allArgs.dropFirst())
                            if ref.name == "<init>",
                               receiver.className == ref.className,
                               let bridge = findBridge(for: ref.className),
                               !(receiver is DexNativeObject)
                            {
                                let constructed = try bridge.construct(className: ref.className, descriptor: ref.descriptor, args: callArgs, interpreter: self)
                                try setReg(firstReg, .object(constructed))
                                lastResult = .void
                            } else {
                                lastResult = try invokeMethod(
                                    className: ref.className,
                                    methodName: ref.name,
                                    descriptor: ref.descriptor,
                                    receiver: receiver,
                                    args: callArgs,
                                    useExactClass: isExact
                                )
                            }
                        } else if ref.className == "Lokhttp3/OkHttpClient;",
                                  ref.name == "newCall",
                                  let bridge = findBridge(for: ref.className),
                                  let client = try? bridge.construct(className: ref.className, descriptor: "()V", args: [], interpreter: self)
                        {
                            let callArgs = Array(allArgs.dropFirst())
                            let argDesc = callArgs.first?.asObject?.className.split(separator: "/").last.map { String($0).replacingOccurrences(of: ";", with: "") } ?? "nil"
                            recordCall("[shim+] OkHttpClient.newCall(\(argDesc))")
                            lastResult = try invokeMethod(
                                className: ref.className,
                                methodName: ref.name,
                                descriptor: ref.descriptor,
                                receiver: client,
                                args: callArgs,
                                useExactClass: false
                            )
                        } else {
                            let shortCls = ref.className.split(separator: "/").last.map { String($0).replacingOccurrences(of: ";", with: "") } ?? ref.className
                            recordCall("[null] \(shortCls).\(ref.name)")
                        }
                    } catch {
                        try throwOrHandle(error)
                        continue
                    }
                }
                pc += 3

            case 0x7b, 0x7c, 0x7d, 0x7e, 0x7f, 0x80, 0x81, 0x82, 0x83, 0x84, 0x85, 0x86, 0x87, 0x88, 0x89, 0x8a, 0x8b, 0x8c, 0x8d, 0x8e, 0x8f:
                let dst = aa & 0x0f
                let src = (aa >> 4) & 0x0f
                let v = try getReg(src)
                switch opcode {
                case 0x7b: try setReg(dst, .int(-v.asInt))
                case 0x7c: try setReg(dst, .int(~v.asInt))
                case 0x7d: try setReg(dst, .long(-v.asLong))
                case 0x7e: try setReg(dst, .long(~v.asLong))
                case 0x7f: try setReg(dst, .float(-v.asFloat))
                case 0x80: try setReg(dst, .double(-v.asDouble))
                case 0x81: try setReg(dst, .long(Int64(v.asInt)))
                case 0x82: try setReg(dst, .float(Float(v.asInt)))
                case 0x83: try setReg(dst, .double(Double(v.asInt)))
                case 0x84: try setReg(dst, .int(Int32(truncatingIfNeeded: v.asLong)))
                case 0x85: try setReg(dst, .float(Float(v.asLong)))
                case 0x86: try setReg(dst, .double(Double(v.asLong)))
                case 0x87: try setReg(dst, .int(Int32(v.asFloat)))
                case 0x88: try setReg(dst, .long(Int64(v.asFloat)))
                case 0x89: try setReg(dst, .double(Double(v.asFloat)))
                case 0x8a: try setReg(dst, .int(Int32(v.asDouble)))
                case 0x8b: try setReg(dst, .long(Int64(v.asDouble)))
                case 0x8c: try setReg(dst, .float(Float(v.asDouble)))
                case 0x8d: try setReg(dst, .int(Int32(Int8(truncatingIfNeeded: v.asInt))))
                case 0x8e: try setReg(dst, .int(Int32(UInt16(truncatingIfNeeded: v.asInt))))
                default:   try setReg(dst, .int(Int32(Int16(truncatingIfNeeded: v.asInt))))
                }
                pc += 1

            case 0x1f: // check-cast (no-op stub for v1)
                pc += 2

            case 0x20: // instance-of
                let dst = aa & 0x0f
                let src = (aa >> 4) & 0x0f
                let typeIdx = Int(try readInsn(pc + 1))
                let targetType = (dex != nil && typeIdx < dex!.types.count) ? dex!.types[typeIdx] : ""
                try setReg(dst, .bool((try getReg(src)).asObject?.className == targetType))
                pc += 2

            case 0x90, 0x91, 0x92, 0x93, 0x94, 0x95, 0x96, 0x97, 0x98, 0x99, 0x9a: // int binary ops
                let w1 = try readInsn(pc + 1)
                let b = (try getReg(Int(w1 & 0xff))).asInt
                let c = (try getReg(Int((w1 >> 8) & 0xff))).asInt
                switch opcode {
                case 0x90: try setReg(aa, .int(b &+ c))
                case 0x91: try setReg(aa, .int(b &- c))
                case 0x92: try setReg(aa, .int(b &* c))
                case 0x93:
                    if c == 0 { try setReg(aa, .int(0)) }
                    else if b == Int32.min && c == -1 { try setReg(aa, .int(Int32.min)) }
                    else { try setReg(aa, .int(b / c)) }
                case 0x94:
                    if c == 0 || (b == Int32.min && c == -1) { try setReg(aa, .int(0)) }
                    else { try setReg(aa, .int(b % c)) }
                case 0x95: try setReg(aa, .int(b & c))
                case 0x96: try setReg(aa, .int(b | c))
                case 0x97: try setReg(aa, .int(b ^ c))
                case 0x98: try setReg(aa, .int(b &<< (c & 31)))
                case 0x99: try setReg(aa, .int(b &>> (c & 31)))
                default:   try setReg(aa, .int(Int32(bitPattern: UInt32(bitPattern: b) &>> UInt32(c & 31))))
                }
                pc += 2

            case 0x9b, 0x9c, 0x9d, 0x9e, 0x9f, 0xa0, 0xa1, 0xa2, 0xa3, 0xa4, 0xa5: // long binary ops
                let w1 = try readInsn(pc + 1)
                let b = (try getReg(Int(w1 & 0xff))).asLong
                let c = (try getReg(Int((w1 >> 8) & 0xff))).asLong
                switch opcode {
                case 0x9b: try setReg(aa, .long(b &+ c))
                case 0x9c: try setReg(aa, .long(b &- c))
                case 0x9d: try setReg(aa, .long(b &* c))
                case 0x9e: try setReg(aa, .long(c == 0 ? 0 : (b == Int64.min && c == -1 ? Int64.min : b / c)))
                case 0x9f: try setReg(aa, .long(c == 0 || (b == Int64.min && c == -1) ? 0 : b % c))
                case 0xa0: try setReg(aa, .long(b & c))
                case 0xa1: try setReg(aa, .long(b | c))
                case 0xa2: try setReg(aa, .long(b ^ c))
                case 0xa3: try setReg(aa, .long(b &<< (c & 63)))
                case 0xa4: try setReg(aa, .long(b &>> (c & 63)))
                default:   try setReg(aa, .long(Int64(bitPattern: UInt64(bitPattern: b) &>> UInt64(c & 63))))
                }
                pc += 2

            case 0xb0, 0xb1, 0xb2, 0xb3, 0xb4, 0xb5, 0xb6, 0xb7, 0xb8, 0xb9, 0xba: // int/2addr
                let dst = aa & 0x0f
                let src = (aa >> 4) & 0x0f
                let a = (try getReg(dst)).asInt
                let b = (try getReg(src)).asInt
                switch opcode {
                case 0xb0: try setReg(dst, .int(a &+ b))
                case 0xb1: try setReg(dst, .int(a &- b))
                case 0xb2: try setReg(dst, .int(a &* b))
                case 0xb3: try setReg(dst, .int(b == 0 ? 0 : (a == Int32.min && b == -1 ? Int32.min : a / b)))
                case 0xb4: try setReg(dst, .int(b == 0 || (a == Int32.min && b == -1) ? 0 : a % b))
                case 0xb5: try setReg(dst, .int(a & b))
                case 0xb6: try setReg(dst, .int(a | b))
                case 0xb7: try setReg(dst, .int(a ^ b))
                case 0xb8: try setReg(dst, .int(a &<< (b & 31)))
                case 0xb9: try setReg(dst, .int(a &>> (b & 31)))
                default:   try setReg(dst, .int(Int32(bitPattern: UInt32(bitPattern: a) &>> UInt32(b & 31))))
                }
                pc += 1

            case 0xd0...0xe2: // int/lit16 and int/lit8
                let w1 = try readInsn(pc + 1)
                if opcode <= 0xd7 {
                    let dst = aa & 0x0f
                    let src = (aa >> 4) & 0x0f
                    let a = (try getReg(src)).asInt
                    let lit = Int32(Int16(bitPattern: w1))
                    switch opcode {
                    case 0xd0: try setReg(dst, .int(a &+ lit))
                    case 0xd1: try setReg(dst, .int(lit &- a))
                    case 0xd2: try setReg(dst, .int(a &* lit))
                    case 0xd3: try setReg(dst, .int(lit == 0 ? 0 : a / lit))
                    case 0xd4: try setReg(dst, .int(lit == 0 ? 0 : a % lit))
                    case 0xd5: try setReg(dst, .int(a & lit))
                    case 0xd6: try setReg(dst, .int(a | lit))
                    default:   try setReg(dst, .int(a ^ lit))
                    }
                } else {
                    let a = (try getReg(Int(w1 & 0xff))).asInt
                    let lit = Int32(Int8(bitPattern: UInt8((w1 >> 8) & 0xff)))
                    switch opcode {
                    case 0xd8: try setReg(aa, .int(a &+ lit))
                    case 0xd9: try setReg(aa, .int(lit &- a))
                    case 0xda: try setReg(aa, .int(a &* lit))
                    case 0xdb: try setReg(aa, .int(lit == 0 ? 0 : a / lit))
                    case 0xdc: try setReg(aa, .int(lit == 0 ? 0 : a % lit))
                    case 0xdd: try setReg(aa, .int(a & lit))
                    case 0xde: try setReg(aa, .int(a | lit))
                    case 0xdf: try setReg(aa, .int(a ^ lit))
                    case 0xe0: try setReg(aa, .int(a &<< (lit & 31)))
                    case 0xe1: try setReg(aa, .int(a &>> (lit & 31)))
                    default:   try setReg(aa, .int(Int32(bitPattern: UInt32(bitPattern: a) &>> UInt32(lit & 31))))
                    }
                }
                pc += 2

            case 0x1d, 0x1e: // monitor-enter / monitor-exit (no-op in single-threaded interpreter)
                pc += 1

            default:
                throw ExtensionError.unsupportedOpcode(opcode)
            }
        }

        return lastResult
    }
}
