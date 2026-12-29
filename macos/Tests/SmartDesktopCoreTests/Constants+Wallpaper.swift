// 扩展 CoreTestConstants 收口桌面壁纸魔数边界校验与模型向后兼容测试常量。
import Foundation

/// 扩展核心测试常量集合以管理壁纸字节边界、格式魔数与历史缺字段 JSON 样本。
extension CoreTestConstants {
    static let wallpaperUnderMinBytes: Int = 1023 // 低于最小合法壁纸体积下界的字节数
    static let wallpaperExactMinBytes: Int = 1024 // 恰好命中最小合法壁纸体积下界的字节数
    static let wallpaperExactMaxBytes: Int = 33_554_432 // 恰好命中最大合法壁纸体积上界的字节数
    static let wallpaperOverMaxBytes: Int = 33_554_433 // 超出最大合法壁纸体积上界的字节数
    static let wallpaperValidPNGHeader: [UInt8] = [
        0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
    ] // 标准 PNG 文件头八字节魔数
    static let wallpaperValidJPEGHeader: [UInt8] = [0xFF, 0xD8, 0xFF, 0xE0] // 标准 JPEG 文件头魔数字节
    static let wallpaperValidWebPHeader: [UInt8] = [
        0x52, 0x49, 0x46, 0x46, 0x24, 0x00, 0x00, 0x00, 0x57, 0x45, 0x42, 0x50,
    ] // 标准 WebP 容器 RIFF 加 WEBP 十二字节文件头
    static let wallpaperCorruptedWebPHeader: [UInt8] = [
        0x52, 0x49, 0x46, 0x46, 0x24, 0x00, 0x00, 0x00, 0x57, 0x45, 0x42, 0x58,
    ] // 截断破坏类型标识的伪造 WebP 文件头字节
    static let wallpaperTruncatedWebPShortBytes: [UInt8] = [
        0x52, 0x49, 0x46, 0x46, 0x00, 0x00, 0x00, 0x00, 0x57, 0x45, 0x42,
    ] // 不足十二字节的截断 WebP 文件头样本
    static let wallpaperSpoofedJSONPrefix: String = #"{"imagePath":"/tmp/fake.png","note":""# // 伪装图像的 JSON 前缀文本
    static let wallpaperPreviousPath: String = "/Users/dev/Pictures/original-wallpaper.heic" // 检查点原壁纸绝对路径样本
    static let wallpaperHarmonySampleScore: Int = 58 // 壁纸搭配评审低分样本
    static let wallpaperHarmonySampleReason: String = "壁纸对比度过杂且干扰液态玻璃可读性" // 壁纸不搭配原因测试文本
    static let wallpaperHarmonySamplePrompt: String = "Calm dark sapphire silk liquid glass wallpaper" // 壁纸推荐词样本
    static let wallpaperCustomGeminiImageModel: String = "gemini-3-pro-image-preview" // 自定义云端生图模型覆写测试名
    static let wallpaperLegacyCritiqueJSON: String = """
    {
      "overallScore": 88,
      "geometryScore": 90,
      "visionScore": 86,
      "passed": true,
      "summary": "历史旧版审校报告无壁纸字段",
      "defects": [],
      "rounds": 1,
      "providerUsed": "antigravity_cli"
    }
    """ // 缺失 wallpaperHarmony 字段的历史 VisualCritiqueReport JSON 样本
    static let wallpaperLegacyUserPrefsJSON: String = """
    {
      "workspaceRoots": ["/tmp/sd-wallpaper-legacy"],
      "preferredEditorId": "cursor",
      "enableProjectGit": true,
      "enableDevPorts": true,
      "enableInbox": true,
      "enableActiveApp": true,
      "enableITerm2": false,
      "hudHotKeyPreset": "option_space",
      "ai": {
        "routeMode": "hybrid",
        "primaryCLI": "antigravity",
        "localProtocol": "ollama",
        "localBaseURL": "http://127.0.0.1:11434",
        "localModel": "qwen2.5-coder:7b",
        "geminiFastModel": "gemini-2.5-flash",
        "geminiProModel": "gemini-2.5-pro"
      },
      "enableChrome": false,
      "hasCompletedOnboarding": true
    }
    """ // 缺失 autoReplaceWallpaperOnBeautify 与 geminiImageModel 的历史偏好 JSON 样本
    static let wallpaperEmptyAIProviderJSON: String = "{}" // 验证全字段缺省回填默认值的空 AI 偏好 JSON 样本
    static let wallpaperExpectedToolRawValue: String = "generate_and_apply_wallpaper" // 第十三工具预期契约标识
}
