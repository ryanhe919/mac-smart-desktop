// 扩展 CoreTestConstants 收口阶段三哈希工具、系统时间时区格式化与状态服务边界回归常量。
import Foundation

/// 扩展核心领域测试常量以集中管理阶段三回归验证夹具。
extension CoreTestConstants {
    static let phase3FNVSampleA: String = "/Users/dev/workspace/alpha" // 验证 FNV-1a 确定性哈希的样本路径甲
    static let phase3FNVSampleB: String = "/Users/dev/workspace/beta" // 验证 FNV-1a 抗碰撞差异的样本路径乙
    static let phase3FNVExpectedLength: Int = 16 // FNV-1a 64 位小写十六进制哈希固定字符长度
    static let phase3SHA256Input: String = "abc" // 验证标准 SHA-256 摘要输出的经典输入文本
    static let phase3SHA256ExpectedLower: String = "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad" // 输入 abc 的标准 64 位小写 SHA-256 摘要
    static let phase3SHA256ExpectedUpper: String = "BA7816BF8F01CFEA414140DE5DAE2223B00361A396177A9CB410FF61F20015AD" // 输入 abc 的 64 位大写 SHA-256 摘要样本
    static let phase3SHA256InvalidChar: String = "ga7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad" // 含非法非十六进制字符 g 的 64 位字符串负例
    static let phase3SHA256ShortHex: String = "ba7816bf8f01cfea" // 长度不足 64 位的十六进制字符串负例
    static let phase3RolloverDateSeconds: TimeInterval = 1_798_576_200.0 // 跨时区日期翻转基准秒数（2026-12-29T20:30:00Z）
    static let phase3RolloverDateMs: Int64 = 1_798_576_200_000 // 跨时区日期翻转基准毫秒时间戳
    static let phase3UTCIdentifier: String = "GMT" // 零偏移标准时区规范标识
    static let phase3ShanghaiIdentifier: String = "Asia/Shanghai" // 东八区上海时区标识
    static let phase3NewYorkIdentifier: String = "America/New_York" // 西五区纽约时区标识
    static let phase3ExpectedUTCDate: String = "2026-12-29" // 基准时刻在 UTC 下的预期公历日期
    static let phase3ExpectedShanghaiDate: String = "2026-12-30" // 基准时刻在东八区跨日后的预期公历日期
    static let phase3ExpectedNewYorkDate: String = "2026-12-29" // 基准时刻在纽约时区下的预期公历日期
    static let phase3BlockerTopId: String = "w-p3-blocker-top" // 填满上半屏的锁定占位组件标识
    static let phase3BlockerBottomId: String = "w-p3-blocker-bottom" // 填满下半屏的锁定占位组件标识
    static let phase3ArchivedTargetId: String = "w-p3-archived-restore" // 验证满屏锁定时恢复失败的归档组件标识
    static let phase3SampleSandboxHTML: String = "<div>p3</div>" // 阶段三回归测试最小沙箱 HTML 样本
}
