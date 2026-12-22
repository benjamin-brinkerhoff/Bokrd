import XCTest
@testable import BokrdDexVM
import BokrdExtensionAPI

final class DexVMTests: XCTestCase {
    func testRejectsMissingManifestAsMalformedPackage() throws {
        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent("bad-\(UUID().uuidString).apk")
        defer { try? FileManager.default.removeItem(at: tempURL) }
        try Data([0x00, 0x01, 0x02, 0x03]).write(to: tempURL)

        XCTAssertThrowsError(try ApkReader.read(apkURL: tempURL)) { error in
            guard case ExtensionError.malformedPackage = error else {
                return XCTFail("Expected ExtensionError.malformedPackage, got \(error)")
            }
        }
    }

    func testInterpreterEnforcesExecutionBudgetOnInfiniteLoop() throws {
        // Minimal hand-built code item: goto +0 (infinite loop)
        let loopCode = DexCodeItem(
            registersSize: 1,
            insSize: 0,
            outsSize: 0,
            instructions: [0x0028], // goto 0
            tries: []
        )
        let method = DexMethodRef(className: "LTest;", name: "spin", descriptor: "()V", parameterCount: 0, returnType: "V")
        let cls = DexClassDef(
            className: "LTest;",
            superClassName: "Ljava/lang/Object;",
            interfaces: [],
            accessFlags: 1,
            staticFields: [],
            instanceFields: [],
            directMethods: [DexEncodedMethod(method: method, accessFlags: 0x09, code: loopCode)],
            virtualMethods: []
        )
        let dex = DexFile(strings: [], types: [], fields: [], methods: [method], classes: ["LTest;": cls])
        let vm = DexInterpreter(instructionBudget: 25)
        vm.load(dexFiles: [dex])

        XCTAssertThrowsError(
            try vm.invoke(target: nil, className: "LTest;", methodName: "spin", descriptor: "()V", args: [])
        ) { error in
            guard case ExtensionError.executionLimitExceeded(let budget) = error else {
                return XCTFail("Expected executionLimitExceeded, got \(error)")
            }
            XCTAssertEqual(budget, 25)
        }
    }

    func testInterpreterExecutesArithmeticAndReturn() throws {
        // const/4 v0, 6; add-int/lit8 v0, v0, 7; return v0
        let code = DexCodeItem(
            registersSize: 1,
            insSize: 0,
            outsSize: 0,
            instructions: [
                0x6012, // const/4 v0, 6
                0x00d8, 0x0700, // add-int/lit8 v0, v0, 7
                0x000f  // return v0
            ],
            tries: []
        )
        let method = DexMethodRef(className: "LMath;", name: "calc", descriptor: "()I", parameterCount: 0, returnType: "I")
        let cls = DexClassDef(
            className: "LMath;",
            superClassName: "Ljava/lang/Object;",
            interfaces: [],
            accessFlags: 1,
            staticFields: [],
            instanceFields: [],
            directMethods: [DexEncodedMethod(method: method, accessFlags: 0x09, code: code)],
            virtualMethods: []
        )
        let dex = DexFile(strings: [], types: [], fields: [], methods: [method], classes: ["LMath;": cls])
        let vm = DexInterpreter()
        vm.load(dexFiles: [dex])

        let result = try vm.invoke(target: nil, className: "LMath;", methodName: "calc", descriptor: "()I", args: [])
        XCTAssertEqual(result.asInt, 13)
    }

    func testDexHeaderRejectsInvalidMagic() {
        let garbage = Data(repeating: 0x41, count: 120)
        XCTAssertThrowsError(try DexFile.parse(garbage)) { error in
            guard case ExtensionError.malformedPackage = error else {
                return XCTFail("Expected malformedPackage, got \(error)")
            }
        }
    }
}
