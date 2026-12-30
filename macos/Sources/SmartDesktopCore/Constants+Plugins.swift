// 扩展 SmartDesktopCore 常量集合以收口 Rust 插件标识、主题校验、目录与迁移常量。
import Foundation

/// 扩展 CoreConstants 统一管理 Rust 插件扩展体系与数据库增量迁移常量。
public extension CoreConstants {
    static let pluginIdRegexPattern: String = "^[a-z][a-z0-9_-]{1,31}$" // Rust 插件唯一标识正则模式
    static let pluginSignalTopicRegexPattern: String =
        "^plugin\\.[a-z][a-z0-9_-]{1,31}\\.[a-z][a-z0-9_-]{1,31}$" // 插件信号主题命名空间校验正则
    static let pluginSignalTopicPrefix: String = "plugin." // 插件动态信号主题固定前缀
    static let pluginSignalTopicMinLength: Int = 12 // 插件信号主题允许的最小字符长度
    static let pluginSignalTopicMaxLength: Int = 72 // 插件信号主题允许的最大字符长度
    static let pluginIdMaxLength: Int = 64 // 插件唯一标识允许的最大字符长度
    static let pluginMinIntervalMs: Int = 500 // 插件采样间隔与限流窗口的最小毫秒下限
    static let pluginMaxIntervalMs: Int = 3_600_000 // 插件名义采样间隔的最大毫秒上限
    static let pluginDefaultIntervalMs: Int = 3_000 // 未显式指定时插件的默认采样间隔毫秒数
    static let pluginMaxNameLength: Int = 80 // 插件展示名称最大字符长度
    static let pluginMaxDescriptionLength: Int = 240 // 插件功能简介最大字符长度
    static let pluginMaxVersionLength: Int = 32 // 插件语义版本号最大字符长度
    static let pluginDefaultVersion: String = "1.0.0" // 新生成 Rust 插件使用的默认语义版本号
    static let pluginMaxSourcePreviewLength: Int = 16_384 // 授权预览卡片允许携带的最大源码字符长度
    static let pluginMaxLastErrorLength: Int = 500 // 插件脱敏诊断错误信息允许保留的最大字符长度
    static let pluginMaxFilesystemPaths: Int = 16 // 插件权限清单最多声明的只读文件系统路径条数
    static let pluginMaxPathLength: Int = 512 // 插件权限路径与工具链可执行路径最大字符长度
    static let pluginSHA256HexLength: Int = 64 // 插件源码 SHA-256 小写十六进制摘要固定字符长度
    static let pluginSHA256RegexPattern: String = "^[a-f0-9]{64}$" // 插件源码 SHA-256 哈希格式正则
    static let rustupInstallHint: String =
        "curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh" // 未安装 Rust 工具链时展示的标准安装指令
    static let pluginsDirectoryName: String = "Plugins" // 应用数据目录下存放 Rust 插件的子目录名称
    static let sqliteSchemaVersionV2: Int32 = 2 // SQLite 增量补充 widgets.plugin_id 列后的架构版本号
}
