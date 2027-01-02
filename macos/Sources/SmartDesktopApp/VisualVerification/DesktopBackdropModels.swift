// 定义真实桌面背景捕获层级、整桌几何映射、窗口过滤规则、实景上下文与捕获协议。
import CoreGraphics
import Foundation
import SmartDesktopCore

/// 标识视觉审校或 Agent 截图实际命中的桌面背景捕获层级来源。
public enum DesktopBackdropSource: String, Sendable, Equatable {
    case liveDesktopComposite = "live_desktop_composite"
    case screenCaptureDesktop = "screen_capture_desktop"
    case wallpaperFile = "wallpaper_file"
    case gradientFallback = "gradient_fallback"
}

/// 封装整屏输出尺寸与顶左坐标系下画布可见区域矩形的桌面捕获几何模型。
public struct DesktopCaptureGeometry: Sendable, Equatable {
    public let outputDesktopSize: CGSize
    public let canvasRectInDesktop: CGRect

    /// 返回缺少有效屏幕信息时的默认 1280x800 回退桌面几何模型。
    public static let fallback = DesktopCaptureGeometry(
        outputDesktopSize: CGSize(
            width: AppConstants.offscreenVerifierWidth,
            height: AppConstants.offscreenVerifierHeight
        ),
        canvasRectInDesktop: CGRect(
            x: 0,
            y: 0,
            width: AppConstants.offscreenVerifierWidth,
            height: AppConstants.offscreenVerifierHeight
        )
    )

    /// 使用整屏输出尺寸与画布可见区域矩形初始化桌面捕获几何模型。
    public init(outputDesktopSize: CGSize, canvasRectInDesktop: CGRect) {
        self.outputDesktopSize = outputDesktopSize
        self.canvasRectInDesktop = canvasRectInDesktop
    }

    /// 将 AppKit 左下角原点的屏幕整框与可见框换算为等比缩放后的顶左坐标系桌面几何模型。
    public static func compute(
        screenFrame: CGRect,
        visibleFrame: CGRect,
        maxWidth: CGFloat = AppConstants.desktopBackdropMaxWidthPx
    ) -> DesktopCaptureGeometry {
        let minDim = AppConstants.desktopBackdropMinDimensionPx
        guard screenFrame.origin.x.isFinite, screenFrame.origin.y.isFinite,
              screenFrame.size.width.isFinite, screenFrame.size.height.isFinite,
              maxWidth.isFinite,
              screenFrame.size.width >= minDim, screenFrame.size.height >= minDim,
              maxWidth >= minDim else {
            return .fallback
        }
        let scale = min(1.0, maxWidth / screenFrame.size.width)
        let outputW = max(minDim, (screenFrame.size.width * scale).rounded())
        let outputH = max(minDim, (screenFrame.size.height * scale).rounded())
        let effectiveVisible = clampedVisibleFrame(visibleFrame, within: screenFrame, minDim: minDim)
        let leftInset = effectiveVisible.minX - screenFrame.minX
        let topInset = screenFrame.maxY - effectiveVisible.maxY
        let canvasX = max(0, min(outputW - minDim, (leftInset * scale).rounded()))
        let canvasY = max(0, min(outputH - minDim, (topInset * scale).rounded()))
        let canvasW = max(minDim, min(outputW - canvasX, (effectiveVisible.size.width * scale).rounded()))
        let canvasH = max(minDim, min(outputH - canvasY, (effectiveVisible.size.height * scale).rounded()))
        return DesktopCaptureGeometry(
            outputDesktopSize: CGSize(width: outputW, height: outputH),
            canvasRectInDesktop: CGRect(x: canvasX, y: canvasY, width: canvasW, height: canvasH)
        )
    }

    /// 将输入可见工作区矩形安全交集夹紧至屏幕总边界内，无效时退回完整屏幕矩形。
    private static func clampedVisibleFrame(
        _ visibleFrame: CGRect,
        within screenFrame: CGRect,
        minDim: CGFloat
    ) -> CGRect {
        guard visibleFrame.origin.x.isFinite, visibleFrame.origin.y.isFinite,
              visibleFrame.size.width.isFinite, visibleFrame.size.height.isFinite,
              visibleFrame.size.width >= minDim, visibleFrame.size.height >= minDim else {
            return screenFrame
        }
        let intersected = visibleFrame.intersection(screenFrame)
        guard !intersected.isNull,
              intersected.size.width >= minDim,
              intersected.size.height >= minDim else {
            return screenFrame
        }
        return intersected
    }
}

/// 封装已捕获的整屏真实桌面背景位图、几何映射与可选画布区域壁纸 JPEG 载荷。
public struct DesktopBackdropSnapshot: @unchecked Sendable {
    public let source: DesktopBackdropSource
    public let geometry: DesktopCaptureGeometry
    public let fullDesktopImage: CGImage
    public let canvasWallpaperJPEGData: Data?

    /// 使用背景来源、几何映射、整屏桌面图像与可选画布壁纸 JPEG 数据初始化快照。
    public init(
        source: DesktopBackdropSource,
        geometry: DesktopCaptureGeometry,
        fullDesktopImage: CGImage,
        canvasWallpaperJPEGData: Data?
    ) {
        self.source = source
        self.geometry = geometry
        self.fullDesktopImage = fullDesktopImage
        self.canvasWallpaperJPEGData = canvasWallpaperJPEGData
    }
}

/// 描述 ScreenCaptureKit 窗口列表过滤所需的轻量窗口标识、层级、所属进程包标识与屏幕边界。
public struct DesktopWindowDescriptor: Sendable, Equatable {
    public let windowID: CGWindowID
    public let windowLayer: Int
    public let bundleIdentifier: String?
    public let frame: CGRect

    /// 使用窗口编号、窗口层级、可选进程 Bundle ID 与可选窗口边界初始化窗口描述符。
    public init(
        windowID: CGWindowID,
        windowLayer: Int,
        bundleIdentifier: String?,
        frame: CGRect = .zero
    ) {
        self.windowID = windowID
        self.windowLayer = windowLayer
        self.bundleIdentifier = bundleIdentifier
        self.frame = frame
    }
}

/// 决定桌面实景或背景捕获时应保留哪些系统桌面、壁纸、菜单栏与程序坞窗口的纯规则过滤器。
public enum DesktopWindowExclusionFilter {
    /// 判断指定窗口是否应保留在桌面合成画面中，其余前台应用窗、第三方状态栏浮窗与弹出面板一律排除。
    public static func shouldKeepWindow(
        _ window: DesktopWindowDescriptor,
        includeOwnDesktopWindowID: CGWindowID?
    ) -> Bool {
        if let ownID = includeOwnDesktopWindowID, window.windowID == ownID {
            return true
        }
        let desktopIconLevel = Int(CGWindowLevelForKey(.desktopIconWindow))
        if window.windowLayer <= desktopIconLevel {
            return isAllowedDesktopLayerWindow(bundleIdentifier: window.bundleIdentifier)
        }
        guard let bundleId = window.bundleIdentifier else {
            return false
        }
        if bundleId == AppConstants.desktopCaptureDockBundleId {
            return window.windowLayer == Int(CGWindowLevelForKey(.dockWindow))
        }
        return isAllowedMenuBarOrStatusWindow(window, bundleId: bundleId)
    }

    /// 校验桌面壁纸与图标层级窗口是否属于系统合成器、访达、程序坞或 Apple 官方壁纸扩展。
    private static func isAllowedDesktopLayerWindow(bundleIdentifier: String?) -> Bool {
        guard let bundleId = bundleIdentifier else {
            return true
        }
        if AppConstants.desktopCaptureDesktopLayerBundleIds.contains(bundleId) {
            return true
        }
        return bundleId.hasPrefix(AppConstants.appleBundleIdPrefix)
            && bundleId.localizedCaseInsensitiveContains(AppConstants.desktopCaptureWallpaperBundleToken)
    }

    /// 校验菜单栏与状态栏层级窗口是否属于 Apple 系统 UI 白名单且未展开为大尺寸弹出面板。
    private static func isAllowedMenuBarOrStatusWindow(
        _ window: DesktopWindowDescriptor,
        bundleId: String
    ) -> Bool {
        guard AppConstants.desktopCaptureMenuBarBundleIds.contains(bundleId) else {
            return false
        }
        let mainMenuLevel = Int(CGWindowLevelForKey(.mainMenuWindow))
        let statusLevel = Int(CGWindowLevelForKey(.statusWindow))
        guard window.windowLayer == mainMenuLevel || window.windowLayer == statusLevel else {
            return false
        }
        if AppConstants.desktopCaptureStatusPopoverGuardedBundleIds.contains(bundleId) {
            return isWithinMenuBarHeight(window.frame)
        }
        return true
    }

    /// 校验受守卫系统 UI 窗口高度是否处于菜单栏条范围内，排除非正高度与展开的控制中心或专注模式弹窗。
    private static func isWithinMenuBarHeight(_ frame: CGRect) -> Bool {
        frame.size.height.isFinite
            && frame.size.height > 0
            && frame.size.height <= AppConstants.desktopCaptureMaxMenuBarWindowHeight
    }
}

/// 封装在线桌面画布窗口当前显示器几何、可见状态、浮层标记与快照签名以判定直截资格。
public struct LiveDesktopCaptureContext: Sendable, Equatable {
    public let windowNumber: Int
    public let displayID: CGDirectDisplayID
    public let screenFrame: CGRect
    public let visibleFrame: CGRect
    public let isCanvasVisible: Bool
    public let windowMode: WindowMode
    public let hasActiveOverlay: Bool
    public let snapshotSignature: String

    /// 使用窗口编号、显示器标识、屏幕几何、可见态、模式、浮层态与快照签名初始化实景上下文。
    public init(
        windowNumber: Int,
        displayID: CGDirectDisplayID,
        screenFrame: CGRect,
        visibleFrame: CGRect,
        isCanvasVisible: Bool,
        windowMode: WindowMode,
        hasActiveOverlay: Bool,
        snapshotSignature: String
    ) {
        self.windowNumber = windowNumber
        self.displayID = displayID
        self.screenFrame = screenFrame
        self.visibleFrame = visibleFrame
        self.isCanvasVisible = isCanvasVisible
        self.windowMode = windowMode
        self.hasActiveOverlay = hasActiveOverlay
        self.snapshotSignature = snapshotSignature
    }

    /// 计算桌面状态快照中活跃组件布局内容与外观主题的确定性指纹签名以校验实景一致性。
    public static func snapshotSignature(for snapshot: StateSnapshot) -> String {
        let grid = snapshot.grid
        let theme = snapshot.theme
        let lumRounded = Int((theme.wallpaperLuminance * AppConstants.luminanceRoundingFactor).rounded())
        var parts: [String] = [
            "g:\(grid.columns)x\(grid.rows)x\(grid.cellGapPx)x\(grid.safePaddingPx)",
            "t:\(theme.appearance.rawValue)|\(theme.accentColor)|\(theme.wallpaperTone.rawValue)"
                + "|\(lumRounded)|\(theme.reducedTransparency)",
        ]
        parts.reserveCapacity(snapshot.widgets.count + 2)
        for widget in snapshot.widgets {
            let rect = widget.grid
            parts.append(
                "w:\(widget.id)|\(rect.x),\(rect.y),\(rect.w),\(rect.h)|\(widget.title)"
                    + "|\(widget.version)|\(widget.updatedAt)|\(widget.renderMode.rawValue)"
            )
        }
        return parts.joined(separator: ";")
    }
}

/// 抽象真实桌面实景捕获与纯净桌面背景回退采集的外部系统 I/O 窄协议。
public protocol DesktopBackdropCapturing: Sendable {
    /// 捕获不含任何应用窗口与画布窗口的纯净真实桌面背景供离屏合成与壁纸折射使用。
    @MainActor
    func captureCleanDesktopBackdrop(
        theme: ThemeState,
        context: LiveDesktopCaptureContext?
    ) async -> DesktopBackdropSnapshot?

    /// 在具备屏幕录制权限且处于干净桌面态时直接捕获 WindowServer 合成的完整实景桌面。
    @MainActor
    func captureLiveDesktopComposite(
        context: LiveDesktopCaptureContext
    ) async -> DesktopBackdropSnapshot?

    /// 在壁纸或系统外观变化时立刻清空纯净桌面背景内存缓存。
    @MainActor
    func invalidateCache()
}

/// 封装不可变 CoreGraphics 位图以在严格并发域之间安全传递。
struct SendableCGImageBox: @unchecked Sendable {
    let image: CGImage
}
