// 提供 CoverageViews 测试套件共用的主题、设置视图模型、插件、本地方案、网格、更新与临时目录夹具工厂。
import Foundation
import SmartDesktopCore
import SmartDesktopLLM
@testable import SmartDesktopApp

/// 为 CoverageViewsRenderSupport 扩展常用主题、视图模型与领域模型测试夹具构造方法。
extension CoverageViewsRenderSupport {
    /// 构造指定外观、壁纸色调与降透降动效组合的 ThemeState 夹具。
    static func makeTheme(
        appearance: AppearanceMode = .dark,
        wallpaperTone: WallpaperTone = .dark,
        reducedTransparency: Bool = false
    ) -> ThemeState {
        ThemeState(
            appearance: appearance,
            accentColor: appearance == .dark
                ? AppUITestConstants.covThemeAccentDarkHex
                : AppUITestConstants.covThemeAccentLightHex,
            wallpaperTone: wallpaperTone,
            wallpaperLuminance: appearance == .dark
                ? AppUITestConstants.covThemeDarkLuminance
                : AppUITestConstants.covThemeLightLuminance,
            reducedTransparency: reducedTransparency,
            reducedMotion: reducedTransparency
        )
    }

    /// 构造用于设置视图渲染与视图模型测试的隔离 SettingsViewModel 实例。
    static func makeSettingsViewModel(
        isDark: Bool = true,
        reducedTransparency: Bool = false,
        preferences: UserPreferences = .defaultPreferences(),
        permissionStates: [SystemPermissionID: SystemPermissionState] = MockSystemPermissionService.allGrantedStates(),
        launchAtLoginService: any LaunchAtLoginManaging = CoverageStubLaunchAtLoginService()
    ) -> SettingsViewModel {
        SettingsViewModel(
            theme: makeTheme(
                appearance: isDark ? .dark : .light,
                wallpaperTone: isDark ? .dark : .light,
                reducedTransparency: reducedTransparency
            ),
            windowMode: .desktop,
            isSensingPaused: false,
            preferences: preferences,
            hasGeminiAPIKey: true,
            permissionService: MockSystemPermissionService(baseStates: permissionStates),
            homeDirectoryPath: AppUITestConstants.settingsFakeHomePath,
            launchAtLoginService: launchAtLoginService
        )
    }

    /// 构造可自定义运行状态、构建方式、执行引擎、权限与错误文案的 RustPluginSummary 夹具。
    static func makePluginSummary(
        id: String,
        name: String,
        status: PluginRuntimeStatus,
        approvalState: PluginApprovalState,
        enabled: Bool,
        source: PluginSource = .aiGenerated,
        buildKind: PluginBuildKind = .rustcSingle,
        engine: PluginExecutionEngine? = .wasm,
        permissions: PluginPermissions = PluginPermissions(),
        lastError: String? = nil
    ) -> RustPluginSummary {
        RustPluginSummary(
            id: id,
            name: name,
            description: "描述 \(name)",
            version: "1.0.0",
            buildKind: buildKind,
            source: source,
            topics: ["plugin.\(id).metrics"],
            permissions: permissions,
            intervalMs: 5_000,
            approvalState: approvalState,
            enabled: enabled,
            status: status,
            sourceHash: AppUITestConstants.covUpdateSHA256,
            lastError: lastError,
            createdAt: AppUITestConstants.covPresetUpdatedAtMs,
            updatedAt: AppUITestConstants.covPresetUpdatedAtMs,
            executionEngine: engine
        )
    }

    /// 构造用于本地方案库卡片渲染与 ViewModel 测试的 LocalPresetSummary 夹具。
    static func makeLocalPresetSummary(
        id: String,
        name: String,
        description: String? = AppUITestConstants.covPresetDescription,
        fileSizeBytes: Int64 = AppUITestConstants.covPresetSmallBytes,
        pluginCount: Int = 1,
        hasWallpaper: Bool = true,
        includesWidgetState: Bool = true
    ) -> LocalPresetSummary {
        let previewCard = PresetPreviewCardItem(
            id: "card-\(id)",
            title: "核心遥测",
            renderMode: .sandbox,
            grid: GridRect(x: 0, y: 0, w: 4, h: 2),
            locked: true,
            pluginId: pluginCount > 0 ? AppUITestConstants.presetPluginId : nil,
            appearance: WidgetAppearance(preset: .auroraMesh)
        )
        return LocalPresetSummary(
            presetId: id,
            name: name,
            description: description,
            author: AppUITestConstants.covPresetAuthor,
            tags: ["glass"],
            scope: .desktopPreset,
            widgetCount: 3,
            pluginCount: pluginCount,
            hasWallpaper: hasWallpaper,
            includesWidgetState: includesWidgetState,
            fileSizeBytes: fileSizeBytes,
            createdAt: AppUITestConstants.covPresetUpdatedAtMs,
            updatedAt: AppUITestConstants.covPresetUpdatedAtMs,
            fileURL: URL(fileURLWithPath: "/tmp/\(id).sdpreset"),
            previewGrid: makeStandardGrid(),
            previewCards: [previewCard]
        )
    }

    /// 构造标准 12×8 桌面网格配置夹具。
    static func makeStandardGrid(columns: Int = 12, rows: Int = 8) -> GridConfig {
        GridConfig(
            columns: columns,
            rows: rows,
            cellGapPx: 14,
            safePaddingPx: 24,
            maxCoverageRatio: 0.72
        )
    }

    /// 构造带发布说明与体积信息的 AppReleaseInfo 测试夹具。
    static func makeReleaseInfo(
        releaseNotes: String = AppUITestConstants.covUpdateMarkdownNotes,
        sizeBytes: Int64 = AppUITestConstants.covUpdateSizeBytes
    ) -> AppReleaseInfo {
        let version = SemanticVersion(major: 0, minor: 9, patch: 5)
        let fallbackURL = URL(fileURLWithPath: "/")
        return AppReleaseInfo(
            tagName: AppUITestConstants.covUpdateTag,
            version: version,
            title: "SmartDesktop \(AppUITestConstants.covUpdateTag)",
            releaseNotes: releaseNotes,
            htmlURL: URL(string: AppUITestConstants.covUpdateReleaseURL) ?? fallbackURL,
            assetName: "SmartDesktop.zip",
            downloadURL: URL(string: AppUITestConstants.covUpdateAssetURL) ?? fallbackURL,
            assetSizeBytes: sizeBytes,
            expectedSHA256: AppUITestConstants.covUpdateSHA256,
            publishedAt: "2027-01-01T00:00:00Z"
        )
    }

    /// 创建隔离的临时测试目录。
    static func makeTempDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(AppUITestConstants.covTempDirPrefix)\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}
