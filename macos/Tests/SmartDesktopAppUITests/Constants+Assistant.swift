// 扩展 AppUITestConstants 定义对话助手 Bridge 路由与单组件离屏裁剪测试统一常量。
import CoreGraphics
import Foundation

/// 扩展原生外壳测试常量以收口对话助手 RPC 边界校验与单组件离屏裁剪计算夹具常量。
extension AppUITestConstants {
    static let reqAssistantSendId: String = "req-asst-send-1" // assistant.sendMessage 请求标识
    static let reqAssistantUndoId: String = "req-asst-undo-1" // assistant.undoTurn 请求标识
    static let reqAssistantResetId: String = "req-asst-reset-1" // assistant.resetSession 请求标识
    static let assistantSessionId: String = "sess-bridge-01" // 桥接测试对话会话标识
    static let assistantTurnId: String = "turn-bridge-01" // 桥接测试轮次标识
    static let assistantValidMessage: String = "只保留时钟并清理其余组件" // 合法对话消息测试样本
    static let assistantReplyText: String = "已完成处理" // 桥接模拟助手返回的回复文本
    static let assistantUndoReplyText: String = "已撤销上一轮改动" // 桥接模拟助手返回的撤销文案
    static let assistantOverlongSessionLen: Int = 129 // 超出 128 字符上限的非法会话标识长度
    static let assistantExpectedSendEnvelopes: Int = 4 // 两条进度事件、一条快照事件加一条响应的封包总数
    static let assistantExpectedUndoEnvelopes: Int = 1 // 仅回传直接携带 snapshot 的单条撤销响应封包总数
    static let cropViewportWidth: CGFloat = 1280.0 // 离屏单组件裁剪测试基准视口宽度
    static let cropViewportHeight: CGFloat = 800.0 // 离屏单组件裁剪测试基准视口高度
    static let cropPaddingPx: CGFloat = 16.0 // 离屏单组件特写裁剪四周留白像素
    static let cropInteriorX: CGFloat = 100.0 // 内部常规组件裁剪原始横坐标
    static let cropInteriorY: CGFloat = 120.0 // 内部常规组件裁剪原始纵坐标
    static let cropInteriorW: CGFloat = 300.0 // 内部常规组件裁剪原始宽度
    static let cropInteriorH: CGFloat = 200.0 // 内部常规组件裁剪原始高度
    static let cropNearOriginX: CGFloat = 6.0 // 紧邻左上角触发零位夹紧的原始横坐标
    static let cropNearOriginY: CGFloat = 8.0 // 紧邻左上角触发零位夹紧的原始纵坐标
    static let cropNearEdgeX: CGFloat = 1000.0 // 紧邻右下角触发边界夹紧的原始横坐标
    static let cropNearEdgeY: CGFloat = 620.0 // 紧邻右下角触发边界夹紧的原始纵坐标
    static let cropCollapsedSizePx: CGFloat = 8.0 // 低于 16 像素最小合法尺寸的坍塌边长
    static let cropTargetWidgetId: String = "w-target-clock" // DOM 缺陷过滤测试目标组件标识
    static let cropOtherWidgetId: String = "w-other-ports" // DOM 缺陷过滤测试其他组件标识
    static let cropUnrelatedWidgetId: String = "w-unrelated-note" // DOM 缺陷过滤测试无关组件标识
}
