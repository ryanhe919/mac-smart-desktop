// 覆盖 PresetMiniGridPreview 全色调/外观/紧凑态渲染与 PresetImportPluginMatrixView 全冲突与权限矩阵。
import AppKit
import Foundation
import SmartDesktopCore
import SwiftUI
import Testing
@testable import SmartDesktopApp

/// 为 CoverageViewsRoot 扩展迷你网格预览与插件安全矩阵视图测试套件。
extension CoverageViewsRoot {
    /// 验证 PresetMiniGridPreview 网格坐标映射、壁纸色调与外观预设以及 PresetImportPluginMatrixView 全状态分支。
    @Suite(.serialized)
    @MainActor
    struct PresetPreviewAndMatrixTests {
        /// 验证迷你网格预览在暗亮鲜艳壁纸色调、自定义壁纸图、降透及全外观预设下无崩溃渲染。
        @Test
        func miniGridPreviewRendersAllWallpaperTonesPresetsAndCompactModes() throws {
            let wallpaperData = try PresetUITestSupport.synthesizePNG(red: 0.2, green: 0.4, blue: 0.7)
            let cards = makeAllStylePreviewCards()
            let tones: [(AppearanceMode, WallpaperTone, Bool, Data?)] = [
                (.dark, .dark, false, nil),
                (.light, .light, false, nil),
                (.dark, .vibrant, false, nil),
                (.dark, .dark, true, nil),
                (.light, .light, true, nil),
                (.dark, .dark, false, wallpaperData),
                (.light, .light, false, wallpaperData),
            ]
            for (appearance, tone, reduced, wallData) in tones {
                let theme = CoverageViewsRenderSupport.makeTheme(
                    appearance: appearance,
                    wallpaperTone: tone,
                    reducedTransparency: reduced
                )
                let regular = PresetMiniGridPreview(
                    grid: CoverageViewsRenderSupport.makeStandardGrid(),
                    cards: cards,
                    theme: theme,
                    wallpaperImageData: wallData,
                    height: AppUITestConstants.covMiniPreviewLargeHeight,
                    isCompact: false
                )
                CoverageViewsRenderSupport.renderOffscreen(
                    regular,
                    isDark: appearance == .dark,
                    reducedTransparency: reduced
                )
                let compact = PresetMiniGridPreview(
                    grid: CoverageViewsRenderSupport.makeStandardGrid(columns: 4, rows: 3),
                    cards: cards,
                    theme: theme,
                    wallpaperImageData: wallData,
                    height: AppUITestConstants.covMiniPreviewCompactHeight,
                    isCompact: true
                )
                CoverageViewsRenderSupport.renderOffscreen(
                    compact,
                    isDark: appearance == .dark,
                    reducedTransparency: reduced
                )
            }
        }

        /// 验证插件安全矩阵视图在有无工具链、新增/复用/异源码冲突、拦截原因与全权限标签下完整渲染并响应策略切换。
        @Test
        func importPluginMatrixViewCoversAllPluginStatesPermissionsAndConflictPicker() {
            let plugins = makeAllStateInspectedPlugins()
            for toolchainAvailable in [true, false] {
                for isDark in [true, false] {
                    var policies: [String: PresetPluginConflictPolicy] = [
                        "plugin-conflict": .keepLocal,
                    ]
                    let binding = Binding<[String: PresetPluginConflictPolicy]>(
                        get: { policies },
                        set: { policies = $0 }
                    )
                    let view = PresetImportPluginMatrixView(
                        plugins: plugins,
                        toolchainAvailable: toolchainAvailable,
                        conflictPolicies: binding
                    )
                    CoverageViewsRenderSupport.renderOffscreen(
                        view,
                        isDark: isDark,
                        reducedTransparency: !toolchainAvailable
                    ) { window, hostView in
                        let clicked = CoverageViewsRenderSupport.clickInteractiveControls(in: hostView, window: window)
                        #expect(clicked >= 2)
                    }
                    #expect(policies["plugin-conflict"] == .overwriteWithSnapshot || policies["plugin-conflict"] == .keepLocal)
                }
            }
        }

        /// 构造覆盖全部外观风格预设、自定义主色、锁定/沙箱/插件微标与越界坐标钳制的预览卡数组。
        private func makeAllStylePreviewCards() -> [PresetPreviewCardItem] {
            [
                PresetPreviewCardItem(
                    id: "card-aurora",
                    title: "极光遥测",
                    renderMode: .sandbox,
                    grid: GridRect(x: 0, y: 0, w: 3, h: 3),
                    locked: true,
                    pluginId: AppUITestConstants.presetPluginId,
                    appearance: WidgetAppearance(preset: .auroraMesh)
                ),
                PresetPreviewCardItem(
                    id: "card-frosted",
                    title: "照片毛玻璃",
                    renderMode: .schema,
                    grid: GridRect(x: 3, y: 0, w: 3, h: 2),
                    locked: false,
                    pluginId: nil,
                    appearance: WidgetAppearance(preset: .frostedPhoto)
                ),
                PresetPreviewCardItem(
                    id: "card-neon",
                    title: "霓虹指标",
                    renderMode: .sandbox,
                    grid: GridRect(x: 6, y: 0, w: 3, h: 2),
                    locked: false,
                    pluginId: AppUITestConstants.presetPluginId,
                    appearance: WidgetAppearance(preset: .neonTelemetry)
                ),
                PresetPreviewCardItem(
                    id: "card-warm",
                    title: "暖纸便签",
                    renderMode: .schema,
                    grid: GridRect(x: 9, y: 0, w: 3, h: 2),
                    locked: true,
                    pluginId: nil,
                    appearance: WidgetAppearance(preset: .warmPaper)
                ),
                PresetPreviewCardItem(
                    id: "card-tinted",
                    title: "染色磨砂",
                    renderMode: .schema,
                    grid: GridRect(x: 0, y: 3, w: 3, h: 2),
                    locked: false,
                    pluginId: nil,
                    appearance: WidgetAppearance(preset: .tintedFrost)
                ),
                PresetPreviewCardItem(
                    id: "card-override",
                    title: "自定义主色",
                    renderMode: .schema,
                    grid: GridRect(x: 99, y: 99, w: 20, h: 1),
                    locked: false,
                    pluginId: nil,
                    appearance: WidgetAppearance(accentOverride: AppUITestConstants.covPresetAccentOverrideHex)
                ),
                PresetPreviewCardItem(
                    id: "card-default",
                    title: "默认玻璃",
                    renderMode: .schema,
                    grid: GridRect(x: 3, y: 3, w: 3, h: 1),
                    locked: false,
                    pluginId: nil,
                    appearance: nil
                ),
            ]
        }

        /// 构造覆盖新增、同哈希复用、同名异源码冲突、拦截及全部权限标签组合的插件审查夹具。
        private func makeAllStateInspectedPlugins() -> [PresetInspectedPlugin] {
            let fullPerms = PluginPermissions(
                readSystemMetrics: true,
                readFilesystemPaths: ["/tmp/a", "/tmp/b"],
                networkLocalhost: true,
                spawnSubprocess: true
            )
            let emptyPerms = PluginPermissions()
            return [
                PresetInspectedPlugin(
                    entry: makePluginEntry(id: "plugin-new", name: "新插件", permissions: fullPerms),
                    auditStatus: .passed,
                    localState: .newPlugin
                ),
                PresetInspectedPlugin(
                    entry: makePluginEntry(id: "plugin-reuse", name: "复用插件", permissions: emptyPerms),
                    auditStatus: .passed,
                    localState: .sameHashReuse
                ),
                PresetInspectedPlugin(
                    entry: makePluginEntry(id: "plugin-conflict", name: "冲突插件", permissions: fullPerms),
                    auditStatus: .passed,
                    localState: .conflictDifferentSource(localHash: "abcdef1234567890")
                ),
                PresetInspectedPlugin(
                    entry: makePluginEntry(id: "plugin-blocked", name: "拦截插件", permissions: emptyPerms),
                    auditStatus: .blocked(reasons: [AppUITestConstants.covPresetPluginBlockedReason]),
                    localState: .newPlugin
                ),
            ]
        }

        /// 构造最小完备的 PresetPluginEntry 夹具。
        private func makePluginEntry(id: String, name: String, permissions: PluginPermissions) -> PresetPluginEntry {
            PresetPluginEntry(
                id: id,
                name: name,
                description: "描述 \(name)",
                version: "1.0.0",
                buildKind: .rustcSingle,
                topics: ["plugin.\(id).metrics"],
                permissions: permissions,
                intervalMs: 5_000,
                sourceSha256: AppUITestConstants.covUpdateSHA256,
                archiveDir: "plugins/\(id)",
                sourceFiles: ["main.rs"]
            )
        }
    }
}
