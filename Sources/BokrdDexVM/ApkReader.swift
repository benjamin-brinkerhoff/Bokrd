import Foundation
import ZIPFoundation
import BokrdExtensionAPI
#if canImport(CryptoKit)
import CryptoKit
#endif

public struct ApkArchive: Sendable {
    public let manifest: ApkManifestMetadata
    public let dexFiles: [DexFile]
    public let hasNativeLibraries: Bool
    public let nativeLibraryNames: [String]
}

public enum ApkReader {
    /// Extracts AndroidManifest.xml, all `classes*.dex` files (multi-dex), native `.so` listing,
    /// and a SHA-256 fingerprint of signing certificate metadata (`META-INF/*.RSA|DSA|EC`).
    public static func read(apkURL: URL) throws -> ApkArchive {
        guard let archive = Archive(url: apkURL, accessMode: .read) else {
            throw ExtensionError.malformedPackage("Unable to open APK ZIP archive at \(apkURL.lastPathComponent)")
        }

        var manifestData: Data?
        var dexEntries: [(String, Entry)] = []
        var nativeLibs: [String] = []
        var certEntries: [Entry] = []

        for entry in archive {
            let path = entry.path
            if path == "AndroidManifest.xml" {
                manifestData = try extract(entry: entry, from: archive)
            } else if path.hasPrefix("classes") && path.hasSuffix(".dex") && !path.contains("/") {
                dexEntries.append((path, entry))
            } else if path.hasPrefix("lib/") && path.hasSuffix(".so") {
                nativeLibs.append(path)
            } else if path.hasPrefix("META-INF/") && (path.hasSuffix(".RSA") || path.hasSuffix(".DSA") || path.hasSuffix(".EC")) {
                certEntries.append(entry)
            }
        }

        guard let manifestData else {
            throw ExtensionError.malformedPackage("APK is missing AndroidManifest.xml")
        }

        guard !dexEntries.isEmpty else {
            throw ExtensionError.malformedPackage("APK contains no classes.dex bytecode files")
        }

        func dexOrder(_ name: String) -> Int {
            let trimmed = name.replacingOccurrences(of: "classes", with: "").replacingOccurrences(of: ".dex", with: "")
            return trimmed.isEmpty ? 1 : (Int(trimmed) ?? Int.max)
        }
        dexEntries.sort { dexOrder($0.0) < dexOrder($1.0) }
        let dexFiles = try dexEntries.map { _, entry in
            let data = try extract(entry: entry, from: archive)
            return try DexFile.parse(data)
        }

        var manifest = BinaryXmlParser.parseManifest(manifestData)
        certEntries.sort { $0.path < $1.path }
        if let certEntry = certEntries.first, let certData = try? extract(entry: certEntry, from: archive) {
            manifest.signatureSha256 = sha256Hex(certData)
        }

        return ApkArchive(
            manifest: manifest,
            dexFiles: dexFiles,
            hasNativeLibraries: !nativeLibs.isEmpty,
            nativeLibraryNames: nativeLibs
        )
    }

    private static func extract(entry: Entry, from archive: Archive) throws -> Data {
        var data = Data()
        do {
            _ = try archive.extract(entry) { chunk in
                data.append(chunk)
            }
        } catch {
            throw ExtensionError.malformedPackage("Failed to extract '\(entry.path)': \(error.localizedDescription)")
        }
        return data
    }

    private static func sha256Hex(_ data: Data) -> String {
        #if canImport(CryptoKit)
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: "%02x", $0) }.joined()
        #else
        // Simple deterministic fallback fingerprint for Linux tests without CryptoKit
        var hash: UInt64 = 1469598103934665603
        for byte in data {
            hash ^= UInt64(byte)
            hash &*= 1099511628211
        }
        return String(format: "%016llx", hash)
        #endif
    }
}
