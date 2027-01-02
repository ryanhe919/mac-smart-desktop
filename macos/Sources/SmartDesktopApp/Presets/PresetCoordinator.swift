// 编排桌面方案包的导出打包、零信任五步安全导入、本地方案库管理、系统分享与一键撤销闭环。
import AppKit
import Foundation
import OSLog
import SmartDesktopCollectors
import SmartDesktopCore
import SmartDesktopLLM
import UniformTypeIdentifiers

/// 协调 .sdpreset 方案包导出、零信任导入、内存撤销快照、资产插件壁纸落盘与状态广播的核心服务。
@MainActor
public final class PresetCoordinator {
    public let stateService: DesktopStateService
    public let libraryStore: LocalPresetLibraryStore
    public let widgetAssetStore: WidgetAssetStore?
    public let wallpaperManager: (any WallpaperManaging)?
    public let rustPluginHost: (any RustPluginHosting)?
    public let rustPluginCompiler: (any RustPluginCompiling)?
    public let clock: any ClockProtocol
    public let appVersionProvider: @Sendable () -> String

    public private(set) var lastUndoSnapshot: PresetUndoSnapshot?
    public private(set) var lastImportWarnings: [String] = []
    public var onSnapshotUpdated: ((StateSnapshot) -> Void)?
    public var onPluginStateUpdated: (([RustPluginSummary], RustToolchainStatus) -> Void)?
    public var onPreferencesUpdated: ((UserPreferences) -> Void)?
    public var onLibraryStateChanged: (() -> Void)?

    let logger = AppLogger.logger(for: .core)
    private var cachedImportArchive: CachedPresetImportArchive?

    /// 使用核心状态服务、本地方案库、资产库、壁纸管理器、Rust 插件宿主演算器与时钟初始化协调器。
    public init(
        stateService: DesktopStateService,
        libraryStore: LocalPresetLibraryStore = LocalPresetLibraryStore(),
        widgetAssetStore: WidgetAssetStore? = nil,
        wallpaperManager: (any WallpaperManaging)? = nil,
        rustPluginHost: (any RustPluginHosting)? = nil,
        rustPluginCompiler: (any RustPluginCompiling)? = nil,
        clock: any ClockProtocol = SystemClock(),
        appVersionProvider: @escaping @Sendable () -> String = {
            Bundle.main.object(forInfoDictionaryKey: AppConstants.infoPlistShortVersionKey) as? String
                ?? SettingsText.defaultAppVersion
        }
    ) {
        self.stateService = stateService
        self.libraryStore = libraryStore
        self.widgetAssetStore = widgetAssetStore
        self.wallpaperManager = wallpaperManager
        self.rustPluginHost = rustPluginHost
        self.rustPluginCompiler = rustPluginCompiler
        self.clock = clock
        self.appVersionProvider = appVersionProvider
    }

    /// 返回当前内存中是否保留可一键撤销的最近导入快照。
    public var canUndoLastImport: Bool {
        lastUndoSnapshot != nil
    }

    /// 返回最近一次导入方案的展示名称供撤销横幅使用。
    public var lastImportedPresetName: String? {
        lastUndoSnapshot?.presetName
    }

    /// 扫描本地方案库目录并按最近更新时间降序返回全部合法方案摘要列表。
    public func listLocalPresets() -> [LocalPresetSummary] {
        libraryStore.listPresets()
    }

    /// 重命名本地方案库中的指定方案并触发界面刷新回调。
    @discardableResult
    public func renameLocalPreset(presetId: String, newName: String) throws -> LocalPresetSummary {
        let updated = try libraryStore.renamePreset(
            presetId: presetId,
            newName: newName,
            nowMs: clock.nowTimestampMs()
        )
        onLibraryStateChanged?()
        return updated
    }

    /// 删除本地方案库中的指定方案文件并触发界面刷新回调。
    public func deleteLocalPreset(presetId: String) throws {
        try libraryStore.deletePreset(presetId: presetId)
        onLibraryStateChanged?()
    }

    /// 原子还原内存中的最近导入撤销快照（组件、默认外观、壁纸与覆写插件快照）并刷新画布。
    @discardableResult
    public func undoLastImport() async throws -> StateSnapshot? {
        guard let undo = lastUndoSnapshot else {
            return nil
        }
        _ = try stateService.restorePresetUndoSnapshot(undo)
        if undo.didReplaceWallpaper, let manager = wallpaperManager {
            if let prevPath = undo.previousWallpaperPath, !prevPath.isEmpty {
                try? await manager.applyWallpaper(atPath: prevPath)
            } else {
                _ = try? await manager.restorePreviousWallpaper()
            }
        }
        if !undo.overwrittenPluginSnapshots.isEmpty, let host = rustPluginHost {
            for (pluginId, snapshotId) in undo.overwrittenPluginSnapshots {
                _ = try? await host.rollbackPlugin(id: pluginId, snapshotId: snapshotId)
            }
            let plugins = await host.listPlugins()
            let toolchain = await host.currentToolchainStatus()
            onPluginStateUpdated?(plugins, toolchain)
        }
        lastUndoSnapshot = nil
        lastImportWarnings = []
        onPreferencesUpdated?(stateService.currentPreferences())
        let finalSnapshot = stateService.currentSnapshot()
        onSnapshotUpdated?(finalSnapshot)
        onLibraryStateChanged?()
        return finalSnapshot
    }

    /// 将本地方案库中的指定 .sdpreset 文件通过原生 NSSavePanel 零重编直接复制导出。
    @discardableResult
    public func exportLocalPresetWithSavePanel(presetId: String, suggestedName: String) throws -> URL? {
        let sourceURL = try libraryStore.presetFileURL(for: presetId)
        guard FileManager.default.fileExists(atPath: sourceURL.path) else {
            throw SmartDesktopError.presetInvalidArchive("Local preset '\(presetId)' not found")
        }
        let values = try? sourceURL.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        guard values?.isRegularFile == true,
              values?.isSymbolicLink != true,
              let fileSize = values?.fileSize,
              fileSize > 0,
              fileSize <= CoreConstants.presetMaxArchiveBytes else {
            throw SmartDesktopError.presetInvalidArchive(PresetSettingsText.importOversizedArchiveError)
        }
        guard let destinationURL = presentSavePanel(suggestedFileName: Self.makeSafeFileName(from: suggestedName)) else {
            return nil
        }
        let data = try Data(contentsOf: sourceURL)
        try data.write(to: destinationURL, options: .atomic)
        return destinationURL
    }

    /// 在 macOS 访达中选中定位指定的方案归档文件。
    public func revealInFinder(fileURL: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([fileURL])
    }

    /// 调起系统原生 NSSharingServicePicker 分享方案文件；无焦点窗口时激活可见窗口或回退访达定位。
    public func sharePresetFile(at fileURL: URL, relativeTo view: NSView? = nil) {
        let picker = NSSharingServicePicker(items: [fileURL])
        let anchorWindow = view?.window
            ?? NSApp.keyWindow
            ?? NSApp.mainWindow
            ?? NSApp.windows.first { $0.isVisible && $0.contentView != nil }
        guard let anchorView = view ?? anchorWindow?.contentView else {
            revealInFinder(fileURL: fileURL)
            return
        }
        NSApplication.shared.activate(ignoringOtherApps: true)
        anchorWindow?.makeKeyAndOrderFront(nil)
        let rect = NSRect(
            x: anchorView.bounds.midX,
            y: anchorView.bounds.midY,
            width: 1,
            height: 1
        )
        picker.show(relativeTo: rect, of: anchorView, preferredEdge: .minY)
    }

    /// 拉起限定 .sdpreset 类型的原生 NSSavePanel 并返回用户确认的目标保存地址。
    public func presentSavePanel(suggestedFileName: String) -> URL? {
        let panel = makeSavePanel(suggestedFileName: suggestedFileName)
        NSApplication.shared.activate(ignoringOtherApps: true)
        return panel.runModal() == .OK ? panel.url : nil
    }

    /// 优先以非阻塞窗口 Sheet 形态拉起 NSSavePanel，无宿主窗口时回退标准模态面板。
    public func presentSavePanelAsync(suggestedFileName: String, hostWindow: NSWindow? = nil) async -> URL? {
        let panel = makeSavePanel(suggestedFileName: suggestedFileName)
        NSApplication.shared.activate(ignoringOtherApps: true)
        if let targetWindow = hostWindow ?? NSApp.keyWindow {
            let response = await panel.beginSheetModal(for: targetWindow)
            return response == .OK ? panel.url : nil
        }
        return panel.runModal() == .OK ? panel.url : nil
    }

    /// 优先以非阻塞窗口 Sheet 形态拉起 NSOpenPanel，无宿主窗口时回退标准模态面板。
    public func presentOpenPanelAsync(hostWindow: NSWindow? = nil) async -> URL? {
        let panel = makeOpenPanel()
        NSApplication.shared.activate(ignoringOtherApps: true)
        if let targetWindow = hostWindow ?? NSApp.keyWindow {
            let response = await panel.beginSheetModal(for: targetWindow)
            return response == .OK ? panel.url : nil
        }
        return panel.runModal() == .OK ? panel.url : nil
    }

    /// 构造限定 .sdpreset 类型与默认文件名的原生保存面板实例。
    private func makeSavePanel(suggestedFileName: String) -> NSSavePanel {
        let panel = NSSavePanel()
        panel.title = PresetSettingsText.savePanelTitle
        panel.prompt = PresetSettingsText.savePanelPrompt
        panel.nameFieldStringValue = suggestedFileName
        panel.canCreateDirectories = true
        if let presetType = UTType(CoreConstants.presetUTI) ?? UTType(filenameExtension: CoreConstants.presetFileExtension) {
            panel.allowedContentTypes = [presetType]
        }
        return panel
    }

    /// 构造限定 .sdpreset 单选文件的原生打开面板实例。
    private func makeOpenPanel() -> NSOpenPanel {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.message = PresetSettingsText.openPanelMessage
        panel.prompt = PresetSettingsText.openPanelPrompt
        if let presetType = UTType(CoreConstants.presetUTI) ?? UTType(filenameExtension: CoreConstants.presetFileExtension) {
            panel.allowedContentTypes = [presetType]
        }
        return panel
    }

    /// 将展示名称清洗为带 .sdpreset 后缀的安全文件名。
    public static func makeSafeFileName(from name: String) -> String {
        let invalidChars = CharacterSet(charactersIn: AppConstants.presetFileNameInvalidChars)
        let cleaned = name
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .components(separatedBy: invalidChars)
            .joined(separator: AppConstants.presetFileNameReplacementDash)
        let stem = cleaned.isEmpty ? PresetSettingsText.libraryDefaultDesktopName : cleaned
        return "\(stem).\(CoreConstants.presetFileExtension)"
    }

    /// 更新内部内存撤销快照引用供导入管线扩展方法记录最新回滚点。
    func recordUndoSnapshot(_ snapshot: PresetUndoSnapshot) {
        lastUndoSnapshot = snapshot
    }

    /// 记录最近一次导入后置非致命警告列表供导入预览界面展示。
    func recordImportWarnings(_ warnings: [String]) {
        lastImportWarnings = warnings
    }

    /// 缓存最近一次后台安检已解压的归档条目及 Cargo 清单预审标记以便提交导入阶段复用。
    func cacheImportEntries(
        _ entries: [String: Data],
        for inspection: PresetImportInspection,
        isCargoManifestPreAudited: Bool
    ) {
        cachedImportArchive = CachedPresetImportArchive(
            sourceURL: inspection.sourceURL,
            metadata: inspection.bundle.metadata,
            archiveData: inspection.archiveData,
            entries: entries,
            isCargoManifestPreAudited: isCargoManifestPreAudited
        )
    }

    /// 在来源、元信息与原始压缩字节完全匹配时返回已缓存的解压归档条目及 Cargo 清单预审标记。
    func cachedImportEntries(
        matching inspection: PresetImportInspection
    ) -> (entries: [String: Data], isCargoManifestPreAudited: Bool)? {
        guard let cached = cachedImportArchive,
              cached.sourceURL == inspection.sourceURL,
              cached.metadata == inspection.bundle.metadata,
              cached.archiveData == inspection.archiveData else {
            return nil
        }
        return (cached.entries, cached.isCargoManifestPreAudited)
    }

    /// 释放最近一次导入安检暂存的解压条目缓存以回收大体积归档内存。
    public func clearCachedImportEntries() {
        cachedImportArchive = nil
    }

    /// 返回当前撤销快照与活跃归档引用的全部背景图资产标识集合以防孤儿回收误删。
    public func protectedAssetRefs() -> Set<String> {
        guard let undo = lastUndoSnapshot else {
            return []
        }
        var refs = Set(
            (undo.activeWidgets + undo.archivedWidgets)
                .compactMap { $0.appearance?.referencedBackdropAssetRef }
        )
        if let defaultRef = undo.defaultWidgetAppearance?.referencedBackdropAssetRef {
            refs.insert(defaultRef)
        }
        return refs
    }
}

/// 暂存单次导入预览安检解压得到的归档条目、匹配元数据与 Cargo 清单预审标记以供提交阶段复用。
private struct CachedPresetImportArchive {
    let sourceURL: URL?
    let metadata: PresetMetadata
    let archiveData: Data
    let entries: [String: Data]
    let isCargoManifestPreAudited: Bool
}
