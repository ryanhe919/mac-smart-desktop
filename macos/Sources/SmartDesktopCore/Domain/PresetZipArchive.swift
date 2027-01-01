// 实现纯 Swift 零第三方依赖的安全 ZIP 归档引擎，全内存拦截解压炸弹、路径穿越、符号链接与二进制夹带。
import Foundation

/// 表示写入 .sdpreset 归档的单条内存文件条目模型。
public struct PresetZipEntry: Sendable, Equatable {
    public let path: String
    public let data: Data

    /// 使用归档内相对路径与原始字节数据初始化待打包条目。
    public init(path: String, data: Data) {
        self.path = path
        self.data = data
    }
}

/// 封装从 ZIP 中央目录解析得到的单条受检归档元数据记录。
struct ZipCentralDirectoryRecord {
    let path: String
    let compressionMethod: UInt16
    let flags: UInt16
    let crc32: UInt32
    let compressedSize: Int
    let uncompressedSize: Int
    let localHeaderOffset: Int
}

/// 提供纯内存、零子进程、零第三方依赖的 .sdpreset 标准 ZIP 读写与全量安全门禁引擎。
public enum PresetZipArchive {
    /// 校验全部条目路径白名单、体积上限与插件纯文本约束后确定性生成标准 ZIP 字节数据。
    public static func write(entries: [PresetZipEntry]) throws -> Data {
        guard !entries.isEmpty, entries.count <= CoreConstants.presetMaxEntryCount else {
            throw SmartDesktopError.presetInvalidArchive(
                "Preset archive entry count \(entries.count) is outside 1...\(CoreConstants.presetMaxEntryCount)"
            )
        }
        let sortedEntries = entries.sorted { $0.path < $1.path }
        try validateEntriesForWrite(sortedEntries)
        var archive = Data()
        var centralDirectory = Data()
        for entry in sortedEntries {
            let localOffset = archive.count
            let packed = try packEntry(entry)
            appendLocalHeader(for: entry.path, packed: packed, to: &archive)
            archive.append(packed.compressedData)
            appendCentralDirectoryHeader(
                for: entry.path,
                packed: packed,
                localOffset: localOffset,
                to: &centralDirectory
            )
        }
        let cdOffset = archive.count
        let cdSize = centralDirectory.count
        archive.append(centralDirectory)
        appendEndOfCentralDirectory(
            entryCount: sortedEntries.count,
            centralDirectorySize: cdSize,
            centralDirectoryOffset: cdOffset,
            to: &archive
        )
        guard archive.count <= CoreConstants.presetMaxArchiveBytes else {
            throw SmartDesktopError.presetInvalidArchive("Preset archive exceeds 32 MB compressed size limit")
        }
        return archive
    }

    /// 在内存中执行全量安全校验与流式限额解压，返回按归档路径索引的文件字节映射表。
    public static func read(data: Data) throws -> [String: Data] {
        let records = try parseAndValidateDirectory(from: data)
        var result: [String: Data] = [:]
        result.reserveCapacity(records.count)
        var totalUncompressedBytes = 0
        for record in records {
            let remaining = CoreConstants.presetMaxTotalUncompressedBytes - totalUncompressedBytes
            let content = try extractEntry(record, from: data, remainingTotalBytes: remaining)
            totalUncompressedBytes += content.count
            try validateExtractedPluginContentIfNeeded(path: record.path, content: content)
            result[record.path] = content
        }
        return result
    }

    /// 在校验整包目录安全性后仅流式解压指定单个条目（如 preset.json），用于快速扫描本地方案库。
    public static func readEntry(named targetPath: String, from data: Data) throws -> Data {
        try validateAllowedEntryPath(targetPath)
        let records = try parseAndValidateDirectory(from: data)
        guard let record = records.first(where: { $0.path == targetPath }) else {
            throw SmartDesktopError.presetInvalidArchive("Preset archive is missing required entry '\(targetPath)'")
        }
        let content = try extractEntry(
            record,
            from: data,
            remainingTotalBytes: CoreConstants.presetMaxTotalUncompressedBytes
        )
        try validateExtractedPluginContentIfNeeded(path: record.path, content: content)
        return content
    }

    /// 校验归档路径是否无穿越字符、无控制字符并严格命中闭合四类白名单路径规范。
    public static func validateAllowedEntryPath(_ path: String) throws {
        guard !path.isEmpty,
              !path.hasPrefix("/"),
              !path.hasSuffix("/"),
              !path.contains("\\"),
              !path.contains("\0") else {
            throw SmartDesktopError.presetInvalidArchive("Unsafe archive entry path '\(path)'")
        }
        for byte in path.utf8 {
            if byte <= CoreConstants.zipMaxControlCharByte || byte == CoreConstants.zipDeleteControlByte {
                throw SmartDesktopError.presetInvalidArchive("Control character in archive entry path")
            }
        }
        let segments = path.split(separator: "/", omittingEmptySubsequences: false)
        for segment in segments where segment.isEmpty || segment == "." || segment == ".." {
            throw SmartDesktopError.presetInvalidArchive("Path traversal segment rejected in '\(path)'")
        }
        guard isPathInClosedAllowlist(path) else {
            throw SmartDesktopError.presetInvalidArchive("Disallowed archive entry path '\(path)'")
        }
    }

    /// 校验待写入条目列表的唯一性、路径白名单、单文件与累计解压上限及插件纯文本约束。
    private static func validateEntriesForWrite(_ entries: [PresetZipEntry]) throws {
        var seen: Set<String> = []
        var totalBytes = 0
        for entry in entries {
            try validateAllowedEntryPath(entry.path)
            guard seen.insert(entry.path.lowercased()).inserted else {
                throw SmartDesktopError.presetInvalidArchive("Duplicate archive entry '\(entry.path)'")
            }
            let maxBytes = maxUncompressedBytes(for: entry.path)
            guard entry.data.count <= maxBytes else {
                throw SmartDesktopError.presetInvalidArchive("Entry '\(entry.path)' exceeds size limit")
            }
            totalBytes += entry.data.count
            guard totalBytes <= CoreConstants.presetMaxTotalUncompressedBytes else {
                throw SmartDesktopError.presetInvalidArchive("Archive total uncompressed size exceeds 64 MB")
            }
            try validateExtractedPluginContentIfNeeded(path: entry.path, content: entry.data)
        }
    }

    /// 解析 EOCD 与全部中央目录记录，拦截加密条目、符号链接、重复路径、路径穿越与超限声明。
    private static func parseAndValidateDirectory(from data: Data) throws -> [ZipCentralDirectoryRecord] {
        guard data.count >= CoreConstants.zipEndOfCentralDirectoryMinLength,
              data.count <= CoreConstants.presetMaxArchiveBytes else {
            throw SmartDesktopError.presetInvalidArchive("Preset archive size is out of allowed bounds")
        }
        let eocd = try locateEndOfCentralDirectory(in: data)
        guard eocd.totalEntries >= 1, eocd.totalEntries <= CoreConstants.presetMaxEntryCount else {
            throw SmartDesktopError.presetInvalidArchive("Preset archive entry count exceeds limit of 128")
        }
        guard eocd.centralDirectoryOffset >= 0,
              eocd.centralDirectorySize >= 0,
              eocd.centralDirectoryOffset + eocd.centralDirectorySize <= eocd.eocdOffset else {
            throw SmartDesktopError.presetInvalidArchive("Corrupted ZIP central directory bounds")
        }
        return try parseCentralDirectoryRecords(from: data, eocd: eocd)
    }

    /// 逐条解析并安检中央目录条目，确保所有条目均通过非加密、非软链、路径白名单与尺寸校验。
    private static func parseCentralDirectoryRecords(
        from data: Data,
        eocd: ZipEndOfCentralDirectory
    ) throws -> [ZipCentralDirectoryRecord] {
        var cursor = eocd.centralDirectoryOffset
        let end = eocd.centralDirectoryOffset + eocd.centralDirectorySize
        var records: [ZipCentralDirectoryRecord] = []
        records.reserveCapacity(eocd.totalEntries)
        var seenPaths: Set<String> = []
        for _ in 0 ..< eocd.totalEntries {
            let (record, nextCursor) = try parseSingleCentralDirectoryRecord(
                from: data,
                at: cursor,
                limit: end,
                cdOffset: eocd.centralDirectoryOffset
            )
            guard seenPaths.insert(record.path.lowercased()).inserted else {
                throw SmartDesktopError.presetInvalidArchive("Duplicate archive entry '\(record.path)'")
            }
            records.append(record)
            cursor = nextCursor
        }
        return records
    }

    /// 封装单条中央目录头原始小端字段供边界与路径解析使用。
    private struct RawCentralDirectoryHeader {
        let flags: UInt16
        let method: UInt16
        let crc: UInt32
        let compressed32: UInt32
        let uncompressed32: UInt32
        let nameLen: Int
        let extraLen: Int
        let commentLen: Int
        let externalAttrs: UInt32
        let localOffset32: UInt32
    }

    /// 从中央目录固定头偏移处安全解码全部固定长度字段并校验签名。
    private static func readCentralDirectoryHeader(
        from data: Data,
        at offset: Int,
        limit: Int
    ) throws -> RawCentralDirectoryHeader {
        guard offset + CoreConstants.zipCentralDirectoryFixedLength <= limit else {
            throw SmartDesktopError.presetInvalidArchive("Truncated ZIP central directory header")
        }
        let signature = try readUInt32LE(from: data, at: offset)
        guard signature == CoreConstants.zipCentralDirectorySignature else {
            throw SmartDesktopError.presetInvalidArchive("Invalid ZIP central directory signature")
        }
        return try RawCentralDirectoryHeader(
            flags: readUInt16LE(from: data, at: offset + 8),
            method: readUInt16LE(from: data, at: offset + 10),
            crc: readUInt32LE(from: data, at: offset + 16),
            compressed32: readUInt32LE(from: data, at: offset + 20),
            uncompressed32: readUInt32LE(from: data, at: offset + 24),
            nameLen: Int(readUInt16LE(from: data, at: offset + 28)),
            extraLen: Int(readUInt16LE(from: data, at: offset + 30)),
            commentLen: Int(readUInt16LE(from: data, at: offset + 32)),
            externalAttrs: readUInt32LE(from: data, at: offset + 38),
            localOffset32: readUInt32LE(from: data, at: offset + 42)
        )
    }

    /// 解析单条中央目录头并校验签名、非加密标志、压缩方式、非符号链接、路径白名单与偏移边界。
    private static func parseSingleCentralDirectoryRecord(
        from data: Data,
        at offset: Int,
        limit: Int,
        cdOffset: Int
    ) throws -> (ZipCentralDirectoryRecord, Int) {
        let header = try readCentralDirectoryHeader(from: data, at: offset, limit: limit)
        try validateCentralDirectoryMetadata(header: header, cdOffset: cdOffset)
        let nameStart = offset + CoreConstants.zipCentralDirectoryFixedLength
        let nextOffset = nameStart + header.nameLen + header.extraLen + header.commentLen
        guard nextOffset <= limit else {
            throw SmartDesktopError.presetInvalidArchive("Truncated ZIP central directory entry payload")
        }
        let path = try decodeEntryName(from: data, start: nameStart, length: header.nameLen)
        try validateAllowedEntryPath(path)
        let uncompressedSize = Int(header.uncompressed32)
        guard uncompressedSize <= maxUncompressedBytes(for: path) else {
            throw SmartDesktopError.presetInvalidArchive("Entry '\(path)' exceeds declared uncompressed size limit")
        }
        let record = ZipCentralDirectoryRecord(
            path: path,
            compressionMethod: header.method,
            flags: header.flags,
            crc32: header.crc,
            compressedSize: Int(header.compressed32),
            uncompressedSize: uncompressedSize,
            localHeaderOffset: Int(header.localOffset32)
        )
        return (record, nextOffset)
    }

    /// 校验单条中央目录头无加密、压缩法合法、非 POSIX 符号链接且无 ZIP64 哨兵溢出。
    private static func validateCentralDirectoryMetadata(
        header: RawCentralDirectoryHeader,
        cdOffset: Int
    ) throws {
        let encryptedMask = CoreConstants.zipFlagEncrypted | CoreConstants.zipFlagStrongEncrypted
        guard (header.flags & encryptedMask) == 0 else {
            throw SmartDesktopError.presetInvalidArchive("Encrypted ZIP entries are forbidden")
        }
        guard header.method == CoreConstants.zipMethodStore
            || header.method == CoreConstants.zipMethodDeflate else {
            throw SmartDesktopError.presetInvalidArchive("Unsupported ZIP compression method \(header.method)")
        }
        let posixType = (header.externalAttrs >> CoreConstants.zipPosixModeShift) & CoreConstants.zipPosixFileTypeMask
        guard posixType != CoreConstants.zipPosixSymlinkMode else {
            throw SmartDesktopError.presetInvalidArchive("POSIX symlink entries are forbidden in preset archives")
        }
        guard header.compressed32 != CoreConstants.zipZip64Sentinel32,
              header.uncompressed32 != CoreConstants.zipZip64Sentinel32,
              header.localOffset32 != CoreConstants.zipZip64Sentinel32,
              Int(header.localOffset32) < cdOffset else {
            throw SmartDesktopError.presetInvalidArchive("Unsupported ZIP64 or out-of-bounds local header offset")
        }
    }

    /// 判断标准化归档路径是否命中四类闭合白名单之一（preset.json、assets/、plugins/<id>/、wallpaper/）。
    private static func isPathInClosedAllowlist(_ path: String) -> Bool {
        if path == CoreConstants.presetManifestEntryPath {
            return true
        }
        if path.hasPrefix(CoreConstants.presetAssetsPathPrefix) {
            return matchesRegex(CoreConstants.presetAssetEntryRegexPattern, in: path)
                || matchesRegex(CoreConstants.presetRawAssetEntryRegexPattern, in: path)
        }
        if path.hasPrefix(CoreConstants.presetWallpaperPathPrefix) {
            return matchesRegex(CoreConstants.presetWallpaperEntryRegexPattern, in: path)
        }
        if path.hasPrefix(CoreConstants.presetPluginsPathPrefix) {
            return isAllowedPluginEntryPath(path)
        }
        return false
    }

    /// 判断 plugins/ 下的归档路径是否为合法插件清单或白名单纯文本源码文件。
    private static func isAllowedPluginEntryPath(_ path: String) -> Bool {
        let remainder = String(path.dropFirst(CoreConstants.presetPluginsPathPrefix.count))
        guard let slashIndex = remainder.firstIndex(of: "/") else {
            return false
        }
        let pluginId = String(remainder[..<slashIndex])
        let relativePath = String(remainder[remainder.index(after: slashIndex)...])
        guard PluginSignalTopicValidator.isValidPluginId(pluginId) else {
            return false
        }
        if relativePath == CoreConstants.presetPluginManifestFileName {
            return true
        }
        return matchesRegex(CoreConstants.presetPluginSourceFileRegexPattern, in: relativePath)
    }

    /// 按路径分类返回允许的单文件解压最大字节数上限。
    static func maxUncompressedBytes(for path: String) -> Int {
        if path == CoreConstants.presetManifestEntryPath {
            return CoreConstants.presetMaxManifestBytes
        }
        if path.hasPrefix(CoreConstants.presetWallpaperPathPrefix) {
            return CoreConstants.presetMaxWallpaperBytes
        }
        return CoreConstants.presetMaxSingleEntryBytes
    }

    /// 扫描 plugins/ 目录条目内容拦截 Mach-O 与 WASM 二进制魔数并强制要求有效 UTF-8 纯文本。
    private static func validateExtractedPluginContentIfNeeded(path: String, content: Data) throws {
        guard path.hasPrefix(CoreConstants.presetPluginsPathPrefix) else {
            return
        }
        for magic in CoreConstants.presetForbiddenPluginBinaryMagics where hasPrefixBytes(magic, in: content) {
            throw SmartDesktopError.presetInvalidArchive(
                "Forbidden binary executable magic detected inside plugins archive path '\(path)'"
            )
        }
        guard String(data: content, encoding: .utf8) != nil else {
            throw SmartDesktopError.presetInvalidArchive(
                "Non-UTF8 content rejected inside plugins archive path '\(path)'"
            )
        }
    }

    /// 校验数据起始字节是否匹配目标魔数字节序列。
    private static func hasPrefixBytes(_ prefix: [UInt8], in data: Data) -> Bool {
        guard data.count >= prefix.count else {
            return false
        }
        for (idx, expected) in prefix.enumerated() where data[data.index(data.startIndex, offsetBy: idx)] != expected {
            return false
        }
        return true
    }

    /// 判断字符串是否完整匹配指定正则表达式。
    private static func matchesRegex(_ pattern: String, in text: String) -> Bool {
        text.range(of: pattern, options: .regularExpression) != nil
    }
}
