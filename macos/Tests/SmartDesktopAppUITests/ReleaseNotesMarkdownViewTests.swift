// 验证 ReleaseNotesMarkdownView 与 GeneralSoftwareUpdateSection 在丰富、空及纯空白发布说明下的原生渲染稳定性。
import AppKit
import Foundation
import SmartDesktopCore
import SwiftUI
import Testing
@testable import SmartDesktopApp

/// 覆盖发布说明 Markdown 渲染视图及软件更新分组卡片多主题无障碍渲染的轻量 UI 测试套件。
@Suite(.serialized)
@MainActor
struct ReleaseNotesMarkdownViewTests {
    /// 验证 ReleaseNotesMarkdownView 在丰富 Markdown、空串、纯空白及预解析块构造下全主题正常渲染。
    @Test
    func releaseNotesMarkdownViewRendersRichEmptyAndWhitespaceAcrossThemes() {
        _ = NSApplication.shared
        let richView = ReleaseNotesMarkdownView(markdown: AppUITestConstants.updateMarkdownRichNotes)
        #expect(richView.blocks.count >= AppUITestConstants.updateMarkdownMinRichBlockCount)

        let preParsedView = ReleaseNotesMarkdownView(blocks: richView.blocks)
        #expect(preParsedView.blocks == richView.blocks)

        let emptyView = ReleaseNotesMarkdownView(markdown: AppUITestConstants.updateMarkdownEmptyNotes)
        #expect(emptyView.blocks.isEmpty)

        let whitespaceView = ReleaseNotesMarkdownView(markdown: AppUITestConstants.updateMarkdownWhitespaceNotes)
        #expect(whitespaceView.blocks.isEmpty)

        let renderSize = NSSize(
            width: AppUITestConstants.updateMarkdownRenderWidth,
            height: AppUITestConstants.updateMarkdownRenderHeight
        )
        for mode in themeModes() {
            let richSize = renderAndAssertHostedView(richView, size: renderSize, isDark: mode.isDark, reduced: mode.reduced)
            let preParsedSize = renderAndAssertHostedView(preParsedView, size: renderSize, isDark: mode.isDark, reduced: mode.reduced)
            let emptySize = renderAndAssertHostedView(
                emptyView,
                size: renderSize,
                isDark: mode.isDark,
                reduced: mode.reduced,
                expectsPositiveHeight: false
            )
            let whitespaceSize = renderAndAssertHostedView(
                whitespaceView,
                size: renderSize,
                isDark: mode.isDark,
                reduced: mode.reduced,
                expectsPositiveHeight: false
            )
            #expect(richSize.height > emptySize.height)
            #expect(richSize.height > whitespaceSize.height)
            #expect(preParsedSize.height > emptySize.height)
        }
    }

    /// 验证 GeneralSoftwareUpdateSection 在新版本可用、就绪安装及空发布说明各状态下正常组装渲染。
    @Test
    func generalSoftwareUpdateSectionRendersAvailableReadyAndEmptyNotesStates() throws {
        _ = NSApplication.shared
        let richRelease = try makeReleaseInfo(notes: AppUITestConstants.updateMarkdownRichNotes)
        let emptyRelease = try makeReleaseInfo(notes: AppUITestConstants.updateMarkdownEmptyNotes)
        let whitespaceRelease = try makeReleaseInfo(notes: AppUITestConstants.updateMarkdownWhitespaceNotes)
        let sectionSize = NSSize(
            width: AppUITestConstants.updateSectionRenderWidth,
            height: AppUITestConstants.updateSectionRenderHeight
        )

        for mode in themeModes() {
            let viewModel = makeSettingsViewModel(isDark: mode.isDark, reduced: mode.reduced)
            let availableRich = renderUpdateSection(viewModel, status: .available(richRelease), selfInstallable: true, size: sectionSize, mode: mode)
            renderUpdateSection(viewModel, status: .available(richRelease), selfInstallable: false, size: sectionSize, mode: mode)
            let availableEmpty = renderUpdateSection(viewModel, status: .available(emptyRelease), selfInstallable: true, size: sectionSize, mode: mode)
            let availableWhitespace = renderUpdateSection(viewModel, status: .available(whitespaceRelease), selfInstallable: true, size: sectionSize, mode: mode)
            renderUpdateSection(
                viewModel,
                status: .readyToInstall(release: richRelease, stagedAppPath: AppUITestConstants.updateStagedAppPath),
                selfInstallable: true,
                size: sectionSize,
                mode: mode
            )
            #expect(availableRich.height > availableEmpty.height)
            #expect(availableRich.height > availableWhitespace.height)
        }
    }

    /// 验证 SettingsViewModel 复用相同发布说明解析缓存并在文本变更或清空时刷新 AST。
    @Test
    func settingsViewModelCachesReleaseNotesBlocks() {
        let viewModel = makeSettingsViewModel(isDark: false, reduced: false)
        let nestedNotes = AppUITestConstants.updateMarkdownNestedAndLargeOrderedNotes
        let firstBlocks = viewModel.releaseNotesBlocks(for: nestedNotes)
        #expect(firstBlocks == ReleaseNotesMarkdownParser.parse(nestedNotes))
        #expect(firstBlocks.count == AppUITestConstants.updateMarkdownNestedOrderedExpectedBlockCount)

        let cachedBlocks = viewModel.releaseNotesBlocks(for: nestedNotes)
        #expect(cachedBlocks == firstBlocks)

        let alternateNotes = AppUITestConstants.updateMarkdownAlternateNotes
        let alternateBlocks = viewModel.releaseNotesBlocks(for: alternateNotes)
        #expect(alternateBlocks == ReleaseNotesMarkdownParser.parse(alternateNotes))
        #expect(alternateBlocks != firstBlocks)
        #expect(viewModel.releaseNotesBlocks(for: AppUITestConstants.updateMarkdownEmptyNotes).isEmpty)
    }

    /// 验证嵌套有序列表、九位大编号与 Int.max 饱和有序列表在多主题下安全渲染且高度严格大于空态。
    @Test
    func nestedAndLargeOrderedListsRenderAcrossThemes() throws {
        _ = NSApplication.shared
        let nestedNotes = AppUITestConstants.updateMarkdownNestedAndLargeOrderedNotes
        let parsedBlocks = ReleaseNotesMarkdownParser.parse(nestedNotes)
        let saturatedItems = AppUITestConstants.updateMarkdownSaturatedItemLabels.map {
            ReleaseNotesMarkdownListItem(indentLevel: 0, inlines: [.text($0)])
        }
        let orderedView = ReleaseNotesMarkdownView(blocks: parsedBlocks + [.orderedList(start: Int.max, items: saturatedItems)])
        let emptyView = ReleaseNotesMarkdownView(markdown: AppUITestConstants.updateMarkdownEmptyNotes)
        let orderedRelease = try makeReleaseInfo(notes: nestedNotes)
        let renderSize = NSSize(
            width: AppUITestConstants.updateMarkdownRenderWidth,
            height: AppUITestConstants.updateMarkdownRenderHeight
        )
        let sectionSize = NSSize(
            width: AppUITestConstants.updateSectionRenderWidth,
            height: AppUITestConstants.updateSectionRenderHeight
        )

        for mode in themeModes() {
            let emptySize = renderAndAssertHostedView(
                emptyView,
                size: renderSize,
                isDark: mode.isDark,
                reduced: mode.reduced,
                expectsPositiveHeight: false
            )
            let orderedSize = renderAndAssertHostedView(orderedView, size: renderSize, isDark: mode.isDark, reduced: mode.reduced)
            #expect(orderedSize.height > emptySize.height)

            let sectionModel = makeSettingsViewModel(isDark: mode.isDark, reduced: mode.reduced)
            renderUpdateSection(sectionModel, status: .available(orderedRelease), selfInstallable: true, size: sectionSize, mode: mode)
        }
    }

    /// 返回浅深外观与常态及降透明四组完整主题组合。
    private func themeModes() -> [(isDark: Bool, reduced: Bool)] {
        [
            (false, false),
            (true, false),
            (false, true),
            (true, true),
        ]
    }

    /// 构造携带指定发布说明文本的强类型 AppReleaseInfo 测试夹具。
    private func makeReleaseInfo(notes: String) throws -> AppReleaseInfo {
        let htmlURL = try #require(URL(string: AppUITestConstants.updateReleaseHTMLURL))
        let downloadURL = try #require(URL(string: AppUITestConstants.updateAssetDownloadURL))
        return AppReleaseInfo(
            tagName: AppUITestConstants.updateNewTag,
            version: SemanticVersion(major: 0, minor: 2, patch: 0),
            title: AppUITestConstants.updateReleaseTitle,
            releaseNotes: notes,
            htmlURL: htmlURL,
            assetName: AppUITestConstants.updateAssetName,
            downloadURL: downloadURL,
            assetSizeBytes: AppUITestConstants.updateAssetSizeBytes
        )
    }

    /// 构造匹配目标外观与降透明设置的 SettingsViewModel 测试实例。
    private func makeSettingsViewModel(isDark: Bool, reduced: Bool) -> SettingsViewModel {
        let theme = ThemeState(
            appearance: isDark ? .dark : .light,
            accentColor: isDark
                ? AppUITestConstants.settingsThemeAccentHexDark
                : AppUITestConstants.settingsThemeAccentHexLight,
            wallpaperTone: isDark ? .dark : .light,
            wallpaperLuminance: isDark
                ? AppUITestConstants.settingsThemeDarkLuminance
                : AppUITestConstants.settingsThemeLightLuminance,
            reducedTransparency: reduced,
            reducedMotion: reduced
        )
        let mock = MockSystemPermissionService(baseStates: MockSystemPermissionService.allGrantedStates())
        return SettingsViewModel(
            theme: theme,
            windowMode: .desktop,
            preferences: UserPreferences(workspaceRoots: [AppUITestConstants.settingsWorkspaceOne]),
            hasGeminiAPIKey: true,
            permissionService: mock,
            homeDirectoryPath: AppUITestConstants.settingsFakeHomePath
        )
    }

    /// 按指定更新状态与自替换能力渲染软件更新分组视图并返回离屏拟合尺寸。
    @discardableResult
    private func renderUpdateSection(
        _ viewModel: SettingsViewModel,
        status: AppUpdateStatus,
        selfInstallable: Bool,
        size: NSSize,
        mode: (isDark: Bool, reduced: Bool)
    ) -> NSSize {
        viewModel.canSelfInstallUpdate = selfInstallable
        viewModel.updateStatus = status
        let section = GeneralSoftwareUpdateSection(viewModel: viewModel)
        return renderAndAssertHostedView(section, size: size, isDark: mode.isDark, reduced: mode.reduced)
    }

    /// 在 NSHostingView 中按指定外观与降透明环境离屏布局视图并校验宿主尺寸与非空拟合高度。
    @discardableResult
    private func renderAndAssertHostedView(
        _ content: some View,
        size: NSSize,
        isDark: Bool,
        reduced: Bool,
        expectsPositiveHeight: Bool = true
    ) -> NSSize {
        let styled = content
            .preferredColorScheme(isDark ? .dark : .light)
            .environment(\.sdReducedTransparency, reduced)
            .environment(\.sdReducedMotion, reduced)
        let host = NSHostingView(rootView: styled)
        host.appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
        host.frame = NSRect(origin: .zero, size: size)
        host.layoutSubtreeIfNeeded()
        CoverageViewsRenderSupport.stopProgressIndicators(in: host)
        let fittingSize = host.fittingSize
        #expect(host.frame.size == size)
        #expect(fittingSize.width >= 0)
        if expectsPositiveHeight {
            #expect(fittingSize.height > 0)
        } else {
            #expect(fittingSize.height >= 0)
        }
        return fittingSize
    }
}
