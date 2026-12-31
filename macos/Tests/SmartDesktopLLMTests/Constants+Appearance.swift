// 扩展 LLMTestConstants 定义第 16 号外观工具 style_widget、离线降级与撤销回滚测试常量。
import Foundation

/// 扩展大模型测试常量以收口组件外观换肤工具、画幅映射与微调保留外观夹具。
extension LLMTestConstants {
    static let styleToolWideAspectExpected: String = "16:9" // 宽幅网格组件预期的生图画幅比例
    static let styleToolStandardAspectExpected: String = "4:3" // 标准横向网格组件预期的生图画幅比例
    static let styleToolSquareAspectExpected: String = "1:1" // 方形与竖向网格组件预期的生图画幅比例
    static let styleToolAssetRefGenerated: String = "d4e5f60708192a3b_b22.webp" // 模拟资产库落盘返回的预模糊背景图资产名
    static let styleToolAssetRefInitial: String = "e5f60708192a3b4c_b18.webp" // 撤销前初始背景图资产名
    static let styleToolDominantHex: String = "#1B2E4B" // 模拟资产库提取的主色十六进制值
    static let styleToolAccentOverrideHex: String = "#FF9F0A" // 外观工具测试使用的强调色覆盖值
    static let styleToolAvgLuminance: Double = 0.22 // 模拟资产库提取的平均相对亮度
    static let styleToolP90Luminance: Double = 0.44 // 模拟资产库提取的高光九十分位亮度
    static let styleToolAIPrompt: String = "Midnight rain bokeh reflections" // 触发 AI 氛围图生成的自然语言提示词
    static let styleToolOfflineErrorMessage: String = "Image provider offline" // 模拟离线无生图通道时的错误描述
    static let styleToolSessionId: String = "sess-style-01" // 外观工具专项测试会话标识
    static let styleToolFinalReplyStyled: String = "已为组件应用朦胧氛围背景。" // 换肤成功后的助手最终回复文案
    static let styleToolFinalReplyDegraded: String = "已降级应用重彩磨砂染风格。" // 离线降级后的助手最终回复文案
    static let styleToolFinalReplyBeautified: String = "已完成组件内容微调并保留原外观。" // 微调保留外观后的最终回复文案
    static let styleToolBlurRadiusPx: Double = 22.0 // 外观工具测试默认模糊半径像素
}
