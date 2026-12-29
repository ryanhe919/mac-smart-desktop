// 扩展 AppConstants 收口单组件离屏裁剪捕获与对话助手 Bridge 路由所需常量。
import CoreGraphics
import Foundation

/// 扩展 AppConstants 定义单组件特写裁剪边距、异步边界查询脚本与助手路由提示文案。
extension AppConstants {
    public static let offscreenWidgetCropPaddingPx: CGFloat = 16 // 单组件特写截图四周附加的视觉留白像素
    public static let offscreenMinCropDimensionPx: CGFloat = 16 // 单组件裁剪矩形允许的最小合法宽高像素
    public static let offscreenArgWidgetId: String = "widgetId" // 单组件边界查询脚本的参数键名
    public static let offscreenWidgetRectScript: String = """
        const cards = Array.from(document.querySelectorAll('[data-widget-id]'));
        const el = cards.find((node) => node.getAttribute('data-widget-id') === widgetId);
        if (!el) { return null; }
        const r = el.getBoundingClientRect();
        return JSON.stringify({ x: r.left, y: r.top, width: r.width, height: r.height });
        """ // 安全查询目标数据标识小组件离屏边界矩形的异步脚本
    public static let bridgeAssistantUnavailableMessage: String =
        "对话式桌面助手服务尚未就绪，请在设置中配置模型通道。" // 未注入对话助手服务时的统一错误提示文案
}
