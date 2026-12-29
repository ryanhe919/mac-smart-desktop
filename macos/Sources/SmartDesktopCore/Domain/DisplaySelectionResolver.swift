// 提供无头多显示器目标选择、鼠标跟随判定与镜像投屏检测的纯函数解析器。
import Foundation

/// 描述单个已连接物理显示器的标识、名称、全局坐标边界与主副镜像状态。
public struct ScreenDescriptor: Sendable, Equatable {
    public let displayId: UInt32
    public let name: String
    public let frame: ScreenRect
    public let visibleFrame: ScreenRect
    public let isPrimary: Bool
    public let isMirrored: Bool

    /// 使用显示器标识、名称、整屏与可用工作区矩形及主屏和镜像标志初始化描述符。
    public init(
        displayId: UInt32,
        name: String,
        frame: ScreenRect,
        visibleFrame: ScreenRect,
        isPrimary: Bool = false,
        isMirrored: Bool = false
    ) {
        self.displayId = displayId
        self.name = name
        self.frame = frame
        self.visibleFrame = visibleFrame
        self.isPrimary = isPrimary
        self.isMirrored = isMirrored
    }
}

/// 无副作用的多显示器屏幕路由与镜像投屏状态纯逻辑解析器。
public enum DisplaySelectionResolver {
    /// 按用户首选显示器标识、主显示器与首个可用显示器的顺序解析桌面画布目标屏幕。
    public static func resolveDesktopScreen(
        screens: [ScreenDescriptor],
        preferredDisplayId: UInt32?
    ) -> ScreenDescriptor? {
        if let preferredDisplayId,
           let matched = screens.first(where: { $0.displayId == preferredDisplayId }) {
            return matched
        }
        if let primary = screens.first(where: \.isPrimary) {
            return primary
        }
        return screens.first
    }

    /// 根据跟随鼠标开关与光标屏幕坐标解析 HUD 目标屏幕，关闭或未命中时回退桌面目标屏幕。
    public static func resolveHUDScreen(
        screens: [ScreenDescriptor],
        mousePoint: ScreenPoint,
        preferredDisplayId: UInt32?,
        hudFollowsMouseScreen: Bool
    ) -> ScreenDescriptor? {
        if hudFollowsMouseScreen {
            if let exact = screens.first(where: { containsHalfOpen(mousePoint, in: $0.frame) }) {
                return exact
            }
            if let edge = screens.first(where: { containsClosed(mousePoint, in: $0.frame) }) {
                return edge
            }
        }
        return resolveDesktopScreen(screens: screens, preferredDisplayId: preferredDisplayId)
    }

    /// 判断当前已连接显示器列表中是否存在处于系统镜像投屏集合的显示器。
    public static func hasMirroredDisplay(screens: [ScreenDescriptor]) -> Bool {
        screens.contains(where: \.isMirrored)
    }

    /// 判断屏幕坐标点是否落在非空矩形的左下闭、右上开区间内以消除相邻接缝歧义。
    private static func containsHalfOpen(_ point: ScreenPoint, in rect: ScreenRect) -> Bool {
        guard rect.width > 0, rect.height > 0 else {
            return false
        }
        return point.x >= rect.minX
            && point.x < rect.maxX
            && point.y >= rect.minY
            && point.y < rect.maxY
    }

    /// 判断屏幕坐标点是否落在非空矩形的闭区间内以兼容最外缘像素。
    private static func containsClosed(_ point: ScreenPoint, in rect: ScreenRect) -> Bool {
        guard rect.width > 0, rect.height > 0 else {
            return false
        }
        return point.x >= rect.minX
            && point.x <= rect.maxX
            && point.y >= rect.minY
            && point.y <= rect.maxY
    }
}
