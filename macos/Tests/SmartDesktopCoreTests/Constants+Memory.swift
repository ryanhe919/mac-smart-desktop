// 扩展 CoreTestConstants 定义 SQLite v3 迁移与本地用户偏好记忆测试使用的统一常量。
import Foundation

/// 扩展核心测试常量以收口 SQLite v3 与 UserMemoryRepository 单元测试夹具常量。
extension CoreTestConstants {
    static let memoryMigrationDirPrefix: String = "smartdesktop-memory-v3-test-" // V3 迁移与记忆持久化测试临时目录前缀
    static let memoryMigrationDBFile: String = "memory-v3.db" // V3 迁移与记忆持久化测试数据库文件名
    static let memoryLegacyV2WidgetId: String = "w-legacy-v2-note" // 验证 V2 升 V3 无损保留的预置组件标识
    static let memoryLegacyV2PluginId: String = "gpu-metrics" // 验证 V2 升 V3 无损保留的插件标识
    static let memoryTableName: String = "user_memories" // 本地偏好记忆 SQLite 目标表名
    static let memoryIndexName: String = "idx_user_memories_updated" // 本地偏好记忆更新时间索引名
    static let memorySampleKeyA: String = "theme_style" // 偏好记忆 CRUD 测试首个键名
    static let memorySampleValueA: String = "极简深色高信息密度" // 偏好记忆 CRUD 测试首个值
    static let memorySampleValueAUpdated: String = "紧凑浅色 Liquid Glass" // 偏好记忆覆写更新测试值
    static let memorySampleKeyB: String = "default_editor" // 偏好记忆 CRUD 测试次个键名
    static let memorySampleValueB: String = "Cursor" // 偏好记忆 CRUD 测试次个值
    static let memoryBaseTimestampMs: Int64 = 1_798_800_000_000 // 记忆仓储 LRU 测试基准毫秒时间戳
    static let memoryStepTimestampMs: Int64 = 1_000 // 记忆仓储递增时间戳测试单步增量毫秒数
    static let memoryLRUOverflowCount: Int = 18 // 触发 16 条上限 LRU 淘汰写入的总键数
    static let memoryLRUSameMsOverflowCount: Int = 18 // 同毫秒写入触发 16 条上限淘汰的总键数
    static let memoryOverlongKeyLength: Int = 55 // 验证 key 截断至 40 字符的超长输入长度
    static let memoryOverlongValueLength: Int = 210 // 验证 value 截断至 160 字符的超长输入长度
    static let memoryWhitespaceOnlyInput: String = "   \n\t  " // 验证空白非法入参拦截的纯空白输入
    static let memoryClockInitialSeconds: TimeInterval = 1_798_800_000.0 // 记忆服务可控时钟初始秒数
    static let memoryClockStepSeconds: TimeInterval = 10.0 // 记忆服务可控时钟步进秒数
}
