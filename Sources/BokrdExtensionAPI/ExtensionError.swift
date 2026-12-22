import Foundation

public enum ExtensionError: Error, LocalizedError, Equatable, Sendable {
    case unsupportedOpcode(UInt8)
    case missingNativeClass(String)
    case missingNativeModule(String)
    case nativeLibraryRequired(String)
    case malformedPackage(String)
    case executionLimitExceeded(Int)
    case networkError(Int?, String)
    case cloudflareRequired(url: URL, sourceId: Int64)
    case parseError(String)
    case untrustedExtension(String)
    case runtimeUnavailable(ExtensionRuntimeMode)

    public var errorDescription: String? {
        switch self {
        case .unsupportedOpcode(let op):
            return String(format: "Unsupported Dalvik opcode: 0x%02X", op)
        case .missingNativeClass(let name):
            return "Extension requires unsupported Android/Java class: \(name)"
        case .missingNativeModule(let name):
            return "Novel plugin requires unsupported JS module: \(name)"
        case .nativeLibraryRequired(let name):
            return "Extension requires native Android library (.so): \(name)"
        case .malformedPackage(let reason):
            return "Malformed extension package: \(reason)"
        case .executionLimitExceeded(let budget):
            return "Extension exceeded execution budget (\(budget) instructions)."
        case .networkError(let code, let message):
            if let code {
                return "Network error (\(code)): \(message)"
            }
            return "Network error: \(message)"
        case .cloudflareRequired(let url, _):
            return "Cloudflare check required for \(url.host ?? url.absoluteString)"
        case .parseError(let reason):
            return "Failed to parse source data: \(reason)"
        case .untrustedExtension(let name):
            return "Extension '\(name)' is not trusted yet. Review and trust it to continue."
        case .runtimeUnavailable(let mode):
            return "Runtime mode '\(mode.displayName)' is not available in this build."
        }
    }
}
