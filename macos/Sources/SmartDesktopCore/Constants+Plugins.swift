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
    static let rustToolchainDirectoryName: String = "Toolchain" // 应用数据目录下存放托管 Rust 工具链的子目录名称
    static let rustToolchainMissingCLTDiagnostic: String =
        "检测到系统 rustc，但缺少 Xcode 命令行链接器（clang/SDK）；请启用 SmartDesktop 内置托管工具链或安装 Xcode CLT。" // 仅检测到系统 rustc 但缺少真实 Xcode CLT 时的诊断提示
    static let rustToolchainDiagnosticMaxLength: Int = 500 // 工具链诊断说明文本允许保留的最大字符长度
    static let pluginsDirectoryName: String = "Plugins" // 应用数据目录下存放 Rust 插件的子目录名称
    static let sqliteSchemaVersionV2: Int32 = 2 // SQLite 增量补充 widgets.plugin_id 列后的架构版本号
    static let sqliteSchemaVersionV4: Int32 = 4 // SQLite 新增 plugins 表与 widgets.appearance_json 列后的架构版本号
    static let pluginLegacyStateFileName: String = "plugin-state.json" // 历史单插件目录持久化状态文件名
    static let pluginLegacyStateMigratedSuffix: String = ".migrated" // 历史插件状态文件迁移完成后的归档后缀
    static let pluginDefaultConfigJSON: String = "{}" // 插件持久化配置默认空 JSON 对象文本
    static let pluginCommandNameRegexPattern: String = "^[a-z][a-z0-9_-]{0,31}$" // 插件双向指令名称合法正则模式
    static let pluginCommandMinTimeoutMs: Int = 500 // 插件双向指令允许的最小超时毫秒下限
    static let pluginCommandMaxTimeoutMs: Int = 30_000 // 插件双向指令允许的最大超时毫秒硬上限
    static let pluginCommandDefaultTimeoutMs: Int = 10_000 // 插件双向指令未显式指定时的默认超时毫秒数
    static let pluginLogsMinLimit: Int = 1 // plugin.getLogs 允许请求的最小日志行数下限
    static let pluginLogsMaxLimit: Int = 200 // plugin.getLogs 允许请求的最大日志行数上限
    static let pluginLogsDefaultLimit: Int = 50 // plugin.getLogs 未指定行数时的默认返回条数
    static let pluginSnapshotIdMaxLength: Int = 128 // plugin.rollback 快照标识符允许的最大字符长度
    static let pluginSnapshotCountMin: Int = 0 // 插件摘要快照计数对外契约允许的最小值
    static let pluginSnapshotCountMax: Int = 10 // 插件摘要快照计数对外契约允许的最大值
    static let pluginFieldKeyMaxLength: Int = 64 // 插件字段规格键名允许的最大字符长度
    static let pluginFieldLabelMaxLength: Int = 80 // 插件字段与指令展示标签的最大字符长度
    static let pluginFieldDescMaxLength: Int = 240 // 插件字段与指令说明文本允许的最大字符长度
    static let pluginContractNormalizedLogPrefix: String =
        "Normalized plugin summary fields to satisfy Bridge contract" // 插件摘要字段契约规范化告警日志固定前缀
    static let pluginContractAdjustmentSeparator: String = "; " // 合并多条插件契约规范化诊断项使用的分隔符
    static let pluginContractFieldConfigSchema: String = "configSchema" // 插件配置规格列表的契约字段路径标识
    static let pluginContractFieldParamsSchemaSuffix: String = ".paramsSchema" // 插件指令参数规格列表的契约字段路径后缀
    static let pluginProtocolVersionV1: Int = 1 // 单向只读标准输出 NDJSON v1 协议版本号
    static let pluginProtocolVersionV2: Int = 2 // 双向交互 NDJSON-RPC v2 协议版本号
}
