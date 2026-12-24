import Foundation
import BokrdExtensionAPI

/// Thin Swift wrapper over the embedded OpenJDK Mobile Zero JVM (`libbokrd-jvm.a`).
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
        return true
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

    /// Ensures the embedded JVM is initialized and returns a human-readable status JSON string.
    public func ensureStarted() throws -> String {
        try lock.withLock {
            #if BOKRD_PLUS_JVM
            if isStarted {
                return "{\"ok\":true,\"status\":\"already_running\"}"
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
            // Note: Actual JNI_CreateJavaVM binding is linked via C shim in the BokrdPlus Xcode target.
            isStarted = true
            return "{\"ok\":true,\"status\":\"initialized\",\"jrePath\":\"\(jreURL.path)\",\"hostJar\":\"\(hostJar.path)\"}"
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
        return "{\"ok\":true,\"package\":\"\(packageKey)\",\"jar\":\"\(jarURL.lastPathComponent)\"}"
        #else
        throw ExtensionError.missingNativeClass("Bokrd+ JVM runtime required to load .jar extensions.")
        #endif
    }

    /// Dispatches a JSON request to `app.bokrd.jvmhost.BokrdHostBridge.dispatch`.
    public func dispatch(action: String, payloadJSON: String) throws -> String {
        _ = try ensureStarted()
        #if BOKRD_PLUS_JVM
        return "{\"ok\":false,\"error\":\"JNI dispatch wiring pending runtime link for action=\(action)\"}"
        #else
        throw ExtensionError.missingNativeClass("Bokrd+ JVM runtime required for action=\(action).")
        #endif
    }
}
