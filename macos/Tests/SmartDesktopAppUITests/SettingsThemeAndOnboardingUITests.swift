// 覆盖 OhMyMac 自适应色板契约、WCAG 对比度门禁以及设置七分页与引导三步多环境渲染回归测试。
import AppKit
import Foundation
import SmartDesktopCore
import SwiftUI
import Testing
@testable import SmartDesktopApp

/// 覆盖 SettingsTheme 自适应色板、WCAG 对比度红线以及 SettingsRootView 与 OnboardingView 全环境渲染的测试套件。
@Suite(.serialized)
@MainActor
struct SettingsThemeAndOnboardingUITests {
    /// 验证 SettingsColors 全量十六进制对与透明度常数与 docs/06 §0.1 OhMyMacTheme 规范完全对齐。
    @Test
    func settingsColorsMatchOhMyMacPaletteContract() {
        #expect(SettingsColors.ohMyMacPanel == AppUITestConstants.ohMyMacExpectedPanel)
        #expect(SettingsColors.ohMyMacPaper == AppUITestConstants.ohMyMacExpectedPaper)
        #expect(SettingsColors.ohMyMacSoft == AppUITestConstants.ohMyMacExpectedSoft)
        #expect(SettingsColors.ohMyMacField == AppUITestConstants.ohMyMacExpectedField)
        #expect(SettingsColors.ohMyMacSelection == AppUITestConstants.ohMyMacExpectedSelection)
        #expect(SettingsColors.ohMyMacSidebar == AppUITestConstants.ohMyMacExpectedSidebar)
        #expect(SettingsColors.ohMyMacSidebarSelection == AppUITestConstants.ohMyMacExpectedSidebarSel)
        #expect(SettingsColors.ohMyMacSidebarLabel == AppUITestConstants.ohMyMacExpectedSidebarLabel)
        #expect(SettingsColors.ohMyMacInk == AppUITestConstants.ohMyMacExpectedInk)
        #expect(SettingsColors.ohMyMacDetail == AppUITestConstants.ohMyMacExpectedDetail)
        #expect(SettingsColors.ohMyMacAccentBlue == AppUITestConstants.ohMyMacExpectedAccentBlue)
        #expect(SettingsColors.ohMyMacPrimaryButton == AppUITestConstants.ohMyMacExpectedPrimaryBtn)
        #expect(SettingsColors.ohMyMacPrimaryButtonRT == AppUITestConstants.ohMyMacExpectedPrimaryBtnRT)
        #expect(SettingsColors.ohMyMacDestructiveButton == AppUITestConstants.ohMyMacExpectedDestructiveBtn)
        #expect(SettingsColors.ohMyMacSafeEmerald == AppUITestConstants.ohMyMacExpectedSafeEmerald)
        #expect(SettingsColors.ohMyMacBrewAmber == AppUITestConstants.ohMyMacExpectedBrewAmber)
        #expect(SettingsColors.ohMyMacDangerCoral == AppUITestConstants.ohMyMacExpectedDangerCoral)
        #expect(SettingsColors.ohMyMacStoreIndigo == AppUITestConstants.ohMyMacExpectedStoreIndigo)
        #expect(SettingsColors.ohMyMacCaskViolet == AppUITestConstants.ohMyMacExpectedCaskViolet)
        #expect(SettingsColors.ohMyMacLine == AppUITestConstants.ohMyMacExpectedLine)
        #expect(SettingsColors.ohMyMacEdge == AppUITestConstants.ohMyMacExpectedEdge)
        #expect(SettingsColors.ohMyMacVeil == AppUITestConstants.ohMyMacExpectedVeil)
        #expect(
            abs(SettingsColors.ohMyMacLineOpacity - AppUITestConstants.ohMyMacExpectedLineOpacity)
                < AppUITestConstants.opacityTolerance
        )
        #expect(
            abs(SettingsColors.ohMyMacEdgeOpacity - AppUITestConstants.ohMyMacExpectedEdgeOpacity)
                < AppUITestConstants.opacityTolerance
        )
    }

    /// 验证 SettingsTheme 动态颜色在系统浅色与深色外观下准确解析为预期 sRGB 通道值。
    @Test
    func settingsThemeResolvesDistinctLightAndDarkSRGBColors() throws {
        let lightAppearance = try #require(NSAppearance(named: .aqua))
        let darkAppearance = try #require(NSAppearance(named: .darkAqua))
        let checks: [(Color, (light: UInt32, dark: UInt32))] = [
            (SettingsTheme.panel, AppUITestConstants.ohMyMacExpectedPanel),
            (SettingsTheme.paper, AppUITestConstants.ohMyMacExpectedPaper),
            (SettingsTheme.soft, AppUITestConstants.ohMyMacExpectedSoft),
            (SettingsTheme.field, AppUITestConstants.ohMyMacExpectedField),
            (SettingsTheme.sidebar, AppUITestConstants.ohMyMacExpectedSidebar),
            (SettingsTheme.sidebarLabel, AppUITestConstants.ohMyMacExpectedSidebarLabel),
            (SettingsTheme.ink, AppUITestConstants.ohMyMacExpectedInk),
            (SettingsTheme.detail, AppUITestConstants.ohMyMacExpectedDetail),
            (SettingsTheme.accentBlue, AppUITestConstants.ohMyMacExpectedAccentBlue),
            (SettingsTheme.primaryButton, AppUITestConstants.ohMyMacExpectedPrimaryBtn),
            (SettingsTheme.safeEmerald, AppUITestConstants.ohMyMacExpectedSafeEmerald),
            (SettingsTheme.brewAmber, AppUITestConstants.ohMyMacExpectedBrewAmber),
            (SettingsTheme.dangerCoral, AppUITestConstants.ohMyMacExpectedDangerCoral),
        ]
        for (color, expected) in checks {
            let resolvedLight = try resolveSRGBBytes(color, appearance: lightAppearance)
            let resolvedDark = try resolveSRGBBytes(color, appearance: darkAppearance)
            assertSRGBClose(resolvedLight, expectedHex: expected.light)
            assertSRGBClose(resolvedDark, expectedHex: expected.dark)
            #expect(resolvedLight != resolvedDark)
        }
    }

    /// 验证 OhMyMac 浅深色语义文本、按钮与侧边栏选中态全部满足 WCAG AA 对比度契约。
    @Test
    func settingsThemeSatisfiesWCAGContrastContractsInLightAndDark() {
        let lightChecks: [(UInt32, UInt32, Double)] = [
            (SettingsColors.ohMyMacInk.light, SettingsColors.ohMyMacPanel.light, AppUITestConstants.wcagHighContrastRatio),
            (SettingsColors.ohMyMacInk.light, SettingsColors.ohMyMacPaper.light, AppUITestConstants.wcagHighContrastRatio),
            (SettingsColors.ohMyMacDetail.light, SettingsColors.ohMyMacPaper.light, AppUITestConstants.wcagAAMinContrastRatio),
            (SettingsColors.ohMyMacAccentBlue.light, SettingsColors.ohMyMacPaper.light, AppUITestConstants.wcagAAMinContrastRatio),
            (AppUITestConstants.ohMyMacWhiteHex, SettingsColors.ohMyMacPrimaryButton.light, AppUITestConstants.wcagAAMinContrastRatio),
            (AppUITestConstants.ohMyMacWhiteHex, SettingsColors.ohMyMacPrimaryButtonRT.light, AppUITestConstants.wcagHighContrastRatio),
            (AppUITestConstants.ohMyMacWhiteHex, SettingsColors.ohMyMacDestructiveButton.light, AppUITestConstants.wcagAAMinContrastRatio),
            (SettingsColors.ohMyMacSafeEmerald.light, SettingsColors.ohMyMacPaper.light, AppUITestConstants.wcagAAMinContrastRatio),
            (SettingsColors.ohMyMacBrewAmber.light, SettingsColors.ohMyMacPaper.light, AppUITestConstants.wcagAAMinContrastRatio),
            (SettingsColors.ohMyMacDangerCoral.light, SettingsColors.ohMyMacPaper.light, AppUITestConstants.wcagAAMinContrastRatio),
        ]
        let darkChecks: [(UInt32, UInt32, Double)] = [
            (SettingsColors.ohMyMacInk.dark, SettingsColors.ohMyMacPanel.dark, AppUITestConstants.wcagHighContrastRatio),
            (SettingsColors.ohMyMacInk.dark, SettingsColors.ohMyMacPaper.dark, AppUITestConstants.wcagHighContrastRatio),
            (SettingsColors.ohMyMacDetail.dark, SettingsColors.ohMyMacPaper.dark, AppUITestConstants.wcagAAMinContrastRatio),
            (SettingsColors.ohMyMacAccentBlue.dark, SettingsColors.ohMyMacPaper.dark, AppUITestConstants.wcagAAMinContrastRatio),
            (AppUITestConstants.ohMyMacWhiteHex, SettingsColors.ohMyMacPrimaryButton.dark, AppUITestConstants.wcagAAMinContrastRatio),
            (AppUITestConstants.ohMyMacWhiteHex, SettingsColors.ohMyMacDestructiveButton.dark, AppUITestConstants.wcagAAMinContrastRatio),
            (SettingsColors.ohMyMacSafeEmerald.dark, SettingsColors.ohMyMacPaper.dark, AppUITestConstants.wcagAAMinContrastRatio),
            (SettingsColors.ohMyMacBrewAmber.dark, SettingsColors.ohMyMacPaper.dark, AppUITestConstants.wcagAAMinContrastRatio),
            (SettingsColors.ohMyMacDangerCoral.dark, SettingsColors.ohMyMacPaper.dark, AppUITestConstants.wcagAAMinContrastRatio),
        ]
        for (fg, bg, threshold) in lightChecks + darkChecks {
            #expect(contrastRatio(hexRGB(fg), hexRGB(bg)) >= threshold)
        }
        assertSidebarSelectionContrast()
    }

    /// 验证 SettingsRootView 在浅深外观及常态与降透明降动效全组合下无崩溃渲染全部八个分页。
    @Test
    func settingsRootViewRendersAllSevenTabsAcrossNormalAndReducedAccessibilityModes() {
        _ = NSApplication.shared
        let expectedTabs: [SettingsTab] = [
            .general, .sensing, .permissions, .ai, .plugins, .appearance, .presets, .diagnostics,
        ]
        #expect(SettingsTab.allCases == expectedTabs)

        let modes: [(isDark: Bool, reduced: Bool)] = [
            (false, false),
            (true, false),
            (false, true),
            (true, true),
        ]
        for mode in modes {
            let viewModel = makeSettingsViewModel(isDark: mode.isDark, reduced: mode.reduced)
            for tab in expectedTabs {
                viewModel.selectedTab = tab
                renderAndAssertSettingsRoot(viewModel: viewModel, isDark: mode.isDark, reduced: mode.reduced)
            }
        }
    }

    /// 验证 OnboardingView 在浅深外观及常态与降透明降动效全组合下无崩溃渲染全部三个引导步骤。
    @Test
    func onboardingViewRendersAllThreeStepsAcrossNormalAndReducedAccessibilityModes() {
        _ = NSApplication.shared
        let expectedSteps: [OnboardingStep] = [.workspace, .ai, .privacy]
        #expect(OnboardingStep.allCases == expectedSteps)
        #expect(OnboardingStep.allCases.count == AppUITestConstants.onboardingStepExpectedCount)
        for step in expectedSteps {
            #expect(!step.title.isEmpty)
            #expect(!step.subtitle.isEmpty)
            #expect(!step.sfSymbol.isEmpty)
        }

        let modes: [(isDark: Bool, reduced: Bool)] = [
            (false, false),
            (true, false),
            (false, true),
            (true, true),
        ]
        for mode in modes {
            let populatedVM = makeOnboardingViewModel(workspaces: [AppUITestConstants.settingsWorkspaceOne])
            let emptyVM = makeOnboardingViewModel(workspaces: [])
            for step in expectedSteps {
                populatedVM.currentStep = step
                renderAndAssertOnboarding(viewModel: populatedVM, isDark: mode.isDark, reduced: mode.reduced)
                emptyVM.currentStep = step
                renderAndAssertOnboarding(viewModel: emptyVM, isDark: mode.isDark, reduced: mode.reduced)
            }
        }
    }

    /// 验证原生设置窗口统一工具栏样式与交通灯按钮严格落在浮空侧边栏内且位于品牌头部上方。
    @Test
    func settingsWindowPlacesUnifiedToolbarTrafficLightsInsideFloatingSidebarAboveBrandHeader() throws {
        _ = NSApplication.shared
        NSWindow.removeFrame(usingName: AppConstants.settingsWindowAutosaveName)
        let mock = MockSystemPermissionService(baseStates: MockSystemPermissionService.allGrantedStates())
        let controller = SettingsWindowController(
            theme: .defaultDark,
            windowMode: .desktop,
            preferences: UserPreferences(workspaceRoots: [AppUITestConstants.settingsWorkspaceOne]),
            hasGeminiAPIKey: true,
            permissionService: mock
        )
        let existingWindows = Set(NSApplication.shared.windows.map(ObjectIdentifier.init))
        controller.showWindow(tab: .general)
        let window = try #require(
            NSApplication.shared.windows.first {
                !existingWindows.contains(ObjectIdentifier($0))
                    && $0.title == AppConstants.settingsWindowTitle
            }
        )
        window.animationBehavior = .none
        defer {
            controller.teardown()
            CoverageViewsRenderSupport.teardownOffscreenWindow(window)
        }

        window.layoutIfNeeded()
        #expect(window.toolbar != nil)
        #expect(window.toolbar?.showsBaselineSeparator == false)
        #expect(window.toolbarStyle == .unified)
        #expect(window.titleVisibility == .hidden)
        #expect(window.titlebarAppearsTransparent == true)

        let closeButton = try #require(window.standardWindowButton(.closeButton))
        let zoomButton = try #require(window.standardWindowButton(.zoomButton))
        let closeRectInWindow = closeButton.convert(closeButton.bounds, to: nil)
        let zoomRectInWindow = zoomButton.convert(zoomButton.bounds, to: nil)
        let topGapFromWindowTop = window.frame.height - closeRectInWindow.maxY
        let leftGapFromWindowLeft = closeRectInWindow.minX
        let zoomTopGapFromWindowTop = window.frame.height - zoomRectInWindow.maxY
        let brandHeaderTopOffset = SettingsMetrics.sidebarOuterInset + SettingsMetrics.sidebar.topInset

        #expect(leftGapFromWindowLeft > SettingsMetrics.sidebarOuterInset)
        #expect(topGapFromWindowTop > SettingsMetrics.sidebarOuterInset)
        #expect(zoomTopGapFromWindowTop > SettingsMetrics.sidebarOuterInset)
        #expect(zoomRectInWindow.maxX < SettingsMetrics.sidebarOuterInset + SettingsMetrics.sidebar.width)
        #expect(topGapFromWindowTop + closeRectInWindow.height < brandHeaderTopOffset)
        #expect(zoomTopGapFromWindowTop + zoomRectInWindow.height < brandHeaderTopOffset)
    }

    /// 核验浅深色侧边栏回退选中胶囊叠于侧边栏基底后与激活文字色的对比度均满足 AA 门禁。
    private func assertSidebarSelectionContrast() {
        let lightBlended = compositeRGB(
            foreground: hexRGB(SettingsColors.ohMyMacSidebarSelection.light),
            alpha: SettingsMetrics.sidebarSelectionLightOpacity,
            background: hexRGB(SettingsColors.ohMyMacSidebar.light)
        )
        let darkBlended = compositeRGB(
            foreground: hexRGB(SettingsColors.ohMyMacSidebarSelection.dark),
            alpha: SettingsMetrics.sidebarSelectionDarkOpacity,
            background: hexRGB(SettingsColors.ohMyMacSidebar.dark)
        )
        #expect(
            contrastRatio(hexRGB(SettingsColors.ohMyMacSidebarLabel.light), lightBlended)
                >= AppUITestConstants.wcagAAMinContrastRatio
        )
        #expect(
            contrastRatio(hexRGB(SettingsColors.ohMyMacSidebarLabel.dark), darkBlended)
                >= AppUITestConstants.wcagAAMinContrastRatio
        )
    }

    /// 构造指定浅深外观与降透明降动效组合的设置视图模型测试实例。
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

    /// 构造携带可选工作区路径、权限测试桩与连通性夹具的首次启动引导视图模型实例。
    private func makeOnboardingViewModel(workspaces: [String]) -> OnboardingViewModel {
        let mock = MockSystemPermissionService(baseStates: MockSystemPermissionService.allGrantedStates())
        let vm = OnboardingViewModel(
            preferences: UserPreferences(workspaceRoots: workspaces),
            permissionService: mock
        )
        vm.resolvedAntigravityPath = AppUITestConstants.settingsAntigravityPath
        return vm
    }

    /// 在 NSHostingView 中渲染指定环境下的 SettingsRootView 并校验布局尺寸完整无异常。
    private func renderAndAssertSettingsRoot(viewModel: SettingsViewModel, isDark: Bool, reduced: Bool) {
        let rootView = SettingsRootView(viewModel: viewModel)
            .preferredColorScheme(isDark ? .dark : .light)
            .environment(\.sdReducedTransparency, reduced)
            .environment(\.sdReducedMotion, reduced)
        let host = NSHostingView(rootView: rootView)
        host.appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
        let expectedSize = NSSize(
            width: AppConstants.settingsWindowWidth,
            height: AppConstants.settingsWindowHeight
        )
        host.frame = NSRect(origin: .zero, size: expectedSize)
        host.layoutSubtreeIfNeeded()
        CoverageViewsRenderSupport.stopProgressIndicators(in: host)
        #expect(host.frame.size == expectedSize)
    }

    /// 在 NSHostingView 中渲染指定环境下的 OnboardingView 并校验窗口壳尺寸完整无异常。
    private func renderAndAssertOnboarding(viewModel: OnboardingViewModel, isDark: Bool, reduced: Bool) {
        let rootView = OnboardingView(viewModel: viewModel)
            .preferredColorScheme(isDark ? .dark : .light)
            .environment(\.sdReducedTransparency, reduced)
            .environment(\.sdReducedMotion, reduced)
        let host = NSHostingView(rootView: rootView)
        host.appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
        let expectedSize = NSSize(
            width: AppConstants.onboardingWindowWidth,
            height: AppConstants.onboardingWindowHeight
        )
        host.frame = NSRect(origin: .zero, size: expectedSize)
        host.layoutSubtreeIfNeeded()
        CoverageViewsRenderSupport.stopProgressIndicators(in: host)
        #expect(host.frame.size == expectedSize)
    }

    /// 在目标系统外观上下文下将 SwiftUI Color 解析为 8 位 sRGB 三通道字节元组。
    private func resolveSRGBBytes(_ color: Color, appearance: NSAppearance) throws -> (Int, Int, Int) {
        var resolved: NSColor?
        appearance.performAsCurrentDrawingAppearance {
            resolved = NSColor(color).usingColorSpace(.sRGB)
        }
        let srgb = try #require(resolved)
        let scale = Double(AppConstants.rgbChannelMax)
        return (
            Int((Double(srgb.redComponent) * scale).rounded()),
            Int((Double(srgb.greenComponent) * scale).rounded()),
            Int((Double(srgb.blueComponent) * scale).rounded())
        )
    }

    /// 断言解析得到的 sRGB 三通道字节与目标十六进制色值偏差在允许舍入范围内。
    private func assertSRGBClose(_ actual: (Int, Int, Int), expectedHex: UInt32) {
        let expR = Int((expectedHex >> AppConstants.hexRedShift) & AppConstants.hexChannelMask)
        let expG = Int((expectedHex >> AppConstants.hexGreenShift) & AppConstants.hexChannelMask)
        let expB = Int(expectedHex & AppConstants.hexChannelMask)
        #expect(abs(actual.0 - expR) <= AppUITestConstants.srgbChannelTolerance)
        #expect(abs(actual.1 - expG) <= AppUITestConstants.srgbChannelTolerance)
        #expect(abs(actual.2 - expB) <= AppUITestConstants.srgbChannelTolerance)
    }

    /// 将 24 位十六进制 RGB 整数拆解为归一化浮点三通道元组。
    private func hexRGB(_ hex: UInt32) -> (Double, Double, Double) {
        let scale = Double(AppConstants.rgbChannelMax)
        let r = Double((hex >> AppConstants.hexRedShift) & AppConstants.hexChannelMask) / scale
        let g = Double((hex >> AppConstants.hexGreenShift) & AppConstants.hexChannelMask) / scale
        let b = Double(hex & AppConstants.hexChannelMask) / scale
        return (r, g, b)
    }

    /// 将半透明前景色按源覆盖公式与不透明背景色合成为 sRGB 浮点三元组。
    private func compositeRGB(
        foreground: (Double, Double, Double),
        alpha: Double,
        background: (Double, Double, Double)
    ) -> (Double, Double, Double) {
        let inv = 1.0 - alpha
        return (
            foreground.0 * alpha + background.0 * inv,
            foreground.1 * alpha + background.1 * inv,
            foreground.2 * alpha + background.2 * inv
        )
    }

    /// 依据 WCAG 2.1 公式计算两个不透明 sRGB 颜色的对比度比值。
    private func contrastRatio(_ first: (Double, Double, Double), _ second: (Double, Double, Double)) -> Double {
        let l1 = relativeLuminance(first)
        let l2 = relativeLuminance(second)
        let lighter = max(l1, l2)
        let darker = min(l1, l2)
        return (lighter + AppUITestConstants.wcagLuminanceOffset)
            / (darker + AppUITestConstants.wcagLuminanceOffset)
    }

    /// 计算单个归一化 sRGB 颜色的 WCAG 2.1 相对亮度值。
    private func relativeLuminance(_ rgb: (Double, Double, Double)) -> Double {
        AppUITestConstants.wcagRedWeight * linearizeChannel(rgb.0)
            + AppUITestConstants.wcagGreenWeight * linearizeChannel(rgb.1)
            + AppUITestConstants.wcagBlueWeight * linearizeChannel(rgb.2)
    }

    /// 将单个归一化 sRGB 分量线性化为物理光强分量。
    private func linearizeChannel(_ channel: Double) -> Double {
        if channel <= AppUITestConstants.wcagSrgbThreshold {
            return channel / AppUITestConstants.wcagSrgbLinearDivisor
        }
        return pow(
            (channel + AppUITestConstants.wcagSrgbGammaOffset) / AppUITestConstants.wcagSrgbGammaDivisor,
            AppUITestConstants.wcagSrgbGammaExponent
        )
    }
}
