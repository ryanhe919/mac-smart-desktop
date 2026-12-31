// 扩展 LLMTestConstants 收口单组件三轮看图自愈、双模式评审、局部重排仿真与严格准入门禁测试常量。
import Foundation
import SmartDesktopCore

/// 扩展大模型测试常量以集中管理单组件质量闭环、软硬预算守卫、溢出晋升与拒收门禁夹具。
extension LLMTestConstants {
    static let singleWidgetPromptPassFragment: String = "overallScore >= 85" // 单组件系统提示词预期包含的 85 分达标门槛片段
    static let singleWidgetPromptOverflowFragment: String = "zero text or control clipping/overflow" // 单组件系统提示词预期包含的零溢出裁切要求
    static let singleWidgetPromptWallpaperFragment: String = "real dark/light desktop wallpaper" // 单组件系统提示词预期包含的真实壁纸对比度要求
    static let singleWidgetPromptNoDesktopPenaltyFragment: String = "NEVER penalize it for full-desktop" // 单组件系统提示词禁止以整桌对称或锯齿误罚的指令片段
    static let transientReportPNGKey: String = "capturedPNGData" // 校验 VisualCritiqueReport 编码输出中必须排除的瞬态截图 JSON 键名

    static let round1CapturedPNGBytes: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x11, 0x01, 0x01, 0x01] // 第 1 轮离屏捕获模拟 PNG 字节序列
    static let round2CapturedPNGBytes: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x22, 0x02, 0x02, 0x02] // 第 2 轮离屏捕获模拟 PNG 字节序列
    static let round3CapturedPNGBytes: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x33, 0x03, 0x03, 0x03] // 第 3 轮离屏捕获模拟 PNG 字节序列

    static let dualModeExpectedDesktop70Score: Int = 84 // 几何 100 与视觉 70 在整桌 0.45/0.55 权重下的预期融合分
    static let dualModeExpectedWidget70Score: Int = 76 // 几何 100 与视觉 70 在单组件 0.20/0.80 权重下的预期融合分
    static let dualModeExpectedWidget84Score: Int = 84 // 单组件恰好低于 85 达标门槛的预期融合分
    static let dualModeExpectedWidget85Score: Int = 85 // 单组件恰好达到 85 达标门槛的预期融合分
    static let dualModeExpectedDesktop81Score: Int = 81 // 整桌恰好低于 82 达标门槛的预期融合分
    static let dualModeExpectedDesktop82Score: Int = 82 // 整桌恰好达到 82 达标门槛的预期融合分

    static let expectedScore52: Int = 52 // 单组件首轮几何 100 与视觉 40 融合后的预期分数
    static let expectedScore74: Int = 74 // 单组件二轮几何 100 与视觉 68 融合后的预期分数
    static let expectedScore89: Int = 89 // 单组件三轮几何 100 与视觉 86 融合后的预期达标分数
    static let expectedScore82: Int = 82 // 单组件几何 100 与视觉 78 融合后满足软预算提前收口的分数
    static let expectedScore83: Int = 83 // 单组件单调择优测试中二轮更优版本的预期融合分数
    static let expectedScore78: Int = 78 // 单组件低于 80 准入底线拒绝软预算收口的预期融合分数
    static let expectedScore79: Int = 79 // 单组件恰好低于 80 准入底线被门禁拒收的预期融合分数
    static let expectedP0CappedScore: Int = 65 // 命中 P0 视觉或 DOM 缺陷后被视觉审校封顶的分数
    static let expectedDirectGateScore88: Int = 88 // 验证 meetsWidgetAcceptanceGate 面对高分含 P0 直接拒收的分数样本
    static let expectedThreeRoundsCount: Int = 3 // 三轮看图自愈完整执行后的预期轮次数
    static let expectedTwoRoundsCount: Int = 2 // 两轮精修后提前达标或收敛的预期轮次数

    static let expectedSandboxTimeoutSeconds: TimeInterval = 120.0 // 沙箱微组件新建或微调单次推理调优后的预期超时秒数
    static let expectedVisualSoftBudgetSeconds: TimeInterval = 120.0 // 单组件三轮视觉精修条件软预算预期秒数
    static let expectedVisualHardBudgetSeconds: TimeInterval = 240.0 // 单组件三轮视觉精修调优后的预期累计硬上限秒数
    static let softBudgetAdvanceSeconds: TimeInterval = 125.0 // 超过 120s 软预算且低于 240s 硬上限的测试推进秒数
    static let belowHardBudgetAdvanceSeconds: TimeInterval = 185.0 // 超过旧 180s 阈值但低于新 240s 硬上限的测试推进秒数
    static let hardBudgetAdvanceSeconds: TimeInterval = 240.0 // 恰好触及 240s 硬上限的测试推进秒数
    static let hardBudgetOverAdvanceSeconds: TimeInterval = 245.0 // 超过 240s 硬上限的测试推进秒数

    static let qualityRound1Title: String = "质量闭环初稿 R1" // 第 1 轮沙箱草稿预期组件标题
    static let qualityRound2Title: String = "质量闭环精修 R2" // 第 2 轮沙箱草稿预期组件标题
    static let qualityRound3Title: String = "质量闭环终稿 R3" // 第 3 轮沙箱草稿预期组件标题
    static let qualityRound3PromotedTitle: String = "质量闭环晋升 M 终稿" // 第 3 轮晋升 M 尺寸后的预期组件标题
    static let qualityLoopPromptText: String = "做一个智能聚焦计时器仪表盘" // 触发新建沙箱微组件三轮自愈闭环的提示词样本
    static let qualityGateRequestId: String = "r-quality-gate" // 严格准入门禁测试使用的请求关联标识
    static let qualityNoVerifierRequestId: String = "r-quality-no-verifier" // 无离屏验证器降级直落盘测试使用的请求关联标识

    static let overlapUnlockedPreferredGrid = GridRect(x: 8, y: 0, w: 2, h: 2) // 与未锁定本地服务雷达重叠的首选测试网格
    static let overlapLockedAnchorGrid = GridRect(x: 0, y: 0, w: 2, h: 2) // 与已锁定活跃项目舱重叠的锁定冲突测试网格
    static let cleanRightRailPreferredGrid = GridRect(x: 8, y: 4, w: 2, h: 2) // 贴齐右轨且零侵入中央区的干净测试网格

    static let sizePromotionPromptHeader: String = "Size promotion allowed for final round" // 第 3 轮溢出尺寸晋升提示词标题片段
    static let sizePromotionMediumFragment: String = "Upgrade sizeHint to \"M\" (4x2)" // 第 3 轮允许由 S 晋升至 M 4x2 的提示词片段
    static let overflowClippingDetail: String = "Text clipped inside 2x2 card" // 模拟 2x2 卡片内容裁切溢出的 DOM 缺陷描述
    static let p0ContrastDefectDetail: String = "Hero label contrast drops below 2.5:1 on light wallpaper" // 模拟残留 P0 视觉对比度缺陷的描述文案
    static let p1DensityDefectDetail: String = "Spacing feels slightly cramped at top edge" // 模拟可修复 P1 视觉细节缺陷的描述文案
    static let round1VerifyingProgressFragment: String = "第 1/3 轮" // 第 1 轮视觉审校实时进度事件预期文案片段
    static let round2VerifyingProgressFragment: String = "第 2/3 轮" // 第 2 轮视觉审校实时进度事件预期文案片段
    static let round3VerifyingProgressFragment: String = "第 3/3 轮" // 第 3 轮视觉审校实时进度事件预期文案片段
    static let refiningProgressFragment: String = "自动精修" // 多轮看图自动精修进度事件预期文案片段

    static let dualModeVision70JSON: String = """
    {"overallScore":70,"passed":false,"summary":"局部留白略紧建议优化","defects":[{"widgetId":null,"severity":"P1","category":"spacing","description":"顶部间距略紧","suggestion":"增加 4px 顶边距"}]}
    """ // 用于验证单组件与整桌权重分流的 70 分视觉审校响应
    static let dualModeVision80JSON: String = """
    {"overallScore":80,"passed":false,"summary":"整体良好但距 85 分仍有打磨空间","defects":[{"widgetId":null,"severity":"P2","category":"typography","description":"副标题字重略轻","suggestion":"微调字重至 500"}]}
    """ // 单组件几何 100 融合得 84 分未达 85 门槛的视觉审校响应
    static let dualModeVision81JSON: String = """
    {"overallScore":81,"passed":true,"summary":"达到单组件 85 分视觉精品线","defects":[]}
    """ // 单组件几何 100 融合得 85 分恰好通过的视觉审校响应
    static let dualModeVision65JSON: String = """
    {"overallScore":65,"passed":false,"summary":"整桌层次距 82 分尚差一分","defects":[{"widgetId":null,"severity":"P2","category":"balance","description":"右轨略偏轻","suggestion":"微调高度"}]}
    """ // 整桌几何 100 融合得 81 分未达 82 门槛的视觉审校响应
    static let dualModeVision67JSON: String = """
    {"overallScore":67,"passed":true,"summary":"整桌达到 82 分通过线","defects":[]}
    """ // 整桌几何 100 融合得 82 分恰好通过的视觉审校响应

    static let visionScore40JSON: String = """
    {"overallScore":40,"passed":false,"summary":"首轮信息拥挤且层次模糊","defects":[{"widgetId":null,"severity":"P1","category":"hierarchy","description":"主数字不够突出","suggestion":"改用 .sd-hero-value 并放宽内边距"}]}
    """ // 单组件几何 100 融合得 52 分的 Round 1 低分视觉审校响应
    static let visionScore68JSON: String = """
    {"overallScore":68,"passed":false,"summary":"次轮层次改善但顶部仍显拥挤","defects":[{"widgetId":null,"severity":"P1","category":"spacing","description":"Spacing feels slightly cramped at top edge","suggestion":"增加 8px 顶部留白"}]}
    """ // 单组件几何 100 融合得 74 分的 Round 2 改进视觉审校响应
    static let visionScore86JSON: String = """
    {"overallScore":86,"passed":true,"summary":"液态玻璃层次通透且对比度优异","defects":[]}
    """ // 单组件几何 100 融合得 89 分的三轮达标视觉审校响应
    static let visionScore78JSON: String = """
    {"overallScore":78,"passed":false,"summary":"已达准入底线但未到 85 精品线","defects":[{"widgetId":null,"severity":"P2","category":"polish","description":"徽章间距略紧","suggestion":"微调横向间距"}]}
    """ // 单组件几何 100 融合得 82 分且零 P0 的软预算可收口视觉审校响应
    static let visionScore79JSON: String = """
    {"overallScore":79,"passed":false,"summary":"二轮结构清晰已达 83 分","defects":[{"widgetId":null,"severity":"P2","category":"polish","description":"副标可略增强","suggestion":"微调次级文本透明度"}]}
    """ // 单组件几何 100 融合得 83 分且零 P0 的单调择优保留版本审校响应
    static let visionScore72JSON: String = """
    {"overallScore":72,"passed":false,"summary":"尚未达到 80 分准入底线","defects":[{"widgetId":null,"severity":"P1","category":"contrast","description":"次级文案对比度偏弱","suggestion":"使用 --sd-text-primary 提升清晰度"}]}
    """ // 单组件几何 100 融合得 78 分低于 80 底线的视觉审校响应
    static let visionScore74JSON: String = """
    {"overallScore":74,"passed":false,"summary":"最高 79 分仍未达 80 准入底线","defects":[{"widgetId":null,"severity":"P1","category":"spacing","description":"Spacing feels slightly cramped at top edge","suggestion":"精简文案并调整留白"}]}
    """ // 单组件几何 100 融合得 79 分恰好低于 80 底线的视觉审校响应
    static let visionScore85WithP0JSON: String = """
    {"overallScore":85,"passed":false,"summary":"存在 P0 级文字不可读硬缺陷","defects":[{"widgetId":null,"severity":"P0","category":"contrast","description":"Hero label contrast drops below 2.5:1 on light wallpaper","suggestion":"改用高对比语义前景色变量"}]}
    """ // 自报高分但残留 P0 硬缺陷必须被门禁拒收的视觉审校响应

    static let qualityRound1DraftJSON: String = """
    {
      "title": "质量闭环初稿 R1",
      "renderMode": "sandbox",
      "sizeHint": "S",
      "capabilities": { "subscriptions": ["system.time"], "actions": ["copy_text"], "storage": false },
      "spec": null,
      "sandboxHtml": "<div class=\\"sd-widget-root\\"><span id=\\"v1\\" class=\\"sd-hero-value\\">25:00</span></div>\
    <script>window.SmartDesktop.subscribe('system.time',function(t){document.getElementById('v1').textContent=t.isoDate;});</script>",
      "rationale": "Round 1 draft."
    }
    """ // 第 1 轮质量闭环测试使用的安全 S 尺寸沙箱草稿 JSON
    static let qualityRound2DraftJSON: String = """
    {
      "title": "质量闭环精修 R2",
      "renderMode": "sandbox",
      "sizeHint": "S",
      "capabilities": { "subscriptions": ["system.time"], "actions": ["copy_text"], "storage": false },
      "spec": null,
      "sandboxHtml": "<div class=\\"sd-widget-root\\"><span id=\\"v2\\" class=\\"sd-hero-value\\">24:59</span></div>\
    <script>window.SmartDesktop.subscribe('system.time',function(t){document.getElementById('v2').textContent=t.isoDate;});</script>",
      "rationale": "Round 2 visual refinement."
    }
    """ // 第 2 轮质量闭环测试使用的安全 S 尺寸沙箱精修草稿 JSON
    static let qualityRound3DraftJSON: String = """
    {
      "title": "质量闭环终稿 R3",
      "renderMode": "sandbox",
      "sizeHint": "S",
      "capabilities": { "subscriptions": ["system.time"], "actions": ["copy_text"], "storage": false },
      "spec": null,
      "sandboxHtml": "<div class=\\"sd-widget-root\\"><span id=\\"v3\\" class=\\"sd-hero-value\\">90+</span></div>\
    <script>window.SmartDesktop.subscribe('system.time',function(t){document.getElementById('v3').textContent=t.isoDate;});</script>",
      "rationale": "Round 3 final polished widget."
    }
    """ // 第 3 轮质量闭环测试使用的安全 S 尺寸沙箱终稿 JSON
    static let qualityRound3PromotedMediumDraftJSON: String = """
    {
      "title": "质量闭环晋升 M 终稿",
      "renderMode": "sandbox",
      "sizeHint": "M",
      "capabilities": { "subscriptions": ["system.time"], "actions": ["copy_text"], "storage": false },
      "spec": null,
      "sandboxHtml": "<div class=\\"sd-widget-root\\"><div class=\\"sd-scroll\\"><span id=\\"vm\\" class=\\"sd-hero-value\\">M 4x2</span></div></div>\
    <script>window.SmartDesktop.subscribe('system.time',function(t){document.getElementById('vm').textContent=t.isoDate;});</script>",
      "rationale": "Round 3 promoted to M 4x2 to eliminate overflow."
    }
    """ // 第 3 轮溢出晋升至 M 尺寸 4x2 的安全沙箱终稿 JSON
}
