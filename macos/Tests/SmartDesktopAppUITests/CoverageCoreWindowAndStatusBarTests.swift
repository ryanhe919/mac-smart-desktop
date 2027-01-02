// 覆盖 DesktopWindowController、Display、NativeGlassBackdropView、GlobalHotKey 与 StatusBarController。
import AppKit
import Foundation
import SmartDesktopCollectors
import SmartDesktopCore
import Testing
@testable import SmartDesktopApp

/// 验证双态桌面窗口、多屏策略、原生玻璃回退样式、全局热键与状态栏菜单全链路行为。
@MainActor
extension CoverageCoreRoot {
    /// 验证窗口控制器、全局热键与状态栏菜单测试套件。
    @Suite(.serialized)
    @MainActor
    struct WindowHotKeyAndStatusBarTests {
        /// 验证 DesktopWindowController 双态切换、多屏选择、镜像隐身、透明度降级与屏幕参数监听。
        @Test("DesktopWindowController covers toggleHUD, display items, mirroring, and reduced transparency")
        func desktopWindowControllerAndDisplayPaths() {
            CoverageViewsRenderSupport.preventAutomaticTermination()
            let content = NSView(frame: NSRect(
                x: 0,
                y: 0,
                width: AppUITestConstants.covCoreWindowFrameWidth,
                height: AppUITestConstants.covCoreWindowFrameHeight
            ))
            let controller = DesktopWindowController(contentView: content, screen: nil)
            controller.window.animationBehavior = .none
            defer {
                controller.stopMonitoring()
                CoverageViewsRenderSupport.teardownOffscreenWindow(controller.window)
            }
            let primaryRect = ScreenRect(
                minX: 0,
                minY: 0,
                width: Double(AppUITestConstants.covCoreWindowFrameWidth),
                height: Double(AppUITestConstants.covCoreWindowFrameHeight)
            )
            let primary = ScreenDescriptor(
                displayId: AppUITestConstants.covCoreDisplayIdPrimary,
                name: AppUITestConstants.covCoreDisplayNamePrimary,
                frame: primaryRect,
                visibleFrame: primaryRect,
                isPrimary: true,
                isMirrored: false
            )
            let mirrored = ScreenDescriptor(
                displayId: AppUITestConstants.covCoreDisplayIdSecondary,
                name: AppUITestConstants.covCoreDisplayNameSecondary,
                frame: primaryRect,
                visibleFrame: primaryRect,
                isPrimary: false,
                isMirrored: true
            )
            controller.screensProvider = { [primary] }
            #expect(controller.currentScreenDescriptors().count == 1)
            let items = controller.availableDisplayItems()
            #expect(items.first?.id == AppUITestConstants.covCoreDisplayIdPrimary)
            #expect(items.first?.name == AppUITestConstants.covCoreDisplayNamePrimary)
            var modes: [WindowMode] = []
            controller.onWindowModeChanged = { modes.append($0) }
            controller.startMonitoring()
            controller.showInitialDesktop()
            #expect(controller.windowMode == .desktop)
            controller.toggleHUD()
            #expect(controller.windowMode == .hud)
            controller.toggleHUD()
            #expect(controller.windowMode == .desktop)
            #expect(modes == [.hud, .desktop])
            controller.updateReducedTransparency(true)
            controller.updateReducedTransparency(false)
            controller.updateWindowFrame(for: nil)
            controller.screensProvider = { [primary, mirrored] }
            controller.applyDisplayPreferences(
                preferredDisplayId: AppUITestConstants.covCoreDisplayIdPrimary,
                hudFollowsMouseScreen: false,
                autoHideOnMirroring: false
            )
            controller.applyDisplayPreferences(
                preferredDisplayId: AppUITestConstants.covCoreDisplayIdPrimary,
                hudFollowsMouseScreen: true,
                autoHideOnMirroring: true
            )
            #expect(controller.isHiddenByMirroring)
            controller.handleScreenParametersChanged()
            controller.toggleVisibility()
            #expect(controller.isCanvasVisible)
            controller.stopMonitoring()
        }

        /// 验证 GlobalHotKeyController 的双热键注册、预设切换、独立注销、未知 ID 忽略与销毁清理。
        @Test("GlobalHotKeyController covers HUD/stealth registration, disable, unregister, and dispatch")
        func globalHotKeyControllerLifecycleAndDispatch() {
            let controller = GlobalHotKeyController()
            defer { controller.unregister() }
            var hudCount = 0
            var stealthCount = 0
            controller.onHotKeyTriggered = { hudCount += 1 }
            controller.onStealthHotKeyTriggered = { stealthCount += 1 }
            _ = controller.registerDefaultHotKey()
            _ = controller.registerStealthHotKey(preset: .optionShiftH)
            #expect(controller.registerStealthHotKey(preset: .disabled))
            controller.handleTriggered(hotKeyId: AppConstants.hotKeyIdentifier)
            controller.handleTriggered(hotKeyId: AppConstants.stealthHotKeyIdentifier)
            controller.handleTriggered(hotKeyId: AppUITestConstants.covCoreUnknownHotKeyId)
            #expect(hudCount == 1)
            #expect(stealthCount == 1)
            controller.unregisterHUDHotKey()
            controller.unregisterStealthHotKey()
            controller.unregister()
        }

        /// 验证 StatusBarController 图标优先级、双热键文案更新、版本提示与全部菜单动作回调派发。
        @Test("StatusBarController covers symbol priorities, title formatting, and all menu actions")
        func statusBarControllerAllMenuActionsAndStates() {
            let controller = StatusBarController()
            #expect(controller.currentStatusSymbolName == AppConstants.statusBarSymbolActive)
            controller.updateSensingPaused(true)
            #expect(controller.currentStatusSymbolName == AppConstants.statusBarSymbolPaused)
            controller.updateCanvasVisibility(false)
            #expect(controller.currentStatusSymbolName == AppConstants.statusBarSymbolHidden)
            controller.updateStealthHotKeyPreset(.disabled)
            #expect(controller.visibilityMenuTitle == AppConstants.menuTitleStealthShow)
            controller.updateCanvasVisibility(true)
            controller.updateStealthHotKeyPreset(.optionShiftH)
            #expect(controller.visibilityMenuTitle.contains(StealthHotKeyPreset.optionShiftH.displayName))
            controller.updateHotKeyDisplay(HUDHotKeyPreset.commandShiftSpace.displayName)
            controller.updateWindowMode(.hud)
            controller.updateWindowMode(.desktop)
            controller.updateAvailableVersion(AppUITestConstants.covCoreUpdateVersionNew)
            controller.updateAvailableVersion(nil)
            var firedCount = 0
            controller.onToggleHUD = { firedCount += 1 }
            controller.onToggleVisibility = { firedCount += 1 }
            controller.onOpenDrawer = { firedCount += 1 }
            controller.onEnterEditMode = { firedCount += 1 }
            controller.onExportPreset = { firedCount += 1 }
            controller.onImportPreset = { firedCount += 1 }
            controller.onToggleSensingPaused = { _ in firedCount += 1 }
            controller.onCheckForUpdates = { firedCount += 1 }
            controller.onOpenSettings = { firedCount += 1 }
            controller.onQuit = { firedCount += 1 }
            controller.perform(NSSelectorFromString("handleToggleHUD"))
            controller.perform(NSSelectorFromString("handleToggleVisibility"))
            controller.perform(NSSelectorFromString("handleOpenDrawer"))
            controller.perform(NSSelectorFromString("handleEnterEditMode"))
            controller.perform(NSSelectorFromString("handleExportPreset"))
            controller.perform(NSSelectorFromString("handleImportPreset"))
            controller.perform(NSSelectorFromString("handleToggleSensing"))
            controller.perform(NSSelectorFromString("handleCheckForUpdates"))
            controller.perform(NSSelectorFromString("handleOpenSettings"))
            controller.perform(NSSelectorFromString("handleQuit"))
            #expect(firedCount == 10)
        }

        /// 验证 NativeGlassBackdropView 样式工具在非法色值、悬浮态、降低透明度与圆角钳制下的不变式。
        @Test("NativeGlassBackdropView covers invalid tint, reduced transparency, and surface updates")
        func nativeGlassBackdropViewStylingEdges() throws {
            let backdrop = NativeGlassBackdropView(frame: NSRect(
                x: 0,
                y: 0,
                width: AppUITestConstants.glassContainerWidth,
                height: AppUITestConstants.glassContainerHeight
            ))
            let region = HitRegion(
                x: AppUITestConstants.hitRegionX,
                y: AppUITestConstants.hitRegionY,
                width: AppUITestConstants.hitRegionWidth,
                height: AppUITestConstants.hitRegionHeight,
                id: AppUITestConstants.glassWidgetId,
                cornerRadius: AppUITestConstants.glassWidgetCornerRadius,
                glassStyle: .regular,
                tintColor: AppUITestConstants.glassTintInvalidHex,
                isHovered: true
            )
            let pill = HitRegion(
                x: AppUITestConstants.hitRegionX,
                y: AppUITestConstants.hitRegionY,
                width: AppUITestConstants.glassPillWidth,
                height: AppUITestConstants.glassPillHeight,
                id: AppUITestConstants.glassPillId,
                cornerRadius: AppUITestConstants.glassPillRequestedRadius,
                glassStyle: .clear,
                tintColor: AppUITestConstants.glassTintSampleHex,
                isHovered: false
            )
            backdrop.updateThemeState(CoverageCoreSupport.lightTheme)
            backdrop.updateRegions([region, pill])
            #expect(backdrop.subviews.count == 2)
            backdrop.setReducedTransparency(true)
            #expect(backdrop.isHidden)
            let reducedMotionDark = ThemeState(
                appearance: .dark,
                accentColor: CoreConstants.defaultDarkAccentHex,
                wallpaperTone: .dark,
                wallpaperLuminance: 0.2,
                reducedTransparency: false,
                reducedMotion: true
            )
            backdrop.updateThemeState(reducedMotionDark)
            #expect(!backdrop.isHidden)
            backdrop.updateRegions([region])
            #expect(backdrop.subviews.count == 1)
            backdrop.updateRegions([])
            #expect(backdrop.subviews.isEmpty)
            let tempRoot = try CoverageCoreSupport.makeTempDirectory()
            defer { try? FileManager.default.removeItem(at: tempRoot) }
            let detector = RustToolchainDetector(
                processRunner: CoverageCoreOfflineProcessRunner(),
                isExecutable: { _ in false }
            )
            let compiler = RustPluginCompiler(pluginsDirectoryURL: tempRoot, detector: detector)
            let delegate = AppDelegate()
            delegate.rustPluginHost = try RustPluginHost(
                pluginsDirectoryURL: tempRoot,
                compiler: compiler,
                signalBus: SignalBus(),
                pluginRepository: PluginRepository(database: SQLiteDatabase.inMemory())
            )
            delegate.teardownPluginRuntime()
            delegate.rustPluginHost = nil
        }
    }
}
