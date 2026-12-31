// 扩展 AppUITestConstants 定义原生设置页偏好记忆状态同步与离屏沙箱健康体检脚本测试常量。
import Foundation

/// 扩展应用壳测试常量以收口 SettingsViewModel 记忆交互与离屏 DOM 探针契约断言常量。
extension AppUITestConstants {
    static let memoryTestKeyA: String = "theme_density" // 设置页记忆测试首条偏好键名
    static let memoryTestValueA: String = "偏爱紧凑深色信息流" // 设置页记忆测试首条偏好值
    static let memoryTestKeyB: String = "default_ide" // 设置页记忆测试次条偏好键名
    static let memoryTestValueB: String = "Cursor" // 设置页记忆测试次条偏好值
    static let memoryTestTimestampMs: Int64 = 1_798_900_000_000 // 设置页记忆测试固定毫秒时间戳
    static let memoryTestDeleteErrorMsg: String = "模拟删除偏好失败" // 模拟单条删除失败抛出的错误文案
    static let memoryTestClearErrorMsg: String = "模拟清空偏好失败" // 模拟清空偏好失败抛出的错误文案
    static let inspectScriptSandboxHostSelector: String = "[data-sandbox-host]" // 离屏脚本定位沙箱宿主容器的属性选择器
    static let inspectScriptSandboxErrorAttr: String = "data-sandbox-error" // 离屏脚本读取沙箱运行期报错信息的属性名
    static let inspectScriptSandboxBlankAttr: String = "data-sandbox-blank" // 离屏脚本读取沙箱空白渲染标记的属性名
    static let inspectScriptSandboxOverflowAttr: String = "data-sandbox-overflow" // 离屏脚本读取沙箱内容溢出标记的属性名
    static let inspectScriptRuntimeErrorKind: String = "'sandbox_runtime_error'" // 离屏脚本输出的运行期异常缺陷类型字面量
    static let inspectScriptBlankRenderKind: String = "'blank_render'" // 离屏脚本输出的空白渲染缺陷类型字面量
    static let inspectScriptOverflowKind: String = "'overflow_clipping'" // 离屏脚本输出的内容溢出缺陷类型字面量
}
