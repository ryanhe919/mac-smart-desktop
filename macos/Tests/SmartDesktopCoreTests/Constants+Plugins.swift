// 扩展 CoreTestConstants 定义 Rust 插件领域模型、主题校验、SQLite V2 迁移与偏好兼容测试常量。
import Foundation

/// 扩展核心测试常量以收口 Rust 插件核心模型与数据库无损迁移测试夹具。
extension CoreTestConstants {
    static let pluginSampleId: String = "gpu-thermal" // 合法 Rust 插件唯一标识符测试夹具
    static let pluginOtherId: String = "cpu-load" // 用于验证跨插件前缀拦截的另一合法插件标识
    static let pluginSampleTopic: String = "plugin.gpu-thermal.metrics" // 合法 Rust 插件信号主题测试夹具
    static let pluginOtherTopic: String = "plugin.cpu-load.metrics" // 归属其他插件的合法信号主题测试夹具
    static let pluginSampleName: String = "GPU Thermal Monitor" // 插件摘要测试展示名称
    static let pluginSampleDesc: String = "Collects Apple Silicon temperature and wattage." // 插件摘要测试简介
    static let pluginSampleVersion: String = "1.0.0" // 插件摘要测试版本号
    static let pluginSampleIntervalMs: Int = 2_000 // 插件摘要测试采样间隔毫秒数
    static let pluginSampleHash: String = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef" // 合法 64 位小写 SHA-256 摘要
    static let pluginInvalidHashUpper: String = "0123456789ABCDEF0123456789abcdef0123456789abcdef0123456789abcdef" // 含大写字符的非法哈希负例
    static let pluginSampleRustcPath: String = "/Users/dev/.cargo/bin/rustc" // 模拟探测到的 rustc 绝对路径
    static let pluginSampleRustcVersion: String = "rustc 1.84.0 (mock)" // 模拟探测到的 rustc 版本横幅
    static let pluginSampleCargoPath: String = "/Users/dev/.cargo/bin/cargo" // 模拟探测到的 cargo 绝对路径
    static let pluginSampleCargoVersion: String = "cargo 1.84.0 (mock)" // 模拟探测到的 cargo 版本横幅
    static let pluginSampleTsMs: Int64 = 1_798_516_950_000 // 插件编解码与迁移测试固定毫秒时间戳
    static let pluginLegacyWidgetId: String = "w-legacy-v1-note" // V1 旧库预置小组件主键标识
    static let pluginLegacyWidgetTitle: String = "Legacy V1 Note" // V1 旧库预置小组件标题
    static let pluginBoundWidgetId: String = "w-bound-rust-01" // V2 新库绑定 Rust 插件的沙箱组件标识
    static let pluginBoundWidgetTitle: String = "GPU 温度" // V2 新库绑定 Rust 插件的沙箱组件标题
    static let pluginMigrationDirPrefix: String = "smartdesktop-v1-v2-migration-" // V1 到 V2 迁移测试临时目录前缀
    static let pluginMigrationDBFile: String = "legacy-v1.db" // V1 到 V2 迁移测试临时数据库文件名
    static let pluginTempCValue: Double = 54.5 // 插件信号帧测试温度数值
    static let pluginInvalidIds: [String] = [
        "",
        "a",
        "1bad-id",
        "GpuThermal",
        "bad.dot",
        "../escape",
        "a" + String(repeating: "b", count: 32),
    ] // 应被 PluginSignalTopicValidator 拒绝的非法 PluginId 样本列表
    static let pluginInvalidTopics: [String] = [
        "plugin.a.b",
        "system.gpu-thermal.metrics",
        "plugin.GpuThermal.metrics",
        "plugin.gpu-thermal.Metrics",
        "plugin.gpu-thermal",
        "plugin.gpu-thermal.m.extra",
        "plugin.gpu-thermal." + String(repeating: "x", count: 60),
    ] // 应被 PluginSignalTopicValidator 拒绝的非法 PluginSignalTopic 样本列表
    static let pluginsTableName: String = "plugins" // Migration v4 新建插件持久化表名
    static let pluginAppearanceColumnName: String = "appearance_json" // Migration v4 为 widgets 表新增的外观配置列名
    static let pluginExpectedTableColumns: [String] = [
        "id",
        "approval_state",
        "enabled",
        "config_json",
        "interval_override",
        "approved_sha256",
        "active_snapshot_id",
        "last_error",
        "last_signal_at",
        "created_at",
        "updated_at",
    ] // Migration v4 plugins 表的完整期望列清单
    static let pluginV4MigrationDirPrefix: String = "smartdesktop-v3-v4-migration-" // V3 到 V4 迁移测试临时目录前缀
    static let pluginV4MigrationDBFile: String = "legacy-v3.db" // V3 到 V4 迁移测试临时数据库文件名
    static let pluginV3LegacyWidgetId: String = "w-legacy-v3-note" // V3 旧库预置小组件主键标识
    static let pluginV3LegacyMemoryKey: String = "v3_pref" // V3 旧库预置用户记忆键名
    static let pluginV3LegacyMemoryVal: String = "compact" // V3 旧库预置用户记忆值
    static let pluginCustomConfigJSON: String = #"{"threshold":75}"# // 插件持久化自定义配置 JSON 测试夹具
    static let pluginSnapshotIdSample: String = "1798516950000-01234567" // 插件持久化快照标识测试夹具
    static let pluginLastErrorSample: String = "transient timeout" // 插件持久化最近错误测试夹具
    static let pluginIntervalOverrideMs: Int = 5_000 // 插件持久化采样间隔覆盖值测试夹具
    static let pluginLegacyUpdatedTsMs: Int64 = 1_798_516_959_000 // 历史状态文件更新时间戳测试夹具
    static let pluginInvalidDirName: String = "InvalidDirName" // 迁移扫描时应跳过的非法插件目录名
    static let pluginPortableSysrootPath: String = "/Applications/SmartDesktop.app/Contents/Helpers/rust-toolchain" // 测试便携工具链 sysroot 示例路径
    static let pluginPortableLinkerPath: String = "/Applications/SmartDesktop.app/Contents/Helpers/rust-toolchain/bin/sd-darwin-ld" // 测试便携工具链链接器示例路径
}
