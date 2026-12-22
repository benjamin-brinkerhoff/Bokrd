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

        if let (encoded, dex) = resolveMethod(className: lookupClass, name: methodName, descriptor: descriptor),
           let code = encoded.code
        {
            let fullArgs = receiver.map { [.object($0)] + args } ?? args
            return try execute(code: code, method: encoded.method, dex: dex, args: fullArgs)
        }

        if let bridge = findBridge(for: lookupClass) ?? findBridge(for: className) {
            if let receiver {
                return try bridge.invokeVirtual(target: receiver, methodName: methodName, descriptor: descriptor, args: args, interpreter: self)
            }
            return try bridge.invokeStatic(className: className, methodName: methodName, descriptor: descriptor, args: args, interpreter: self)
        }

        throw ExtensionError.missingNativeClass("\(lookupClass).\(methodName)\(descriptor)")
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

            case 0x16: // const-wide/16
                try setReg(aa, .long(Int64(Int16(bitPattern: try readInsn(pc + 1)))))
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

            case 0x27: // throw
                let val = try getReg(aa)
                let msg = val.asString ?? val.asObject?.className ?? "DexException"
                try throwOrHandle(ExtensionError.parseError(msg))

            case 0x28: // goto
                try safeJump(Int(Int8(bitPattern: UInt8(aa))))

            case 0x29: // goto/16
                try safeJump(Int(Int16(bitPattern: try readInsn(pc + 1))))

            case 0x32, 0x33, 0x34, 0x35, 0x36, 0x37: // if-eq..if-le
                let a = (try getReg(aa & 0x0f)).asInt
                let b = (try getReg((aa >> 4) & 0x0f)).asInt
                let offset = Int(Int16(bitPattern: try readInsn(pc + 1)))
                let cond: Bool
                switch opcode {
                case 0x32: cond = a == b
                case 0x33: cond = a != b
                case 0x34: cond = a < b
                case 0x35: cond = a >= b
                case 0x36: cond = a > b
                default:   cond = a <= b
                }
                if cond { try safeJump(offset) } else { pc += 2 }

            case 0x38, 0x39, 0x3a, 0x3b, 0x3c, 0x3d: // if-eqz..if-lez
                let val = try getReg(aa)
                let a = val.asInt
                let isNull = val.isNull
                let offset = Int(Int16(bitPattern: try readInsn(pc + 1)))
                let cond: Bool
                switch opcode {
                case 0x38: cond = isNull || a == 0
                case 0x39: cond = !isNull && a != 0
                case 0x3a: cond = a < 0
                case 0x3b: cond = a >= 0
                case 0x3c: cond = a > 0
                default:   cond = a <= 0
                }
                if cond { try safeJump(offset) } else { pc += 2 }

            case 0x44, 0x45, 0x46: // aget, aget-wide, aget-object
                let w1 = try readInsn(pc + 1)
                let arrReg = Int(w1 & 0xff)
                let idxReg = Int((w1 >> 8) & 0xff)
                if let arr = (try getReg(arrReg)).asObject as? DexArrayObject {
                    let i = Int((try getReg(idxReg)).asInt)
                    try setReg(aa, (i >= 0 && i < arr.elements.count) ? arr.elements[i] : .int(0))
                }
                pc += 2

            case 0x4b, 0x4c, 0x4d: // aput, aput-wide, aput-object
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

            case 0x52, 0x53, 0x54, 0x55: // iget, iget-wide, iget-object, iget-boolean
                let dst = aa & 0x0f
                let objReg = (aa >> 4) & 0x0f
                let fieldIdx = Int(try readInsn(pc + 1))
                if let dex, fieldIdx < dex.fields.count, let inst = (try getReg(objReg)).asObject as? DexClassInstance {
                    try setReg(dst, inst.fields[dex.fields[fieldIdx].name] ?? .int(0))
                }
                pc += 2

            case 0x59, 0x5a, 0x5b, 0x5c: // iput, iput-wide, iput-object, iput-boolean
                let src = aa & 0x0f
                let objReg = (aa >> 4) & 0x0f
                let fieldIdx = Int(try readInsn(pc + 1))
                if let dex, fieldIdx < dex.fields.count, let inst = (try getReg(objReg)).asObject as? DexClassInstance {
                    inst.fields[dex.fields[fieldIdx].name] = try getReg(src)
                }
                pc += 2

            case 0x60, 0x61, 0x62, 0x63: // sget*
                let fieldIdx = Int(try readInsn(pc + 1))
                if let dex, fieldIdx < dex.fields.count {
                    let ref = dex.fields[fieldIdx]
                    let key = "\(ref.className).\(ref.name)"
                    if let cached = staticFields[key] {
                        try setReg(aa, cached)
                    } else if let bridge = findBridge(for: ref.className),
                              let val = try bridge.getStaticField(className: ref.className, fieldName: ref.name, descriptor: ref.typeDescriptor)
                    {
                        try setReg(aa, val)
                    } else {
                        try setReg(aa, .int(0))
                    }
                }
                pc += 2

            case 0x67, 0x68, 0x69, 0x6a: // sput*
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
                        }
                    } catch {
                        try throwOrHandle(error)
                        continue
                    }
                }
                pc += 3

            case 0x1f: // check-cast (no-op stub for v1)
                pc += 2

            case 0x20: // instance-of
                let dst = aa & 0x0f
                let src = (aa >> 4) & 0x0f
                let typeIdx = Int(try readInsn(pc + 1))
                let targetType = (dex != nil && typeIdx < dex!.types.count) ? dex!.types[typeIdx] : ""
                try setReg(dst, .bool((try getReg(src)).asObject?.className == targetType))
                pc += 2

            case 0x90, 0x91, 0x92, 0x93, 0x94: // add/sub/mul/div/rem-int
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
                default:
                    if c == 0 || (b == Int32.min && c == -1) { try setReg(aa, .int(0)) }
                    else { try setReg(aa, .int(b % c)) }
                }
                pc += 2

            case 0xb0, 0xb1, 0xb2: // add/sub/mul-int/2addr
                let dst = aa & 0x0f
                let src = (aa >> 4) & 0x0f
                let a = (try getReg(dst)).asInt
                let b = (try getReg(src)).asInt
                switch opcode {
                case 0xb0: try setReg(dst, .int(a &+ b))
                case 0xb1: try setReg(dst, .int(a &- b))
                default:   try setReg(dst, .int(a &* b))
                }
                pc += 1

            case 0xd0, 0xd8: // add-int/lit16, add-int/lit8
                let w1 = try readInsn(pc + 1)
                if opcode == 0xd0 {
                    let dst = aa & 0x0f
                    let src = (aa >> 4) & 0x0f
                    let lit = Int32(Int16(bitPattern: w1))
                    try setReg(dst, .int((try getReg(src)).asInt &+ lit))
                } else {
                    let src = Int(w1 & 0xff)
                    let lit = Int32(Int8(bitPattern: UInt8((w1 >> 8) & 0xff)))
                    try setReg(aa, .int((try getReg(src)).asInt &+ lit))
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
