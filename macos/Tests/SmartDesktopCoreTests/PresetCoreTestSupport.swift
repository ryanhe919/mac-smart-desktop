// 提供 SmartDesktopCoreTests 方案包测试复用的归档夹具构造、图像生成与断言辅助工具。
import Foundation
import SmartDesktopCore
import Testing

/// 收口方案包核心单元测试共用的归档样本构造、临时目录管理与错误码断言工具。
enum PresetCoreTestSupport {
    /// 构造包含完整资产、低清原图、纯文本插件与壁纸且全部哈希一致的合法归档条目映射。
    static func makeValidPresetArchiveEntries(
        presetId: String,
        name: String,
        updatedAt: Int64
    ) throws -> (PresetBundle, [String: Data]) {
        let webpBytes = makeWebPBytes(totalLength: CoreTestConstants.presetZipValidAssetPaddingBytes)
        let rawPNGBytes = makePNGBytes(totalLength: CoreTestConstants.presetZipValidAssetPaddingBytes)
        let wallBytes = makePNGBytes(totalLength: CoreTestConstants.presetZipValidWallpaperBytes)
        let rustBytes = Data(CoreTestConstants.presetSampleRustSource.utf8)
        let pluginManifest = makeSamplePluginManifest()
        let manifestBytes = try JSONEncoder().encode(pluginManifest)
        let sourceSha = try PresetBundleValidator.computePluginSourceHash(
            buildKind: .rustcSingle,
            sourceFilesByRelativePath: [CoreConstants.presetPluginMainSourcePath: rustBytes]
        )

        let bundle = PresetBundle(
            scope: .desktopPreset,
            metadata: PresetMetadata(
                presetId: presetId,
                name: name,
                description: "Core validator fixture",
                author: "SmartDesktop",
                tags: ["dev"],
                createdAt: CoreTestConstants.presetOlderTimestampMs,
                updatedAt: updatedAt,
                sourceAppVersion: CoreTestConstants.presetSampleAppVersion,
                includesWidgetState: false,
                includesWallpaper: true
            ),
            layout: PresetLayout(grid: .defaultConfig, defaultWidgetAppearance: WidgetAppearance(preset: .liquidGlass)),
            widgets: [makeSampleSandboxEntry()],
            plugins: [makeSamplePluginEntry(manifest: pluginManifest, sourceSha: sourceSha)],
            assets: [
                PresetAssetEntry(
                    assetRef: CoreTestConstants.presetSampleAssetRef,
                    archivePath: CoreTestConstants.presetSampleAssetArchivePath,
                    sha256: PresetBundleValidator.sha256Hex(of: webpBytes),
                    mimeType: CoreConstants.wallpaperWebPMimeType,
                    sizeBytes: webpBytes.count,
                    rawArchivePath: CoreTestConstants.presetSampleRawArchivePath,
                    rawSha256: PresetBundleValidator.sha256Hex(of: rawPNGBytes),
                    rawSizeBytes: rawPNGBytes.count
                ),
            ],
            wallpaper: PresetWallpaperEntry(
                archivePath: CoreTestConstants.presetSampleWallpaperArchivePath,
                sha256: PresetBundleValidator.sha256Hex(of: wallBytes),
                mimeType: CoreConstants.wallpaperPNGMimeType,
                sizeBytes: wallBytes.count,
                wallpaperTone: .dark,
                wallpaperLuminance: 0.22,
                dominantColor: "#162238"
            )
        )
        let bundleBytes = try JSONEncoder().encode(bundle)
        let entries: [String: Data] = [
            CoreConstants.presetManifestEntryPath: bundleBytes,
            CoreTestConstants.presetSampleAssetArchivePath: webpBytes,
            CoreTestConstants.presetSampleRawArchivePath: rawPNGBytes,
            CoreTestConstants.presetSampleWallpaperArchivePath: wallBytes,
            CoreTestConstants.presetSamplePluginManifestPath: manifestBytes,
            CoreTestConstants.presetSamplePluginMainPath: rustBytes,
        ]
        return (bundle, entries)
    }

    /// 构造仅包含单个声明式积木小组件的方案包用于校验 SafeAction 协议守卫。
    static func makeSingleBlockBundle(root: BlockNode) -> PresetBundle {
        PresetBundle(
            scope: .widgetSubset,
            metadata: PresetMetadata(
                presetId: CoreTestConstants.presetSampleId,
                name: CoreTestConstants.presetSampleName,
                createdAt: CoreTestConstants.presetOlderTimestampMs,
                updatedAt: CoreTestConstants.presetOlderTimestampMs,
                sourceAppVersion: CoreTestConstants.presetSampleAppVersion,
                includesWidgetState: false,
                includesWallpaper: false
            ),
            layout: PresetLayout(grid: .defaultConfig),
            widgets: [
                PresetWidgetEntry(
                    presetWidgetKey: "pw-blocks-1",
                    title: "Blocks",
                    source: .userPrompt,
                    status: .active,
                    locked: false,
                    sizeHint: .medium,
                    grid: GridRect(x: 0, y: 0, w: 4, h: 2),
                    priorityScore: 0.8,
                    userPrompt: nil,
                    capabilities: WidgetCapabilities(subscriptions: [], actions: [.openInChrome], storage: false),
                    state: [:],
                    payload: .schema(.blocks(root))
                ),
            ]
        )
    }

    /// 构造仅包含单个 XL 超大尺寸声明式组件的 PresetBundle 供归档与布局跨分支回归测试使用。
    static func makeExtraLargePresetBundle(rect: GridRect) -> PresetBundle {
        PresetBundle(
            scope: .widgetSubset,
            metadata: PresetMetadata(
                presetId: CoreTestConstants.presetSampleId,
                name: CoreTestConstants.presetSampleName,
                createdAt: CoreTestConstants.presetOlderTimestampMs,
                updatedAt: CoreTestConstants.presetNewerTimestampMs,
                sourceAppVersion: CoreTestConstants.presetSampleAppVersion,
                includesWidgetState: false,
                includesWallpaper: false
            ),
            layout: PresetLayout(grid: .defaultConfig),
            widgets: [
                PresetWidgetEntry(
                    presetWidgetKey: CoreTestConstants.presetXLWidgetKey,
                    title: CoreTestConstants.largeWidgetTitle,
                    source: .userPrompt,
                    status: .active,
                    locked: false,
                    sizeHint: .extraLarge,
                    grid: rect,
                    priorityScore: CoreTestConstants.largeWidgetPriority,
                    userPrompt: nil,
                    capabilities: WidgetCapabilities(subscriptions: [], actions: [], storage: false),
                    state: [:],
                    payload: .schema(
                        .quickNote(
                            QuickNoteConfig(
                                placeholder: CoreTestConstants.presetRegressionNotePlaceholder,
                                monospace: false,
                                copyable: true
                            )
                        )
                    )
                ),
            ]
        )
    }

    /// 构造用于布局适配与事务回滚断言的最小合法 WidgetInstance 实例。
    static func makeWidgetInstance(
        id: String,
        grid: GridRect,
        locked: Bool,
        priority: Double,
        sizeHint: SizeHint = .medium,
        source: WidgetSource = .auto
    ) -> WidgetInstance {
        WidgetInstance(
            id: id,
            title: "Card \(id)",
            source: source,
            status: .active,
            locked: locked,
            sizeHint: sizeHint,
            grid: grid,
            priorityScore: priority,
            userPrompt: nil,
            capabilities: WidgetCapabilities(subscriptions: [], actions: [], storage: false),
            state: [:],
            version: 1,
            createdAt: CoreTestConstants.presetOlderTimestampMs,
            updatedAt: CoreTestConstants.presetOlderTimestampMs,
            lastInteractedAt: CoreTestConstants.presetOlderTimestampMs,
            payload: .schema(.quickNote(QuickNoteConfig(placeholder: "Notes", monospace: true, copyable: true)))
        )
    }

    /// 构造指定长度带 PNG 魔数的测试图像字节数据。
    static func makePNGBytes(totalLength: Int) -> Data {
        var data = Data(CoreConstants.wallpaperPNGMagicBytes)
        data.append(Data(repeating: 0x55, count: max(0, totalLength - data.count)))
        return data
    }

    /// 构造指定长度带 WebP 魔数的测试图像字节数据。
    static func makeWebPBytes(totalLength: Int) -> Data {
        var data = Data(CoreConstants.wallpaperWebPRIFFMagicBytes)
        data.append(Data([0x24, 0x00, 0x00, 0x00]))
        data.append(Data(CoreConstants.wallpaperWebPTypeMagicBytes))
        data.append(Data(repeating: 0x66, count: max(0, totalLength - data.count)))
        return data
    }

    /// 定位仓库根目录路径以读取 shared/fixtures 下确定性夹具。
    static func repoRootURL(from filePath: String = #filePath) -> URL {
        var url = URL(fileURLWithPath: filePath)
        for _ in 0 ..< CoreTestConstants.repoRootParentDepth {
            url.deleteLastPathComponent()
        }
        return url
    }

    /// 创建隔离测试用的临时文件夹。
    static func makeTempDirectory() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(
            "\(CoreTestConstants.presetTempDirPrefix)\(UUID().uuidString)",
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// 断言同步闭包抛出 presetInvalidArchive 领域错误。
    static func expectInvalidArchive(_ body: () throws -> Void) {
        do {
            try body()
            Issue.record("Expected SmartDesktopError.presetInvalidArchive")
        } catch let error as SmartDesktopError {
            #expect(error.code == .presetInvalidArchive)
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
    }

    /// 拼装最小原始 Store ZIP 字节流以绕过写端去重构造读端大小写重复攻防样本。
    static func buildMinimalStoredZip(entries: [(String, Data)]) -> Data {
        var archive = Data()
        var centralDir = Data()
        for (path, payload) in entries {
            let localOffset = archive.count
            let nameData = Data(path.utf8)
            let crc = computeCRC32(payload)
            appendStoredLocalHeader(nameData: nameData, payload: payload, crc: crc, to: &archive)
            appendStoredCentralHeader(nameData: nameData, payload: payload, crc: crc, localOffset: localOffset, to: &centralDir)
        }
        let cdOffset = archive.count
        archive.append(centralDir)
        appendLE32(CoreConstants.zipEndOfCentralDirectorySignature, to: &archive)
        appendLE16(0, to: &archive)
        appendLE16(0, to: &archive)
        appendLE16(UInt16(entries.count), to: &archive)
        appendLE16(UInt16(entries.count), to: &archive)
        appendLE32(UInt32(centralDir.count), to: &archive)
        appendLE32(UInt32(cdOffset), to: &archive)
        appendLE16(0, to: &archive)
        return archive
    }

    /// 向原始 ZIP 缓冲写入单条 Store 本地文件头与原始负载字节。
    private static func appendStoredLocalHeader(nameData: Data, payload: Data, crc: UInt32, to data: inout Data) {
        appendLE32(CoreConstants.zipLocalFileHeaderSignature, to: &data)
        appendLE16(CoreConstants.zipVersionNeeded, to: &data)
        appendLE16(CoreConstants.zipFlagUTF8, to: &data)
        appendLE16(CoreConstants.zipMethodStore, to: &data)
        appendLE16(CoreConstants.zipDefaultDosTime, to: &data)
        appendLE16(CoreConstants.zipDefaultDosDate, to: &data)
        appendLE32(crc, to: &data)
        appendLE32(UInt32(payload.count), to: &data)
        appendLE32(UInt32(payload.count), to: &data)
        appendLE16(UInt16(nameData.count), to: &data)
        appendLE16(0, to: &data)
        data.append(nameData)
        data.append(payload)
    }

    /// 向原始 ZIP 中央目录缓冲写入单条 Store 条目元数据记录。
    private static func appendStoredCentralHeader(
        nameData: Data,
        payload: Data,
        crc: UInt32,
        localOffset: Int,
        to data: inout Data
    ) {
        appendLE32(CoreConstants.zipCentralDirectorySignature, to: &data)
        appendLE16(CoreConstants.zipVersionMadeByUnix, to: &data)
        appendLE16(CoreConstants.zipVersionNeeded, to: &data)
        appendLE16(CoreConstants.zipFlagUTF8, to: &data)
        appendLE16(CoreConstants.zipMethodStore, to: &data)
        appendLE16(CoreConstants.zipDefaultDosTime, to: &data)
        appendLE16(CoreConstants.zipDefaultDosDate, to: &data)
        appendLE32(crc, to: &data)
        appendLE32(UInt32(payload.count), to: &data)
        appendLE32(UInt32(payload.count), to: &data)
        appendLE16(UInt16(nameData.count), to: &data)
        appendLE16(0, to: &data)
        appendLE16(0, to: &data)
        appendLE16(0, to: &data)
        appendLE16(0, to: &data)
        appendLE32(CoreConstants.zipPosixRegularFileAttrs, to: &data)
        appendLE32(UInt32(localOffset), to: &data)
        data.append(nameData)
    }

    /// 计算 IEEE 802.3 CRC-32 校验和供原始 ZIP 样本构造使用。
    private static func computeCRC32(_ data: Data) -> UInt32 {
        var crc: UInt32 = CoreTestConstants.presetCRC32InitialMask
        for byte in data {
            crc ^= UInt32(byte)
            for _ in 0 ..< 8 {
                crc = (crc & 1) != 0 ? ((crc >> 1) ^ CoreTestConstants.presetCRC32Polynomial) : (crc >> 1)
            }
        }
        return ~crc
    }

    /// 按小端序追加 16 位无符号整数。
    private static func appendLE16(_ value: UInt16, to data: inout Data) {
        data.append(UInt8(value & 0xFF))
        data.append(UInt8((value >> 8) & 0xFF))
    }

    /// 按小端序追加 32 位无符号整数。
    private static func appendLE32(_ value: UInt32, to data: inout Data) {
        data.append(UInt8(value & 0xFF))
        data.append(UInt8((value >> 8) & 0xFF))
        data.append(UInt8((value >> 16) & 0xFF))
        data.append(UInt8((value >> 24) & 0xFF))
    }

    /// 构造方案核心测试用单文件 RustPluginManifest 样本。
    private static func makeSamplePluginManifest() -> RustPluginManifest {
        RustPluginManifest(
            id: CoreTestConstants.presetSamplePluginId,
            name: "GPU Thermal",
            description: "Telemetry collector",
            version: "1.0.0",
            buildKind: .rustcSingle,
            source: .local,
            topics: [CoreTestConstants.presetSamplePluginTopic],
            permissions: PluginPermissions(readSystemMetrics: true),
            intervalMs: 2_000
        )
    }

    /// 构造绑定测试背景图与 Rust 插件的合法沙箱组件条目。
    private static func makeSampleSandboxEntry() -> PresetWidgetEntry {
        PresetWidgetEntry(
            presetWidgetKey: "pw-sandbox-thermal",
            title: "Thermal",
            source: .userPrompt,
            status: .active,
            locked: false,
            sizeHint: .medium,
            grid: GridRect(x: 0, y: 0, w: 4, h: 2),
            priorityScore: 0.9,
            userPrompt: "thermal",
            pluginId: CoreTestConstants.presetSamplePluginId,
            capabilities: WidgetCapabilities(
                subscriptions: [],
                pluginSubscriptions: [CoreTestConstants.presetSamplePluginTopic],
                actions: [.copyText],
                storage: false
            ),
            state: [:],
            appearance: WidgetAppearance(
                preset: .frostedPhoto,
                backdrop: WidgetBackdropConfig(
                    kind: .image,
                    image: WidgetBackdropImageConfig(
                        source: .userFile,
                        assetRef: CoreTestConstants.presetSampleAssetRef,
                        scrimOpacityFloor: 0.25
                    )
                )
            ),
            payload: .sandbox(CoreTestConstants.presetSampleSandboxHTML)
        )
    }

    /// 基于清单与源码哈希构造合法的 PresetPluginEntry 描述符。
    private static func makeSamplePluginEntry(
        manifest: RustPluginManifest,
        sourceSha: String
    ) -> PresetPluginEntry {
        PresetPluginEntry(
            id: manifest.id,
            name: manifest.name,
            description: manifest.description,
            version: manifest.version,
            buildKind: manifest.buildKind,
            topics: manifest.topics,
            permissions: manifest.permissions,
            intervalMs: manifest.intervalMs,
            sourceSha256: sourceSha,
            archiveDir: CoreTestConstants.presetSamplePluginDir,
            sourceFiles: [CoreConstants.presetPluginMainSourcePath]
        )
    }
}
