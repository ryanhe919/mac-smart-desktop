// 提供用于桌面点击穿透判定的视口坐标换算与热区命中纯函数。
import Foundation

/// 表示以桌面画布视口左上角为原点的 CSS 像素坐标点。
public struct ViewportPoint: Sendable, Equatable {
    public let x: Double
    public let y: Double

    /// 使用水平与向下递增的垂直坐标初始化视口坐标点。
    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

/// 表示 AppKit 全局屏幕坐标系中的点位置。
public struct ScreenPoint: Sendable, Equatable {
    public let x: Double
    public let y: Double

    /// 使用屏幕横纵坐标初始化全局屏幕坐标点。
    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

/// 表示 AppKit 全局屏幕坐标系中的窗口矩形边界。
public struct ScreenRect: Sendable, Equatable {
    public let minX: Double
    public let minY: Double
    public let width: Double
    public let height: Double

    /// 使用左下角原点坐标与宽高初始化屏幕矩形。
    public init(minX: Double, minY: Double, width: Double, height: Double) {
        self.minX = minX
        self.minY = minY
        self.width = width
        self.height = height
    }

    /// 返回屏幕矩形右边界横坐标。
    public var maxX: Double {
        minX + width
    }

    /// 返回屏幕矩形顶部边界纵坐标。
    public var maxY: Double {
        minY + height
    }
}

/// 负责将屏幕鼠标位置换算为视口坐标并判定是否应捕获鼠标事件。
public struct HitRegionEvaluator: Sendable {
    /// 创建无状态的点击穿透热区判定器实例。
    public init() {}

    /// 将 AppKit 屏幕坐标点换算为相对窗口视口左上角的 CSS 坐标点。
    public func viewportPoint(from screenPoint: ScreenPoint, in windowFrame: ScreenRect) -> ViewportPoint {
        ViewportPoint(
            x: screenPoint.x - windowFrame.minX,
            y: windowFrame.maxY - screenPoint.y
        )
    }

    /// 判断视口坐标点是否落在单个非空交互热区矩形（悬浮态含 1.02 倍外扩与滞回边距）内部或边界上。
    public func contains(_ point: ViewportPoint, in region: HitRegion) -> Bool {
        guard region.width > 0, region.height > 0 else {
            return false
        }
        let expandX: Double
        let expandY: Double
        if region.isHovered == true {
            expandX = region.width * CoreConstants.hitRegionHoverHalfExpansionRatio
                + CoreConstants.hitRegionHoverHysteresisPt
            expandY = region.height * CoreConstants.hitRegionHoverHalfExpansionRatio
                + CoreConstants.hitRegionHoverHysteresisPt
        } else {
            expandX = 0
            expandY = 0
        }
        return point.x >= region.x - expandX
            && point.x <= region.x + region.width + expandX
            && point.y >= region.y - expandY
            && point.y <= region.y + region.height + expandY
    }

    /// 判断指定视口坐标点在当前热区集合与拖拽状态下是否应捕获鼠标。
    public func shouldCaptureMouse(
        at viewportPoint: ViewportPoint,
        regions: [HitRegion],
        isDragging: Bool
    ) -> Bool {
        if isDragging {
            return true
        }
        return regions.contains { contains(viewportPoint, in: $0) }
    }

    /// 根据屏幕鼠标位置与窗口边界综合判定当前桌面窗口是否应捕获鼠标。
    public func shouldCaptureMouse(
        atScreenPoint screenPoint: ScreenPoint,
        windowFrame: ScreenRect,
        regions: [HitRegion],
        isDragging: Bool
    ) -> Bool {
        if isDragging {
            return true
        }
        let point = viewportPoint(from: screenPoint, in: windowFrame)
        guard point.x >= 0, point.x <= windowFrame.width,
              point.y >= 0, point.y <= windowFrame.height else {
            return false
        }
        return shouldCaptureMouse(at: point, regions: regions, isDragging: false)
    }
}
