// 扩展 CoreTestConstants 收口单组件聚焦美学评估与中央呼吸区解除误杀测试常量。
import Foundation

/// 扩展核心领域测试常量以覆盖单组件中央呼吸区不封顶、越界重叠封顶与整桌保底场景。
extension CoreTestConstants {
    static let focusedCenterWidgetId: String = "w-focused-center" // 聚焦在中央呼吸区测试组件的唯一标识
    static let focusedOutOfBoundsWidgetId: String = "w-focused-oob" // 聚焦且超出网格边界测试组件的唯一标识
    static let focusedOverlapWidgetId: String = "w-focused-overlap" // 聚焦且与右轨发生重叠测试组件的唯一标识
    static let focusedCenterX: Int = 4 // 中央呼吸区聚焦测试组件起始列索引
    static let focusedCenterY: Int = 2 // 中央呼吸区聚焦测试组件起始行索引
    static let focusedCenterW: Int = 4 // 中央呼吸区聚焦测试组件宽度格数
    static let focusedCenterH: Int = 2 // 中央呼吸区聚焦测试组件高度格数
    static let focusedOverlapX: Int = 6 // 与右轨八至十一列发生碰撞的聚焦组件起始列
    static let focusedBottomRowY: Int = 5 // 占满左右双轨时底层三行卡片的起始行坐标
    static let focusedBottomRowH: Int = 3 // 占满左右双轨时底层卡片的高度格数
    static let focusedMidRowY: Int = 3 // 占满左右双轨时中层卡片的起始行坐标
    static let focusedTopRowH: Int = 3 // 占满左右双轨时顶层卡片的高度格数
    static let focusedStandardRowH: Int = 2 // 占满左右双轨时中层标准卡片的高度格数
    static let focusedRailWidth: Int = 4 // 标准左右轨道四列卡片宽度格数
    static let focusedBreathingKeyword: String = "中央壁纸呼吸区" // 中央呼吸区扣分提示预期包含的关键字
    static let focusedOutOfBoundsKeyword: String = "超出" // 越界硬缺陷提示预期包含的关键字
    static let focusedOverlapKeyword: String = "重叠" // 重叠硬缺陷提示预期包含的关键字
    static let focusedDefaultPriority: Double = 0.85 // 聚焦美学测试组件使用的默认优先级分值
    static let focusedDefaultVersion: Int = 1 // 聚焦美学测试组件使用的默认初始版本号
    static let focusedNotePlaceholder: String = "note" // 聚焦美学测试内置便签模板占位文本
}
