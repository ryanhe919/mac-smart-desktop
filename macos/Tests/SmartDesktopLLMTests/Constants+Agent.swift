// 扩展 LLMTestConstants 收口对话式桌面 Agent 十二工具、锁定守卫、熔断与撤销栈测试统一常量。
import Foundation

/// 扩展大模型测试常量以集中管理对话式桌面 Agent 全部测试场景输入与断言样本。
extension LLMTestConstants {
    static let agentSessionPrimary: String = "sess-agent-primary" // 对话 Agent 主测试会话标识
    static let agentSessionSecondary: String = "sess-agent-secondary" // 对话 Agent 隔离测试次会话标识
    static let agentRequestId: String = "req-agent-001" // 对话 Agent 测试请求关联标识
    static let agentClockWidgetId: String = "w-analog-clock" // 核心回归场景既有带表盘时钟组件标识
    static let agentClockWidgetTitle: String = "极简模拟时钟" // 核心回归场景既有带表盘时钟组件标题
    static let agentClockPrompt: String = "设计一个带表盘的极简模拟时钟" // 既有模拟时钟原始创建需求文本
    static let agentKeepClockPrompt: String = "移除多余的组件，只保留带表盘的时钟" // 核心回归测试中文指令
    static let agentQuickConfirmPrompt: String = "确认一并处理" // 显式 confirmLockedIds 快路径用户消息
    static let agentNLConfirmPrompt: String = "好的，确认一起收起" // 自然语言肯定确认消息样本
    static let agentNLNegationPrompt: String = "不要，保持锁定别动" // 含否定词的自然语言拒绝确认消息样本
    static let agentBypassPrompt: String = "强制帮我清理已锁定组件" // 测试反同轮解锁绕过的用户指令
    static let agentMovedRectX: Int = 4 // 精准移动缩放测试目标列坐标
    static let agentMovedRectY: Int = 0 // 精准移动缩放测试目标行坐标
    static let agentMovedRectW: Int = 4 // 精准移动缩放测试目标网格宽度
    static let agentMovedRectH: Int = 3 // 精准移动缩放测试目标网格高度
    static let agentPreferredDesignX: Int = 4 // 新建组件首选落位测试列坐标
    static let agentPreferredDesignY: Int = 0 // 新建组件首选落位测试行坐标
    static let agentPreferredDesignW: Int = 2 // 新建组件首选落位测试网格宽度
    static let agentPreferredDesignH: Int = 2 // 新建组件首选落位测试网格高度
    static let agentWidgetPNGBytes: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x01, 0x02, 0x03, 0x04] // 单组件特写测试模拟 PNG
    static let agentDesktopPNGBytes: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x05, 0x06, 0x07, 0x08] // 整桌截图测试模拟 PNG
    static let agentCaptureLatencyMs: Int = 42 // 离屏截图测试桩固定耗时毫秒数
    static let agentElevenMutationsCount: Int = 11 // 验证十轮先进先出撤销栈淘汰最早项的写操作轮数
    static let agentExpectedUndoCap: Int = 10 // 单会话撤销检查点栈允许保留的最大检查点数量
    static let agentExpectedSingleCallCount: Int = 1 // 单步批量快路径预期的模型调用总次数
    static let agentExpectedTwoStepCallCount: Int = 2 // 遇跳锁失败或截图放弃快路径预期的模型调用次数
    static let agentTenToolStepsCount: Int = 10 // 验证无八步硬上限时连续执行十步工具调用的步数
    static let agentElevenTotalCallsCount: Int = 11 // 十步工具调用加最终自主收敛步预期的模型调用总次数
    static let agentThreeConsecutiveFailureCount: Int = 3 // 验证无两次熔断时连续三次同类失败的步数
    static let agentExpectedFourStepRecoveryCount: Int = 4 // 三次连续失败加第四步自主调整或收口预期的模型调用总次数
    static let agentUnboundedConvergedReply: String = "已完成十步巡检并自主收口。" // 超过八步后模型自主收敛返回的预期回复
    static let agentAutonomousGiveUpReply: String = "连续三次未找到该组件，已停止重试并汇报原因。" // 连续三次失败后模型自主决定收口的预期回复
    static let agentAutonomousRecoveredReply: String = "已改用正确组件标识并成功读取详情。" // 连续三次失败后模型调整参数成功的预期回复
    static let agentCancelStepTriggerIndex: Int = 2 // 在外部任务取消测试中触发取消信号的推理步索引
    static let agentMissingWidgetId: String = "w-nonexistent-agent" // 触发 widget_not_found 失败的缺失组件标识
    static let agentBeautifyPrompt: String = "把时钟指针改得更清晰优雅" // 单组件美化工具测试提示词
    static let agentDesignPrompt: String = "新建一个发布检查便签" // 新建组件工具测试提示词
    static let agentArrangePrompt: String = "按四四四规则美化桌面布局" // 桌面重排工具测试指令
    static let agentSeedActiveCountWithClock: Int = 6 // 五张默认组件加一张既有模拟时钟后的活跃总数
    static let agentSeedLockedCount: Int = 2 // 默认种子中处于锁定状态的组件数量（project-pods 与 quick-note）
    static let agentClockHTML: String =
        "<div class=\"sd-bento-tile\"><svg viewBox=\"0 0 100 100\"></svg></div>" // 模拟时钟沙箱 HTML
    static let agentBeautifiedClockDraftJSON: String = """
    {
      "title": "极简模拟时钟 Pro",
      "renderMode": "sandbox",
      "sizeHint": "S",
      "capabilities": { "subscriptions": ["system.time"], "actions": [], "storage": false },
      "spec": null,
      "sandboxHtml": "<div class=\\"sd-bento-tile\\"><span id=\\"c\\">12:00</span></div>\
    <script>window.SmartDesktop.subscribe('system.time',function(t){\
    document.getElementById('c').textContent=t.isoDate;});</script>",
      "rationale": "Refined analog clock dial contrast and typography."
    }
    """ // 美化时钟测试使用的合法沙箱改造草稿 JSON
    static let agentBeautifiedClockTitle: String = "极简模拟时钟 Pro" // 美化后模拟时钟预期标题
    static let visualPromptAccentHex: String = "#0A84FF" // 视觉与代理提示词回归测试使用的强调色
    static let visualPromptVibrantLuminance: Double = 0.78 // 视觉审校提示词测试使用的鲜艳壁纸亮度
    static let visualPromptLightLuminance: Double = 0.84 // 代理提示词测试使用的浅色壁纸亮度
    static let visualPromptExpectedToneFragment: String = "wallpaperTone: vibrant" // 视觉审校提示词预期携带的壁纸色调片段
    static let visualPromptExpectedLuminanceFragment: String = "wallpaperLuminance: 0.78" // 视觉审校提示词预期携带的壁纸亮度片段
    static let visualPromptExpectedAppearanceFragment: String = "appearance: light" // 视觉审校提示词预期携带的外观片段
    static let visualPromptFocusWallpaperFragment: String = "real wallpaper" // 单组件视觉审校提示词预期携带的真实壁纸对比度片段
    static let visualSystemWallpaperFragment: String = "real desktop wallpaper" // 视觉审校系统提示词预期携带的真实桌面壁纸评审要求
    static let visualSystemMenuBarFragment: String = "menu bar" // 视觉审校系统提示词预期携带的顶栏评审要求
    static let visualSystemDockFragment: String = "Dock" // 视觉审校系统提示词预期携带的程序坞评审要求
    static let visualSystemContrastFragment: String = "contrast" // 视觉审校系统提示词预期携带的对比度评审要求
    static let visualSystemReadabilityFragment: String = "readability" // 视觉审校系统提示词预期携带的可读性评审要求
    static let visualSystemHarmonyFragment: String = "wallpaperHarmony" // 整桌视觉审校系统提示词预期携带的壁纸搭配评估字段
    static let visualPromptToneKey: String = "wallpaperTone" // 校验整桌提示词零重复使用的壁纸色调键名
    static let visualPromptLuminanceKey: String = "wallpaperLuminance" // 校验整桌提示词零重复使用的壁纸亮度键名
    static let visualPromptAccentKey: String = "accentColor=" // 整桌视觉审校用户提示词预期携带的强调色上下文键名
    static let visualPromptDesktopHarmonyFragment: String = "real desktop wallpaper" // 整桌用户提示词预期携带的真实壁纸协调性要求
    static let agentOverviewAppearanceFragment: String = "appearance=light" // 代理桌面概览预期携带的外观字段
    static let agentOverviewToneFragment: String = "wallpaperTone=light" // 代理桌面概览预期携带的壁纸色调字段
    static let agentOverviewLuminanceFragment: String = "wallpaperLuminance=0.84" // 代理桌面概览预期携带的壁纸亮度字段
    static let agentCompositeNoteFragment: String = "real macOS desktop composite" // 代理附带截图时预期携带的真实桌面合成评估指引
    static let agentCompositeHarmonyFragment: String = "wallpaper harmony" // 代理附带截图时预期携带的壁纸协调性评估指引
    static let agentSystemCompositeFragment: String = "real desktop composite" // 代理系统提示词预期携带的真实桌面合成图审校规则
    static let agentPromptCheckMessage: String = "检查桌面对比度与视觉美感" // 代理提示词回归测试使用的用户消息样本
}
