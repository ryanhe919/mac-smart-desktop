// 提供方案包安全回归测试共用的 Cargo 编译器桩、失败壁纸桩、Bridge 收集器与归档夹具构造器。
import Foundation
import SmartDesktopApp
import SmartDesktopCollectors
import SmartDesktopCore

/// 支持计算 Cargo 与单文件真实源码哈希并可模拟编译失败的编译器测试桩。
actor PresetCargoAwareStubCompiler: RustPluginCompiling {
    private let pluginsDirectoryURL: URL
    private let toolchain: RustToolchainStatus
    private let shouldFail: Bool
    private(set) var compileCount: Int = 0

    /// 使用插件目录、工具链状态与是否模拟失败开关初始化编译器测试桩。
    init(pluginsDirectoryURL: URL, toolchain: RustToolchainStatus, shouldFail: Bool) {
        self.pluginsDirectoryURL = pluginsDirectoryURL
        self.toolchain = toolchain
        self.shouldFail = shouldFail
    }

    /// 返回预设的 Rust 工具链探测状态。
    func detectToolchain() async -> RustToolchainStatus {
        toolchain
    }

    /// 累加编译计数并在允许时使用与生产一致的源码哈希落盘可执行产物与 source.sha256。
    func compile(_ request: RustPluginCompileRequest) async throws -> RustPluginCompileOutput {
        compileCount += 1
        if shouldFail {
            throw SmartDesktopError.pluginCompileFailed(AppUITestConstants.presetSimulatedCompileFailure)
        }
        let pluginDir = pluginsDirectoryURL.appendingPathComponent(request.manifest.id, isDirectory: true)
        let hash = try RustPluginCompiler.computeSourceHash(pluginDir: pluginDir, buildKind: request.manifest.buildKind)
        let binDir = pluginDir.appendingPathComponent(CollectorsConstants.pluginBinDirName, isDirectory: true)
        try FileManager.default.createDirectory(at: binDir, withIntermediateDirectories: true)
        let binaryURL = binDir.appendingPathComponent(request.manifest.id, isDirectory: false)
        try Data("#!/bin/sh\nexit 0\n".utf8).write(to: binaryURL, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: binaryURL.path)
        try hash.write(
            to: pluginDir.appendingPathComponent(CollectorsConstants.pluginSourceHashFileName, isDirectory: false),
            atomically: true,
            encoding: .utf8
        )
        return RustPluginCompileOutput(
            manifest: request.manifest,
            sourceHash: hash,
            binaryURL: binaryURL,
            sourcePreview: RustPluginCompiler.readSourcePreview(pluginDir: pluginDir)
        )
    }
}

/// 在 applyGeneratedWallpaper 时抛出模拟错误以验证部分失败后仍保留撤销快照的壁纸管理器桩。
actor PresetFailingWallpaperManager: WallpaperManaging {
    private(set) var currentPath: String?
    private(set) var restoreCount: Int = 0

    /// 使用初始桌面壁纸路径初始化失败壁纸管理器测试桩。
    init(initialWallpaperPath: String?) {
        currentPath = initialWallpaperPath
    }

    /// 返回当前模拟桌面壁纸路径。
    func currentWallpaperPath() async -> String? {
        currentPath
    }

    /// 模拟导入阶段壁纸应用失败并抛出领域错误。
    func applyGeneratedWallpaper(_ image: ValidatedWallpaperImage) async throws -> WallpaperApplyResult {
        throw SmartDesktopError.actionFailed(AppUITestConstants.presetSimulatedWallpaperFailure)
    }

    /// 记录显式按路径恢复壁纸的调用。
    func applyWallpaper(atPath path: String) async throws {
        currentPath = path
        restoreCount += 1
    }

    /// 模拟恢复上一张壁纸并返回当前路径。
    func restorePreviousWallpaper() async throws -> String? {
        restoreCount += 1
        return currentPath
    }

    /// 返回当前不存在可恢复历史壁纸标记。
    func hasPreviousWallpaper() async -> Bool {
        false
    }
}

/// 在内存中收集 BridgeRouter 输出 JSON 响应供回归测试解码断言。
@MainActor
final class PresetRegressionBridgeSink: BridgeMessageSink {
    private(set) var rawMessages: [String] = []

    /// 记录单条下发给画布的 Bridge JSON 字符串。
    func sendBridgeJSON(_ json: String) {
        rawMessages.append(json)
    }
}

/// 收口方案包安全回归测试复用的 Cargo、单文件、壁纸归档与小组件样本构造工具。
enum PresetRegressionTestSupport {
    /// 构造包含指定 Cargo.toml、src/main.rs 与可选伴生合法组件的 .cargo 方案归档字节。
    static func buildCargoPluginArchive(
        cargoToml: String,
        includeHelperFile: Bool,
        includeSafeCompanion: Bool
    ) throws -> Data {
        var sourceMap: [String: Data] = [
            CoreConstants.presetPluginCargoTomlFileName: Data(cargoToml.utf8),
            CoreConstants.presetPluginMainSourcePath: Data(AppUITestConstants.presetSafeRustSourceV1.utf8),
        ]
        if includeHelperFile {
            sourceMap[AppUITestConstants.presetCargoHelperRelPath] = Data(AppUITestConstants.presetCargoHelperRustSource.utf8)
        }
        let manifest = makeCargoPluginManifest()
        var widgets = [makeCargoBoundWidget(pluginId: manifest.id)]
        if includeSafeCompanion {
            widgets.append(makeSafeCompanionWidget())
        }
        return try packPluginArchive(manifest: manifest, sourceMap: sourceMap, widgets: widgets)
    }

    /// 构造绑定单文件 Rust 插件的完整 .sdpreset 归档字节数据。
    static func buildSingleFilePluginArchive(rustSource: String) throws -> Data {
        let manifest = RustPluginManifest(
            id: AppUITestConstants.presetPluginId,
            name: AppUITestConstants.presetPluginName,
            description: AppUITestConstants.presetPluginDesc,
            version: CoreConstants.pluginDefaultVersion,
            buildKind: .rustcSingle,
            source: .local,
            topics: [AppUITestConstants.presetPluginTopic],
            permissions: PluginPermissions(readSystemMetrics: true),
            intervalMs: CoreConstants.pluginDefaultIntervalMs
        )
        let sourceMap = [CoreConstants.presetPluginMainSourcePath: Data(rustSource.utf8)]
        return try packPluginArchive(
            manifest: manifest,
            sourceMap: sourceMap,
            widgets: [makeSingleFileBoundWidget(pluginId: manifest.id)]
        )
    }

    /// 打包单插件清单、纯文本源码集合与关联组件列表为校验一致的 .sdpreset 字节数据。
    private static func packPluginArchive(
        manifest: RustPluginManifest,
        sourceMap: [String: Data],
        widgets: [PresetWidgetEntry]
    ) throws -> Data {
        let sourceSha = try PresetBundleValidator.computePluginSourceHash(
            buildKind: manifest.buildKind,
            sourceFilesByRelativePath: sourceMap
        )
        let archiveDir = "\(CoreConstants.presetPluginsPathPrefix)\(manifest.id)"
        let pluginEntry = PresetPluginEntry(
            id: manifest.id,
            name: manifest.name,
            description: manifest.description,
            version: manifest.version,
            buildKind: manifest.buildKind,
            topics: manifest.topics,
            permissions: manifest.permissions,
            intervalMs: manifest.intervalMs,
            sourceSha256: sourceSha,
            archiveDir: archiveDir,
            sourceFiles: sourceMap.keys.sorted()
        )
        let bundle = PresetBundle(
            scope: .desktopPreset,
            metadata: PresetMetadata(
                presetId: AppUITestConstants.presetCargoBundleId,
                name: AppUITestConstants.presetCargoBundleName,
                createdAt: AppUITestConstants.presetFixedClockMs,
                updatedAt: AppUITestConstants.presetFixedClockMs,
                sourceAppVersion: AppUITestConstants.presetAppVersion,
                includesWidgetState: false,
                includesWallpaper: false
            ),
            layout: PresetLayout(grid: .defaultConfig),
            widgets: widgets,
            plugins: [pluginEntry]
        )
        let bundleData = try JSONEncoder().encode(bundle)
        let manifestData = try JSONEncoder().encode(manifest)
        var zipEntries = [
            PresetZipEntry(path: CoreConstants.presetManifestEntryPath, data: bundleData),
            PresetZipEntry(path: "\(archiveDir)/\(CoreConstants.presetPluginManifestFileName)", data: manifestData),
        ]
        for (relativePath, bytes) in sourceMap {
            zipEntries.append(PresetZipEntry(path: "\(archiveDir)/\(relativePath)", data: bytes))
        }
        return try PresetZipArchive.write(entries: zipEntries)
    }

    /// 构造包含单张合法组件、默认外观与有效 PNG 壁纸的方案归档用于部分失败撤销测试。
    static func buildWallpaperPresetArchive() throws -> Data {
        let wallBytes = try PresetUITestSupport.synthesizePNG(
            red: 0.14,
            green: 0.28,
            blue: 0.56,
            minimumBytes: CoreConstants.presetMinWallpaperBytes + 512
        )
        let wallPath = "\(CoreConstants.presetWallpaperEntryPrefix)\(AppConstants.widgetAssetRawFileExtension)"
        let wallpaperEntry = PresetWallpaperEntry(
            archivePath: wallPath,
            sha256: PresetBundleValidator.sha256Hex(of: wallBytes),
            mimeType: CoreConstants.wallpaperPNGMimeType,
            sizeBytes: wallBytes.count,
            wallpaperTone: .dark,
            wallpaperLuminance: 0.2
        )
        let bundle = PresetBundle(
            scope: .desktopPreset,
            metadata: PresetMetadata(
                presetId: AppUITestConstants.presetPartialFailBundleId,
                name: AppUITestConstants.presetPartialFailBundleName,
                createdAt: AppUITestConstants.presetFixedClockMs,
                updatedAt: AppUITestConstants.presetFixedClockMs,
                sourceAppVersion: AppUITestConstants.presetAppVersion,
                includesWidgetState: false,
                includesWallpaper: true
            ),
            layout: PresetLayout(
                grid: .defaultConfig,
                defaultWidgetAppearance: WidgetAppearance(preset: .auroraMesh, inkMode: .auto)
            ),
            widgets: [makeSafeCompanionWidget()],
            wallpaper: wallpaperEntry
        )
        let bundleData = try JSONEncoder().encode(bundle)
        return try PresetZipArchive.write(entries: [
            PresetZipEntry(path: CoreConstants.presetManifestEntryPath, data: bundleData),
            PresetZipEntry(path: wallPath, data: wallBytes),
        ])
    }

    /// 构造绑定指定背景图资产标识的活跃沙箱小组件实例。
    static func makeImageBackdropWidget(id: String, title: String, assetRef: String, x: Int) -> WidgetInstance {
        let appearance = WidgetAppearance(
            preset: .frostedPhoto,
            backdrop: WidgetBackdropConfig(
                kind: .image,
                image: WidgetBackdropImageConfig(source: .userFile, assetRef: assetRef, scrimOpacityFloor: 0.25)
            )
        )
        return WidgetInstance(
            id: id,
            title: title,
            source: .auto,
            status: .active,
            locked: false,
            sizeHint: .small,
            grid: GridRect(x: x, y: 0, w: 3, h: 2),
            priorityScore: 0.85,
            userPrompt: nil,
            capabilities: WidgetCapabilities(subscriptions: [], actions: [], storage: false),
            state: [:],
            appearance: appearance,
            version: 1,
            createdAt: AppUITestConstants.presetFixedClockMs,
            updatedAt: AppUITestConstants.presetFixedClockMs,
            lastInteractedAt: AppUITestConstants.presetFixedClockMs,
            payload: .schema(.quickNote(QuickNoteConfig(placeholder: title, monospace: false, copyable: true)))
        )
    }

    /// 构造携带指定私有状态字典的速记便签小组件实例。
    static func makeStateWidget(id: String, title: String, state: JSONObject, x: Int) -> WidgetInstance {
        WidgetInstance(
            id: id,
            title: title,
            source: .auto,
            status: .active,
            locked: false,
            sizeHint: .small,
            grid: GridRect(x: x, y: 4, w: 2, h: 2),
            priorityScore: 0.75,
            userPrompt: nil,
            capabilities: WidgetCapabilities(subscriptions: [], actions: [], storage: true),
            state: state,
            version: 1,
            createdAt: AppUITestConstants.presetFixedClockMs,
            updatedAt: AppUITestConstants.presetFixedClockMs,
            lastInteractedAt: AppUITestConstants.presetFixedClockMs,
            payload: .schema(.quickNote(QuickNoteConfig(placeholder: title, monospace: false, copyable: true)))
        )
    }

    /// 构造 Cargo 回归测试插件的 RustPluginManifest 样本。
    private static func makeCargoPluginManifest() -> RustPluginManifest {
        RustPluginManifest(
            id: AppUITestConstants.presetCargoPluginId,
            name: AppUITestConstants.presetCargoPluginName,
            description: AppUITestConstants.presetCargoPluginDesc,
            version: CoreConstants.pluginDefaultVersion,
            buildKind: .cargo,
            source: .local,
            topics: [AppUITestConstants.presetCargoPluginTopic],
            permissions: PluginPermissions(readSystemMetrics: true),
            intervalMs: CoreConstants.pluginDefaultIntervalMs
        )
    }

    /// 构造绑定测试 Cargo 插件的方案沙箱组件条目。
    private static func makeCargoBoundWidget(pluginId: String) -> PresetWidgetEntry {
        PresetWidgetEntry(
            presetWidgetKey: AppUITestConstants.presetCargoWidgetKey,
            title: AppUITestConstants.presetCargoWidgetTitle,
            source: .userPrompt,
            status: .active,
            locked: false,
            sizeHint: .medium,
            grid: GridRect(x: 0, y: 0, w: 4, h: 2),
            priorityScore: 0.9,
            userPrompt: AppUITestConstants.presetCargoWidgetTitle,
            pluginId: pluginId,
            capabilities: WidgetCapabilities(
                subscriptions: [],
                pluginSubscriptions: [AppUITestConstants.presetCargoPluginTopic],
                actions: [],
                storage: false
            ),
            state: [:],
            payload: .sandbox(AppUITestConstants.presetSafeSandboxHTML)
        )
    }

    /// 构造绑定单文件测试插件的方案沙箱组件条目。
    private static func makeSingleFileBoundWidget(pluginId: String) -> PresetWidgetEntry {
        PresetWidgetEntry(
            presetWidgetKey: AppUITestConstants.presetCargoWidgetKey,
            title: AppUITestConstants.presetCargoWidgetTitle,
            source: .userPrompt,
            status: .active,
            locked: false,
            sizeHint: .medium,
            grid: GridRect(x: 0, y: 0, w: 4, h: 2),
            priorityScore: 0.9,
            userPrompt: AppUITestConstants.presetCargoWidgetTitle,
            pluginId: pluginId,
            capabilities: WidgetCapabilities(
                subscriptions: [],
                pluginSubscriptions: [AppUITestConstants.presetPluginTopic],
                actions: [],
                storage: false
            ),
            state: [:],
            payload: .sandbox(AppUITestConstants.presetSafeSandboxHTML)
        )
    }

    /// 构造无插件依赖的安全声明式伴生组件条目。
    private static func makeSafeCompanionWidget() -> PresetWidgetEntry {
        PresetWidgetEntry(
            presetWidgetKey: AppUITestConstants.presetCompanionWidgetKey,
            title: AppUITestConstants.presetCompanionWidgetTitle,
            source: .auto,
            status: .active,
            locked: false,
            sizeHint: .small,
            grid: GridRect(x: 4, y: 0, w: 2, h: 2),
            priorityScore: 0.8,
            userPrompt: nil,
            capabilities: WidgetCapabilities(subscriptions: [], actions: [], storage: false),
            state: [:],
            payload: .schema(
                .quickNote(
                    QuickNoteConfig(
                        placeholder: AppUITestConstants.presetCompanionWidgetTitle,
                        monospace: false,
                        copyable: true
                    )
                )
            )
        )
    }
}
