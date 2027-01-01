// 扩展 LLMTestConstants 收口单组件中央呼吸区审校、网关截止时间钳制与代理轮次预算收口测试常量。
import Foundation
import SmartDesktopCore

/// 扩展大模型测试常量以集中管理单组件中央审校直通、网关截止时间与代理轮次总预算守卫夹具。
extension LLMTestConstants {
    static let centerFocusWidgetId: String = "w-center-focus" // 位于中央呼吸区的聚焦单组件测试标识
    static let centerOutOfBoundsWidgetId: String = "w-center-oob" // 越界聚焦单组件测试标识
    static let centerOverlapWidgetId: String = "w-center-overlap" // 与右轨重叠的聚焦单组件测试标识
    static let centerFocusGrid = GridRect(x: 4, y: 2, w: 4, h: 2) // 左右轨满载时中央呼吸区四乘二坐标
    static let centerOutOfBoundsGrid = GridRect(x: 10, y: 2, w: 4, h: 2) // 触发越界硬缺陷封顶的聚焦网格坐标
    static let centerOverlapGrid = GridRect(x: 6, y: 2, w: 4, h: 2) // 与右轨八列重叠触发硬缺陷封顶的聚焦网格坐标
    static let centerFocusRequestId: String = "r-center-focus-pass" // 验证中央呼吸区首轮直通使用的生成请求标识
    static let centerVisionScore92JSON: String = """
    {"overallScore":92,"passed":true,"summary":"液态玻璃与壁纸对比度清晰且结构紧凑","defects":[]}
    """ // 多模态视觉评审返回九十二分且零缺陷的通过响应
    static let centerMediumDraftJSON: String = """
    {
      "title": "中央呼吸区焦点卡",
      "renderMode": "sandbox",
      "sizeHint": "M",
      "capabilities": { "subscriptions": ["system.time"], "actions": [], "storage": false },
      "spec": null,
      "sandboxHtml": "<div class=\\"sd-widget-root\\"><span id=\\"cf\\" class=\\"sd-hero-value\\">92</span></div>\
    <script>window.SmartDesktop.subscribe('system.time',function(t){document.getElementById('cf').textContent=t.isoDate;});</script>",
      "rationale": "Medium sandbox card placed in remaining center slot."
    }
    """ // 落在中央四乘二槽位验证首轮视觉直通的合法 M 尺寸沙箱草稿

    static let deadlineInitialSeconds: TimeInterval = 1_798_700_000.0 // 截止时间与预算测试统一初始时钟秒数
    static let deadlineFallbackBudgetSeconds: TimeInterval = 100.0 // 网关防双 CLI 击穿测试初始总截止窗口秒数
    static let deadlinePrimaryConsumedSeconds: TimeInterval = 90.0 // 主 CLI 失败前消耗耗时使剩余仅十秒的推进秒数
    static let deadlineRemainingThirtySeconds: TimeInterval = 30.0 // 网关单次请求超时钳制测试目标剩余秒数
    static let deadlineOriginalTimeoutSeconds: TimeInterval = 120.0 // 网关单次请求钳制前原始超时秒数
    static let deadlineDraftBudgetSeconds: TimeInterval = 100.0 // 自修正重试截止守卫测试初始总预算秒数
    static let deadlineDraftConsumedSeconds: TimeInterval = 90.0 // 首轮校验失败时消耗至剩余十秒的推进秒数
    static let deadlinePrimaryFailureReason: String = "primary CLI timed out" // 主通道抛出不可用错误时的模拟原因文本
    static let deadlineBudgetExceededNeedle: String = "Remaining time budget below" // 跳过备选降级时聚合错误预期包含的预算不足片段

    static let refinerLongElapsedNoDeadlineSeconds: TimeInterval = 200.0 // 无外部截止时模拟首轮耗时两百秒仍继续次轮精修的推进秒数
    static let refinerOuterTurnBudgetSeconds: TimeInterval = 100.0 // 显式传入的外层轮次截止窗口秒数
    static let refinerOuterExpiredAdvanceSeconds: TimeInterval = 105.0 // 超过显式百秒外层截止以触发次轮收口的测试推进秒数
    static let refinerMinRemainingRequestId: String = "r-refiner-min-remain" // 单组件无外部截止持续精修测试请求标识
    static let refinerOuterDeadlineTurnId: String = "turn-outer-deadline" // 外层 turnDeadlineMs 约束收口测试轮次标识

    static let agentBudgetAdvanceSeconds: TimeInterval = 400.0 // Step 0 耗时四百秒（超过原 360s 预算）验证不再截断 Step 1 的推进秒数
    static let agentBudgetTurnMessage: String = "先整理桌面再继续分析" // 验证长耗时多步对话不被轮次预算截断的用户指令
    static let agentStepOneConvergedReply: String = "已完成首步收起并在第二步自主收敛。" // Step 1 正常执行后模型自主收敛的预期回复
}
