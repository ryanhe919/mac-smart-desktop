// 扩展 CoreTestConstants 定义悬停外扩热区判定与规划器状态清零防复活回归测试常量。
import Foundation

/// 扩展核心测试常量以收口热区 1.02 倍外扩几何参数与规划器错误清零夹具常量。
extension CoreTestConstants {
    static let hoverBaseX: Double = 100.0 // 悬停外扩基准热区左上横坐标像素
    static let hoverBaseY: Double = 200.0 // 悬停外扩基准热区左上纵坐标像素
    static let hoverBaseWidth: Double = 300.0 // 悬停外扩基准热区宽度像素（单边 0.01 倍加 2pt 等于 5pt）
    static let hoverBaseHeight: Double = 200.0 // 悬停外扩基准热区高度像素（单边 0.01 倍加 2pt 等于 4pt）
    static let hoverExpectedExpandX: Double = 5.0 // 300pt 宽卡片在 1.02 倍外扩加 2pt 滞回后的水平单边外扩值
    static let hoverExpectedExpandY: Double = 4.0 // 200pt 高卡片在 1.02 倍外扩加 2pt 滞回后的垂直单边外扩值
    static let hoverEdgeInsideEpsilon: Double = 0.5 // 紧贴外扩边界内侧的合法容差像素
    static let hoverEdgeOutsideEpsilon: Double = 0.5 // 紧贴外扩边界外侧应判未命中的越界像素
    static let plannerStaleErrorReqId: String = "req-stale-err-1" // 模拟残留旧错误规划器状态关联请求标识
    static let plannerStaleErrorMsg: String = "模型响应超时，请稍后重试" // 模拟残留旧错误规划器状态文案
}
