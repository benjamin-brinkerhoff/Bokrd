import Foundation
#if canImport(zlib)
import zlib
#endif

/// Pure-Swift decoder for Mihon/Tadami's `NetworkExtensionStore` format:
/// - `index.pb` / `index.pb.gz` (gzip-compressed protobuf)
/// - `index.json` (proto3-JSON object with `extensionList`)
public struct ProtoExtensionStore: Sendable {
    public struct Source: Sendable {
        public let id: Int64
        public let name: String
        public let language: String
        public let homeUrl: String
    }

    public struct Resources: Sendable {
        public let apkUrl: String
        public let iconUrl: String
        public let jarUrl: String?
    }

    public struct Extension: Sendable {
        public let name: String
        public let packageName: String
        public let resources: Resources
        public let extensionLib: String
        public let versionCode: Int64
        public let versionName: String
        public let contentWarning: Int // 0=UNSPECIFIED, 1=SAFE, 2=MIXED, 3=NSFW
        public let sources: [Source]
    }

    public let name: String
    public let badgeLabel: String
    public let signingKey: String
    public let extensions: [Extension]
    public let extensionListUrl: String?
}

public enum ProtoStoreDecoder {
    /// Decompresses gzip data if magic bytes match `0x1f 0x8b`, otherwise returns input unchanged.
    public static func gunzipIfNeeded(_ data: Data) -> Data {
        guard data.count >= 2, data[data.startIndex] == 0x1f, data[data.startIndex + 1] == 0x8b else {
            return data
        }
        #if canImport(zlib)
        var stream = z_stream()
        var status = inflateInit2_(&stream, 16 + MAX_WBITS, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size))
        guard status == Z_OK else { return data }
        defer { inflateEnd(&stream) }

        var output = Data()
        let chunkSize = 64 * 1024
        var buffer = [UInt8](repeating: 0, count: chunkSize)

        let success: Bool = data.withUnsafeBytes { rawPtr in
            guard let baseAddress = rawPtr.bindMemory(to: Bytef.self).baseAddress else { return false }
            stream.next_in = UnsafeMutablePointer<Bytef>(mutating: baseAddress)
            stream.avail_in = uInt(data.count)

            repeat {
                let wrote: Int = buffer.withUnsafeMutableBytes { outPtr in
                    stream.next_out = outPtr.bindMemory(to: Bytef.self).baseAddress
                    stream.avail_out = uInt(chunkSize)
                    status = inflate(&stream, Z_NO_FLUSH)
                    return chunkSize - Int(stream.avail_out)
                }
                if wrote > 0 {
                    output.append(buffer, count: wrote)
                }
            } while status == Z_OK

            return status == Z_STREAM_END
        }
        return success ? output : data
        #else
        return data
        #endif
    }

    /// Decodes a `NetworkExtensionStore` from either `index.pb` (gzipped or raw protobuf) or `index.json` (proto3-JSON).
    public static func decode(_ data: Data) -> ProtoExtensionStore? {
        let raw = gunzipIfNeeded(data)
        guard !raw.isEmpty else { return nil }
        let first = raw[raw.startIndex]
        if first == UInt8(ascii: "{") {
            return decodeProto3JSON(raw)
        }
        if first == UInt8(ascii: "[") {
            return nil // Legacy JSON array handled by array decoders
        }
        return decodeProtobuf(raw)
    }

    // MARK: - Proto3-JSON

    private static func decodeProto3JSON(_ data: Data) -> ProtoExtensionStore? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        guard root["extensionList"] != nil || root["extensionListUrl"] != nil else { return nil }

        let name = root["name"] as? String ?? ""
        let badge = root["badgeLabel"] as? String ?? ""
        let signingKey = root["signingKey"] as? String ?? ""
        let listUrl = root["extensionListUrl"] as? String

        var extensions: [ProtoExtensionStore.Extension] = []
        if let listObj = root["extensionList"] as? [String: Any],
           let extArr = listObj["extensions"] as? [[String: Any]]
        {
            extensions = extArr.compactMap(parseExtensionJSON)
        }
        return ProtoExtensionStore(name: name, badgeLabel: badge, signingKey: signingKey, extensions: extensions, extensionListUrl: listUrl)
    }

    private static func parseExtensionJSON(_ dict: [String: Any]) -> ProtoExtensionStore.Extension? {
        guard let pkg = dict["packageName"] as? String,
              let name = dict["name"] as? String
        else { return nil }

        let resDict = dict["resources"] as? [String: Any] ?? [:]
        let resources = ProtoExtensionStore.Resources(
            apkUrl: resDict["apkUrl"] as? String ?? "",
            iconUrl: resDict["iconUrl"] as? String ?? "",
            jarUrl: resDict["jarUrl"] as? String
        )

        let versionCode: Int64
        if let num = dict["versionCode"] as? Int64 {
            versionCode = num
        } else if let num = dict["versionCode"] as? Int {
            versionCode = Int64(num)
        } else if let str = dict["versionCode"] as? String, let parsed = Int64(str) {
            versionCode = parsed
        } else {
            versionCode = 1
        }

        let contentWarning: Int
        if let cwInt = dict["contentWarning"] as? Int {
            contentWarning = cwInt
        } else if let cwStr = dict["contentWarning"] as? String {
            switch cwStr {
            case "CONTENT_WARNING_SAFE", "SAFE": contentWarning = 1
            case "CONTENT_WARNING_MIXED", "MIXED": contentWarning = 2
            case "CONTENT_WARNING_NSFW", "NSFW": contentWarning = 3
            default: contentWarning = 0
            }
        } else {
            contentWarning = 0
        }

        let sources: [ProtoExtensionStore.Source] = (dict["sources"] as? [[String: Any]] ?? []).compactMap { s in
            let sName = s["name"] as? String ?? name
            let lang = s["language"] as? String ?? "en"
            let homeUrl = s["homeUrl"] as? String ?? ""
            let id: Int64
            if let v = s["id"] as? Int64 { id = v }
            else if let v = s["id"] as? Int { id = Int64(v) }
            else if let str = s["id"] as? String, let v = Int64(str) { id = v }
            else { id = 0 }
            return ProtoExtensionStore.Source(id: id, name: sName, language: lang, homeUrl: homeUrl)
        }

        return ProtoExtensionStore.Extension(
            name: name,
            packageName: pkg,
            resources: resources,
            extensionLib: dict["extensionLib"] as? String ?? "",
            versionCode: versionCode,
            versionName: dict["versionName"] as? String ?? "1.0.0",
            contentWarning: contentWarning,
            sources: sources
        )
    }

    // MARK: - Protobuf Wire Format

    private static func decodeProtobuf(_ data: Data) -> ProtoExtensionStore? {
        var reader = ProtoReader(bytes: [UInt8](data))
        var name = ""
        var badge = ""
        var signingKey = ""
        var extensions: [ProtoExtensionStore.Extension] = []
        var listUrl: String?

        while let (field, wire) = reader.readTag() {
            switch (field, wire) {
            case (1, 2): name = reader.readString() ?? ""
            case (2, 2): badge = reader.readString() ?? ""
            case (3, 2): signingKey = reader.readString() ?? ""
            case (101, 2):
                if let sub = reader.readBytes() {
                    extensions.append(contentsOf: parseExtensionListProto(sub))
                }
            case (102, 2): listUrl = reader.readString()
            default:
                if !reader.skip(wireType: wire) { return nil }
            }
        }

        if extensions.isEmpty && listUrl == nil {
            // Fallback: payload may be a bare ExtensionList message
            let bare = parseExtensionListProto([UInt8](data))
            if bare.isEmpty { return nil }
            return ProtoExtensionStore(name: name, badgeLabel: badge, signingKey: signingKey, extensions: bare, extensionListUrl: nil)
        }
        return ProtoExtensionStore(name: name, badgeLabel: badge, signingKey: signingKey, extensions: extensions, extensionListUrl: listUrl)
    }

    private static func parseExtensionListProto(_ bytes: [UInt8]) -> [ProtoExtensionStore.Extension] {
        var reader = ProtoReader(bytes: bytes)
        var list: [ProtoExtensionStore.Extension] = []
        while let (field, wire) = reader.readTag() {
            if field == 1, wire == 2, let sub = reader.readBytes(), let ext = parseExtensionProto(sub) {
                list.append(ext)
            } else if !reader.skip(wireType: wire) {
                break
            }
        }
        return list
    }

    private static func parseExtensionProto(_ bytes: [UInt8]) -> ProtoExtensionStore.Extension? {
        var reader = ProtoReader(bytes: bytes)
        var name = ""
        var pkg = ""
        var resources = ProtoExtensionStore.Resources(apkUrl: "", iconUrl: "", jarUrl: nil)
        var extLib = ""
        var versionCode: Int64 = 1
        var versionName = "1.0.0"
        var contentWarning = 0
        var sources: [ProtoExtensionStore.Source] = []

        while let (field, wire) = reader.readTag() {
            switch (field, wire) {
            case (1, 2): name = reader.readString() ?? ""
            case (2, 2): pkg = reader.readString() ?? ""
            case (3, 2):
                if let sub = reader.readBytes() {
                    resources = parseResourcesProto(sub)
                }
            case (4, 2): extLib = reader.readString() ?? ""
            case (5, 0): versionCode = Int64(bitPattern: reader.readVarint() ?? 1)
            case (6, 2): versionName = reader.readString() ?? "1.0.0"
            case (7, 0): contentWarning = Int(reader.readVarint() ?? 0)
            case (8, 2):
                if let sub = reader.readBytes(), let src = parseSourceProto(sub) {
                    sources.append(src)
                }
            default:
                if !reader.skip(wireType: wire) { break }
            }
        }

        guard !pkg.isEmpty else { return nil }
        return ProtoExtensionStore.Extension(
            name: name.isEmpty ? pkg : name,
            packageName: pkg,
            resources: resources,
            extensionLib: extLib,
            versionCode: versionCode,
            versionName: versionName,
            contentWarning: contentWarning,
            sources: sources
        )
    }

    private static func parseResourcesProto(_ bytes: [UInt8]) -> ProtoExtensionStore.Resources {
        var reader = ProtoReader(bytes: bytes)
        var apkUrl = ""
        var iconUrl = ""
        var jarUrl: String?
        while let (field, wire) = reader.readTag() {
            switch (field, wire) {
            case (1, 2): apkUrl = reader.readString() ?? ""
            case (2, 2): iconUrl = reader.readString() ?? ""
            case (501, 2): jarUrl = reader.readString()
            default:
                if !reader.skip(wireType: wire) { break }
            }
        }
        return ProtoExtensionStore.Resources(apkUrl: apkUrl, iconUrl: iconUrl, jarUrl: jarUrl)
    }

    private static func parseSourceProto(_ bytes: [UInt8]) -> ProtoExtensionStore.Source? {
        var reader = ProtoReader(bytes: bytes)
        var id: Int64 = 0
        var name = ""
        var lang = "en"
        var homeUrl = ""
        while let (field, wire) = reader.readTag() {
            switch (field, wire) {
            case (1, 0): id = Int64(bitPattern: reader.readVarint() ?? 0)
            case (2, 2): name = reader.readString() ?? ""
            case (3, 2): lang = reader.readString() ?? "en"
            case (4, 2): homeUrl = reader.readString() ?? ""
            default:
                if !reader.skip(wireType: wire) { break }
            }
        }
        return ProtoExtensionStore.Source(id: id, name: name, language: lang, homeUrl: homeUrl)
    }
}

private struct ProtoReader {
    let bytes: [UInt8]
    var index: Int = 0

    mutating func readVarint() -> UInt64? {
        var result: UInt64 = 0
        var shift: UInt64 = 0
        while index < bytes.count {
            let byte = bytes[index]
            index += 1
            result |= UInt64(byte & 0x7f) << shift
            if (byte & 0x80) == 0 { return result }
            shift += 7
            if shift >= 70 { return nil }
        }
        return nil
    }

    mutating func readTag() -> (Int, Int)? {
        guard index < bytes.count, let raw = readVarint() else { return nil }
        let field = Int(raw >> 3)
        let wire = Int(raw & 0x07)
        guard field > 0 else { return nil }
        return (field, wire)
    }

    mutating func readBytes() -> [UInt8]? {
        guard let length = readVarint() else { return nil }
        let len = Int(length)
        guard len >= 0, len <= bytes.count - index else { return nil }
        let slice = Array(bytes[index..<(index + len)])
        index += len
        return slice
    }

    mutating func readString() -> String? {
        guard let raw = readBytes() else { return nil }
        return String(decoding: raw, as: UTF8.self)
    }

    mutating func skip(wireType: Int) -> Bool {
        switch wireType {
        case 0: return readVarint() != nil
        case 1:
            guard 8 <= bytes.count - index else { return false }
            index += 8
            return true
        case 2: return readBytes() != nil
        case 5:
            guard 4 <= bytes.count - index else { return false }
            index += 4
            return true
        default: return false
        }
    }
}
