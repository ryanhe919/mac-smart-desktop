// 定义 SmartDesktopCore 领域内核使用的全局常量与默认配置值。
import Foundation

/// 核心领域模块的统一常量集合。
public enum CoreConstants {
    public static let loggerSubsystem: String = "com.smartdesktop.app" // 统一结构化日志子系统标识
    public static let defaultGridColumns: Int = 12 // 标准屏幕默认横向网格列数
    public static let defaultGridRows: Int = 8 // 标准屏幕默认纵向网格行数
    public static let defaultCellGapPx: Int = 14 // 桌面相邻小组件默认网格间距像素
    public static let defaultSafePaddingPx: Int = 24 // 画布四周默认安全留白边距像素
    public static let defaultMaxCoverageRatio: Double = 0.38 // 桌面自动组件最大允许覆盖比例
    public static let stabilityPriorityBonus: Double = 0.15 // 已有未锁定组件防抖动保位加分
    public static let bridgeChannelName: String = "smartDesktop" // WebView 脚本消息通信通道名称
    public static let bridgeReceiveFunction: String = "window.__SD_BRIDGE__?.receive" // 原生向画布投递消息函数名
    public static let customSchemeName: String = "smartdesktop" // 内嵌画布静态资源的自定义 Scheme
    public static let customSchemeHost: String = "app" // 内嵌画布静态资源的自定义主机名
    public static let canvasEntryPath: String = "/index.html" // 内嵌画布默认入口资源路径
    public static let devURLEnvironmentKey: String = "SMARTDESKTOP_DEV_URL" // 开发期覆盖画布地址环境变量
    public static let defaultHotKeyDisplay: String = "⌥Space" // 默认全局呼出 HUD 快捷键展示文本
    public static let bridgeEnvelopeRequestKind: String = "request" // Bridge 请求封包类型标识
    public static let bridgeEnvelopeResponseKind: String = "response" // Bridge 响应封包类型标识
    public static let bridgeEnvelopeEventKind: String = "event" // Bridge 事件封包类型标识
    public static let schemaVersionCurrent: Int = 1 // 当前支持的 Schema 组件契约版本号
    public static let sandboxBundleVersionCurrent: Int = 1 // 当前支持的沙箱组件打包版本号
    public static let sandboxStrictCSPProfile: String = "strict_no_network" // 沙箱微组件断网 CSP 策略标识
    public static let defaultDarkAccentHex: String = "#409CFF" // 暗色模式下默认系统强调色
    public static let defaultLightAccentHex: String = "#0062CC" // 亮色模式下默认系统强调色
    public static let defaultWallpaperLuminance: Double = 0.22 // 默认初始桌面壁纸相对亮度
    public static let millisecondsPerSecond: Double = 1000.0 // 秒到毫秒时间戳转换系数
    public static let maxRequestIdLength: Int = 128 // Bridge 请求关联 ID 最大长度
    public static let maxPromptLength: Int = 1000 // 用户提交小需求文本最大长度
    public static let maxHitRegionIdLength: Int = 128 // 交互热区稳定标识允许的最大字符长度
    public static let maxHitRegionCornerRadius: Double = 9999.0 // 交互热区同步圆角允许的最大数值
    public static let hexColorLength: Int = 7 // 带井号前缀的六位十六进制色值固定字符长度
    public static let hexColorRegexPattern: String = "^#[0-9A-Fa-f]{6}$" // 六位 sRGB 十六进制色值格式校验正则
    public static let bridgeMethodRegexPattern: String = "^[a-z]+\\.[a-zA-Z0-9]+$" // Bridge 方法与主题格式正则
    public static let isoDateFormat: String = "yyyy-MM-dd" // 系统时间信号使用的 ISO 日期格式
    public static let posixLocaleIdentifier: String = "en_US_POSIX" // 确定性日期格式化区域标识
    public static let maxInitialDiscoveredProjects: Int = 6 // 启动扫描工作区目录最多返回的项目条目数
    public static let defaultProjectsRelativePath: String = "Documents/Projects" // 默认扫描用户本地项目根目录的相对路径
    public static let gitDirectoryName: String = ".git" // Git 仓库元数据目录或指针文件名称
    public static let gitHeadFileName: String = "HEAD" // Git 当前分支头指针文件名称
    public static let gitRefPrefix: String = "ref: " // Git HEAD 符号引用标准前缀
    public static let gitHeadsRefPrefix: String = "refs/heads/" // Git 本地分支引用标准前缀
    public static let gitDirPointerPrefix: String = "gitdir: " // Git 工作树目录指针前缀
    public static let gitDetachedShortHashLength: Int = 7 // 游离 HEAD 截断短哈希字符长度
    public static let projectIdPrefix: String = "proj-" // 扫描发现项目唯一标识前缀
    public static let projectIdHexFormat: String = "%016llx" // 项目路径哈希十六进制格式化模板
    public static let fnvOffsetBasis64: UInt64 = 14_695_981_039_346_656_037 // FNV-1a 64 位稳定哈希初始偏移量
    public static let fnvPrime64: UInt64 = 1_099_511_628_211 // FNV-1a 64 位稳定哈希质数乘子
    public static let discoveredProjectBaseHeat: Double = 0.96 // 扫描发现首条项目的初始活跃热度分
    public static let discoveredProjectHeatStep: Double = 0.08 // 扫描发现项目按排序递减的热度步长
    public static let discoveredProjectMinHeat: Double = 0.40 // 扫描发现项目的最低活跃热度下限
    public static let discoveredProjectHeatRounding: Double = 100.0 // 扫描发现项目热度分保留两位小数的舍入系数
}

/// M0 阶段初始桌面状态快照使用的固定种子常量集合。
public enum M0SeedConstants {
    public static let projectsWidgetId: String = "w-m0-project-pods" // M0 初始活跃项目舱标识
    public static let projectsWidgetTitle: String = "活跃项目" // M0 初始活跃项目舱标题
    public static let projectsGridX: Int = 0 // M0 活跃项目舱网格起始列
    public static let projectsGridY: Int = 0 // M0 活跃项目舱网格起始行
    public static let projectsGridW: Int = 4 // M0 活跃项目舱网格宽度
    public static let projectsGridH: Int = 3 // M0 活跃项目舱网格高度
    public static let projectsPriorityScore: Double = 0.95 // M0 活跃项目舱初始优先级
    public static let projectsMaxItems: Int = 6 // M0 活跃项目舱最大条数
    public static let quickNoteWidgetId: String = "w-m0-quick-note" // M0 初始验证便签标识
    public static let quickNoteWidgetTitle: String = "液态玻璃便签" // M0 初始验证便签标题
    public static let quickNoteGridX: Int = 9 // M0 便签网格起始列
    public static let quickNoteGridY: Int = 0 // M0 便签网格起始行
    public static let quickNoteGridW: Int = 3 // M0 便签网格宽度
    public static let quickNoteGridH: Int = 2 // M0 便签网格高度
    public static let quickNotePriorityScore: Double = 0.85 // M0 便签初始优先级
    public static let quickNotePrompt: String = "创建一个液态玻璃验证便签卡" // M0 便签初始提示词
    public static let quickNotePlaceholder: String = "记录临时想法或联调命令..." // M0 便签占位文案
    public static let quickNoteStateKey: String = "content" // M0 便签文本状态键名
    public static let quickNoteInitialContent: String = "SmartDesktop M0 液态玻璃联调就绪" // M0 便签初始内容
    public static let initialVersion: Int = 1 // M0 组件初始版本号
    public static let projectId: String = "proj-smartdesktop" // M0 示例项目标识
    public static let projectName: String = "SmartDesktop" // M0 示例项目名称
    public static let projectRootPath: String = "/Users/developer/Projects/SmartDesktop" // M0 示例项目路径
    public static let projectBranch: String = "main" // M0 示例项目 Git 分支名
    public static let projectDirtyCount: Int = 2 // M0 示例项目未提交计数
    public static let projectAheadCount: Int = 1 // M0 示例项目未推送计数
    public static let projectLastCommitMsg: String = "feat(m0): initialize desktop shell" // M0 示例提交摘要
    public static let projectHeatScore: Double = 0.96 // M0 示例项目热度分
    public static let devPortNumber: Int = 5173 // M0 示例监听端口号
    public static let devPortPid: Int = 1024 // M0 示例监听进程号
    public static let devPortProcessName: String = "node" // M0 示例监听进程名
    public static let devPortFramework: String = "Vite" // M0 示例本地开发框架
    public static let devPortURL: String = "http://localhost:5173" // M0 示例本地服务地址
    public static let contextBriefSummary: String = "M0 原生桌面壳与双向 Bridge 已就绪。" // M0 初始上下文简报
}
