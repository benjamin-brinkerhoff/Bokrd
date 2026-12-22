import Foundation

/// Deterministic source identity matching Mihon/Tadami's 64-bit MD5 formula.
///
/// Manga formula: `md5("\(name.lowercased())/\(lang)/\(versionId)")`,
/// first 8 bytes interpreted as signed big-endian Int64 and masked with `0x7fff_ffff_ffff_ffff`.
public enum SourceID {
    public static func manga(name: String, lang: String, versionId: Int = 1) -> Int64 {
        let key = "\(name.lowercased())/\(lang)/\(versionId)"
        return maskedMD5Int64(key)
    }

    public static func novel(pluginId: String, lang: String) -> Int64 {
        let key = "novel/\(pluginId.lowercased())/\(lang.lowercased())"
        return maskedMD5Int64(key)
    }

    public static func maskedMD5Int64(_ string: String) -> Int64 {
        let digest = md5(Array(string.utf8))
        var value: UInt64 = 0
        for index in 0..<8 {
            value = (value << 8) | UInt64(digest[index])
        }
        return Int64(bitPattern: value & 0x7fff_ffff_ffff_ffff)
    }

    /// Pure-Swift RFC 1321 MD5 so Linux and Apple platforms produce identical IDs.
    public static func md5(_ bytes: [UInt8]) -> [UInt8] {
        var message = bytes
        let originalBitLength = UInt64(bytes.count) &* 8
        message.append(0x80)
        while (message.count % 64) != 56 {
            message.append(0)
        }
        for i in 0..<8 {
            message.append(UInt8((originalBitLength >> (8 * i)) & 0xff))
        }

        let s: [UInt32] = [
            7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22,
            5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20,
            4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23,
            6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21
        ]
        let k: [UInt32] = (0..<64).map { i in
            UInt32(floor(abs(sin(Double(i + 1))) * 4_294_967_296.0))
        }

        var a0: UInt32 = 0x6745_2301
        var b0: UInt32 = 0xefcd_ab89
        var c0: UInt32 = 0x98ba_dcfe
        var d0: UInt32 = 0x1032_5476

        var offset = 0
        while offset < message.count {
            var m = [UInt32](repeating: 0, count: 16)
            for j in 0..<16 {
                let idx = offset + j * 4
                m[j] = UInt32(message[idx])
                    | (UInt32(message[idx + 1]) << 8)
                    | (UInt32(message[idx + 2]) << 16)
                    | (UInt32(message[idx + 3]) << 24)
            }

            var a = a0, b = b0, c = c0, d = d0
            for i in 0..<64 {
                let f: UInt32
                let g: Int
                switch i {
                case 0..<16:
                    f = (b & c) | ((~b) & d)
                    g = i
                case 16..<32:
                    f = (d & b) | ((~d) & c)
                    g = (5 * i + 1) % 16
                case 32..<48:
                    f = b ^ c ^ d
                    g = (3 * i + 5) % 16
                default:
                    f = c ^ (b | (~d))
                    g = (7 * i) % 16
                }
                let temp = d
                d = c
                c = b
                let sum = a &+ f &+ k[i] &+ m[g]
                let rotated = (sum << s[i]) | (sum >> (32 - s[i]))
                b = b &+ rotated
                a = temp
            }

            a0 = a0 &+ a
            b0 = b0 &+ b
            c0 = c0 &+ c
            d0 = d0 &+ d
            offset += 64
        }

        var out: [UInt8] = []
        out.reserveCapacity(16)
        for word in [a0, b0, c0, d0] {
            out.append(UInt8(word & 0xff))
            out.append(UInt8((word >> 8) & 0xff))
            out.append(UInt8((word >> 16) & 0xff))
            out.append(UInt8((word >> 24) & 0xff))
        }
        return out
    }
}
