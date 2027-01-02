// 扩展 AppUITestConstants 收口阶段三路径安全守卫与字节大小格式化回归常量。
import Foundation

/// 扩展原生应用测试常量以集中管理阶段三回归夹具值。
extension AppUITestConstants {
    static let phase3GuardTempPrefix: String = "sd-p3-path-guard-" // 路径包含守卫回归临时目录前缀
    static let phase3RootDirName: String = "root" // 受控根目录名称
    static let phase3PrefixSiblingDirName: String = "root-sibling" // 构造同前缀兄弟目录碰撞测试的目录名
    static let phase3NestedSubdirName: String = "nested" // 受控根目录内合法嵌套子目录名
    static let phase3NestedFileName: String = "asset.png" // 受控根目录内合法嵌套文件名
    static let phase3SecretFileName: String = "secret.txt" // 受控根目录外受保护目标文件名
    static let phase3SymlinkFileName: String = "escape-link.txt" // 指向根目录外部文件的符号链接名
    static let phase3SamplePayload: String = "ok" // 测试临时文件写入占位内容
    static let phase3NegativeBytes: Int64 = -512 // 验证负字节值钳制至最小 1 KB 的输入
    static let phase3ZeroBytes: Int64 = 0 // 验证零字节值格式化为 1 KB 的输入
    static let phase3SmallBytes: Int64 = 2_048 // 验证常规 KB 区间格式化的 2 KB 输入
    static let phase3OneMegabyteBytes: Int64 = 1_048_576 // 验证 MB 临界值格式化为 1.0 MB 的输入
    static let phase3MultiMegabyteBytes: Int64 = 2_621_440 // 验证多兆字节格式化为 2.5 MB 的输入
    static let phase3ExpectedMinKBText: String = "1 KB" // 零与负字节输入对应的预期文案
    static let phase3ExpectedSmallKBText: String = "2 KB" // 2048 字节对应的预期 KB 文案
    static let phase3ExpectedOneMBText: String = "1.0 MB" // 1 MiB 对应的预期 MB 文案
    static let phase3ExpectedMultiMBText: String = "2.5 MB" // 2.5 MiB 对应的预期 MB 文案
}
