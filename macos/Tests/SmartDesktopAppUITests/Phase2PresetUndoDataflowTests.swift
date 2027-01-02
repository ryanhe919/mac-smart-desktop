// 回归验证 DF-01 PresetCoordinator.undoLastImport 返回并广播回滚后最新主题与插件状态快照。
import Foundation
import SmartDesktopCore
import Testing
@testable import SmartDesktopApp

/// 模拟壁纸回滚并将最新后置主题同步写入 DesktopStateService 的壁纸管理器测试桩。
private final class Phase2UndoWallpaperStub: WallpaperManaging, @unchecked Sendable {
    private let onApplyPath: @Sendable (String) async -> Void

    /// 使用壁纸路径应用回调初始化撤销回滚测试桩。
    init(onApplyPath: @escaping @Sendable (String) async -> Void) {
        self.onApplyPath = onApplyPath
    }

    /// 返回预设撤销前壁纸路径。
    func currentWallpaperPath() async -> String? {
        AppUITestConstants.phase2PresetPrevWallpaperPath
    }

    /// 未在撤销测试使用的生成壁纸占位实现。
    func applyGeneratedWallpaper(_ image: ValidatedWallpaperImage) async throws -> WallpaperApplyResult {
        throw SmartDesktopError.internalError("Unused")
    }

    /// 触发外部主题刷新回调以模拟真实壁纸恢复引发的 AppearanceMonitor 同步。
    func applyWallpaper(atPath path: String) async throws {
        await onApplyPath(path)
    }

    /// 未在带路径撤销路径使用的回滚占位实现。
    func restorePreviousWallpaper() async throws -> String? {
        nil
    }

    /// 返回存在可恢复壁纸标志。
    func hasPreviousWallpaper() async -> Bool {
        true
    }
}

/// 模拟插件回滚并将内存插件列表切回 v1 摘要的 RustPluginHosting 测试桩。
private actor Phase2UndoPluginHostStub: RustPluginHosting {
    nonisolated let pluginsDirectoryURL = URL(fileURLWithPath: "/tmp/p2-undo-plugins", isDirectory: true)
    private var currentPlugin: RustPluginSummary
    private let restoredPlugin: RustPluginSummary
    private let toolchain: RustToolchainStatus
    private(set) var rolledBackPairs: [(String, String?)] = []

    /// 使用回滚前 v2 插件、回滚后 v1 插件与工具链状态初始化测试桩。
    init(
        currentPlugin: RustPluginSummary,
        restoredPlugin: RustPluginSummary,
        toolchain: RustToolchainStatus
    ) {
        self.currentPlugin = currentPlugin
        self.restoredPlugin = restoredPlugin
        self.toolchain = toolchain
    }

    /// 返回预设工具链状态。
    func currentToolchainStatus() async -> RustToolchainStatus {
        toolchain
    }

    /// 返回当前生效的单条插件摘要。
    func listPlugins() async -> [RustPluginSummary] {
        [currentPlugin]
    }

    /// 返回扫描结果。
    func scanLocalPlugins() async -> (plugins: [RustPluginSummary], toolchain: RustToolchainStatus) {
        ([currentPlugin], toolchain)
    }

    /// 未使用的注册占位方法。
    func registerCompiledPlugin(_ output: RustPluginCompileOutput, autoApprove: Bool) async throws -> RustPluginSummary {
        currentPlugin
    }

    /// 未使用的批准占位方法。
    func approvePlugin(id: String) async throws -> RustPluginSummary {
        currentPlugin
    }

    /// 未使用的启停占位方法。
    func setPluginEnabled(id: String, enabled: Bool) async throws -> RustPluginSummary {
        currentPlugin
    }

    /// 未使用的移除占位方法。
    func removePlugin(id: String) async throws {}

    /// 模拟暂停回调。
    func setPaused(_ paused: Bool) async {}

    /// 模拟退出停止回调。
    func stopAll() async {}

    /// 记录回滚参数并将当前插件切换为 v1 回滚后摘要。
    func rollbackPlugin(id: String, snapshotId: String?) async throws -> RustPluginSummary {
        rolledBackPairs.append((id, snapshotId))
        currentPlugin = restoredPlugin
        return restoredPlugin
    }
}

/// 覆盖 DF-01 预设导入撤销后置主题与插件快照一致性的回归测试套件。
@Suite(.serialized)
@MainActor
struct Phase2PresetUndoDataflowTests {
    /// 验证 PresetCoordinator.undoLastImport 返回并广播包含回滚后主题与回滚后插件状态的最终快照。
    @Test
    func presetUndoLastImportReturnsAndPushesPostRollbackThemeAndPluginSnapshot() async throws {
        let tempDir = try PresetUITestSupport.makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let staleTheme = ThemeState(
            appearance: .light,
            accentColor: AppUITestConstants.phase2PresetPreRollbackAccent,
            wallpaperTone: .light,
            wallpaperLuminance: AppUITestConstants.phase2PresetPreRollbackLuminance,
            reducedTransparency: false,
            reducedMotion: false
        )
        let restoredTheme = ThemeState(
            appearance: .dark,
            accentColor: AppUITestConstants.phase2PresetPostRollbackAccent,
            wallpaperTone: .dark,
            wallpaperLuminance: AppUITestConstants.phase2PresetPostRollbackLuminance,
            reducedTransparency: false,
            reducedMotion: false
        )
        let service = try DesktopStateService(database: SQLiteDatabase.inMemory(), initialTheme: staleTheme)
        let toolchain = PresetUITestSupport.makeToolchain(available: true)
        let pluginV1 = makePluginSummary(
            version: AppUITestConstants.phase2PresetV1Version,
            hash: AppUITestConstants.phase2PresetV1Hash
        )
        let pluginV2 = makePluginSummary(
            version: AppUITestConstants.phase2PresetV2Version,
            hash: AppUITestConstants.phase2PresetV2Hash
        )
        _ = service.updatePluginState(plugins: [pluginV2], rustToolchain: toolchain)

        let pluginHost = Phase2UndoPluginHostStub(
            currentPlugin: pluginV2,
            restoredPlugin: pluginV1,
            toolchain: toolchain
        )
        let wallpaperStub = Phase2UndoWallpaperStub { _ in
            await MainActor.run {
                _ = service.updateTheme(restoredTheme)
            }
        }
        let coordinator = PresetCoordinator(
            stateService: service,
            libraryStore: LocalPresetLibraryStore(directoryURL: tempDir.appendingPathComponent("Presets", isDirectory: true)),
            wallpaperManager: wallpaperStub,
            rustPluginHost: pluginHost
        )
        var pushedSnapshots: [StateSnapshot] = []
        coordinator.onPluginStateUpdated = { plugins, tc in
            _ = service.updatePluginState(plugins: plugins, rustToolchain: tc)
        }
        coordinator.onSnapshotUpdated = { snapshot in
            pushedSnapshots.append(snapshot)
        }

        let initialWidgets = service.currentSnapshot().widgets
        let undoSnapshot = PresetUndoSnapshot(
            capturedAtMs: AppUITestConstants.presetImportClockMs,
            presetName: AppUITestConstants.phase2PresetName,
            activeWidgets: initialWidgets,
            archivedWidgets: [],
            defaultWidgetAppearance: nil,
            previousWallpaperPath: AppUITestConstants.phase2PresetPrevWallpaperPath,
            didReplaceWallpaper: true,
            overwrittenPluginSnapshots: [AppUITestConstants.phase2PresetPluginId: AppUITestConstants.phase2PresetSnapshotId]
        )
        coordinator.recordUndoSnapshot(undoSnapshot)

        let returned = try #require(try await coordinator.undoLastImport())
        try #require(pushedSnapshots.count == 1)
        let pushed = pushedSnapshots[0]

        #expect(returned.theme == restoredTheme)
        #expect(pushed.theme == restoredTheme)
        #expect(returned.plugins.first?.version == AppUITestConstants.phase2PresetV1Version)
        #expect(returned.plugins.first?.sourceHash == AppUITestConstants.phase2PresetV1Hash)
        #expect(pushed.plugins.first?.version == AppUITestConstants.phase2PresetV1Version)
        #expect(pushed.plugins.first?.sourceHash == AppUITestConstants.phase2PresetV1Hash)
    }

    /// 构造指定版本号与源码哈希的测试用 RustPluginSummary。
    private func makePluginSummary(version: String, hash: String) -> RustPluginSummary {
        RustPluginSummary(
            id: AppUITestConstants.phase2PresetPluginId,
            name: AppUITestConstants.phase2PresetPluginId,
            description: "Phase 2 rollback test plugin",
            version: version,
            buildKind: .rustcSingle,
            source: .aiGenerated,
            topics: [AppUITestConstants.phase2PresetPluginTopic],
            permissions: PluginPermissions(readSystemMetrics: true),
            intervalMs: CoreConstants.pluginDefaultIntervalMs,
            approvalState: .approved,
            enabled: true,
            status: .running,
            sourceHash: hash,
            sourcePreview: "fn main() {}",
            lastError: nil,
            lastSignalAt: nil,
            createdAt: AppUITestConstants.presetImportClockMs,
            updatedAt: AppUITestConstants.presetImportClockMs
        )
    }
}
