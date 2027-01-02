// 提供跨模块复用的 FNV-1a 稳定哈希、SHA-256 摘要编码与十六进制格式校验纯函数。
import CryptoKit
import Foundation

/// 收口核心领域与采集器共享的非加密稳定哈希、SHA-256 编码与格式校验辅助方法。
public enum CoreHashing {
    /// 计算字符串 UTF-8 字节序列的 16 位小写十六进制 FNV-1a 64 位稳定哈希。
    public static func fnv1a64Hex(_ value: String) -> String {
        var hash = CoreConstants.fnvOffsetBasis64
        for byte in value.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* CoreConstants.fnvPrime64
        }
        return String(format: CoreConstants.projectIdHexFormat, hash)
    }

    /// 计算字节缓冲区的 64 位小写十六进制 SHA-256 摘要。
    public static func sha256Hex(of data: Data) -> String {
        sha256Hex(of: SHA256.hash(data: data))
    }

    /// 将 CryptoKit SHA-256 摘要对象格式化为 64 位小写十六进制文本。
    public static func sha256Hex(of digest: SHA256.Digest) -> String {
        digest.map { String(format: CoreConstants.presetSHA256ByteHexFormat, $0) }.joined()
    }

    /// 校验字符串是否为合法 64 位十六进制 SHA-256 摘要并支持限定仅小写字符。
    public static func isValidSHA256Hex(_ value: String, lowercaseOnly: Bool = true) -> Bool {
        guard value.count == CoreConstants.pluginSHA256HexLength else {
            return false
        }
        return value.unicodeScalars.allSatisfy { scalar in
            let isDigit = scalar >= "0" && scalar <= "9"
            let isLowerHex = scalar >= "a" && scalar <= "f"
            let isUpperHex = !lowercaseOnly && scalar >= "A" && scalar <= "F"
            return isDigit || isLowerHex || isUpperHex
        }
    }
}
