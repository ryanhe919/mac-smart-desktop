// 验证原生 Force Touch Haptics 映射与静默守卫及设置窗口减弱动效切换的渲染稳定性。
import AppKit
import Foundation
import SmartDesktopCore
import SwiftUI
import Testing
@testable import SmartDesktopApp

/// 覆盖原生触觉反馈全真值表、无头环境探测与设置页减弱动效稳定性的测试套件。
@Suite(.serialized)
@MainActor
struct NativeHapticFeedbackTests {
    /// 验证全部 NativeHapticKind 枚举档位精确映射到对应的 AppKit FeedbackPattern。
    @Test
    func hapticKindMapsExactlyToAppKitFeedbackPatterns() {
        #expect(NativeHapticKind.allCases.count == AppUITestConstants.hapticKindExpectedCount)
        let expected: [NativeHapticKind: NSHapticFeedbackManager.FeedbackPattern] = [
            .alignment: .alignment,
            .generic: .generic,
            .levelChange: .levelChange,
        ]
        for kind in NativeHapticKind.allCases {
            #expect(kind.feedbackPattern == expected[kind])
        }
    }

    /// 验证 shouldTrigger 对减弱动效、系统减弱动效与无头测试标志的完整八行真值表。
    @Test
    func shouldTriggerEvaluatesCompleteTruthTable() {
        let combinations: [(Bool, Bool, Bool, Bool)] = [
            (false, false, false, true),
            (false, false, true, false),
            (false, true, false, false),
            (false, true, true, false),
            (true, false, false, false),
            (true, false, true, false),
            (true, true, false, false),
            (true, true, true, false),
        ]
        for (reducedMotion, systemReduced, headlessOrTesting, expected) in combinations {
            let actual = NativeHapticFeedback.shouldTrigger(
                reducedMotion: reducedMotion,
                isSystemReducedMotion: systemReduced,
                isHeadlessOrTesting: headlessOrTesting
            )
            #expect(actual == expected)
        }
    }

    /// 验证无头与测试环境探测准确识别三项环境变量、headless 参数与 XCTestCase 类存在性。
    @Test
    func isHeadlessOrTestingDetectsEnvironmentArgumentsAndXCTestClass() {
        let clean = NativeHapticFeedback.isHeadlessOrTestingEnvironment(
            environment: [AppUITestConstants.hapticEnvUnrelatedKey: AppUITestConstants.settingsFakeHomePath],
            arguments: [AppUITestConstants.hapticArgBinaryName, AppUITestConstants.hapticArgUnrelated],
            hasXCTestClass: false
        )
        #expect(clean == false)

        let envKeys = [
            AppUITestConstants.hapticEnvXCTestKey,
            AppUITestConstants.hapticEnvSwiftTestingKey,
            AppUITestConstants.hapticEnvCIKey,
        ]
        for key in envKeys {
            let detected = NativeHapticFeedback.isHeadlessOrTestingEnvironment(
                environment: [key: AppUITestConstants.hapticEnvDummyValue],
                arguments: [AppUITestConstants.hapticArgBinaryName],
                hasXCTestClass: false
            )
            #expect(detected == true)
        }

        let byArg = NativeHapticFeedback.isHeadlessOrTestingEnvironment(
            environment: [:],
            arguments: [AppUITestConstants.hapticArgBinaryName, AppUITestConstants.hapticArgHeadless],
            hasXCTestClass: false
        )
        #expect(byArg == true)

        let byXCTest = NativeHapticFeedback.isHeadlessOrTestingEnvironment(
            environment: [:],
            arguments: [AppUITestConstants.hapticArgBinaryName],
            hasXCTestClass: true
        )
        #expect(byXCTest == true)
    }

    /// 验证在单元测试宿主中以各档位和减弱动效组合调用 perform 均静默跳过且无崩溃。
    @Test
    func performIsSilentAndSafeInTestingEnvironment() {
        #expect(NativeHapticFeedback.isHeadlessOrTestingEnvironment() == true)
        for kind in NativeHapticKind.allCases {
            NativeHapticFeedback.perform(kind, reducedMotion: false)
            NativeHapticFeedback.perform(kind, reducedMotion: true)
        }
    }

    /// 验证 SettingsRootView 与 PermissionsSettingsView 在 reducedMotion 往返切换下稳定渲染。
    @Test
    func settingsAndPermissionsViewsRemainStableAcrossReducedMotionToggle() {
        _ = NSApplication.shared
        let mock = MockSystemPermissionService(baseStates: makePartialPermissionStates())
        let viewModel = SettingsViewModel(
            theme: makeTheme(reducedMotion: false),
            windowMode: .desktop,
            permissionService: mock,
            homeDirectoryPath: AppUITestConstants.settingsFakeHomePath
        )
        let rootHost = NSHostingView(rootView: SettingsRootView(viewModel: viewModel))
        rootHost.frame = NSRect(
            x: 0,
            y: 0,
            width: AppConstants.settingsWindowWidth,
            height: AppConstants.settingsWindowHeight
        )
        let permHost = NSHostingView(rootView: PermissionsSettingsView(viewModel: viewModel))
        permHost.frame = NSRect(
            x: 0,
            y: 0,
            width: AppConstants.settingsWindowWidth,
            height: AppUITestConstants.hapticPermissionHostHeight
        )

        for reduced in [false, true, false] {
            viewModel.theme = makeTheme(reducedMotion: reduced)
            for tab in SettingsTab.allCases {
                viewModel.selectedTab = tab
                rootHost.layoutSubtreeIfNeeded()
                CoverageViewsRenderSupport.stopProgressIndicators(in: rootHost)
                #expect(rootHost.frame.width == AppConstants.settingsWindowWidth)
            }
            mock.setBaseStates(
                reduced ? MockSystemPermissionService.allGrantedStates() : makePartialPermissionStates()
            )
            viewModel.refreshPermissions()
            permHost.rootView = PermissionsSettingsView(viewModel: viewModel)
            permHost.layoutSubtreeIfNeeded()
            CoverageViewsRenderSupport.stopProgressIndicators(in: permHost)
            #expect(permHost.frame.height == AppUITestConstants.hapticPermissionHostHeight)
        }
    }

    /// 构造包含未授权核心权限与已授权项混合的权限初始状态字典。
    private func makePartialPermissionStates() -> [SystemPermissionID: SystemPermissionState] {
        [
            .accessibility: .notDetermined,
            .screenRecording: .granted,
            .automationITerm2: .notInstalled,
            .automationChrome: .granted,
            .automationFinder: .granted,
            .automationSystemEvents: .targetNotRunning,
            .fullDiskAccess: .notDetermined,
            .folderDownloads: .notDetermined,
            .folderDesktop: .granted,
            .folderDocuments: .granted,
        ]
    }

    /// 构造指定减弱动效标志的设置页渲染测试主题状态。
    private func makeTheme(reducedMotion: Bool) -> ThemeState {
        ThemeState(
            appearance: .dark,
            accentColor: AppUITestConstants.settingsPreviewAccentHex,
            wallpaperTone: .dark,
            wallpaperLuminance: AppUITestConstants.settingsPreviewDarkLuminance,
            reducedTransparency: false,
            reducedMotion: reducedMotion
        )
    }
}
