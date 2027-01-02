// 扩展 AppConstants 定义原生液态玻璃底座与 HUD 窗口全场景同频动效时长、曲线与变换常量。
import CoreGraphics
import Foundation

/// 为原生外壳常量集合补充小组件、浮层玻璃底座与 HUD 浮现的动效同步参数。
public extension AppConstants {
    static let layoutReflowAnimationDuration: TimeInterval = 0.38 // AI 布局重排位移动画时长秒数
    static let layoutResizeAnimationDuration: TimeInterval = 0.36 // 小组件尺寸缩放形变动画时长秒数
    static let layoutSettleAnimationDuration: TimeInterval = 0.26 // 拖拽或缩放松手吸附落位动画时长秒数
    static let widgetMountAnimationDuration: TimeInterval = 0.26 // 新组件挂载入场动画时长秒数
    static let widgetExitAnimationDuration: TimeInterval = 0.20 // 组件归档退场动画时长秒数
    static let contextMenuHitRegionId: String = "sd-context-menu" // 右键上下文菜单上报的稳定热区标识
    static let historyDrawerHitRegionId: String = "sd-history-drawer" // 历史收纳抽屉上报的稳定热区标识
    static let assistantThreadHitRegionId: String = "sd-assistant-thread" // 悬浮对话助手面板上报的稳定热区标识
    static let editBeautifyHitRegionId: String = "sd-edit-beautify" // 编辑模式 AI 美化布局顶部胶囊热区标识
    static let editDoneHitRegionId: String = "sd-edit-done" // 编辑模式完成顶部胶囊热区标识
    static let editDrawerHitRegionId: String = "sd-edit-drawer" // 编辑模式历史抽屉顶部胶囊热区标识
    static let editScrimHitRegionId: String = "sd-edit-scrim" // 编辑模式透明空白退出层热区标识
    static let editBarHitRegionId: String = "sd-edit-bar" // 编辑模式顶部控制条热区标识
    static let hudBarHitRegionId: String = "sd-hud-bar" // HUD 底部控制栏热区标识
    static let promptStatusHitRegionId: String = "sd-prompt-status" // 规划进度与审校状态胶囊热区标识
    static let promptErrorHitRegionId: String = "sd-prompt-error" // 错误反馈与重试胶囊热区标识
    static let assistantExpandHitRegionId: String = "sd-assistant-expand" // 对话收起态快捷重展胶囊热区标识
    static let styleStudioHitRegionId: String = "sd-style-studio" // 样式工坊侧边浮层稳定热区标识
    static let pluginInspectorHitRegionId: String = "sd-plugin-inspector" // 插件参数检查器侧边浮层稳定热区标识
    static let pluginReviewHitRegionId: String = "sd-plugin-review" // 插件安全审查侧边浮层稳定热区标识
    static let styleUndoToastHitRegionId: String = "sd-style-undo-toast" // 全桌换装撤销轻提示热区标识
    static let mockPreviewBarHitRegionId: String = "sd-mock-preview-bar" // 预览控制条热区标识
    static let editHitRegionPrefix: String = "sd-edit-" // 编辑模式衍生胶囊热区标识前缀
    static let promptHitRegionPrefix: String = "sd-prompt-" // 底部提示与建议胶囊热区标识前缀
    static let suggestionHitRegionPrefix: String = "sd-suggestion-" // 创意建议芯片热区标识前缀
    static let emptyDesktopHitRegionPrefix: String = "sd-empty-" // 空桌面引导恢复胶囊热区标识前缀
    static let desktopOverlayPillPrefix: String = "sd-desktop-" // 桌面态顶部状态胶囊热区标识前缀
    static let desktopFocusableOverlayHitRegionIds: Set<String> = [
        promptBarHitRegionId,
        editScrimHitRegionId,
        styleStudioHitRegionId,
        pluginInspectorHitRegionId,
        pluginReviewHitRegionId,
        historyDrawerHitRegionId,
        contextMenuHitRegionId,
        assistantThreadHitRegionId,
    ] // 桌面态需要画布自动获取与释放键盘焦点的交互浮层热区标识集合
    static let sidePopoverHitRegionIds: Set<String> = [
        styleStudioHitRegionId,
        pluginInspectorHitRegionId,
        pluginReviewHitRegionId,
    ] // 归属侧边检查器与审查浮层语义层级的稳定热区标识集合
    static let dockAndPillHitRegionIds: Set<String> = [
        promptBarHitRegionId,
        assistantThreadHitRegionId,
        assistantExpandHitRegionId,
        promptStatusHitRegionId,
        promptErrorHitRegionId,
        editBeautifyHitRegionId,
        editDoneHitRegionId,
        editDrawerHitRegionId,
        editBarHitRegionId,
        hudBarHitRegionId,
        styleUndoToastHitRegionId,
        mockPreviewBarHitRegionId,
    ] // 归属底部 Dock 与顶部状态编辑胶囊语义层级的稳定热区标识集合
    static let positionAwarePillHitRegionIds: Set<String> = [
        promptStatusHitRegionId,
        promptErrorHitRegionId,
    ] // 按视口上下半区自动判定进退场位移方向的状态与错误胶囊标识集合
    static let instantExitHitRegionIds: Set<String> = [
        promptStatusHitRegionId,
        promptErrorHitRegionId,
        assistantExpandHitRegionId,
        mockPreviewBarHitRegionId,
    ] // 前端零毫秒瞬时卸载时需即时移除原生玻璃避免空玻璃鬼影的热区标识集合
    static let glassZLayerExitingClear: Int = 10 // 退场中清玻璃小组件底座语义分层权重
    static let glassZLayerActiveClear: Int = 20 // 活跃桌面清玻璃小组件底座语义分层权重
    static let glassZLayerDockAndPill: Int = 30 // 底部 Dock 与顶部状态或编辑胶囊语义分层权重
    static let glassZLayerDraggingWidget: Int = 35 // 拖拽提升态小组件底座语义分层权重
    static let glassZLayerHistoryDrawer: Int = 42 // 历史收纳抽屉底座语义分层权重
    static let glassZLayerSidePopover: Int = 48 // 样式工坊与插件侧边浮层底座语义分层权重
    static let glassZLayerContextMenu: Int = 55 // 右键上下文菜单绝对顶层语义分层权重
    static let sidePopoverEnterDuration: TimeInterval = 0.16 // 侧边样式工坊与插件浮层入场动画时长秒数
    static let sidePopoverExitDuration: TimeInterval = 0.12 // 侧边样式工坊与插件浮层退场动画时长秒数
    static let sidePopoverEnterScale: CGFloat = 0.95 // 侧边浮层入场起始原位缩放比例
    static let sidePopoverExitScale: CGFloat = 0.96 // 侧边浮层退场目标原位缩放比例
    static let mousePassthroughDeferNanos: UInt64 = 16_000_000 // 本地鼠标离界延后切回穿透以送达 mouseleave 的缓冲纳秒
    static let contextMenuEnterDuration: TimeInterval = 0.13 // 右键菜单玻璃底座入场动画时长秒数
    static let contextMenuExitDuration: TimeInterval = 0.09 // 右键菜单玻璃底座退场动画时长秒数
    static let contextMenuEnterScale: CGFloat = 0.96 // 右键菜单入场起始中心缩放比例
    static let contextMenuExitScale: CGFloat = 0.97 // 右键菜单退场目标中心缩放比例
    static let historyDrawerEnterDuration: TimeInterval = 0.18 // 历史收纳抽屉玻璃底座入场动画时长秒数
    static let historyDrawerExitDuration: TimeInterval = 0.14 // 历史收纳抽屉玻璃底座退场动画时长秒数
    static let historyDrawerEnterOffsetX: CGFloat = 16.0 // 历史收纳抽屉入场起始向右偏移像素
    static let historyDrawerExitOffsetX: CGFloat = 14.0 // 历史收纳抽屉退场目标向右偏移像素
    static let historyDrawerScale: CGFloat = 0.985 // 历史收纳抽屉进退场中心缩放比例
    static let assistantThreadEnterDuration: TimeInterval = 0.18 // 悬浮对话面板玻璃底座入场动画时长秒数
    static let assistantThreadExitDuration: TimeInterval = 0.13 // 悬浮对话面板玻璃底座退场动画时长秒数
    static let assistantThreadEnterOffsetY: CGFloat = -8.0 // 悬浮对话面板入场 AppKit 起始纵向偏移像素
    static let assistantThreadExitOffsetY: CGFloat = -6.0 // 悬浮对话面板退场 AppKit 目标纵向偏移像素
    static let assistantThreadEnterScale: CGFloat = 0.98 // 悬浮对话面板入场起始中心缩放比例
    static let assistantThreadExitScale: CGFloat = 0.985 // 悬浮对话面板退场目标中心缩放比例
    static let floatingPillEnterDuration: TimeInterval = 0.15 // 常规悬浮胶囊玻璃底座入场动画时长秒数
    static let floatingPillExitDuration: TimeInterval = 0.13 // 常规悬浮胶囊玻璃底座退场动画时长秒数
    static let floatingPillOffsetY: CGFloat = -6.0 // 底部常规悬浮胶囊进退场 AppKit 纵向偏移像素
    static let topEditPillEnterOffsetY: CGFloat = 8.0 // 顶部编辑胶囊入场 AppKit 起始纵向偏移像素
    static let topEditPillExitOffsetY: CGFloat = 6.0 // 顶部编辑胶囊退场 AppKit 目标纵向偏移像素
    static let floatingPillEnterScale: CGFloat = 0.97 // 常规悬浮胶囊入场起始中心缩放比例
    static let floatingPillExitScale: CGFloat = 0.98 // 常规悬浮胶囊退场目标中心缩放比例
    static let hudEnterAnimationDuration: TimeInterval = 0.15 // 原生 HUD 窗口浮现过渡动画时长秒数
    static let hudEnterInitialOpacity: Float = 0.92 // 原生 HUD 窗口浮现过渡起始不透明度
    static let frameAnimationEpsilon: CGFloat = 1.0 // 忽略亚像素布局抖动的最小矩形变化阈值像素
    static let widgetMountInitialScale: CGFloat = 0.94 // 新组件入场动画起始中心缩放比例
    static let widgetMountOffsetY: CGFloat = -6.0 // 新组件入场动画 AppKit 起始纵向偏移像素
    static let widgetExitTargetScale: CGFloat = 0.94 // 组件归档退场动画目标中心缩放比例
    static let widgetExitOffsetY: CGFloat = -8.0 // 组件归档退场动画 AppKit 目标纵向偏移像素
    static let opacityHidden: Float = 0.0 // 图层完全透明不透明度数值
    static let opacityVisible: Float = 1.0 // 图层完全不透明不透明度数值
    static let centerAnchorRatio: CGFloat = 0.5 // 围绕视图中心计算缩放变换的锚点比例
    static let unitScaleZ: CGFloat = 1.0 // 三维缩放变换矩阵 Z 轴单位缩放系数
    static let layoutReflowCurveC1X: Float = 0.22 // 布局重排缓动曲线控制点一横坐标
    static let layoutReflowCurveC1Y: Float = 1.0 // 布局重排缓动曲线控制点一纵坐标
    static let layoutReflowCurveC2X: Float = 0.36 // 布局重排缓动曲线控制点二横坐标
    static let layoutReflowCurveC2Y: Float = 1.0 // 布局重排缓动曲线控制点二纵坐标
    static let layoutSpringCurveC1X: Float = 0.22 // 尺寸缩放与松手落位微过冲曲线控制点一横坐标
    static let layoutSpringCurveC1Y: Float = 1.06 // 尺寸缩放与松手落位微过冲曲线控制点一纵坐标
    static let layoutSpringCurveC2X: Float = 0.36 // 尺寸缩放与松手落位微过冲曲线控制点二横坐标
    static let layoutSpringCurveC2Y: Float = 1.0 // 尺寸缩放与松手落位微过冲曲线控制点二纵坐标
    static let widgetMountCurveC1X: Float = 0.20 // 新组件挂载入场缓动曲线控制点一横坐标
    static let widgetMountCurveC1Y: Float = 1.06 // 新组件挂载入场缓动曲线控制点一纵坐标
    static let widgetMountCurveC2X: Float = 0.32 // 新组件挂载入场缓动曲线控制点二横坐标
    static let widgetMountCurveC2Y: Float = 1.0 // 新组件挂载入场缓动曲线控制点二纵坐标
    static let widgetExitCurveC1X: Float = 0.40 // 组件归档与抽屉退场缓动曲线控制点一横坐标
    static let widgetExitCurveC1Y: Float = 0.0 // 组件归档与抽屉退场缓动曲线控制点一纵坐标
    static let widgetExitCurveC2X: Float = 1.0 // 组件归档与抽屉退场缓动曲线控制点二横坐标
    static let widgetExitCurveC2Y: Float = 1.0 // 组件归档与抽屉退场缓动曲线控制点二纵坐标
    static let contextMenuEnterCurveC1X: Float = 0.20 // 右键菜单入场缓动曲线控制点一横坐标
    static let contextMenuEnterCurveC1Y: Float = 1.04 // 右键菜单入场缓动曲线控制点一纵坐标
    static let contextMenuEnterCurveC2X: Float = 0.32 // 右键菜单入场缓动曲线控制点二横坐标
    static let contextMenuEnterCurveC2Y: Float = 1.0 // 右键菜单入场缓动曲线控制点二纵坐标
    static let contextMenuExitCurveC1X: Float = 0.42 // 右键菜单退场缓动曲线控制点一横坐标
    static let contextMenuExitCurveC1Y: Float = 0.0 // 右键菜单退场缓动曲线控制点一纵坐标
    static let contextMenuExitCurveC2X: Float = 1.0 // 右键菜单退场缓动曲线控制点二横坐标
    static let contextMenuExitCurveC2Y: Float = 1.0 // 右键菜单退场缓动曲线控制点二纵坐标
    static let overlaySpringCurveC1X: Float = 0.22 // 浮层入场微过冲缓动曲线控制点一横坐标
    static let overlaySpringCurveC1Y: Float = 1.08 // 浮层入场微过冲缓动曲线控制点一纵坐标
    static let overlaySpringCurveC2X: Float = 0.36 // 浮层入场微过冲缓动曲线控制点二横坐标
    static let overlaySpringCurveC2Y: Float = 1.0 // 浮层入场微过冲缓动曲线控制点二纵坐标
    static let overlayFastExitCurveC1X: Float = 0.40 // 对话面板与悬浮胶囊快收退场控制点一横坐标
    static let overlayFastExitCurveC1Y: Float = 0.0 // 对话面板与悬浮胶囊快收退场控制点一纵坐标
    static let overlayFastExitCurveC2X: Float = 0.20 // 对话面板与悬浮胶囊快收退场控制点二横坐标
    static let overlayFastExitCurveC2Y: Float = 1.0 // 对话面板与悬浮胶囊快收退场控制点二纵坐标
    static let frameTransitionAnimationKey: String = "sdFrameTransition" // 玻璃底座几何形变与位移过渡动画键名
    static let widgetLifecycleAnimationKey: String = "sdWidgetLifecycle" // 玻璃底座入场与退场生命周期动画键名
    static let hudEnterAnimationKey: String = "sdHUDEnter" // 原生 HUD 浮现过渡动画注册键名
    static let opacityAnimationKeyPath: String = "opacity" // Core Animation 图层透明度动画属性键路径
}
