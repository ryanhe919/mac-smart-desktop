// 扩展 AppUITestConstants 定义原生液态玻璃同频动效、浮层生命周期与 HUD 浮现测试常量。
import CoreGraphics
import Foundation

/// 扩展原生外壳测试常量以收口玻璃底座帧过渡、五类生命周期参数与 HUD 动画断言常量。
extension AppUITestConstants {
    static let motionCurveTolerance: Float = 0.0001 // Core Animation 三次贝塞尔控制点浮点允许误差
    static let motionDurationTolerance: TimeInterval = 0.0001 // Core Animation 时长浮点允许误差
    static let motionReflowDuration: TimeInterval = 0.38 // 布局重排位移动画规格预期时长秒数
    static let motionResizeDuration: TimeInterval = 0.36 // 小组件尺寸缩放动画规格预期时长秒数
    static let motionSettleDuration: TimeInterval = 0.26 // 拖拽或缩放松手落位动画规格预期时长秒数
    static let motionHoverDuration: TimeInterval = 0.20 // 桌面小组件悬浮缩放动画规格预期时长秒数
    static let motionWidgetMountDuration: TimeInterval = 0.26 // 新组件入场挂载动画规格预期时长秒数
    static let motionWidgetExitDuration: TimeInterval = 0.20 // 组件归档退场动画规格预期时长秒数
    static let motionMenuEnterDuration: TimeInterval = 0.13 // 右键菜单入场动画规格预期时长秒数
    static let motionMenuExitDuration: TimeInterval = 0.09 // 右键菜单退场动画规格预期时长秒数
    static let motionDrawerEnterDuration: TimeInterval = 0.18 // 历史收纳抽屉入场动画规格预期时长秒数
    static let motionDrawerExitDuration: TimeInterval = 0.14 // 历史收纳抽屉退场动画规格预期时长秒数
    static let motionAssistantEnterDuration: TimeInterval = 0.18 // 悬浮对话面板入场动画规格预期时长秒数
    static let motionAssistantExitDuration: TimeInterval = 0.13 // 悬浮对话面板退场动画规格预期时长秒数
    static let motionPillEnterDuration: TimeInterval = 0.15 // 悬浮胶囊入场动画规格预期时长秒数
    static let motionPillExitDuration: TimeInterval = 0.13 // 悬浮胶囊退场动画规格预期时长秒数
    static let motionHUDEnterDuration: TimeInterval = 0.15 // 原生 HUD 浮现过渡动画规格预期时长秒数
    static let motionWidgetInitialScale: CGFloat = 0.94 // 小组件入场与退场规格预期缩放比例
    static let motionWidgetMountOffsetY: CGFloat = -6.0 // 小组件入场 AppKit 规格预期纵向偏移
    static let motionWidgetExitOffsetY: CGFloat = -8.0 // 小组件退场 AppKit 规格预期纵向偏移
    static let motionMenuEnterScale: CGFloat = 0.96 // 右键菜单入场规格预期缩放比例
    static let motionMenuExitScale: CGFloat = 0.97 // 右键菜单退场规格预期缩放比例
    static let motionDrawerEnterOffsetX: CGFloat = 16.0 // 历史抽屉入场规格预期横向偏移
    static let motionDrawerExitOffsetX: CGFloat = 14.0 // 历史抽屉退场规格预期横向偏移
    static let motionDrawerScale: CGFloat = 0.985 // 历史抽屉进退场规格预期缩放比例
    static let motionAssistantEnterOffsetY: CGFloat = -8.0 // 对话面板入场规格预期纵向偏移
    static let motionAssistantExitOffsetY: CGFloat = -6.0 // 对话面板退场规格预期纵向偏移
    static let motionAssistantEnterScale: CGFloat = 0.98 // 对话面板入场规格预期缩放比例
    static let motionAssistantExitScale: CGFloat = 0.985 // 对话面板退场规格预期缩放比例
    static let motionPillOffsetY: CGFloat = -6.0 // 底部常规悬浮胶囊进退场规格预期纵向偏移
    static let motionTopEditEnterOffsetY: CGFloat = 8.0 // 顶部编辑胶囊入场 AppKit 规格预期纵向偏移
    static let motionTopEditExitOffsetY: CGFloat = 6.0 // 顶部编辑胶囊退场 AppKit 规格预期纵向偏移
    static let motionPillEnterScale: CGFloat = 0.97 // 悬浮胶囊入场规格预期缩放比例
    static let motionPillExitScale: CGFloat = 0.98 // 悬浮胶囊退场规格预期缩放比例
    static let motionHUDEnterInitialOpacity: Float = 0.92 // HUD 纯透明度浮现起始不透明度规格值
    static let motionOpacityVisible: Float = 1.0 // HUD 纯透明度浮现目标完全可见不透明度值
    static let motionControlPointIndexOne: Int = 1 // 贝塞尔控制点一在 CAMediaTimingFunction 中的索引
    static let motionControlPointIndexTwo: Int = 2 // 贝塞尔控制点二在 CAMediaTimingFunction 中的索引
    static let motionBaseRect = NSRect(x: 40, y: 60, width: 200, height: 120) // 帧过渡判定基准矩形
    static let motionSubpixelRect = NSRect(x: 40.5, y: 60.4, width: 200.5, height: 120.2) // 亚像素抖动矩形
    static let motionMovedRect = NSRect(x: 160, y: 120, width: 200, height: 120) // 纯位移重排目标矩形
    static let motionResizedRect = NSRect(x: 40, y: 60, width: 320, height: 180) // 尺寸形变目标矩形
    static let motionPrimaryWidgetKey: String = "w-motion-primary" // 主清玻璃小组件测试热区键
    static let motionSecondaryWidgetKey: String = "w-motion-secondary" // 次清玻璃小组件测试热区键
    static let motionTertiaryWidgetKey: String = "w-motion-tertiary" // 第三清玻璃小组件测试热区键
    static let motionContextMenuKey: String = "sd-context-menu" // 右键菜单热区稳定键
    static let motionHistoryDrawerKey: String = "sd-history-drawer" // 历史抽屉热区稳定键
    static let motionAssistantThreadKey: String = "sd-assistant-thread" // 悬浮对话面板热区稳定键
    static let motionFloatingPillKey: String = "sd-prompt-bar" // 底部常规悬浮胶囊热区稳定键
    static let motionTopEditPillKeys: [String] = [
        "sd-edit-done",
        "sd-edit-beautify",
        "sd-edit-drawer",
    ] // 顶部编辑模式三枚控制胶囊热区稳定键列表
    static let motionWidgetMovedX: Double = 300.0 // 小组件位移测试目标 X 坐标
    static let motionWidgetMovedY: Double = 180.0 // 小组件位移测试目标 Y 坐标
    static let motionWidgetResizedW: Double = 340.0 // 小组件缩放测试目标宽度
    static let motionWidgetResizedH: Double = 210.0 // 小组件缩放测试目标高度
    static let motionWidgetSettleX: Double = 420.0 // 拖拽松手落位测试目标 X 坐标
    static let motionWidgetSettleY: Double = 240.0 // 拖拽松手落位测试目标 Y 坐标
    static let motionSecondaryX: Double = 560.0 // 次组件新增挂载测试 X 坐标
    static let motionSecondaryY: Double = 100.0 // 次组件新增挂载测试 Y 坐标
    static let motionTertiaryX: Double = 780.0 // 第三组件新增挂载测试 X 坐标
    static let motionTertiaryY: Double = 140.0 // 第三组件新增挂载测试 Y 坐标
    static let motionOverlayX: Double = 220.0 // 浮层进退场测试统一 X 坐标
    static let motionOverlayY: Double = 160.0 // 浮层进退场测试统一 Y 坐标
    static let motionOverlayW: Double = 280.0 // 浮层进退场测试统一宽度
    static let motionOverlayH: Double = 180.0 // 浮层进退场测试统一高度
    static let motionOverlayShiftedX: Double = 360.0 // 浮层入场中途显著位移目标 X 坐标
    static let motionOverlayShiftedY: Double = 220.0 // 浮层入场中途显著位移目标 Y 坐标
    static let motionOverlayShiftedW: Double = 340.0 // 浮层入场中途显著形变目标宽度
    static let motionOverlayShiftedH: Double = 210.0 // 浮层入场中途显著形变目标高度
    static let motionExpectedShiftedOverlayY: CGFloat = 470.0 // 高度 900 容器中位移形变后预期 AppKit Y
    static let motionResizedContainerWidth: CGFloat = 1600.0 // 容器尺寸变化测试目标宽度
    static let motionResizedContainerHeight: CGFloat = 1000.0 // 容器尺寸变化测试目标高度
    static let motionExpectedResizedWidgetY: CGFloat = 820.0 // 高度 1000 容器中 y=60 height=120 预期 Y
    static let motionSameResWidth: Double = 2560.0 // 同分辨率双屏跨屏清理测试单屏宽度
    static let motionSameResHeight: Double = 1440.0 // 同分辨率双屏跨屏清理测试单屏高度
    static let motionSameResSecondaryOriginX: Double = 2560.0 // 同分辨率副屏水平起始坐标
    static let motionReflowCurve: (Float, Float, Float, Float) = (0.22, 1.0, 0.36, 1.0) // 重排曲线控制点
    static let motionSpringCurve: (Float, Float, Float, Float) = (0.22, 1.06, 0.36, 1.0) // 缩放落位曲线控制点
    static let motionHoverEnterCurve: (Float, Float, Float, Float) = (0.22, 1.12, 0.36, 1.0) // 悬浮进曲线
    static let motionHoverExitCurve: (Float, Float, Float, Float) = (0.22, 1.0, 0.36, 1.0) // 悬浮出曲线
    static let motionWidgetMountCurve: (Float, Float, Float, Float) = (0.20, 1.06, 0.32, 1.0) // 组件入场曲线
    static let motionWidgetExitCurve: (Float, Float, Float, Float) = (0.40, 0.0, 1.0, 1.0) // 组件与抽屉退场曲线
    static let motionMenuEnterCurve: (Float, Float, Float, Float) = (0.20, 1.04, 0.32, 1.0) // 菜单入场曲线
    static let motionMenuExitCurve: (Float, Float, Float, Float) = (0.42, 0.0, 1.0, 1.0) // 菜单退场曲线
    static let motionOverlaySpringCurve: (Float, Float, Float, Float) = (0.22, 1.08, 0.36, 1.0) // 浮层入场曲线
    static let motionOverlayFastExitCurve: (Float, Float, Float, Float) = (0.40, 0.0, 0.20, 1.0) // 浮层快退曲线
}
