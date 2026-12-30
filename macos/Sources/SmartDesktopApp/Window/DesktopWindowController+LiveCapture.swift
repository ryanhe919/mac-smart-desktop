// 扩展桌面窗口控制器提供实景桌面捕获上下文查询与精确浮层热区活跃态判定能力。
import AppKit
import CoreGraphics
import SmartDesktopCore

/// 为 DesktopWindowController 扩展实景桌面直截所需的浮层避让与多屏几何上下文读取能力。
public extension DesktopWindowController {
    /// 返回当前桌面画布是否存在拖拽、输入条聚焦或明确登记的浮层热区。
    var hasActiveOverlay: Bool {
        if isDraggingWidget || isDesktopPromptFocused {
            return true
        }
        return hitRegions.contains { region in
            guard let id = region.id else {
                return false
            }
            return AppConstants.liveCaptureOverlayHitRegionIds.contains(id)
        }
    }

    /// 读取当前画布窗口所在显示器的几何信息、可见态与快照指纹以供实景桌面捕获判定。
    func currentLiveCaptureContext(snapshot: StateSnapshot) -> LiveDesktopCaptureContext? {
        guard let screenInfo = resolveLiveCaptureScreenGeometry() else {
            return nil
        }
        return LiveDesktopCaptureContext(
            windowNumber: window.windowNumber,
            displayID: screenInfo.displayID,
            screenFrame: screenInfo.screenFrame,
            visibleFrame: screenInfo.visibleFrame,
            isCanvasVisible: isCanvasVisible && window.isVisible,
            windowMode: windowMode,
            hasActiveOverlay: hasActiveOverlay,
            snapshotSignature: LiveDesktopCaptureContext.snapshotSignature(for: snapshot)
        )
    }

    /// 优先读取宿主窗口实际所在物理屏几何，窗口尚未入屏时回退当前模式对应的多屏解析结果。
    private func resolveLiveCaptureScreenGeometry() -> (
        displayID: CGDirectDisplayID,
        screenFrame: CGRect,
        visibleFrame: CGRect
    )? {
        if let screen = window.screen,
           let displayID = SystemDesktopBackdropCapturer.displayID(for: screen) {
            return (displayID, screen.frame, screen.visibleFrame)
        }
        guard let descriptor = resolveScreenForCurrentMode(from: screensProvider()),
              descriptor.displayId != 0 else {
            return nil
        }
        let screenFrame = CGRect(
            x: descriptor.frame.minX,
            y: descriptor.frame.minY,
            width: descriptor.frame.width,
            height: descriptor.frame.height
        )
        let visibleFrame = CGRect(
            x: descriptor.visibleFrame.minX,
            y: descriptor.visibleFrame.minY,
            width: descriptor.visibleFrame.width,
            height: descriptor.visibleFrame.height
        )
        return (CGDirectDisplayID(descriptor.displayId), screenFrame, visibleFrame)
    }
}
