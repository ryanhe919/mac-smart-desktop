// 扩展 SettingsMetrics 收口设置窗口侧边栏滑动、内容过渡、行间距透明度与权限数字翻滚动效常量。
import CoreGraphics
import Foundation

/// 扩展 SettingsMetrics 定义侧边栏选中指示滑移、导航行排版透明度、详情页过渡与计数翻滚参数。
public extension SettingsMetrics {
    static let sidebarSelectionMatchId: String = "sd.settings.sidebar.selection" // 侧边栏选中背景几何匹配标识
    static let sidebarSpringResponse: Double = 0.28 // 侧边栏选中指示弹簧滑动响应时长秒数
    static let sidebarSpringDamping: Double = 0.86 // 侧边栏选中指示弹簧滑动阻尼系数
    static let tabTransitionOffsetY: CGFloat = 4.0 // 非减弱动效下详情页切换的轻量纵向位移点数
    static let tabTransitionDuration: Double = 0.16 // 非减弱动效下详情页切换的柔和过渡时长秒数
    static let numericCountSnappyDuration: Double = 0.28 // 权限就绪计数数字翻滚动画时长秒数
    static let sidebarRowIconSpacing: CGFloat = 9.0 // 侧边栏导航行图标与分页标题横向间距
    static let sidebarRowTrailingMinGap: CGFloat = 4.0 // 侧边栏导航行标题与微徽章之间最小弹性留白
    static let sidebarInactiveSelectedDarkOpacity: Double = 0.12 // 失焦窗口下暗色模式选中行背板透明度
    static let sidebarInactiveSelectedLightOpacity: Double = 0.10 // 失焦窗口下亮色模式选中行背板透明度
    static let sidebarHoverDarkOpacity: Double = 0.07 // 暗色模式侧边栏行指针悬停背板透明度
    static let sidebarHoverLightOpacity: Double = 0.05 // 亮色模式侧边栏行指针悬停背板透明度
    static let sidebarBadgeOnAccentOpacity: Double = 0.24 // 激活强调底色上未授权数字徽章背板透明度
    static let sidebarBadgeAccessibilityFormat: String = "%@，%d 项待授权" // 侧边栏权限项携带待授权计数的无障碍朗读模板
    static let backgroundLaunchPollIntervalMs: UInt64 = 50 // 轮询等待无界面系统服务就绪的间隔毫秒数
    static let backgroundLaunchMaxPollAttempts: Int = 12 // 轮询等待无界面系统服务就绪的最大尝试次数
}
