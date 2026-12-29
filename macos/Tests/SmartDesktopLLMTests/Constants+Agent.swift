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
    static let agentExpectedSixStepLimit: Int = 6 // 触发六步硬上限收口时的预期模型调用总次数
    static let agentExpectedBreakerCallCount: Int = 2 // 连续两次同类失败触发熔断时的预期模型调用次数
    static let agentMissingWidgetId: String = "w-nonexistent-agent" // 触发 widget_not_found 失败与熔断的缺失组件标识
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
}
