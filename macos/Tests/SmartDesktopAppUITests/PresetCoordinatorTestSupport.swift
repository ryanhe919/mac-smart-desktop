// 提供 PresetCoordinator 闭环测试复用的壁纸桩、插件宿主桩、编译器桩、图像合成与归档构造工具。
import CoreGraphics
import Foundation
import ImageIO
import SmartDesktopApp
import SmartDesktopCollectors
import SmartDesktopCore
import SmartDesktopLLM

/// 提供可配置固定毫秒时间戳的确定性时钟测试替身。
struct PresetFixedClock: ClockProtocol {
    let timestampMs: Int64

    /// 返回预设的固定毫秒时间戳对应的 Date 对象。
    func now() -> Date {
        Date(timeIntervalSince1970: Double(timestampMs) / 1_000.0)
    }

    /// 返回预设的固定 Unix 毫秒时间戳。
    func nowTimestampMs() -> Int64 {
        timestampMs
    }
}

/// 模拟桌面壁纸读取、应用与恢复的并发安全内存壁纸管理器测试桩。
actor PresetStubWallpaperManager: WallpaperManaging {
    private(set) var currentPath: String?
    private(set) var previousPath: String?
    private(set) var appliedHistory: [String] = []
    private let outputDirectory: URL

    /// 使用初始壁纸路径与生成壁纸落盘目录初始化壁纸管理器测试桩。
    init(initialWallpaperPath: String?, outputDirectory: URL) {
        currentPath = initialWallpaperPath
        self.outputDirectory = outputDirectory
    }

    /// 返回当前模拟桌面壁纸的磁盘绝对路径。
    func currentWallpaperPath() async -> String? {
        currentPath
    }

    /// 将导入壁纸写入测试隔离目录并记录原壁纸路径以供撤销恢复验证。
    func applyGeneratedWallpaper(_ image: ValidatedWallpaperImage) async throws -> WallpaperApplyResult {
        try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
        let targetURL = outputDirectory.appendingPathComponent("imported-\(UUID().uuidString).\(image.fileExtension)")
        try image.data.write(to: targetURL, options: .atomic)
        previousPath = currentPath
        currentPath = targetURL.path
        appliedHistory.append(targetURL.path)
        return WallpaperApplyResult(appliedPath: targetURL.path, previousWallpaperPath: previousPath)
    }

    /// 按绝对路径恢复指定模拟桌面壁纸路径并记录历史轨迹。
    func applyWallpaper(atPath path: String) async throws {
        previousPath = currentPath
        currentPath = path
        appliedHistory.append(path)
    }

    /// 恢复上一张模拟桌面壁纸路径并返回恢复后的地址。
    func restorePreviousWallpaper() async throws -> String? {
        guard let previousPath else {
            return nil
        }
        currentPath = previousPath
        appliedHistory.append(previousPath)
        return previousPath
    }

    /// 返回当前是否记录有上一张可恢复桌面壁纸。
    func hasPreviousWallpaper() async -> Bool {
        previousPath != nil
    }
}

/// 模拟本地 Rust 插件目录、注册授权开关、配置更新与版本回滚的宿主测试桩。
actor PresetStubPluginHost: RustPluginHosting {
    nonisolated let pluginsDirectoryURL: URL
    private var plugins: [String: RustPluginSummary]
    private var toolchain: RustToolchainStatus
    private(set) var registeredAutoApproveFlags: [Bool] = []
    private(set) var rolledBackSnapshots: [(pluginId: String, snapshotId: String?)] = []
    private(set) var scanCount: Int = 0

    /// 使用插件目录、初始插件列表与工具链探测状态初始化插件宿主测试桩。
    init(
        pluginsDirectoryURL: URL,
        plugins: [RustPluginSummary] = [],
        toolchain: RustToolchainStatus
    ) {
        self.pluginsDirectoryURL = pluginsDirectoryURL
        self.plugins = Dictionary(uniqueKeysWithValues: plugins.map { ($0.id, $0) })
        self.toolchain = toolchain
    }

    /// 返回当前预设的工具链探测状态。
    func currentToolchainStatus() async -> RustToolchainStatus {
        toolchain
    }

    /// 返回按标识符排序的全部插件摘要列表。
    func listPlugins() async -> [RustPluginSummary] {
        plugins.values.sorted { $0.id < $1.id }
    }

    /// 模拟扫描本地插件目录并递增扫描计数。
    func scanLocalPlugins() async -> (plugins: [RustPluginSummary], toolchain: RustToolchainStatus) {
        scanCount += 1
        return await (listPlugins(), toolchain)
    }

    /// 记录调用方传入的 autoApprove 参数并以严格遵循门禁的状态注册已编译插件。
    func registerCompiledPlugin(
        _ output: RustPluginCompileOutput,
        autoApprove: Bool
    ) async throws -> RustPluginSummary {
        registeredAutoApproveFlags.append(autoApprove)
        let manifest = output.manifest
        let nowMs = AppUITestConstants.presetImportClockMs
        let summary = RustPluginSummary(
            id: manifest.id,
            name: manifest.name,
            description: manifest.description,
            version: manifest.version,
            buildKind: manifest.buildKind,
            source: manifest.source,
            topics: manifest.topics,
            permissions: manifest.permissions,
            intervalMs: manifest.intervalMs,
            approvalState: autoApprove ? .approved : .pending,
            enabled: autoApprove,
            status: autoApprove ? .running : .pendingApproval,
            sourceHash: output.sourceHash,
            sourcePreview: output.sourcePreview,
            lastError: nil,
            lastSignalAt: nil,
            createdAt: nowMs,
            updatedAt: nowMs,
            samplePayloads: manifest.samplePayloads,
            executionEngine: manifest.executionEngine
        )
        plugins[manifest.id] = summary
        return summary
    }

    /// 批准指定插件并标记为启用运行状态。
    func approvePlugin(id: String) async throws -> RustPluginSummary {
        guard var summary = plugins[id] else {
            throw SmartDesktopError.pluginNotFound(id)
        }
        summary.approvalState = .approved
        summary.enabled = true
        summary.status = .running
        plugins[id] = summary
        return summary
    }

    /// 切换指定插件启用状态。
    func setPluginEnabled(id: String, enabled: Bool) async throws -> RustPluginSummary {
        guard var summary = plugins[id] else {
            throw SmartDesktopError.pluginNotFound(id)
        }
        summary.enabled = enabled
        plugins[id] = summary
        return summary
    }

    /// 从内存表移除指定插件。
    func removePlugin(id: String) async throws {
        plugins.removeValue(forKey: id)
    }

    /// 更新指定插件持久化配置字段并返回更新后的摘要。
    func updatePluginConfig(id: String, config: JSONObject, intervalMs: Int?) async throws -> RustPluginSummary {
        guard var summary = plugins[id] else {
            throw SmartDesktopError.pluginNotFound(id)
        }
        summary.config = config
        if let intervalMs {
            summary.intervalMs = intervalMs
        }
        plugins[id] = summary
        return summary
    }

    /// 记录插件快照回滚调用并返回当前摘要。
    func rollbackPlugin(id: String, snapshotId: String?) async throws -> RustPluginSummary {
        rolledBackSnapshots.append((pluginId: id, snapshotId: snapshotId))
        guard let summary = plugins[id] else {
            throw SmartDesktopError.pluginNotFound(id)
        }
        return summary
    }

    /// 模拟暂停全部插件回调。
    func setPaused(_ paused: Bool) async {}

    /// 模拟停止全部插件回调。
    func stopAll() async {}
}

/// 模拟本地 Rust 插件编译器以在零外部 rustc 依赖下验证重编译与强制待批准流程。
actor PresetStubPluginCompiler: RustPluginCompiling {
    private let pluginsDirectoryURL: URL
    private let toolchain: RustToolchainStatus
    private(set) var compileCount: Int = 0

    /// 使用插件根目录与工具链状态初始化编译器测试桩。
    init(pluginsDirectoryURL: URL, toolchain: RustToolchainStatus) {
        self.pluginsDirectoryURL = pluginsDirectoryURL
        self.toolchain = toolchain
    }

    /// 返回预设工具链状态。
    func detectToolchain() async -> RustToolchainStatus {
        toolchain
    }

    /// 读取落盘源码、计算源码哈希并写入模拟可执行产物返回编译输出。
    func compile(_ request: RustPluginCompileRequest) async throws -> RustPluginCompileOutput {
        compileCount += 1
        let pluginDir = pluginsDirectoryURL.appendingPathComponent(request.manifest.id, isDirectory: true)
        let srcURL = pluginDir.appendingPathComponent(CoreConstants.presetPluginMainSourcePath)
        let rawSource = try Data(contentsOf: srcURL)
        let hash = PresetBundleValidator.sha256Hex(of: rawSource)
        let binDir = pluginDir.appendingPathComponent("bin", isDirectory: true)
        try FileManager.default.createDirectory(at: binDir, withIntermediateDirectories: true)
        let binaryURL = binDir.appendingPathComponent(request.manifest.id)
        try Data("#!/bin/sh\necho ok\n".utf8).write(to: binaryURL, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: binaryURL.path)
        try hash.write(to: pluginDir.appendingPathComponent("source.sha256"), atomically: true, encoding: .utf8)
        return RustPluginCompileOutput(
            manifest: request.manifest,
            sourceHash: hash,
            binaryURL: binaryURL,
            sourcePreview: String(data: rawSource, encoding: .utf8)
        )
    }
}

/// 汇总方案协调器测试中常用的目录、图像合成、插件磁盘布置与工具链状态构造辅助工具。
enum PresetUITestSupport {
    /// 创建测试隔离使用的临时根目录。
    static func makeTempDirectory() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(
            "\(AppUITestConstants.presetTempDirPrefix)\(UUID().uuidString)",
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// 构造可用或不可用状态的 RustToolchainStatus 样本。
    static func makeToolchain(available: Bool) -> RustToolchainStatus {
        RustToolchainStatus(
            available: available,
            rustcPath: available ? AppUITestConstants.pluginRouteRustcPath : nil,
            rustcVersion: available ? AppUITestConstants.pluginRouteRustcVersion : nil,
            cargoPath: nil,
            cargoVersion: nil,
            installHint: CoreConstants.rustupInstallHint,
            checkedAt: AppUITestConstants.presetFixedClockMs
        )
    }

    /// 在指定插件目录内落盘完整清单、源码、哈希、可执行文件及应被排除的运行产物用于导出或快照测试。
    @discardableResult
    static func seedLocalPluginOnDisk(
        pluginsRoot: URL,
        pluginId: String = AppUITestConstants.presetPluginId,
        rustSource: String,
        samplePayloads: [String: JSONObject]? = [AppUITestConstants.presetPluginTopic: ["tempC": .int(54)]],
        includeForbiddenRuntimeFiles: Bool = false
    ) throws -> (manifest: RustPluginManifest, sourceHash: String) {
        let fm = FileManager.default
        let pluginDir = pluginsRoot.appendingPathComponent(pluginId, isDirectory: true)
        let srcDir = pluginDir.appendingPathComponent("src", isDirectory: true)
        let binDir = pluginDir.appendingPathComponent("bin", isDirectory: true)
        try fm.createDirectory(at: srcDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: binDir, withIntermediateDirectories: true)

        let manifest = RustPluginManifest(
            id: pluginId,
            name: AppUITestConstants.presetPluginName,
            description: AppUITestConstants.presetPluginDesc,
            version: CoreConstants.pluginDefaultVersion,
            buildKind: .rustcSingle,
            source: .local,
            topics: [AppUITestConstants.presetPluginTopic],
            permissions: PluginPermissions(readSystemMetrics: true),
            intervalMs: CoreConstants.pluginDefaultIntervalMs,
            configSchema: [
                PluginFieldSpec(key: "logPath", label: "日志路径", type: .path, required: false),
                PluginFieldSpec(key: "note", label: "备注", type: .string, required: false),
            ],
            samplePayloads: samplePayloads
        )
        let manifestData = try JSONEncoder().encode(manifest)
        try manifestData.write(to: pluginDir.appendingPathComponent("manifest.json"), options: .atomic)
        let srcData = Data(rustSource.utf8)
        try srcData.write(to: srcDir.appendingPathComponent("main.rs"), options: .atomic)
        let hash = PresetBundleValidator.sha256Hex(of: srcData)
        try hash.write(to: pluginDir.appendingPathComponent("source.sha256"), atomically: true, encoding: .utf8)

        let binURL = binDir.appendingPathComponent(pluginId)
        try Data([0xCF, 0xFA, 0xED, 0xFE, 0x00, 0x00, 0x00, 0x01]).write(to: binURL, options: .atomic)
        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: binURL.path)

        if includeForbiddenRuntimeFiles {
            let dataDir = pluginDir.appendingPathComponent("data", isDirectory: true)
            try fm.createDirectory(at: dataDir, withIntermediateDirectories: true)
            try Data("{\"secret\":\"private-kv\"}".utf8).write(to: dataDir.appendingPathComponent("kv.json"))
        }
        return (manifest, hash)
    }

    /// 构造与磁盘插件对应的 RustPluginSummary 模型（可附带含 path 与敏感文本的配置）。
    static func makePluginSummary(
        manifest: RustPluginManifest,
        sourceHash: String,
        config: JSONObject? = nil
    ) -> RustPluginSummary {
        RustPluginSummary(
            id: manifest.id,
            name: manifest.name,
            description: manifest.description,
            version: manifest.version,
            buildKind: manifest.buildKind,
            source: .aiGenerated,
            topics: manifest.topics,
            permissions: manifest.permissions,
            intervalMs: manifest.intervalMs,
            approvalState: .approved,
            enabled: true,
            status: .running,
            sourceHash: sourceHash,
            sourcePreview: nil,
            lastError: nil,
            lastSignalAt: AppUITestConstants.presetFixedClockMs,
            createdAt: AppUITestConstants.presetFixedClockMs,
            updatedAt: AppUITestConstants.presetFixedClockMs,
            configSchema: manifest.configSchema,
            config: config,
            samplePayloads: manifest.samplePayloads
        )
    }

    /// 使用 CoreGraphics 合成单色合法 PNG 图像字节数据（满足 >= 1 KB 或图像魔数测试要求）。
    static func synthesizePNG(
        edgePx: Int = AppUITestConstants.presetAssetImageEdgePx,
        red: CGFloat,
        green: CGFloat,
        blue: CGFloat,
        minimumBytes: Int = 0
    ) throws -> Data {
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                  data: nil,
                  width: edgePx,
                  height: edgePx,
                  bitsPerComponent: 8,
                  bytesPerRow: edgePx * 4,
                  space: colorSpace,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else {
            throw SmartDesktopError.internalError("Failed creating CGContext")
        }
        context.setFillColor(red: red, green: green, blue: blue, alpha: 1.0)
        context.fill(CGRect(x: 0, y: 0, width: edgePx, height: edgePx))
        guard let image = context.makeImage() else {
            throw SmartDesktopError.internalError("Failed creating CGImage")
        }
        let mutable = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(mutable, AppConstants.widgetAssetPNGUTI as CFString, 1, nil) else {
            throw SmartDesktopError.internalError("Failed creating PNG destination")
        }
        CGImageDestinationAddImage(dest, image, nil)
        guard CGImageDestinationFinalize(dest) else {
            throw SmartDesktopError.internalError("Failed finalizing PNG")
        }
        var data = mutable as Data
        if data.count < minimumBytes {
            data.append(Data(repeating: 0x00, count: minimumBytes - data.count))
        }
        return data
    }

    /// 创建用于测试隔离的内存 DesktopStateService。
    @MainActor
    static func makeInMemoryStateService() throws -> DesktopStateService {
        let db = try SQLiteDatabase.inMemory()
        guard let utc = TimeZone(identifier: AppUITestConstants.utcTimeZoneIdentifier) else {
            throw SmartDesktopError.internalError("Missing UTC timezone")
        }
        return try DesktopStateService(database: db, timeZoneProvider: { utc })
    }
}
