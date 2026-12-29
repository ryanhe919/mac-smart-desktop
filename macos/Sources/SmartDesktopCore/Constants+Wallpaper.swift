// 扩展 SmartDesktopCore 核心常量集合以收口智能壁纸生成、魔数校验、存储与搭配评审常量。
import Foundation

/// 扩展 CoreConstants 统一管理 AI 桌面壁纸默认模型、存储配额、字节校验与搭配阈值常量。
public extension CoreConstants {
    static let aiDefaultGeminiImageModel: String = "gemini-2.5-flash-image" // Google AI Studio 默认壁纸生图模型名
    static let wallpaperDirectoryName: String = "Wallpapers" // 应用支持目录下存储生成壁纸的子目录名称
    static let wallpaperMaxRetainedCount: Int = 12 // 受控壁纸目录滚动保留的最近生成壁纸张数上限
    static let wallpaperMinImageBytes: Int = 1024 // 壁纸图像校验允许的最小合法字节数
    static let wallpaperMaxImageBytes: Int = 33_554_432 // 壁纸图像校验允许的最大合法字节数上限（32MB）
    static let wallpaperMaxBase64Chars: Int = 45_000_000 // 内联图像 Base64 字符串解码前允许的最大字符长度上限
    static let wallpaperHarmonyMinScore: Int = 72 // 终检判定壁纸与液态玻璃小组件搭配达标的最低分阈值
    static let wallpaperDefaultAspectRatio: String = "16:9" // 桌面壁纸生图默认使用的宽屏画面宽高比
    static let wallpaperMaxPromptLength: Int = 800 // 壁纸生图提示词在单一信任边界允许的最大字符长度
    static let wallpaperMaxReasonLength: Int = 200 // 壁纸搭配评审不搭配原因文本允许保留的最大字符长度
    static let wallpaperAllowedAspectRatios: Set<String> = [
        "16:9",
        "16:10",
        "21:9",
        "4:3",
        "3:2",
        "1:1",
    ] // 生图工具入参允许传递的标准宽高比白名单集合
    static let wallpaperPNGMagicBytes: [UInt8] = [
        0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
    ] // PNG 文件头八字节标准魔数签名
    static let wallpaperJPEGMagicBytes: [UInt8] = [0xFF, 0xD8, 0xFF] // JPEG 文件头三字节标准魔数签名
    static let wallpaperWebPRIFFMagicBytes: [UInt8] = [0x52, 0x49, 0x46, 0x46] // WebP RIFF 容器四字节前缀魔数
    static let wallpaperWebPTypeMagicBytes: [UInt8] = [0x57, 0x45, 0x42, 0x50] // WebP 格式四字节偏移魔数
    static let wallpaperWebPMinHeaderBytes: Int = 12 // 校验 WebP RIFF 与 WEBP 文件头所需的最小字节数
    static let wallpaperWebPTypeOffset: Int = 8 // WebP 文件头中 WEBP 魔数的起始字节偏移量
    static let wallpaperPNGExtension: String = "png" // PNG 栅格壁纸的标准文件扩展名
    static let wallpaperJPEGExtension: String = "jpg" // JPEG 栅格壁纸的标准文件扩展名
    static let wallpaperWebPExtension: String = "webp" // WebP 栅格壁纸的标准文件扩展名
    static let wallpaperPNGMimeType: String = "image/png" // PNG 栅格壁纸的标准 MIME 媒体类型
    static let wallpaperJPEGMimeType: String = "image/jpeg" // JPEG 栅格壁纸的标准 MIME 媒体类型
    static let wallpaperWebPMimeType: String = "image/webp" // WebP 栅格壁纸的标准 MIME 媒体类型
}
