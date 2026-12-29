// 验证真实桌面捕获几何换算与窗口过滤白名单规则。
import CoreGraphics
import Foundation
import SmartDesktopApp
import SmartDesktopCore
import Testing

/// 覆盖桌面捕获几何坐标换算、多屏副屏与窗口过滤白名单规则的单元测试套件。
@Suite
struct DesktopBackdropCaptureTests {
    /// 验证标准 16:10 与 16:9 屏幕带顶栏和底部程序坞时的等比缩放与顶左坐标系画布留白。
    @Test
    func desktopCaptureGeometryComputesStandard16x10And16x9WithBottomDock() {
        let geo16x10 = computeBottomDockGeometry(
            width: AppUITestConstants.capture16x10Width,
            height: AppUITestConstants.capture16x10Height,
            menuBarH: AppUITestConstants.capture16x10MenuBarH,
            dockH: AppUITestConstants.capture16x10DockH
        )
        #expect(
            geo16x10.outputDesktopSize == CGSize(
                width: AppUITestConstants.capture16x10ExpectedOutW,
                height: AppUITestConstants.capture16x10ExpectedOutH
            )
        )
        #expect(
            geo16x10.canvasRectInDesktop == CGRect(
                x: 0,
                y: AppUITestConstants.capture16x10ExpectedCanvasY,
                width: AppUITestConstants.capture16x10ExpectedOutW,
                height: AppUITestConstants.capture16x10ExpectedCanvasH
            )
        )

        let geo16x9 = computeBottomDockGeometry(
            width: AppUITestConstants.capture16x9Width,
            height: AppUITestConstants.capture16x9Height,
            menuBarH: AppUITestConstants.capture16x9MenuBarH,
            dockH: AppUITestConstants.capture16x9DockH
        )
        #expect(
            geo16x9.outputDesktopSize == CGSize(
                width: AppUITestConstants.capture16x9ExpectedOutW,
                height: AppUITestConstants.capture16x9ExpectedOutH
            )
        )
        #expect(
            geo16x9.canvasRectInDesktop == CGRect(
                x: 0,
                y: AppUITestConstants.capture16x9ExpectedCanvasY,
                width: AppUITestConstants.capture16x9ExpectedOutW,
                height: AppUITestConstants.capture16x9ExpectedCanvasH
            )
        )
    }

    /// 构造标准底部程序坞屏幕与可见框并调用 DesktopCaptureGeometry.compute。
    private func computeBottomDockGeometry(
        width: CGFloat,
        height: CGFloat,
        menuBarH: CGFloat,
        dockH: CGFloat
    ) -> DesktopCaptureGeometry {
        DesktopCaptureGeometry.compute(
            screenFrame: CGRect(x: 0, y: 0, width: width, height: height),
            visibleFrame: CGRect(x: 0, y: dockH, width: width, height: height - dockH - menuBarH)
        )
    }

    /// 验证左侧与右侧程序坞场景下顶左坐标系画布偏移与宽高准确留出侧栏。
    @Test
    func desktopCaptureGeometryHandlesLeftAndRightDocks() {
        let screen16x9 = CGRect(
            x: 0,
            y: 0,
            width: AppUITestConstants.capture16x9Width,
            height: AppUITestConstants.capture16x9Height
        )
        let sideHeight = AppUITestConstants.capture16x9Height - AppUITestConstants.capture16x9MenuBarH
        let sideWidth = AppUITestConstants.capture16x9Width - AppUITestConstants.capture16x9SideDockW

        let leftDockGeo = DesktopCaptureGeometry.compute(
            screenFrame: screen16x9,
            visibleFrame: CGRect(
                x: AppUITestConstants.capture16x9SideDockW,
                y: 0,
                width: sideWidth,
                height: sideHeight
            )
        )
        #expect(
            leftDockGeo.canvasRectInDesktop == CGRect(
                x: AppUITestConstants.capture16x9ExpectedLeftDockX,
                y: AppUITestConstants.capture16x9ExpectedCanvasY,
                width: AppUITestConstants.capture16x9ExpectedSideCanvasW,
                height: AppUITestConstants.capture16x9ExpectedSideCanvasH
            )
        )

        let rightDockGeo = DesktopCaptureGeometry.compute(
            screenFrame: screen16x9,
            visibleFrame: CGRect(x: 0, y: 0, width: sideWidth, height: sideHeight)
        )
        #expect(
            rightDockGeo.canvasRectInDesktop == CGRect(
                x: 0,
                y: AppUITestConstants.capture16x9ExpectedCanvasY,
                width: AppUITestConstants.capture16x9ExpectedSideCanvasW,
                height: AppUITestConstants.capture16x9ExpectedSideCanvasH
            )
        )
    }

    /// 验证多显示器非零原点副屏坐标换算与宽度小于上限时不放大行为。
    @Test
    func desktopCaptureGeometryHandlesSecondaryMonitorAndSmallScreenWithoutUpscaling() {
        let secondaryGeo = computeSecondaryDisplayGeometry()
        #expect(
            secondaryGeo.outputDesktopSize == CGSize(
                width: AppConstants.desktopBackdropMaxWidthPx,
                height: AppUITestConstants.captureSecondaryExpectedOutH
            )
        )
        #expect(
            secondaryGeo.canvasRectInDesktop == CGRect(
                x: 0,
                y: AppUITestConstants.captureSecondaryExpectedCanvasY,
                width: AppConstants.desktopBackdropMaxWidthPx,
                height: AppUITestConstants.captureSecondaryExpectedCanvasH
            )
        )

        let smallScreen = CGRect(
            x: 0,
            y: 0,
            width: AppUITestConstants.captureSmallWidth,
            height: AppUITestConstants.captureSmallHeight
        )
        let smallVisible = CGRect(
            x: 0,
            y: AppUITestConstants.captureSmallDockH,
            width: AppUITestConstants.captureSmallWidth,
            height: AppUITestConstants.captureSmallCanvasH
        )
        let smallGeo = DesktopCaptureGeometry.compute(screenFrame: smallScreen, visibleFrame: smallVisible)
        #expect(smallGeo.outputDesktopSize == smallScreen.size)
        #expect(
            smallGeo.canvasRectInDesktop == CGRect(
                x: 0,
                y: AppUITestConstants.captureSmallMenuBarH,
                width: AppUITestConstants.captureSmallWidth,
                height: AppUITestConstants.captureSmallCanvasH
            )
        )
    }

    /// 验证零值、负值、非有限数与无交集可见区输入时的安全回退行为。
    @Test
    func desktopCaptureGeometrySafelyFallsBackOnInvalidAndDisjointFrames() {
        let validScreen = CGRect(
            x: 0,
            y: 0,
            width: AppUITestConstants.captureSmallWidth,
            height: AppUITestConstants.captureSmallHeight
        )
        #expect(DesktopCaptureGeometry.compute(screenFrame: .zero, visibleFrame: .zero) == .fallback)
        #expect(
            DesktopCaptureGeometry.compute(
                screenFrame: CGRect(x: 0, y: 0, width: -100, height: 800),
                visibleFrame: validScreen
            ) == .fallback
        )
        #expect(
            DesktopCaptureGeometry.compute(
                screenFrame: CGRect(x: CGFloat.nan, y: 0, width: 1280, height: 800),
                visibleFrame: validScreen
            ) == .fallback
        )
        #expect(
            DesktopCaptureGeometry.compute(
                screenFrame: validScreen,
                visibleFrame: validScreen,
                maxWidth: .nan
            ) == .fallback
        )

        let disjointVisible = CGRect(
            x: AppUITestConstants.captureDisjointOriginX,
            y: 0,
            width: AppUITestConstants.captureSmallWidth,
            height: AppUITestConstants.captureSmallHeight
        )
        let disjointGeo = DesktopCaptureGeometry.compute(screenFrame: validScreen, visibleFrame: disjointVisible)
        #expect(disjointGeo.outputDesktopSize == validScreen.size)
        #expect(disjointGeo.canvasRectInDesktop == CGRect(origin: .zero, size: validScreen.size))

        let nanVisible = CGRect(x: 0, y: CGFloat.nan, width: 100, height: 100)
        let nanVisibleGeo = DesktopCaptureGeometry.compute(screenFrame: validScreen, visibleFrame: nanVisible)
        #expect(nanVisibleGeo.canvasRectInDesktop == CGRect(origin: .zero, size: validScreen.size))
    }

    /// 验证桌面窗口过滤规则在排除自身与包含精确自身画布窗口编号两种模式下的白名单与黑名单判定。
    @Test
    func desktopWindowExclusionFilterKeepsSystemLayersAndOptionalOwnCanvasOnly() {
        let normalLayer = level(.normalWindow)
        let floatingLayer = level(.floatingWindow)
        for descriptor in makeSystemKeepDescriptors() {
            #expect(DesktopWindowExclusionFilter.shouldKeepWindow(descriptor, includeOwnDesktopWindowID: nil))
        }
        let ownCanvas = makeDescriptor(
            id: AppUITestConstants.filterOwnDesktopWindowID,
            layer: normalLayer,
            bundle: AppUITestConstants.filterOwnBundleId
        )
        let excludedOthers = makeExcludedDescriptors(normalLayer: normalLayer, floatingLayer: floatingLayer)
        for excluded in [ownCanvas] + excludedOthers {
            #expect(!DesktopWindowExclusionFilter.shouldKeepWindow(excluded, includeOwnDesktopWindowID: nil))
        }
        let ownID = AppUITestConstants.filterOwnDesktopWindowID
        #expect(DesktopWindowExclusionFilter.shouldKeepWindow(ownCanvas, includeOwnDesktopWindowID: ownID))
        for stillExcluded in excludedOthers {
            #expect(!DesktopWindowExclusionFilter.shouldKeepWindow(stillExcluded, includeOwnDesktopWindowID: ownID))
        }
    }

    /// 验证状态栏与菜单栏层级的第三方浮窗（1Password、Slack、微信与空包标识）一律被隐私过滤器排除。
    @Test
    func desktopWindowExclusionFilterRejectsThirdPartyStatusAndMenuBarPopovers() {
        let thirdPartyBundles: [String?] = [
            AppUITestConstants.filterOnePasswordBundleId,
            AppUITestConstants.filterSlackBundleId,
            AppUITestConstants.filterWeChatBundleId,
            nil,
        ]
        let heights = [
            AppUITestConstants.filterMenuBarValidHeight,
            AppUITestConstants.filterControlCenterPopoverHeight,
        ]
        for layer in [level(.statusWindow), level(.mainMenuWindow)] {
            for bundleId in thirdPartyBundles {
                for height in heights {
                    let win = makeDescriptor(
                        id: AppUITestConstants.filterStatusWindowIDBase,
                        layer: layer,
                        bundle: bundleId,
                        height: height
                    )
                    #expect(!DesktopWindowExclusionFilter.shouldKeepWindow(win, includeOwnDesktopWindowID: nil))
                }
            }
        }
    }

    /// 验证控制中心与 SystemUIServer 在状态栏层级仅放行正高度且不超过 60pt 的菜单栏条，拒绝弹窗与非正高度。
    @Test
    func desktopWindowExclusionFilterGuardsStatusPopoverHeightForGuardedSystemUIBundles() {
        let statusLevel = level(.statusWindow)
        let allowedHeights = [
            AppUITestConstants.filterMenuBarValidHeight,
            AppConstants.desktopCaptureMaxMenuBarWindowHeight,
        ]
        let rejectedHeights = [
            AppUITestConstants.filterMenuBarOverLimitHeight,
            AppUITestConstants.filterControlCenterPopoverHeight,
            AppUITestConstants.filterMenuBarZeroHeight,
            AppUITestConstants.filterMenuBarNegativeHeight,
            CGFloat.nan,
        ]
        for bundleId in AppConstants.desktopCaptureStatusPopoverGuardedBundleIds.sorted() {
            for height in allowedHeights {
                let allowed = makeDescriptor(
                    id: AppUITestConstants.filterStatusWindowIDBase,
                    layer: statusLevel,
                    bundle: bundleId,
                    height: height
                )
                #expect(DesktopWindowExclusionFilter.shouldKeepWindow(allowed, includeOwnDesktopWindowID: nil))
            }
            for height in rejectedHeights {
                let rejected = makeDescriptor(
                    id: AppUITestConstants.filterStatusWindowIDBase + 1,
                    layer: statusLevel,
                    bundle: bundleId,
                    height: height
                )
                #expect(!DesktopWindowExclusionFilter.shouldKeepWindow(rejected, includeOwnDesktopWindowID: nil))
            }
            let normal = makeDescriptor(
                id: AppUITestConstants.filterStatusWindowIDBase + 2,
                layer: level(.normalWindow),
                bundle: bundleId,
                height: AppUITestConstants.filterMenuBarValidHeight
            )
            #expect(!DesktopWindowExclusionFilter.shouldKeepWindow(normal, includeOwnDesktopWindowID: nil))
        }
    }

    /// 验证第三方壁纸应用在任意层级及 Apple 壁纸扩展在普通层级均被排除，仅 Apple 前缀且位于桌面层放行。
    @Test
    func desktopWindowExclusionFilterEnforcesApplePrefixAndDesktopLayerForWallpaperWindows() {
        let allowedLayers = [level(.desktopWindow), level(.desktopIconWindow)]
        let blockedLayers = [level(.normalWindow), level(.floatingWindow), level(.statusWindow)]
        for layer in allowedLayers + blockedLayers {
            let thirdParty = makeDescriptor(
                id: AppUITestConstants.filterWallpaperWindowIDBase,
                layer: layer,
                bundle: AppUITestConstants.filterThirdPartyWallpaperBundleId
            )
            #expect(!DesktopWindowExclusionFilter.shouldKeepWindow(thirdParty, includeOwnDesktopWindowID: nil))
        }
        let appleWallpapers = [
            AppUITestConstants.filterWallpaperLowerBundleId,
            AppUITestConstants.filterWallpaperMixedBundleId,
            AppUITestConstants.filterWallpaperUpperBundleId,
        ]
        for bundleId in appleWallpapers {
            #expect(bundleId.hasPrefix(AppConstants.appleBundleIdPrefix))
            for layer in allowedLayers {
                let kept = makeDescriptor(id: AppUITestConstants.filterWallpaperWindowIDBase + 1, layer: layer, bundle: bundleId)
                #expect(DesktopWindowExclusionFilter.shouldKeepWindow(kept, includeOwnDesktopWindowID: nil))
            }
            for layer in blockedLayers {
                let blocked = makeDescriptor(id: AppUITestConstants.filterWallpaperWindowIDBase + 2, layer: layer, bundle: bundleId)
                #expect(!DesktopWindowExclusionFilter.shouldKeepWindow(blocked, includeOwnDesktopWindowID: nil))
            }
        }
    }

    /// 验证 com.apple.dock 仅在 dockWindow 与桌面层级放行，普通层级与高层级调度中心缩略图一律排除。
    @Test
    func desktopWindowExclusionFilterRestrictsDockToDockAndDesktopLayersOnly() {
        let allowedLayers = [level(.desktopWindow), level(.desktopIconWindow), level(.dockWindow)]
        let blockedLayers = [
            level(.normalWindow),
            level(.floatingWindow),
            level(.mainMenuWindow),
            level(.statusWindow),
            level(.popUpMenuWindow),
        ]
        for layer in allowedLayers {
            let kept = makeDescriptor(
                id: AppUITestConstants.filterDockWindowIDBase,
                layer: layer,
                bundle: AppConstants.desktopCaptureDockBundleId
            )
            #expect(DesktopWindowExclusionFilter.shouldKeepWindow(kept, includeOwnDesktopWindowID: nil))
        }
        for layer in blockedLayers {
            let blocked = makeDescriptor(
                id: AppUITestConstants.filterDockWindowIDBase + 1,
                layer: layer,
                bundle: AppConstants.desktopCaptureDockBundleId
            )
            #expect(!DesktopWindowExclusionFilter.shouldKeepWindow(blocked, includeOwnDesktopWindowID: nil))
        }
    }

    /// 计算带非零原点的多显示器副屏桌面捕获几何。
    private func computeSecondaryDisplayGeometry() -> DesktopCaptureGeometry {
        let screen = CGRect(
            x: AppUITestConstants.captureSecondaryOriginX,
            y: AppUITestConstants.captureSecondaryOriginY,
            width: AppUITestConstants.captureSecondaryWidth,
            height: AppUITestConstants.captureSecondaryHeight
        )
        let visible = CGRect(
            x: AppUITestConstants.captureSecondaryOriginX,
            y: AppUITestConstants.captureSecondaryOriginY + AppUITestConstants.captureSecondaryDockH,
            width: AppUITestConstants.captureSecondaryWidth,
            height: AppUITestConstants.captureSecondaryHeight
                - AppUITestConstants.captureSecondaryDockH
                - AppUITestConstants.captureSecondaryMenuBarH
        )
        return DesktopCaptureGeometry.compute(screenFrame: screen, visibleFrame: visible)
    }

    /// 将 CoreGraphics 窗口层级键转换为整型层级值。
    private func level(_ key: CGWindowLevelKey) -> Int {
        Int(CGWindowLevelForKey(key))
    }

    /// 按窗口编号、层级、包标识与可选高度构造轻量窗口描述符。
    private func makeDescriptor(
        id: CGWindowID,
        layer: Int,
        bundle: String?,
        height: CGFloat? = nil
    ) -> DesktopWindowDescriptor {
        let frame = height.map { CGRect(x: 0, y: 0, width: AppUITestConstants.filterMenuBarWidth, height: $0) } ?? .zero
        return DesktopWindowDescriptor(windowID: id, windowLayer: layer, bundleIdentifier: bundle, frame: frame)
    }

    /// 构造覆盖全部应保留系统桌面层级、程序坞层级、菜单栏白名单与桌面层壁纸扩展的窗口描述符列表。
    private func makeSystemKeepDescriptors() -> [DesktopWindowDescriptor] {
        let desktopIcon = level(.desktopIconWindow)
        let barH = AppUITestConstants.filterMenuBarValidHeight
        var list: [DesktopWindowDescriptor] = [
            makeDescriptor(id: 1, layer: level(.desktopWindow), bundle: nil),
            makeDescriptor(id: 2, layer: desktopIcon, bundle: nil),
            makeDescriptor(id: 3, layer: level(.dockWindow), bundle: AppConstants.desktopCaptureDockBundleId),
            makeDescriptor(id: 4, layer: desktopIcon, bundle: AppUITestConstants.filterWallpaperLowerBundleId),
            makeDescriptor(id: 5, layer: desktopIcon, bundle: AppUITestConstants.filterWallpaperMixedBundleId),
            makeDescriptor(id: 6, layer: level(.desktopWindow), bundle: AppUITestConstants.filterWallpaperUpperBundleId),
        ]
        for (offset, bundleId) in AppConstants.desktopCaptureDesktopLayerBundleIds.sorted().enumerated() {
            list.append(makeDescriptor(id: AppUITestConstants.filterSystemWindowID + CGWindowID(offset), layer: desktopIcon, bundle: bundleId))
        }
        for (offset, bundleId) in AppConstants.desktopCaptureMenuBarBundleIds.sorted().enumerated() {
            let baseID = AppUITestConstants.filterSystemWindowID + 100 + CGWindowID(offset * 2)
            list.append(makeDescriptor(id: baseID, layer: level(.mainMenuWindow), bundle: bundleId, height: barH))
            list.append(makeDescriptor(id: baseID + 1, layer: level(.statusWindow), bundle: bundleId, height: barH))
        }
        return list
    }

    /// 构造设置窗、第三方应用窗、浮窗与无包标识窗等应被排除的窗口描述符列表。
    private func makeExcludedDescriptors(normalLayer: Int, floatingLayer: Int) -> [DesktopWindowDescriptor] {
        [
            makeDescriptor(id: AppUITestConstants.filterSettingsWindowID, layer: normalLayer, bundle: AppUITestConstants.filterOwnBundleId),
            makeDescriptor(id: AppUITestConstants.filterThirdPartyWindowID, layer: normalLayer, bundle: AppUITestConstants.filterChromeBundleId),
            makeDescriptor(id: AppUITestConstants.filterThirdPartyWindowID + 1, layer: floatingLayer, bundle: AppUITestConstants.filterSafariBundleId),
            makeDescriptor(id: AppUITestConstants.filterThirdPartyWindowID + 2, layer: normalLayer, bundle: nil),
            makeDescriptor(id: AppUITestConstants.filterThirdPartyWindowID + 3, layer: normalLayer, bundle: AppConstants.desktopCaptureFinderBundleId),
        ]
    }
}
