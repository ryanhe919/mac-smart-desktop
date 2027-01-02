// 定义 Agent 编解码、样式工具与桌面重排深度边界及负向测试专用常量。
import Foundation

/// 扩展大模型测试常量以收口 Agent 编解码、样式工具与重排异常分支测试夹具。
extension LLMTestConstants {
    static let covMissingWidgetId: String = "widget-does-not-exist-999" // 不存在于活跃桌面的目标组件标识
    static let covStyleSessionId: String = "sess-cov-style-01" // 样式工具覆盖率测试会话标识
    static let covArrangeSessionId: String = "sess-cov-arrange-01" // 桌面重排覆盖率测试会话标识
    static let covBuiltinBackdropId: String = "aurora_dusk" // 内置氛围背景图资产标识
    static let covReblurredAssetRef: String = "reblurred_asset_b30.webp" // 模拟重烘焙后返回的新背景图资产名
    static let covLowercaseAccentHex: String = "#33aaff" // 用于验证十六进制强调色规范大写的输入值
    static let covUppercaseAccentHex: String = "#33AAFF" // 期望规范化后的大写十六进制强调色
    static let covInvalidAccentHex: String = "not-a-hex" // 非法十六进制强调色输入
    static let covOutOfRangeBlurPx: Double = 999.0 // 超出合法范围的模糊半径像素值
    static let covOutOfRangeOpacity: Double = 1.5 // 超出合法范围的背景不透明度值
    static let covOutOfRangeScrimFloor: Double = 0.05 // 低于最小合法下限的护盾不透明度值
    static let covUpdatedBlurPx: Double = 30.0 // 触发既有背景图重烘焙的新模糊半径像素
    static let covUpdatedOpacity: Double = 0.65 // 合法的背景不透明度微调值
    static let covUpdatedScrimFloor: Double = 0.42 // 合法的护盾下限微调值
    static let covLongCallIdRepeat: Int = 80 // 超过最大长度限制的调用标识重复次数
    static let covStyleFinalReply: String = "已完成组件外观深度调整。" // 样式工具测试助手收尾回复
    static let covArrangeFinalReply: String = "已完成桌面重排处理。" // 重排工具测试助手收尾回复
    static let covInvalidWallpaperRatio: String = "99:1" // 不在白名单内的壁纸宽高比字符串
    static let covValidWallpaperRatio: String = "16:9" // 白名单内合法的壁纸宽高比字符串
    static let covFallbackPromptText: String = "创建一个极简时钟" // 通过 instruction 兜底字段传入的提示词
    static let covPrefKey: String = "theme_tone" // 偏好记忆工具测试键名
    static let covPrefValue: String = "minimal_dark" // 偏好记忆工具测试键值
    static let covAssetStoreErrorText: String = "disk full while storing backdrop" // 模拟资产库落盘失败错误文案
    static let covImageTimeoutErrorText: String = "image provider timed out" // 模拟生图非离线类超时错误文案
    static let covArrangeAllPrompt: String = "请帮我重新排布整个桌面布局" // 触发全局桌面重排的自然语言指令
    static let covArrangeIncludeLockedPrompt: String = "请重新整理包括锁定的所有组件" // 显式包含锁定项的重排指令
}
