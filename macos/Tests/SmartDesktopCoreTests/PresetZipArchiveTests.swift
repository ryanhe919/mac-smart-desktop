// 验证 PresetZipArchive 读写回环、跨工具互操作及解压炸弹/路径穿越/软链/CRC/二进制全量攻防。
import Foundation
import SmartDesktopCore
import Testing

/// 描述用于构造恶意或边界原始 ZIP 归档字节流的测试条目参数。
private struct RawZipEntrySpec {
    let path: String
    let payload: Data
    let flags: UInt16
    let method: UInt16
    let crc32: UInt32
    let uncompressedSize: UInt32
    let externalAttrs: UInt32
}

/// 覆盖纯 Swift 安全 ZIP 引擎读写、跨工具互操作与全量安全攻防拦截的测试套件。
@Suite
struct PresetZipArchiveTests {
    /// 验证 Store 图片与 Deflate 文本写入读取回环及 readEntry 单项按需解压能力。
    @Test
    func roundTripsStoreAndDeflateEntriesAndReadsSingleEntry() throws {
        let repeatedJSON = String(repeating: "{\"key\":\"smartdesktop-liquid-glass\"}", count: CoreTestConstants.presetZipRepeatCount)
        let manifestData = Data(repeatedJSON.utf8)
        let webpData = makeWebPBytes(totalLength: CoreTestConstants.presetZipValidAssetPaddingBytes)
        let rustData = Data(CoreTestConstants.presetSampleRustSource.utf8)

        let archive = try PresetZipArchive.write(entries: [
            PresetZipEntry(path: CoreConstants.presetManifestEntryPath, data: manifestData),
            PresetZipEntry(path: CoreTestConstants.presetSampleAssetArchivePath, data: webpData),
            PresetZipEntry(path: CoreTestConstants.presetSamplePluginMainPath, data: rustData),
        ])
        #expect(archive.count < manifestData.count + webpData.count + rustData.count)

        let extracted = try PresetZipArchive.read(data: archive)
        #expect(extracted.count == 3)
        #expect(extracted[CoreConstants.presetManifestEntryPath] == manifestData)
        #expect(extracted[CoreTestConstants.presetSampleAssetArchivePath] == webpData)
        #expect(extracted[CoreTestConstants.presetSamplePluginMainPath] == rustData)

        let manifestOnly = try PresetZipArchive.readEntry(named: CoreConstants.presetManifestEntryPath, from: archive)
        #expect(manifestOnly == manifestData)
        expectInvalidArchive {
            _ = try PresetZipArchive.readEntry(named: CoreTestConstants.presetSampleWallpaperArchivePath, from: archive)
        }
    }

    /// 验证 PresetZipArchive 产出归档可被 /usr/bin/unzip 与 Python zipfile 解压，且可解析 Python Deflate ZIP。
    @Test
    func interoperatesWithSystemUnzipAndPythonZipfile() throws {
        let tempDir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let manifestData = Data(String(repeating: "smartdesktop-interop ", count: 64).utf8)
        let pngData = makePNGBytes(totalLength: CoreTestConstants.presetZipValidAssetPaddingBytes)
        let rustData = Data(CoreTestConstants.presetSampleRustSource.utf8)
        let swiftZip = try PresetZipArchive.write(entries: [
            PresetZipEntry(path: CoreConstants.presetManifestEntryPath, data: manifestData),
            PresetZipEntry(path: CoreTestConstants.presetSampleRawArchivePath, data: pngData),
            PresetZipEntry(path: CoreTestConstants.presetSamplePluginMainPath, data: rustData),
        ])
        let swiftZipURL = tempDir.appendingPathComponent("swift-out.sdpreset")
        try swiftZip.write(to: swiftZipURL, options: .atomic)

        let unzipCode = try runTool(
            executable: CoreTestConstants.presetUnzipExecutablePath,
            arguments: ["-t", swiftZipURL.path]
        )
        #expect(unzipCode == 0)

        let pyZipURL = tempDir.appendingPathComponent("python-out.sdpreset")
        let pyScript = """
        import sys, zipfile
        with zipfile.ZipFile(sys.argv[1], 'r') as zf:
            assert zf.testzip() is None
            assert len(zf.read('preset.json')) == int(sys.argv[3])
            assert zf.read('assets/.raw-a1b2c3d4e5f60708.png')[:8] == b'\\x89PNG\\r\\n\\x1a\\n'
            assert b'fn main()' in zf.read('plugins/gpu-thermal/src/main.rs')
        with zipfile.ZipFile(sys.argv[2], 'w', compression=zipfile.ZIP_DEFLATED) as out:
            out.writestr('preset.json', 'smartdesktop-from-python ' * 80)
            out.writestr('plugins/gpu-thermal/src/main.rs', 'fn main() {}\\n')
            out.writestr('assets/a1b2c3d4e5f60708_b22.webp', b'RIFF\\x00\\x00\\x00\\x00WEBP' + b'A' * 128, compress_type=zipfile.ZIP_STORED)
        """
        let pyCode = try runTool(
            executable: CoreTestConstants.presetPythonExecutablePath,
            arguments: ["-c", pyScript, swiftZipURL.path, pyZipURL.path, String(manifestData.count)]
        )
        #expect(pyCode == 0)

        let pyZipData = try Data(contentsOf: pyZipURL)
        let decoded = try PresetZipArchive.read(data: pyZipData)
        #expect(decoded[CoreConstants.presetManifestEntryPath] == Data(String(repeating: "smartdesktop-from-python ", count: 80).utf8))
        #expect(decoded[CoreTestConstants.presetSamplePluginMainPath] == Data("fn main() {}\n".utf8))
        #expect(decoded[CoreTestConstants.presetSampleAssetArchivePath]?.count == 140)
    }

    /// 验证压缩超 32 MB、超 128 条目与四类解压炸弹（总计 >64 MB / 单文件 >16 MB / 清单 >4 MB / 伪报尺寸）均被拦截。
    @Test
    func rejectsOversizedArchivesTooManyEntriesAndZipBombs() throws {
        let overCompressed = Data(repeating: 0x00, count: CoreConstants.presetMaxArchiveBytes + 1)
        expectInvalidArchive {
            _ = try PresetZipArchive.read(data: overCompressed)
        }

        let manyEntries = (0 ..< CoreTestConstants.presetZipEntryOverflowCount).map { idx -> RawZipEntrySpec in
            let hex = String(format: "%016x", idx)
            return makeStoredSpec(path: "assets/\(hex)_b10.png", payload: Data([0x01, 0x02]))
        }
        let tooManyZip = buildRawZip(entries: manyEntries)
        expectInvalidArchive {
            _ = try PresetZipArchive.read(data: tooManyZip)
        }

        let tempDir = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let bombPaths = [
            tempDir.appendingPathComponent("manifest-bomb.zip"),
            tempDir.appendingPathComponent("single-bomb.zip"),
            tempDir.appendingPathComponent("total-bomb.zip"),
        ]
        let bombScript = """
        import sys, zipfile
        with zipfile.ZipFile(sys.argv[1], 'w', compression=zipfile.ZIP_DEFLATED) as zf:
            zf.writestr('preset.json', b'0' * int(sys.argv[4]))
        with zipfile.ZipFile(sys.argv[2], 'w', compression=zipfile.ZIP_DEFLATED) as zf:
            zf.writestr('assets/a1b2c3d4e5f60708_b22.webp', b'0' * int(sys.argv[5]))
        with zipfile.ZipFile(sys.argv[3], 'w', compression=zipfile.ZIP_DEFLATED) as zf:
            for i in range(int(sys.argv[7])):
                zf.writestr(f'assets/{i:016x}_b10.png', b'0' * int(sys.argv[6]))
        """
        let exitCode = try runTool(
            executable: CoreTestConstants.presetPythonExecutablePath,
            arguments: [
                "-c", bombScript,
                bombPaths[0].path, bombPaths[1].path, bombPaths[2].path,
                String(CoreTestConstants.presetZipManifestBombBytes),
                String(CoreTestConstants.presetZipSingleBombBytes),
                String(CoreTestConstants.presetZipTotalBombEntryBytes),
                String(CoreTestConstants.presetZipTotalBombEntryCount),
            ]
        )
        #expect(exitCode == 0)

        for bombURL in bombPaths {
            let bombData = try Data(contentsOf: bombURL)
            expectInvalidArchive {
                _ = try PresetZipArchive.read(data: bombData)
            }
        }
    }

    /// 验证加密标志、POSIX 符号链接、路径穿越、控制字符、重复路径、CRC-32 损坏与白名单外路径均被拦截。
    @Test
    func rejectsEncryptedSymlinkTraversalDuplicateCrcCorruptAndDisallowedPaths() {
        let encryptedZip = buildRawZip(entries: [
            makeStoredSpec(path: CoreConstants.presetManifestEntryPath, payload: Data("{}".utf8), flags: CoreConstants.zipFlagEncrypted),
        ])
        expectInvalidArchive {
            _ = try PresetZipArchive.read(data: encryptedZip)
        }

        let symlinkZip = buildRawZip(entries: [
            makeStoredSpec(
                path: CoreConstants.presetManifestEntryPath,
                payload: Data("/etc/passwd".utf8),
                externalAttrs: CoreTestConstants.presetZipSymlinkExternalAttrs
            ),
        ])
        expectInvalidArchive {
            _ = try PresetZipArchive.read(data: symlinkZip)
        }

        for badPath in CoreTestConstants.presetZipBadPaths {
            let badZip = buildRawZip(entries: [makeStoredSpec(path: badPath, payload: Data("x".utf8))])
            expectInvalidArchive {
                _ = try PresetZipArchive.read(data: badZip)
            }
        }

        let duplicateZip = buildRawZip(entries: [
            makeStoredSpec(path: CoreConstants.presetManifestEntryPath, payload: Data("{}".utf8)),
            makeStoredSpec(path: CoreConstants.presetManifestEntryPath, payload: Data("{}".utf8)),
        ])
        expectInvalidArchive {
            _ = try PresetZipArchive.read(data: duplicateZip)
        }

        let corruptCrcZip = buildRawZip(entries: [
            makeStoredSpec(
                path: CoreConstants.presetManifestEntryPath,
                payload: Data("{\"schemaVersion\":1}".utf8),
                crcOverride: 0xDEAD_BEEF
            ),
        ])
        expectInvalidArchive {
            _ = try PresetZipArchive.read(data: corruptCrcZip)
        }
    }

    /// 验证 plugins/ 下伪装为 .rs 的 Mach-O（CFFAEDFE / CAFEBABE）与 WASM（\0asm）魔数在读写两端均被拦截。
    @Test
    func rejectsMachOAndWasmMagicsDisguisedAsRustSourceInPluginsDir() {
        let binaryPayloads: [Data] = [
            Data(CoreTestConstants.presetZipMachOLittleEndianMagic),
            Data(CoreTestConstants.presetZipMachOFatMagic),
            Data(CoreTestConstants.presetZipWasmMagic),
        ]
        for binary in binaryPayloads {
            expectInvalidArchive {
                _ = try PresetZipArchive.write(entries: [
                    PresetZipEntry(path: CoreTestConstants.presetSamplePluginMainPath, data: binary),
                ])
            }
            let smuggledZip = buildRawZip(entries: [
                makeStoredSpec(path: CoreTestConstants.presetSamplePluginMainPath, payload: binary),
            ])
            expectInvalidArchive {
                _ = try PresetZipArchive.read(data: smuggledZip)
            }
        }
    }

    /// 构造指定长度带 PNG 魔数字节头的测试图片数据。
    private func makePNGBytes(totalLength: Int) -> Data {
        var data = Data(CoreConstants.wallpaperPNGMagicBytes)
        if totalLength > data.count {
            data.append(Data(repeating: 0x42, count: totalLength - data.count))
        }
        return data
    }

    /// 构造指定长度带 WebP 魔数字节头的测试图片数据。
    private func makeWebPBytes(totalLength: Int) -> Data {
        var data = Data(CoreConstants.wallpaperWebPRIFFMagicBytes)
        data.append(Data([0x24, 0x00, 0x00, 0x00]))
        data.append(Data(CoreConstants.wallpaperWebPTypeMagicBytes))
        if totalLength > data.count {
            data.append(Data(repeating: 0x33, count: totalLength - data.count))
        }
        return data
    }

    /// 创建单个 Store 条目原始 ZIP 规格并可选覆写标志位、CRC 或 POSIX 外部属性。
    private func makeStoredSpec(
        path: String,
        payload: Data,
        flags: UInt16 = CoreConstants.zipFlagUTF8,
        crcOverride: UInt32? = nil,
        externalAttrs: UInt32 = CoreConstants.zipPosixRegularFileAttrs
    ) -> RawZipEntrySpec {
        let crc = crcOverride ?? computeIEEECRC32(payload)
        return RawZipEntrySpec(
            path: path,
            payload: payload,
            flags: flags,
            method: CoreConstants.zipMethodStore,
            crc32: crc,
            uncompressedSize: UInt32(payload.count),
            externalAttrs: externalAttrs
        )
    }

    /// 按原始 ZIP 字节布局拼装不受写端安全白名单限制的恶意攻防测试归档。
    private func buildRawZip(entries: [RawZipEntrySpec]) -> Data {
        var archive = Data()
        var centralDir = Data()
        for entry in entries {
            let localOffset = archive.count
            let nameData = Data(entry.path.utf8)
            appendUInt32LE(CoreConstants.zipLocalFileHeaderSignature, to: &archive)
            appendUInt16LE(CoreConstants.zipVersionNeeded, to: &archive)
            appendUInt16LE(entry.flags, to: &archive)
            appendUInt16LE(entry.method, to: &archive)
            appendUInt16LE(0, to: &archive)
            appendUInt16LE(0x0021, to: &archive)
            appendUInt32LE(entry.crc32, to: &archive)
            appendUInt32LE(UInt32(entry.payload.count), to: &archive)
            appendUInt32LE(entry.uncompressedSize, to: &archive)
            appendUInt16LE(UInt16(nameData.count), to: &archive)
            appendUInt16LE(0, to: &archive)
            archive.append(nameData)
            archive.append(entry.payload)
            appendRawCDEntry(entry, nameData: nameData, localOffset: localOffset, to: &centralDir)
        }
        let cdOffset = archive.count
        archive.append(centralDir)
        appendUInt32LE(CoreConstants.zipEndOfCentralDirectorySignature, to: &archive)
        appendUInt16LE(0, to: &archive)
        appendUInt16LE(0, to: &archive)
        appendUInt16LE(UInt16(entries.count), to: &archive)
        appendUInt16LE(UInt16(entries.count), to: &archive)
        appendUInt32LE(UInt32(centralDir.count), to: &archive)
        appendUInt32LE(UInt32(cdOffset), to: &archive)
        appendUInt16LE(0, to: &archive)
        return archive
    }

    /// 向中央目录缓冲追加单条原始 ZIP 攻防条目记录头。
    private func appendRawCDEntry(_ entry: RawZipEntrySpec, nameData: Data, localOffset: Int, to data: inout Data) {
        appendUInt32LE(CoreConstants.zipCentralDirectorySignature, to: &data)
        appendUInt16LE(CoreConstants.zipVersionMadeByUnix, to: &data)
        appendUInt16LE(CoreConstants.zipVersionNeeded, to: &data)
        appendUInt16LE(entry.flags, to: &data)
        appendUInt16LE(entry.method, to: &data)
        appendUInt16LE(0, to: &data)
        appendUInt16LE(0x0021, to: &data)
        appendUInt32LE(entry.crc32, to: &data)
        appendUInt32LE(UInt32(entry.payload.count), to: &data)
        appendUInt32LE(entry.uncompressedSize, to: &data)
        appendUInt16LE(UInt16(nameData.count), to: &data)
        appendUInt16LE(0, to: &data)
        appendUInt16LE(0, to: &data)
        appendUInt16LE(0, to: &data)
        appendUInt16LE(0, to: &data)
        appendUInt32LE(entry.externalAttrs, to: &data)
        appendUInt32LE(UInt32(localOffset), to: &data)
        data.append(nameData)
    }

    /// 计算 IEEE 802.3 标准 CRC-32 校验和供原始 ZIP 攻防构造器使用。
    private func computeIEEECRC32(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFF_FFFF
        for byte in data {
            crc ^= UInt32(byte)
            for _ in 0 ..< 8 {
                crc = (crc & 1) != 0 ? ((crc >> 1) ^ 0xEDB8_8320) : (crc >> 1)
            }
        }
        return ~crc
    }

    /// 以小端序向缓冲追加 16 位无符号整数。
    private func appendUInt16LE(_ value: UInt16, to data: inout Data) {
        data.append(UInt8(value & 0xFF))
        data.append(UInt8((value >> 8) & 0xFF))
    }

    /// 以小端序向缓冲追加 32 位无符号整数。
    private func appendUInt32LE(_ value: UInt32, to data: inout Data) {
        data.append(UInt8(value & 0xFF))
        data.append(UInt8((value >> 8) & 0xFF))
        data.append(UInt8((value >> 16) & 0xFF))
        data.append(UInt8((value >> 24) & 0xFF))
    }

    /// 运行外部校验工具进程并返回其退出码。
    private func runTool(executable: String, arguments: [String]) throws -> Int32 {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.standardOutput = Pipe()
        process.standardError = Pipe()
        try process.run()
        process.waitUntilExit()
        return process.terminationStatus
    }

    /// 创建隔离测试用的临时文件夹。
    private func makeTempDirectory() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(
            "\(CoreTestConstants.presetTempDirPrefix)\(UUID().uuidString)",
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// 断言同步闭包抛出 presetInvalidArchive 领域错误。
    private func expectInvalidArchive(_ body: () throws -> Void) {
        do {
            try body()
            Issue.record("Expected SmartDesktopError.presetInvalidArchive")
        } catch let error as SmartDesktopError {
            #expect(error.code == .presetInvalidArchive)
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
    }
}
