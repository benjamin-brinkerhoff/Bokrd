import Foundation
import BokrdExtensionAPI

#if BOKRD_PLUS_JVM
@_silgen_name("bokrd_vm_available")
private func bokrd_vm_available() -> Int32

@_silgen_name("bokrd_vm_start")
private func bokrd_vm_start(
    _ javaHome: UnsafePointer<CChar>?,
    _ classpath: UnsafePointer<CChar>?,
    _ additionalOptions: UnsafePointer<UnsafePointer<CChar>?>?,
    _ optionCount: Int,
    _ error: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?
) -> Int32

@_silgen_name("bokrd_host_load_jar")
private func bokrd_host_load_jar(
    _ packageKey: UnsafePointer<UInt16>?,
    _ packageKeyLength: Int,
    _ jarPath: UnsafePointer<UInt16>?,
    _ jarPathLength: Int,
    _ response: UnsafeMutablePointer<UnsafeMutablePointer<UInt16>?>?,
    _ responseLength: UnsafeMutablePointer<Int>?,
    _ error: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?
) -> Int32

@_silgen_name("bokrd_host_dispatch")
private func bokrd_host_dispatch(
    _ action: UnsafePointer<UInt16>?,
    _ actionLength: Int,
    _ payload: UnsafePointer<UInt16>?,
    _ payloadLength: Int,
    _ response: UnsafeMutablePointer<UnsafeMutablePointer<UInt16>?>?,
    _ responseLength: UnsafeMutablePointer<Int>?,
    _ error: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?
) -> Int32

@_silgen_name("bokrd_host_runtime_info")
private func bokrd_host_runtime_info(
    _ response: UnsafeMutablePointer<UnsafeMutablePointer<UInt16>?>?,
    _ responseLength: UnsafeMutablePointer<Int>?,
    _ error: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?
) -> Int32

@_silgen_name("bokrd_free")
private func bokrd_free(_ memory: UnsafeMutableRawPointer?)
#endif

/// Swift wrapper over the embedded OpenJDK Mobile Zero JVM (`libbokrd-jvm.a`).
///
/// Active only when compiled with `-DBOKRD_PLUS_JVM` (Bokrd+ target).
/// In Bokrd Lite, this compiles cleanly with zero JVM dependencies.
public final class JvmRuntimeBridge: @unchecked Sendable {
    public static let shared = JvmRuntimeBridge()

    private let lock = NSLock()
    private var isStarted = false
    private var startupError: String?

    private init() {}

    /// Returns true when this binary was built with the embedded OpenJDK Mobile Zero runtime.
    public var isCompiledWithJvm: Bool {
        #if BOKRD_PLUS_JVM
        return bokrd_vm_available() != 0
        #else
        return false
        #endif
    }

    /// Location of the bundled Java runtime image inside `BokrdPlus.app/jre`.
    public var bundledJreURL: URL? {
        Bundle.main.resourceURL?.appendingPathComponent("jre", isDirectory: true)
    }

    /// Location of the bundled host runner JAR inside `BokrdPlus.app/bokrd-jvm-host.jar`.
    public var bundledHostJarURL: URL? {
        Bundle.main.resourceURL?.appendingPathComponent("bokrd-jvm-host.jar")
    }

    /// Location of bundled runtime dependency JARs inside `BokrdPlus.app/lib`.
    public var bundledLibDirURL: URL? {
        Bundle.main.resourceURL?.appendingPathComponent("lib", isDirectory: true)
    }

    private func buildClasspath(hostJar: URL) -> String {
        var entries: [String] = [hostJar.path]
        if let libDir = bundledLibDirURL,
           let items = try? FileManager.default.contentsOfDirectory(
               at: libDir,
               includingPropertiesForKeys: nil,
               options: [.skipsHiddenFiles]
           ) {
            let jars = items
                .filter { $0.pathExtension.lowercased() == "jar" }
                .sorted { $0.lastPathComponent < $1.lastPathComponent }
                .map(\.path)
            entries.append(contentsOf: jars)
        }
        return entries.joined(separator: ":")
    }

    /// Ensures the embedded JVM is initialized and returns a JSON status string.
    public func ensureStarted() throws -> String {
        try lock.withLock {
            #if BOKRD_PLUS_JVM
            if isStarted {
                return try runtimeInfoUnlocked()
            }
            if let err = startupError {
                throw ExtensionError.parseError("JVM failed to start: \(err)")
            }
            guard let jreURL = bundledJreURL, FileManager.default.fileExists(atPath: jreURL.path) else {
                let msg = "Bundled Java runtime image (jre/) not found in app bundle."
                startupError = msg
                throw ExtensionError.parseError(msg)
            }
            guard let hostJar = bundledHostJarURL, FileManager.default.fileExists(atPath: hostJar.path) else {
                let msg = "Bundled bokrd-jvm-host.jar not found in app bundle."
                startupError = msg
                throw ExtensionError.parseError(msg)
            }
            let classpath = buildClasspath(hostJar: hostJar)
            var cError: UnsafeMutablePointer<CChar>?
            let status: Int32 = jreURL.path.withCString { homePtr in
                classpath.withCString { cpPtr in
                    bokrd_vm_start(homePtr, cpPtr, nil, 0, &cError)
                }
            }
            if status != 0 {
                let message = cError.map { String(cString: $0) } ?? "JNI_CreateJavaVM failed (status \(status))"
                if let cError { bokrd_free(cError) }
                startupError = message
                throw ExtensionError.parseError("JVM startup failed: \(message)")
            }
            isStarted = true
            return try runtimeInfoUnlocked()
            #else
            throw ExtensionError.missingNativeClass("OpenJDK Mobile Zero JVM is only included in Bokrd+ builds.")
            #endif
        }
    }

    /// Loads an extension JAR file into an isolated `URLClassLoader` inside the embedded JVM.
    public func loadExtensionJar(packageKey: String, jarURL: URL) throws -> String {
        _ = try ensureStarted()
        #if BOKRD_PLUS_JVM
        guard FileManager.default.fileExists(atPath: jarURL.path) else {
            throw ExtensionError.malformedPackage("Extension JAR missing at \(jarURL.path)")
        }
        return try callUTF16(operationName: "loadExtensionJar") { outPtr, outLen, errPtr in
            let keyUnits = Array(packageKey.utf16)
            let pathUnits = Array(jarURL.path.utf16)
            return keyUnits.withUnsafeBufferPointer { keyBuf in
                pathUnits.withUnsafeBufferPointer { pathBuf in
                    bokrd_host_load_jar(
                        keyBuf.baseAddress, keyBuf.count,
                        pathBuf.baseAddress, pathBuf.count,
                        outPtr, outLen, errPtr
                    )
                }
            }
        }
        #else
        throw ExtensionError.missingNativeClass("Bokrd+ JVM runtime required to load .jar extensions.")
        #endif
    }

    /// Dispatches a JSON request to `app.bokrd.jvmhost.BokrdHostBridge.dispatch`.
    public func dispatch(action: String, payloadJSON: String) throws -> String {
        _ = try ensureStarted()
        #if BOKRD_PLUS_JVM
        return try callUTF16(operationName: "dispatch(\(action))") { outPtr, outLen, errPtr in
            let actionUnits = Array(action.utf16)
            let payloadUnits = Array(payloadJSON.utf16)
            return actionUnits.withUnsafeBufferPointer { actionBuf in
                payloadUnits.withUnsafeBufferPointer { payloadBuf in
                    bokrd_host_dispatch(
                        actionBuf.baseAddress, actionBuf.count,
                        payloadBuf.baseAddress, payloadBuf.count,
                        outPtr, outLen, errPtr
                    )
                }
            }
        }
        #else
        throw ExtensionError.missingNativeClass("Bokrd+ JVM runtime required for action=\(action).")
        #endif
    }

    /// Queries `app.bokrd.jvmhost.BokrdHostBridge.runtimeInfo()`.
    public func runtimeInfo() throws -> String {
        try ensureStarted()
    }

    #if BOKRD_PLUS_JVM
    private func runtimeInfoUnlocked() throws -> String {
        try callUTF16(operationName: "runtimeInfo") { outPtr, outLen, errPtr in
            bokrd_host_runtime_info(outPtr, outLen, errPtr)
        }
    }

    private func callUTF16(
        operationName: String,
        _ invoke: (
            UnsafeMutablePointer<UnsafeMutablePointer<UInt16>?>,
            UnsafeMutablePointer<Int>,
            UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>
        ) -> Int32
    ) throws -> String {
        var outPtr: UnsafeMutablePointer<UInt16>?
        var outLen: Int = 0
        var errPtr: UnsafeMutablePointer<CChar>?
        let status = invoke(&outPtr, &outLen, &errPtr)
        defer {
            if let outPtr { bokrd_free(outPtr) }
            if let errPtr { bokrd_free(errPtr) }
        }
        if status != 0 {
            let message = errPtr.map { String(cString: $0) } ?? "JVM call failed (status \(status))"
            throw ExtensionError.parseError("\(operationName): \(message)")
        }
        guard let outPtr else { return "" }
        let buffer = UnsafeBufferPointer(start: outPtr, count: outLen)
        return String(utf16CodeUnits: buffer.baseAddress!, count: buffer.count)
    }
    #endif
}
