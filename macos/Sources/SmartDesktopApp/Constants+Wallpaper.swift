// 扩展 AppConstants 并定义智能壁纸落盘管理、离屏真实壁纸合成与设置页文案常量。
import CoreGraphics
import Foundation

/// 扩展 AppConstants 收口真实壁纸离屏缩略编码与受控壁纸文件命名常量。
public extension AppConstants {
    static let offscreenRealWallpaperMaxPixelSize: Int = 1280 // 离屏合成读取真实壁纸缩略图的最大边长像素
    static let offscreenRealWallpaperJPEGQuality: CGFloat = 0.78 // 离屏真实壁纸 JPEG 编码压缩质量系数
    static let wallpaperFileNamePrefix: String = "wallpaper-" // 受控目录保存生成壁纸的唯一文件名前缀
    static let wallpaperUUIDPrefixLength: Int = 8 // 生成壁纸唯一文件名截取的随机短标识长度
    static let wallpaperAllowedExtensions: Set<String> = [
        "png",
        "jpg",
        "jpeg",
        "webp",
    ] // 受控壁纸目录滚动配额清理识别的栅格图像扩展名集合
    static let offscreenWallpaperJPEGDataURIPrefix: String = "data:image/jpeg;base64," // 离屏壁纸内联 JPEG 前缀
    static let offscreenWallpaperSizeCover: String = "cover" // 离屏真实壁纸铺满视口的背景缩放模式
    static let offscreenWallpaperPositionCenter: String = "center" // 离屏真实壁纸居中对齐位置
    static let offscreenWallpaperRepeatNone: String = "no-repeat" // 离屏真实壁纸禁止平铺策略
}

/// 定义外观与 AI 设置分页中智能壁纸搭配开关、恢复上一张壁纸及生图模型配置文案常量。
public enum WallpaperSettingsText {
    public static let sectionHeader: String = "AI 智能壁纸搭配" // 外观设置页智能壁纸搭配分组卡标题
    public static let autoReplaceTitle: String = "美化终检自动替换不搭配壁纸" // 自动换壁纸开关主标题
    public static let autoReplaceSubtitle: String =
        "美化终检发现当前壁纸与液态玻璃小组件不搭配时，自动生图并安全替换桌面壁纸" // 自动换壁纸开关副标题
    public static let restoreTitle: String = "恢复上一张壁纸" // 恢复上一张壁纸操作行主标题
    public static let restoreSubtitle: String =
        "还原最近一次 AI 替换前的原桌面背景并即时重采样液态玻璃参数" // 恢复上一张壁纸操作行副标题
    public static let restoreButton: String = "恢复上一张壁纸" // 恢复上一张壁纸胶囊按钮文案
    public static let restoringButton: String = "恢复中…" // 正在恢复上一张壁纸时的胶囊按钮文案
    public static let restoredNotice: String =
        "已恢复上一张桌面壁纸，液态玻璃材质与对比度参数已同步刷新。" // 恢复上一张壁纸成功轻提示
    public static let restoreEmptyNotice: String = "当前没有可恢复的上一张桌面壁纸记录。" // 无上一张壁纸时的轻提示
    public static let geminiImageModelLabel: String = "生图模型" // AI 设置页云端卡片生图模型文本框标签
}
