// 扩展 LLMTestConstants 收口 XL 档位与 preferredSize 解码、生成钳位、微调缩放及溢出晋升测试常量。
import Foundation
import SmartDesktopCore

/// 扩展大模型测试常量以覆盖大型小组件草稿解码、新建钳位、微调缩放保锁与三轮溢出晋升场景。
extension LLMTestConstants {
    static let largeDraftTitle: String = "全景开发大屏" // 大型小组件草稿解码测试标题
    static let largeDraftCustomW: Int = 8 // 大型组件建议尺寸自定义列宽
    static let largeDraftCustomH: Int = 6 // 大型组件建议尺寸自定义行高
    static let largeDraftOverflowW: Int = 20 // 超画布钳位测试建议列宽
    static let largeDraftOverflowH: Int = 15 // 超画布钳位测试建议行高
    static let largeDraftClampedW: Int = 12 // 十二列画布钳位后的预期列宽
    static let largeDraftClampedH: Int = 8 // 八行画布钳位后的预期行高
    static let largeTweakInitialW: Int = 4 // 微调缩放测试初始组件列宽
    static let largeTweakInitialH: Int = 2 // 微调缩放测试初始组件行高
    static let largeTweakResizedW: Int = 8 // 微调缩放测试目标列宽
    static let largeTweakResizedH: Int = 5 // 微调缩放测试目标行高
    static let largeTweakWidgetId: String = "w-large-tweak-locked" // 微调缩放保锁测试既有锁定组件标识
    static let largeTweakInitialTitle: String = "锁定的面板" // 微调缩放保锁测试初始标题
    static let largeTweakUpdatedTitle: String = "放大后的锁面板" // 微调缩放保锁测试更新后标题
    static let largeXLExpectedW: Int = 6 // XL 晋升后的预期网格列宽
    static let largeXLExpectedH: Int = 4 // XL 晋升后的预期网格行高
    static let largeCreateRequestId: String = "req-large-create" // 新建大尺寸组件请求标识
    static let largeClampRequestId: String = "req-large-clamp" // 新建超界钳位组件请求标识
    static let largeTweakRequestId: String = "req-large-tweak" // 微调大尺寸缩放请求标识
    static let largeRefineSimRequestId: String = "req-large-sim" // 大尺寸离屏仿真请求标识
    static let largePromoteRequestId: String = "req-large-promote" // L 到 XL 溢出晋升请求标识
    static let largeCreatePrompt: String = "创建一个 8x6 超大全景监控沙箱组件" // 新建大尺寸沙箱组件提示词
    static let largeClampPrompt: String = "创建一个满屏超大交互沙箱看板组件" // 新建满画布钳位沙箱组件提示词
    static let largeTweakPrompt: String = "把这个沙箱面板放大到 8x5 宽屏模式" // 微调缩放沙箱组件提示词
    static let largePromotePrompt: String = "创建一个高密度开发仪表盘沙箱组件" // 触发三轮溢出晋升测试提示词
    static let largeOverflowDetail: String = "content clipped vertically by 38px" // 模拟连续溢出裁切 DOM 缺陷描述
    static let largePluginDraftTitle: String = "超大监控面板" // Rust 插件 XL 草稿测试标题
    static let largePluginEditTitle: String = "编辑后的超大面板" // Rust 插件增量编辑 XL 草稿测试标题
    static let largePluginDescription: String = "监控本机指标并渲染超大面板" // Rust 插件 XL 草稿描述文案
    static let largePluginSizeHintXL: String = "XL" // 草稿 JSON 中 XL 档位字符串常量
    static let largePluginSizeHintL: String = "L" // 草稿 JSON 中 L 档位字符串常量
    static let largePluginSampleIntervalMs: Int = 2000 // Rust 插件草稿测试采样间隔毫秒数
    static let largeCleanSandboxHTML: String = "<div class=\"sd-panel\"><h3 class=\"sd-title\">Wide</h3></div>" // 合法轻量沙箱测试 HTML 片段
    static let largePromoteRound1Title: String = "密度看板 V1" // 溢出晋升第 1 轮草稿标题
    static let largePromoteRound2Title: String = "密度看板 V2" // 溢出晋升第 2 轮草稿标题
    static let largePromoteRound3Title: String = "密度看板 V3" // 溢出晋升第 3 轮草稿标题
    static let largeTweakPriority: Double = 0.9 // 微调缩放测试组件的默认优先级分值
    static let largeOverflowTriggerRounds: Int = 2 // 连续溢出触发尺寸晋升所需的前置轮次数
    static let largeEditExplicitTargetX: Int = 2 // 显式 targetGrid 覆盖测试目标网格起始列
    static let largeEditExplicitTargetY: Int = 2 // 显式 targetGrid 覆盖测试目标网格起始行
    static let largeEditExplicitTargetW: Int = 4 // 显式 targetGrid 覆盖测试目标网格列宽
    static let largeEditExplicitTargetH: Int = 3 // 显式 targetGrid 覆盖测试目标网格行高
    static let largeEditResizePrompt: String = "把采集间隔改成 5 秒并把面板扩展到 8x6 超大宽屏" // Rust 插件增量编辑触发大尺寸缩放的测试提示词
    static let largeRefineRound2Title: String = "全景开发大屏 V2" // 次轮精修省略 preferredSize 时的候选草稿标题
    static let largeRefinePreserveRequestId: String = "req-large-refine-preserve" // 验证次轮保留自定义 8x6 尺寸的精修请求标识
    static let largeRefineFeedbackSummary: String = "标题对比度略低需增强可读性" // 构造 formatFeedback 测试报告使用的审校摘要
    static let largeRefineFeedbackScore: Int = 76 // 构造 formatFeedback 测试报告使用的未达标视觉总分
    static let largeRefineFeedbackGeometryScore: Int = 92 // 构造 formatFeedback 测试报告使用的几何评分
    static let largeRefineFeedbackRound: Int = 1 // 构造 formatFeedback 测试报告使用的审校轮次
    static let largeFeedbackCustomSizeToken: String = "8x6" // 预期 formatFeedback 对 8x6 自定义尺寸包含的目标尺寸标记
    static let largeFeedbackPreferredSizeKey: String = "preferredSize" // 预期 formatFeedback 对非标准尺寸包含的保留键名提示
    static let largeFeedbackPreferredSizePair: String = "\"w\": 8, \"h\": 6" // 预期 formatFeedback 对 8x6 尺寸包含的具体宽高 JSON 片段
    static let largeCrowdedTweakWidgetId: String = "w-large-crowded-target" // 满屏拥挤微调防驱逐测试的目标组件标识
    static let largeCrowdedTweakRequestId: String = "req-large-crowded-tweak" // 满屏拥挤微调防驱逐测试的请求标识
    static let largeCrowdedNeighborPrefix: String = "w-large-crowded-neighbor-" // 满屏拥挤桌面占位邻居组件标识前缀
    static let largeCrowdedNeighborRects: [GridRect] = [
        GridRect(x: 4, y: 0, w: 4, h: 4),
        GridRect(x: 8, y: 0, w: 4, h: 4),
        GridRect(x: 0, y: 2, w: 4, h: 6),
        GridRect(x: 4, y: 4, w: 8, h: 4),
    ] // 占满 12x8 剩余 88 格导致任何扩缩均需驱逐邻居的矩形集合
    static let largeExpectedTwoRoundsCount: Int = 2 // 验证两轮精修保活测试预期的离屏审校捕获轮数
    static let largeCrowdedExpectedWidgetCount: Int = 5 // 验证拥挤微调零驱逐测试预期保留的活跃组件总数
}
