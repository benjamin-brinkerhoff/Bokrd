import Foundation

public struct ApkManifestMetadata: Equatable, Sendable {
    public var packageName: String
    public var versionName: String
    public var versionCode: Int
    public var extensionClass: String?
    public var isNsfw: Bool
    public var signatureSha256: String?

    public init(
        packageName: String,
        versionName: String,
        versionCode: Int,
        extensionClass: String? = nil,
        isNsfw: Bool = false,
        signatureSha256: String? = nil
    ) {
        self.packageName = packageName
        self.versionName = versionName
        self.versionCode = versionCode
        self.extensionClass = extensionClass
        self.isNsfw = isNsfw
        self.signatureSha256 = signatureSha256
    }
}

/// Minimal Android Binary XML (AXML) parser extracting `<manifest>` and Tachiyomi `<meta-data>` attributes.
public enum BinaryXmlParser {
    private static let chunkStringPool: UInt16 = 0x0001
    private static let chunkStartElement: UInt16 = 0x0102

    public static func parseManifest(_ data: Data) -> ApkManifestMetadata {
        let cursor = BinaryCursor(data: data)
        var packageName = ""
        var versionName = "1.0"
        var versionCode = 1
        var extensionClass: String?
        var isNsfw = false
        var strings: [String] = []

        guard data.count >= 8 else {
            return ApkManifestMetadata(packageName: packageName, versionName: versionName, versionCode: versionCode)
        }

        var offset = 8 // skip XML header
        while offset + 8 <= data.count {
            guard let chunkType = try? cursor.readUInt16(at: offset),
                  let headerSize = try? cursor.readUInt16(at: offset + 2),
                  let chunkSize = try? cursor.readUInt32(at: offset + 4),
                  chunkSize >= 8,
                  Int(chunkSize) <= data.count - offset
            else {
                break
            }

            if chunkType == chunkStringPool {
                strings = parseStringPool(data: data, offset: offset)
            } else if chunkType == chunkStartElement, offset + 36 <= data.count {
                let nameIdx = (try? cursor.readUInt32(at: offset + 20)).map(Int.init) ?? -1
                let attrCount = (try? cursor.readUInt16(at: offset + 28)).map(Int.init) ?? 0
                let tagName = (nameIdx >= 0 && nameIdx < strings.count) ? strings[nameIdx] : ""

                var attrs: [String: String] = [:]
                var attrOffset = offset + 36
                for _ in 0..<min(attrCount, 64) {
                    guard attrOffset + 20 <= data.count else { break }
                    let attrNameIdx = Int((try? cursor.readUInt32(at: attrOffset + 4)) ?? 0xffff_ffff)
                    let rawValueIdx = Int((try? cursor.readUInt32(at: attrOffset + 8)) ?? 0xffff_ffff)
                    let typedDataType = data[attrOffset + 15]
                    let typedData = (try? cursor.readUInt32(at: attrOffset + 16)) ?? 0

                    let attrName = (attrNameIdx >= 0 && attrNameIdx < strings.count) ? strings[attrNameIdx] : ""
                    let value: String
                    if rawValueIdx >= 0 && rawValueIdx < strings.count {
                        value = strings[rawValueIdx]
                    } else if typedDataType == 0x10 || typedDataType == 0x11 { // int dec/hex
                        value = String(Int32(bitPattern: typedData))
                    } else if typedDataType == 0x12 { // bool
                        value = typedData != 0 ? "true" : "false"
                    } else {
                        value = ""
                    }
                    if !attrName.isEmpty {
                        attrs[attrName] = value
                    }
                    attrOffset += 20
                }

                if tagName == "manifest" {
                    if let pkg = attrs["package"], !pkg.isEmpty { packageName = pkg }
                    if let ver = attrs["versionName"], !ver.isEmpty { versionName = ver }
                    if let codeStr = attrs["versionCode"], let code = Int(codeStr) { versionCode = code }
                } else if tagName == "meta-data" {
                    let key = attrs["name"] ?? ""
                    let val = attrs["value"] ?? ""
                    if (key == "tachiyomi.extension.class"
                        || key == "tachiyomi.novelextension.class"
                        || key == "tachiyomix.extension.class") && !val.isEmpty
                    {
                        extensionClass = val
                    } else if key == "tachiyomi.extension.nsfw" || key == "tachiyomi.novelextension.nsfw" {
                        isNsfw = (val == "1" || val.lowercased() == "true")
                    }
                }
            }

            let next = offset + Int(chunkSize)
            if next <= offset || headerSize == 0 { break }
            offset = next
        }

        return ApkManifestMetadata(
            packageName: packageName,
            versionName: versionName,
            versionCode: versionCode,
            extensionClass: extensionClass,
            isNsfw: isNsfw
        )
    }

    private static func parseStringPool(data: Data, offset: Int) -> [String] {
        let cursor = BinaryCursor(data: data)
        guard let stringCount = try? cursor.readUInt32(at: offset + 8),
              let flags = try? cursor.readUInt32(at: offset + 16),
              let stringsStart = try? cursor.readUInt32(at: offset + 20)
        else { return [] }

        let isUTF8 = (flags & (1 << 8)) != 0
        var result: [String] = []
        result.reserveCapacity(Int(stringCount))

        for i in 0..<Int(stringCount) {
            guard let relOff = try? cursor.readUInt32(at: offset + 28 + i * 4) else { break }
            let absOff = offset + Int(stringsStart) + Int(relOff)
            guard absOff < data.count else {
                result.append("")
                continue
            }
            if isUTF8 {
                var pos = absOff
                // Skip UTF-16 length and UTF-8 byte length (1 or 2 bytes each)
                if pos < data.count { pos += (data[pos] & 0x80) != 0 ? 2 : 1 }
                if pos < data.count { pos += (data[pos] & 0x80) != 0 ? 2 : 1 }
                let str = (try? cursor.readCString(at: pos)) ?? ""
                result.append(str)
            } else {
                guard let utf16Len = try? cursor.readUInt16(at: absOff) else {
                    result.append("")
                    continue
                }
                let start = absOff + 2
                let byteLen = Int(utf16Len) * 2
                guard start + byteLen <= data.count else {
                    result.append("")
                    continue
                }
                let slice = data[start..<(start + byteLen)]
                result.append(String(data: slice, encoding: .utf16LittleEndian) ?? "")
            }
        }
        return result
    }
}
