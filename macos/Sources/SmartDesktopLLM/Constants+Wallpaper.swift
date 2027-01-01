// 扩展 LLMConstants 收口三通道桌面壁纸生图参数、提示词、Schema 与中文状态文案常量。
import Foundation

/// 扩展 LLMConstants 集中管理壁纸生图超时、CLI 参数、提示词与可视化壁纸搭配评审常量。
public extension LLMConstants {
    static let wallpaperImageGenTimeoutSeconds: TimeInterval = noTimeoutSeconds // 单次桌面壁纸生图默认无硬性超时
    static let codexFlagEnable: String = "--enable" // Codex CLI 启用实验特性参数名
    static let codexFeatureImageGeneration: String = "image_generation" // Codex CLI 内置生图特性名
    static let codexFlagJSON: String = "--json" // Codex CLI 输出 JSONL 事件流参数名
    static let codexHomeEnvironmentKey: String = "CODEX_HOME" // Codex 主数据目录环境变量键名
    static let codexDefaultHomeSubdir: String = ".codex" // 用户主目录下默认 Codex 数据子目录名
    static let codexGeneratedImagesDirName: String = "generated_images" // Codex 内置生图产物子目录名
    static let codexThreadStartedEventType: String = "thread.started" // Codex JSONL 线程启动事件标识
    static let wallpaperSupportedRasterExtensions: Set<String> = [
        "png",
        "jpg",
        "jpeg",
        "webp",
    ] // 扫描 CLI 生图产物目录允许读取的栅格图片扩展名集合
    static let antigravityAllowedHomeSubdirs: [String] = [
        ".gemini",
        "Library/Application Support/Antigravity",
        "Library/Application Support/orca",
    ] // Antigravity CLI 生图允许读取的用户主目录下受控产物子目录列表
    static let wallpaperPathCurrentSegment: String = "." // 安全单段标识预检禁止的当前目录段
    static let wallpaperPathTraversalSegment: String = ".." // 生图路径与单段标识预检禁止的父目录穿越段
    static let wallpaperPathSlash: String = "/" // 路径分段与安全单段标识预检使用的正斜杠分隔符
    static let wallpaperPathBackslash: String = "\\" // 生图路径与单段标识预检禁止的反斜杠字符
    static let wallpaperPathNullChar: String = "\0" // 生图路径与单段标识预检禁止的空字节字符
    static let safeSingleSegmentCharset = CharacterSet(
        charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789._-"
    ) // 仅允许出现在安全单段路径与模型标识符中的 ASCII 字符白名单
    static let geminiResponseModalitiesImageText: [String] = ["IMAGE", "TEXT"] // Gemini 图文生图响应模态配置
    static let geminiSupportedImageAspectRatios: Set<String> = [
        "1:1",
        "3:4",
        "4:3",
        "9:16",
        "16:9",
    ] // Gemini 图文生图接口原生支持的画幅比例白名单集合

    static let wallpaperEngineLabelAntigravity: String = "Antigravity Nano Banana" // Antigravity 生图通道名称
    static let wallpaperEngineLabelCodex: String = "Codex GPT Image 2" // Codex 生图通道名称
    static let wallpaperEngineLabelGemini: String = "Gemini Nano Banana" // Gemini 云端生图通道名称

    static let wallpaperStatusGenerating: String =
        "终检发现壁纸与小组件不搭配，正在自动生成适配壁纸…" // 直接美化管线触发自动换壁纸时的状态文案
    static let wallpaperStatusAppliedSuffix: String = "，并已自动替换适配壁纸" // 直接美化终态提示追加的换壁纸文案
    static let wallpaperAgentToolRunningMessage: String =
        "正在生成适配液态玻璃小组件的桌面壁纸并替换…" // 第十三工具运行前推送给前端的中文进度提示
    static let agentErrorKindWallpaperUnavailable: String =
        "wallpaper_unavailable" // 未注入壁纸管理器或全生图通道不可用的熔断错误类别
    static let agentErrorKindWallpaperApplyFailed: String =
        "wallpaper_apply_failed" // 落盘或调用系统壁纸接口失败的熔断错误类别

    static let wallpaperCLIOutputJSONSchema: String = """
    {"type":"object","additionalProperties":false,"required":["imagePath","summary"],\
    "properties":{"imagePath":{"type":["string","null"]},"summary":{"type":["string","null"]}}}
    """ // 约束订阅 CLI 生图输出绝对文件路径与中文摘要的紧凑 JSON Schema 字符串

    static let wallpaperFallbackDarkPrompt: String = """
    Minimalist ultra-high-resolution macOS dark desktop wallpaper crafted for Apple Liquid Glass widgets, \
    deep midnight slate and subtle luminous sapphire-indigo silk glass waves, calm open negative space in the \
    center, refined soft specular rim glow near outer edges, zero text, zero letters, zero watermarks, \
    zero UI icons or frames
    """ // 暗色外观下缺省生图推荐词时使用的确定性液态玻璃适配壁纸提示词

    static let wallpaperFallbackLightPrompt: String = """
    Minimalist ultra-high-resolution macOS light desktop wallpaper crafted for Apple Liquid Glass widgets, \
    airy frosted porcelain sky and soft translucent glacier-blue mist ribbons, calm open breathing space in \
    the center, gentle studio daylight luminance with soft edge depth, zero text, zero letters, zero \
    watermarks, zero UI icons or frames
    """ // 亮色外观下缺省生图推荐词时使用的确定性液态玻璃适配壁纸提示词

    static let visualCritiqueDesktopSystemPrompt: String = """
    You are SmartDesktop's Apple Liquid Glass visual design critic. The attached PNG is a full macOS desktop \
    composite showing translucent glass widgets over the real desktop wallpaper alongside the macOS menu bar \
    and Dock. Inspect the image and DOM metrics against the 5-dimension 100-point rubric: (1) Rail alignment \
    & zero sawtooth (25), (2) Central wallpaper breathing room & visual harmony with wallpaper focal areas \
    (20), (3) Left-right visual balance & clean spacing from the menu bar and Dock (20), (4) Bento cohesion & \
    zero 1-cell slits (20), (5) Aspect ratio, text/icon contrast & readability on translucent Liquid Glass \
    against the real wallpaper, zero blank voids, zero text clipping (15). Flag low-contrast illegible text \
    over busy or bright wallpaper regions as concrete defects.
    Also evaluate wallpaperHarmony (score 0..100, mismatch true when the wallpaper is visually cluttered, \
    clashes in color/contrast with Liquid Glass readability, or competes with the widgets; concise Simplified \
    Chinese reason; and a concrete English recommendedPrompt for a calm 16:9 Apple Liquid Glass matching \
    wallpaper with open central breathing space and zero text/logos/watermarks when mismatch is true or \
    score < 72).
    Return ONLY valid JSON matching the schema with overallScore (0..100), passed (overallScore>=82 and zero \
    P0), concise Simplified Chinese summary (<=120 chars), concrete defects (severity "P0"|"P1"|"P2"), and \
    wallpaperHarmony.
    """ // 整桌多模态可视化审校含实景桌面对比度与真实壁纸搭配度评估使用的系统提示词模板

    static let visualCritiqueDesktopJSONSchema: String = """
    {"type":"object","additionalProperties":false,"required":["overallScore","passed","summary","defects",\
    "wallpaperHarmony"],"properties":{"overallScore":{"type":"integer"},"passed":{"type":"boolean"},\
    "summary":{"type":"string"},"defects":{"type":"array","items":{"type":"object","additionalProperties":\
    false,"required":["widgetId","severity","category","description","suggestion"],"properties":{"widgetId":\
    {"type":["string","null"]},"severity":{"type":"string","enum":["P0","P1","P2"]},"category":{"type":\
    "string"},"description":{"type":"string"},"suggestion":{"type":"string"}}}},"wallpaperHarmony":{"anyOf":\
    [{"type":"null"},{"type":"object","additionalProperties":false,"required":["score","mismatch","reason",\
    "recommendedPrompt"],"properties":{"score":{"type":"integer"},"mismatch":{"type":"boolean"},"reason":\
    {"type":["string","null"]},"recommendedPrompt":{"type":["string","null"]}}}]}}}
    """ // 约束整桌多模态视觉审校返回含壁纸搭配评估的严格 JSON Schema 字符串
}
