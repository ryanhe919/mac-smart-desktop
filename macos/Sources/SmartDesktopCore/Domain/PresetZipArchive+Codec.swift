// 扩展 PresetZipArchive 提供基于 Darwin zlib 的 Raw Deflate/Inflate、CRC-32 与 ZIP 二进制编解码实现。
import Foundation
import zlib

/// 封装从 ZIP 尾部解析得到的中央目录定位元数据。
struct ZipEndOfCentralDirectory {
    let eocdOffset: Int
    let totalEntries: Int
    let centralDirectorySize: Int
    let centralDirectoryOffset: Int
}

/// 封装单条已压缩待写入 ZIP 归档的编码负载与校验元数据。
struct PackedZipEntry {
    let method: UInt16
    let crc32: UInt32
    let compressedData: Data
    let uncompressedSize: UInt32
}

/// 为 PresetZipArchive 扩展 Darwin zlib 流式压缩解压、本地头解析与小端序列化辅助方法。
extension PresetZipArchive {
    /// 按扩展名策略为单条文件选择 Store 或 Raw Deflate 编码并计算精确 CRC-32。
    static func packEntry(_ entry: PresetZipEntry) throws -> PackedZipEntry {
        let raw = entry.data
        let crc = computeCRC32(raw)
        let ext = URL(fileURLWithPath: entry.path).pathExtension.lowercased()
        if raw.isEmpty || CoreConstants.zipStoreOnlyExtensions.contains(ext) {
            return PackedZipEntry(
                method: CoreConstants.zipMethodStore,
                crc32: crc,
                compressedData: raw,
                uncompressedSize: UInt32(raw.count)
            )
        }
        let deflated = try compressDeflate(raw)
        if deflated.count < raw.count {
            return PackedZipEntry(
                method: CoreConstants.zipMethodDeflate,
                crc32: crc,
                compressedData: deflated,
                uncompressedSize: UInt32(raw.count)
            )
        }
        return PackedZipEntry(
            method: CoreConstants.zipMethodStore,
            crc32: crc,
            compressedData: raw,
            uncompressedSize: UInt32(raw.count)
        )
    }

    /// 校验本地文件头与中央目录一致性，流式限额解压并验证解压尺寸与 CRC-32。
    static func extractEntry(
        _ record: ZipCentralDirectoryRecord,
        from archive: Data,
        remainingTotalBytes: Int
    ) throws -> Data {
        let offset = record.localHeaderOffset
        guard offset + CoreConstants.zipLocalFileHeaderFixedLength <= archive.count else {
            throw SmartDesktopError.presetInvalidArchive("Truncated ZIP local file header")
        }
        let signature = try readUInt32LE(from: archive, at: offset)
        guard signature == CoreConstants.zipLocalFileHeaderSignature else {
            throw SmartDesktopError.presetInvalidArchive("Invalid ZIP local file header signature")
        }
        let localFlags = try readUInt16LE(from: archive, at: offset + 6)
        let localMethod = try readUInt16LE(from: archive, at: offset + 8)
        let localCRC = try readUInt32LE(from: archive, at: offset + 14)
        let localNameLen = try Int(readUInt16LE(from: archive, at: offset + 26))
        let localExtraLen = try Int(readUInt16LE(from: archive, at: offset + 28))
        let encryptedMask = CoreConstants.zipFlagEncrypted | CoreConstants.zipFlagStrongEncrypted
        guard (localFlags & encryptedMask) == 0, localMethod == record.compressionMethod else {
            throw SmartDesktopError.presetInvalidArchive("Mismatched or encrypted ZIP local header")
        }
        let nameStart = offset + CoreConstants.zipLocalFileHeaderFixedLength
        let localName = try decodeEntryName(from: archive, start: nameStart, length: localNameLen)
        guard localName == record.path else {
            throw SmartDesktopError.presetInvalidArchive("ZIP local header path mismatch for '\(record.path)'")
        }
        let payloadStart = nameStart + localNameLen + localExtraLen
        let payloadEnd = payloadStart + record.compressedSize
        guard payloadStart >= 0, payloadEnd >= payloadStart, payloadEnd <= archive.count else {
            throw SmartDesktopError.presetInvalidArchive("ZIP entry payload out of archive bounds")
        }
        let compressedSlice = sliceData(archive, start: payloadStart, length: record.compressedSize)
        let maxAllowed = min(maxUncompressedBytes(for: record.path), remainingTotalBytes)
        let extracted = try decompressPayload(
            Data(compressedSlice),
            method: record.compressionMethod,
            expectedSize: record.uncompressedSize,
            maxAllowedBytes: maxAllowed
        )
        guard extracted.count == record.uncompressedSize else {
            throw SmartDesktopError.presetInvalidArchive("Uncompressed size mismatch for '\(record.path)'")
        }
        let actualCRC = computeCRC32(extracted)
        let hasDataDescriptor = (localFlags & CoreConstants.zipFlagDataDescriptor) != 0
        guard actualCRC == record.crc32, hasDataDescriptor || localCRC == record.crc32 else {
            throw SmartDesktopError.presetInvalidArchive("CRC-32 checksum mismatch for '\(record.path)'")
        }
        return extracted
    }

    /// 从归档末尾反向定位唯一的 EOCD 记录并拒绝多卷或 ZIP64 归档。
    static func locateEndOfCentralDirectory(in data: Data) throws -> ZipEndOfCentralDirectory {
        let minOffset = max(
            0,
            data.count - CoreConstants.zipEndOfCentralDirectoryMinLength - CoreConstants.zipMaxCommentLength
        )
        let maxOffset = data.count - CoreConstants.zipEndOfCentralDirectoryMinLength
        var candidate = maxOffset
        while candidate >= minOffset {
            if (try? readUInt32LE(from: data, at: candidate)) == CoreConstants.zipEndOfCentralDirectorySignature {
                let commentLen = try Int(readUInt16LE(from: data, at: candidate + 20))
                if candidate + CoreConstants.zipEndOfCentralDirectoryMinLength + commentLen == data.count {
                    return try parseEndOfCentralDirectory(from: data, at: candidate)
                }
            }
            candidate -= 1
        }
        throw SmartDesktopError.presetInvalidArchive("Invalid ZIP archive: End of Central Directory not found")
    }

    /// 解析已定位的 EOCD 字段并拒绝分卷归档及 ZIP64 哨兵。
    private static func parseEndOfCentralDirectory(from data: Data, at offset: Int) throws -> ZipEndOfCentralDirectory {
        let diskNumber = try readUInt16LE(from: data, at: offset + 4)
        let cdStartDisk = try readUInt16LE(from: data, at: offset + 6)
        let diskEntries = try readUInt16LE(from: data, at: offset + 8)
        let totalEntries = try readUInt16LE(from: data, at: offset + 10)
        let cdSize = try readUInt32LE(from: data, at: offset + 12)
        let cdOffset = try readUInt32LE(from: data, at: offset + 16)
        guard diskNumber == 0,
              cdStartDisk == 0,
              diskEntries == totalEntries,
              totalEntries != CoreConstants.zipZip64Sentinel16,
              cdSize != CoreConstants.zipZip64Sentinel32,
              cdOffset != CoreConstants.zipZip64Sentinel32 else {
            throw SmartDesktopError.presetInvalidArchive("Multi-disk or ZIP64 preset archives are not supported")
        }
        return ZipEndOfCentralDirectory(
            eocdOffset: offset,
            totalEntries: Int(totalEntries),
            centralDirectorySize: Int(cdSize),
            centralDirectoryOffset: Int(cdOffset)
        )
    }

    /// 按 Store 或 Raw Deflate 方式在严格字节上限内解压单条条目负载。
    private static func decompressPayload(
        _ compressed: Data,
        method: UInt16,
        expectedSize: Int,
        maxAllowedBytes: Int
    ) throws -> Data {
        guard expectedSize >= 0, expectedSize <= maxAllowedBytes else {
            throw SmartDesktopError.presetInvalidArchive("Preset archive exceeds uncompressed size limit")
        }
        if method == CoreConstants.zipMethodStore {
            guard compressed.count == expectedSize else {
                throw SmartDesktopError.presetInvalidArchive("Stored ZIP entry size mismatch")
            }
            return compressed
        }
        return try decompressDeflate(compressed, maxAllowedBytes: min(maxAllowedBytes, expectedSize))
    }

    /// 使用 Darwin zlib Raw Deflate 压缩输入字节缓冲区。
    private static func compressDeflate(_ input: Data) throws -> Data {
        var stream = z_stream()
        let initStatus = deflateInit2_(
            &stream,
            Z_DEFAULT_COMPRESSION,
            Z_DEFLATED,
            -MAX_WBITS,
            CoreConstants.zipZlibDeflateMemLevel,
            Z_DEFAULT_STRATEGY,
            ZLIB_VERSION,
            Int32(MemoryLayout<z_stream>.size)
        )
        guard initStatus == Z_OK else {
            throw SmartDesktopError.presetInvalidArchive("Failed initializing zlib deflate stream")
        }
        defer { deflateEnd(&stream) }
        return try runDeflateLoop(input: input, stream: &stream)
    }

    /// 在固定块缓冲区内推进 zlib Raw Deflate 压缩循环直到流结束。
    private static func runDeflateLoop(input: Data, stream: inout z_stream) throws -> Data {
        var output = Data()
        var chunk = [UInt8](repeating: 0, count: CoreConstants.zipZlibChunkBytes)
        try input.withUnsafeBytes { inputRaw in
            stream.next_in = inputRaw.baseAddress.map { UnsafeMutablePointer<Bytef>(mutating: $0.assumingMemoryBound(to: Bytef.self)) }
            stream.avail_in = uInt(inputRaw.count)
            var status = Z_OK
            while status != Z_STREAM_END {
                let produced = try chunk.withUnsafeMutableBytes { outRaw -> Int in
                    stream.next_out = outRaw.baseAddress?.assumingMemoryBound(to: Bytef.self)
                    stream.avail_out = uInt(outRaw.count)
                    status = deflate(&stream, Z_FINISH)
                    guard status == Z_OK || status == Z_STREAM_END else {
                        throw SmartDesktopError.presetInvalidArchive("zlib deflate compression failed")
                    }
                    return outRaw.count - Int(stream.avail_out)
                }
                if produced > 0 {
                    output.append(contentsOf: chunk[0 ..< produced])
                }
            }
        }
        return output
    }

    /// 使用 Darwin zlib Raw Inflate 流式解压输入数据并在每块输出前实时校验字节上限。
    private static func decompressDeflate(_ compressed: Data, maxAllowedBytes: Int) throws -> Data {
        var stream = z_stream()
        let initStatus = inflateInit2_(
            &stream,
            -MAX_WBITS,
            ZLIB_VERSION,
            Int32(MemoryLayout<z_stream>.size)
        )
        guard initStatus == Z_OK else {
            throw SmartDesktopError.presetInvalidArchive("Failed initializing zlib inflate stream")
        }
        defer { inflateEnd(&stream) }
        return try runInflateLoop(compressed: compressed, maxAllowedBytes: maxAllowedBytes, stream: &stream)
    }

    /// 在固定块缓冲区内推进 zlib Raw Inflate 循环并即时阻断超限解压炸弹。
    private static func runInflateLoop(
        compressed: Data,
        maxAllowedBytes: Int,
        stream: inout z_stream
    ) throws -> Data {
        var output = Data()
        var chunk = [UInt8](repeating: 0, count: CoreConstants.zipZlibChunkBytes)
        try compressed.withUnsafeBytes { inputRaw in
            stream.next_in = inputRaw.baseAddress.map { UnsafeMutablePointer<Bytef>(mutating: $0.assumingMemoryBound(to: Bytef.self)) }
            stream.avail_in = uInt(inputRaw.count)
            var status = Z_OK
            while status != Z_STREAM_END {
                let produced = try chunk.withUnsafeMutableBytes { outRaw -> Int in
                    stream.next_out = outRaw.baseAddress?.assumingMemoryBound(to: Bytef.self)
                    stream.avail_out = uInt(outRaw.count)
                    status = inflate(&stream, Z_NO_FLUSH)
                    guard status == Z_OK || status == Z_STREAM_END else {
                        throw SmartDesktopError.presetInvalidArchive("Corrupted Deflate stream in preset archive")
                    }
                    return outRaw.count - Int(stream.avail_out)
                }
                guard output.count + produced <= maxAllowedBytes else {
                    throw SmartDesktopError.presetInvalidArchive("Preset archive exceeds uncompressed size limit")
                }
                if produced > 0 {
                    output.append(contentsOf: chunk[0 ..< produced])
                }
                if status == Z_OK, produced == 0, stream.avail_in == 0 {
                    throw SmartDesktopError.presetInvalidArchive("Truncated Deflate stream in preset archive")
                }
            }
        }
        return output
    }

    /// 使用 Darwin zlib 计算字节缓冲区的 IEEE CRC-32 校验和。
    static func computeCRC32(_ data: Data) -> UInt32 {
        guard !data.isEmpty else {
            return 0
        }
        let result = data.withUnsafeBytes { rawBuffer -> uLong in
            guard let base = rawBuffer.baseAddress?.assumingMemoryBound(to: Bytef.self) else {
                return 0
            }
            return zlib.crc32(0, base, uInt(rawBuffer.count))
        }
        return UInt32(truncatingIfNeeded: result)
    }

    /// 将标准 ZIP 本地文件头与 UTF-8 路径名写入目标字节缓冲。
    static func appendLocalHeader(for path: String, packed: PackedZipEntry, to data: inout Data) {
        let nameData = Data(path.utf8)
        appendUInt32LE(CoreConstants.zipLocalFileHeaderSignature, to: &data)
        appendUInt16LE(CoreConstants.zipVersionNeeded, to: &data)
        appendUInt16LE(CoreConstants.zipFlagUTF8, to: &data)
        appendUInt16LE(packed.method, to: &data)
        appendUInt16LE(CoreConstants.zipDefaultDosTime, to: &data)
        appendUInt16LE(CoreConstants.zipDefaultDosDate, to: &data)
        appendUInt32LE(packed.crc32, to: &data)
        appendUInt32LE(UInt32(packed.compressedData.count), to: &data)
        appendUInt32LE(packed.uncompressedSize, to: &data)
        appendUInt16LE(UInt16(nameData.count), to: &data)
        appendUInt16LE(0, to: &data)
        data.append(nameData)
    }

    /// 将标准 ZIP 中央目录条目头（带 Unix 常规文件权限位）写入目标字节缓冲。
    static func appendCentralDirectoryHeader(
        for path: String,
        packed: PackedZipEntry,
        localOffset: Int,
        to data: inout Data
    ) {
        let nameData = Data(path.utf8)
        appendUInt32LE(CoreConstants.zipCentralDirectorySignature, to: &data)
        appendUInt16LE(CoreConstants.zipVersionMadeByUnix, to: &data)
        appendUInt16LE(CoreConstants.zipVersionNeeded, to: &data)
        appendUInt16LE(CoreConstants.zipFlagUTF8, to: &data)
        appendUInt16LE(packed.method, to: &data)
        appendUInt16LE(CoreConstants.zipDefaultDosTime, to: &data)
        appendUInt16LE(CoreConstants.zipDefaultDosDate, to: &data)
        appendUInt32LE(packed.crc32, to: &data)
        appendUInt32LE(UInt32(packed.compressedData.count), to: &data)
        appendUInt32LE(packed.uncompressedSize, to: &data)
        appendUInt16LE(UInt16(nameData.count), to: &data)
        appendUInt16LE(0, to: &data)
        appendUInt16LE(0, to: &data)
        appendUInt16LE(0, to: &data)
        appendUInt16LE(0, to: &data)
        appendUInt32LE(CoreConstants.zipPosixRegularFileAttrs, to: &data)
        appendUInt32LE(UInt32(localOffset), to: &data)
        data.append(nameData)
    }

    /// 将标准 ZIP 末尾中央目录结束记录写入目标字节缓冲。
    static func appendEndOfCentralDirectory(
        entryCount: Int,
        centralDirectorySize: Int,
        centralDirectoryOffset: Int,
        to data: inout Data
    ) {
        appendUInt32LE(CoreConstants.zipEndOfCentralDirectorySignature, to: &data)
        appendUInt16LE(0, to: &data)
        appendUInt16LE(0, to: &data)
        appendUInt16LE(UInt16(entryCount), to: &data)
        appendUInt16LE(UInt16(entryCount), to: &data)
        appendUInt32LE(UInt32(centralDirectorySize), to: &data)
        appendUInt32LE(UInt32(centralDirectoryOffset), to: &data)
        appendUInt16LE(0, to: &data)
    }

    /// 从归档指定字节切片按严格 UTF-8 解码条目路径名。
    static func decodeEntryName(from data: Data, start: Int, length: Int) throws -> String {
        guard length > 0, start >= 0, start + length <= data.count else {
            throw SmartDesktopError.presetInvalidArchive("Invalid ZIP entry filename length")
        }
        let slice = sliceData(data, start: start, length: length)
        guard let name = String(data: slice, encoding: .utf8) else {
            throw SmartDesktopError.presetInvalidArchive("Non-UTF8 ZIP entry filename")
        }
        return name
    }

    /// 基于数据起始索引安全截取子切片以兼容非零 startIndex 的 Data 视图。
    private static func sliceData(_ data: Data, start: Int, length: Int) -> Data.SubSequence {
        let lower = data.index(data.startIndex, offsetBy: start)
        let upper = data.index(lower, offsetBy: length)
        return data[lower ..< upper]
    }

    /// 从数据缓冲指定偏移处以小端序安全读取 16 位无符号整数。
    static func readUInt16LE(from data: Data, at offset: Int) throws -> UInt16 {
        guard offset >= 0, offset + 2 <= data.count else {
            throw SmartDesktopError.presetInvalidArchive("Unexpected end of ZIP archive")
        }
        let idx0 = data.index(data.startIndex, offsetBy: offset)
        let idx1 = data.index(after: idx0)
        return UInt16(data[idx0]) | (UInt16(data[idx1]) << 8)
    }

    /// 从数据缓冲指定偏移处以小端序安全读取 32 位无符号整数。
    static func readUInt32LE(from data: Data, at offset: Int) throws -> UInt32 {
        guard offset >= 0, offset + 4 <= data.count else {
            throw SmartDesktopError.presetInvalidArchive("Unexpected end of ZIP archive")
        }
        let i0 = data.index(data.startIndex, offsetBy: offset)
        let i1 = data.index(after: i0)
        let i2 = data.index(after: i1)
        let i3 = data.index(after: i2)
        return UInt32(data[i0])
            | (UInt32(data[i1]) << 8)
            | (UInt32(data[i2]) << 16)
            | (UInt32(data[i3]) << 24)
    }

    /// 将 16 位无符号整数按小端序追加到字节缓冲。
    private static func appendUInt16LE(_ value: UInt16, to data: inout Data) {
        data.append(UInt8(value & 0xFF))
        data.append(UInt8((value >> 8) & 0xFF))
    }

    /// 将 32 位无符号整数按小端序追加到字节缓冲。
    private static func appendUInt32LE(_ value: UInt32, to data: inout Data) {
        data.append(UInt8(value & 0xFF))
        data.append(UInt8((value >> 8) & 0xFF))
        data.append(UInt8((value >> 16) & 0xFF))
        data.append(UInt8((value >> 24) & 0xFF))
    }
}
