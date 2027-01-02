// 扩展 CoreTestConstants 定义插件摘要契约边界规范化回归测试夹具与边界常量。
import Foundation

/// 扩展核心测试常量以收口 PluginContractNormalizer 与 RustPluginSummary 边界测试夹具。
extension CoreTestConstants {
    static let normalizerAgentOfficeId: String = "agent-office" // 复现真实超长简介场景的插件标识夹具
    static let normalizerAgentOfficeName: String = "Agent Office Monitor" // 复现场景使用的标准插件展示名称
    static let normalizerAgentOfficeTopic: String = "plugin.agent-office.agents" // 复现场景使用的合法插件信号主题
    static let normalizerAgentOfficeDescPrefix: String =
        "Tracks active local Claude Code, Codex, and Orca agent workstreams across open workspaces in real time. " // 超长简介前半段合法文本
    static let normalizerAgentOfficeDescLength: Int = 244 // 复现 agent-office 越界简介触发截断的 244 字符长度
    static let normalizerOverlongNameLength: Int = 96 // 超出 80 字符上限的插件名称测试长度
    static let normalizerOverlongVersionLength: Int = 44 // 超出 32 字符上限的语义版本号测试长度
    static let normalizerBlankText: String = "   \n\t  " // 验证空值与纯空白级联回退使用的空白文本夹具
    static let normalizerPaddedName: String = "  Agent Office  " // 带首尾空白待裁剪的插件名称夹具
    static let normalizerTrimmedName: String = "Agent Office" // 裁剪首尾空白后的预期插件名称

    static let normalizerIntervalTooLow: Int = 100 // 低于 500ms 下限待钳位的采样间隔测试值
    static let normalizerIntervalTooHigh: Int = 9_999_999 // 高于 3_600_000ms 上限待钳位的采样间隔测试值
    static let normalizerSnapshotCountTooLow: Int = -3 // 低于 0 下限待钳位的快照计数测试值
    static let normalizerSnapshotCountTooHigh: Int = 42 // 高于 10 上限待钳位的快照计数测试值
    static let normalizerOverlongPreviewLength: Int = 16_500 // 超出 16384 字符上限的源码预览测试长度
    static let normalizerOverlongLastErrorLength: Int = 540 // 超出 500 字符上限的错误信息测试长度

    static let normalizerPaddedFirstPath: String = "  /Users/dev/workspace/alpha  " // 含首尾空白的首条只读路径测试夹具
    static let normalizerCleanFirstPath: String = "/Users/dev/workspace/alpha" // 去除空白后预期保留的首条只读路径
    static let normalizerLongPathPrefixA: String = "/Users/dev/long-a/" // 用于构造超 512 字符路径 A 的前缀
    static let normalizerLongPathPrefixB: String = "/Users/dev/long-b/" // 用于构造超 512 字符路径 B 的前缀
    static let normalizerLongPathExtraLength: Int = 24 // 超出 512 字符上限的附加后缀长度
    static let normalizerCollisionSuffixA: String = "-tail-one" // 截断后与前一条路径碰撞的后缀样本一
    static let normalizerCollisionSuffixB: String = "-tail-two" // 截断后与前一条路径碰撞的后缀样本二
    static let normalizerExtraUniquePathCount: Int = 18 // 确保去重后总数超过 16 条的附加唯一路径数量
    static let normalizerIndexedPathPrefix: String = "/Users/dev/projects/p-" // 批量构造唯一测试路径使用的公共前缀

    static let normalizerInvalidCommandNames: [String] = [
        "",
        "BadCmd",
        "1start",
        "has space",
    ] // 应被规范化过滤丢弃的非法插件指令名集合
    static let normalizerValidCommandRefresh: String = "refresh" // 合法双向指令名刷新测试夹具
    static let normalizerValidCommandReset: String = "reset_state" // 合法双向指令名重置测试夹具
    static let normalizerCommandTimeoutTooLow: Int = 100 // 低于 500ms 下限待钳位的指令超时测试值
    static let normalizerCommandTimeoutTooHigh: Int = 99_999 // 高于 30_000ms 上限待钳位的指令超时测试值
    static let normalizerCommandTimeoutValid: Int = 5_000 // 合法区间内保持不变的指令超时测试值
    static let normalizerOverlongFieldKeyLength: Int = 72 // 超出 64 字符上限的字段键名测试长度
    static let normalizerOverlongFieldLabelLength: Int = 95 // 超出 80 字符上限的字段标签测试长度
    static let normalizerOverlongFieldDescLength: Int = 260 // 超出 240 字符上限的字段说明测试长度
    static let normalizerParamKeyValid: String = "mode" // 合法指令参数字段键名夹具
    static let normalizerParamLabelValid: String = "Run Mode" // 合法指令参数字段标签夹具
    static let normalizerParamDescValid: String = "Select execution cadence." // 合法指令参数字段说明夹具
    static let normalizerOptionFast: String = "fast" // 枚举字段保留的合法选项值一
    static let normalizerOptionSlow: String = "slow" // 枚举字段保留的合法选项值二
    static let normalizerConfigKeyValid: String = "threshold" // 合法配置字段键名夹具
    static let normalizerConfigLabelValid: String = "Alert Threshold" // 合法配置字段标签夹具
    static let normalizerConfigDescValid: String = "Triggers warning above threshold." // 合法配置字段说明夹具
    static let normalizerConfigMin: Double = 1.0 // 配置数值字段合法下限夹具
    static let normalizerConfigMax: Double = 100.0 // 配置数值字段合法上限夹具
    static let normalizerConfigDefault: Double = 75.0 // 配置数值字段合法默认值夹具
    static let normalizerFillCharA: String = "a" // 构造定长文本夹具使用的填充字符 a
    static let normalizerFillCharB: String = "b" // 构造定长文本夹具使用的填充字符 b
    static let normalizerFillCharD: String = "d" // 构造定长文本夹具使用的填充字符 d
    static let normalizerFillCharE: String = "e" // 构造定长文本夹具使用的填充字符 e
    static let normalizerFillCharK: String = "k" // 构造定长文本夹具使用的填充字符 k
    static let normalizerFillCharL: String = "l" // 构造定长文本夹具使用的填充字符 l
    static let normalizerFillCharN: String = "n" // 构造定长文本夹具使用的填充字符 n
    static let normalizerFillCharP: String = "p" // 构造定长文本夹具使用的填充字符 p
    static let normalizerFillCharV: String = "v" // 构造定长文本夹具使用的填充字符 v
}
