// 定义 SmartDesktopCoreTests 单元测试模块使用的统一夹具与断言常量。
import Foundation

/// 核心领域单元测试模块使用的常量集合。
enum CoreTestConstants {
    static let repoRootParentDepth: Int = 4 // 测试文件向上回溯到仓库根目录的目录层数
    static let fixtureRelativePath: String = "shared/fixtures/desktop-snapshot.fixture.json" // 跨端桌面快照夹具相对路径
    static let expectedActiveWidgetCount: Int = 5 // 夹具中活跃桌面小组件预期数量
    static let expectedArchivedWidgetCount: Int = 2 // 夹具中已归档历史小组件预期数量
    static let expectedSignalTopicCount: Int = 6 // 跨端协议允许的只读信号主题总数
    static let expectedGridColumns: Int = 12 // 夹具桌面网格预期列数
    static let expectedGridRows: Int = 8 // 夹具桌面网格预期行数
    static let expectedCellGapPx: Int = 14 // 夹具网格相邻组件预期间距像素
    static let expectedSafePaddingPx: Int = 24 // 夹具桌面安全留白预期边距像素
    static let expectedMaxCoverageRatio: Double = 0.38 // 夹具允许的最大覆盖率预期值
    static let expectedFixtureAccentHex: String = "#0A84FF" // 夹具默认主题系统强调色
    static let expectedFixtureLuminance: Double = 0.22 // 夹具默认主题壁纸相对亮度
    static let expectedFixtureGeneratedAt: Int64 = 1_798_516_800_000 // 夹具顶层生成毫秒时间戳
    static let expectedProjectsCount: Int = 3 // 夹具活跃项目信号条目预期数量
    static let expectedPortsCount: Int = 3 // 夹具监听端口信号条目预期数量
    static let expectedWorkstreamsCount: Int = 2 // 夹具上下文工作主线预期数量
    static let expectedInboxCount: Int = 2 // 夹具临时收件箱条目预期数量
    static let expectedChromeTabsCount: Int = 2 // 夹具浏览器标签条目预期数量
    static let expectedFixtureTimezone: String = "Asia/Shanghai" // 夹具系统时间预期时区标识
    static let expectedFixtureIsoDate: String = "2026-12-29" // 夹具系统时间预期日期字符串
    static let expectedArchivedBlocksId: String = "w-archived-blocks" // 夹具归档积木组件标识
    static let expectedArchivedSandboxId: String = "w-archived-sandbox" // 夹具归档沙箱组件标识
    static let expectedBlocksChildCount: Int = 3 // 夹具积木堆叠容器预期子节点数量
    static let expectedProjectPodsId: String = "w-project-pods" // 夹具活跃项目舱组件标识
    static let expectedQuickNoteId: String = "w-quick-note" // 夹具速记便签组件标识
    static let expectedErrorCodeCount: Int = 11 // 跨端共享机器可读错误码枚举总数

    static let sampleRequestId: String = "req-core-001" // 协议请求测试关联标识
    static let sampleResponseId: String = "resp-core-001" // 协议响应测试关联标识
    static let sampleEventTimestampMs: Int64 = 1_798_516_900_000 // 协议事件测试毫秒时间戳
    static let negativeEventTimestampMs: Int64 = -1 // 负值非法事件时间戳
    static let invalidEnvelopeKind: String = "invalid" // 非法封包类型字符串
    static let invalidMethodName: String = "CanvasReady" // 不符合命名空间点分格式的非法方法名
    static let overlongIdCharacter: Character = "a" // 构造超长请求标识的重复字符
    static let sampleErrorMessage: String = "sample failure message" // 错误映射测试统一提示文本
    static let sampleLightAccentHex: String = "#0062CC" // 亮色主题测试强调色
    static let sampleLightLuminance: Double = 0.82 // 亮色主题测试壁纸相对亮度
    static let sampleBlockValue: Double = 85.0 // 夹具进度条积木预期当前值
    static let sampleBlockMax: Double = 100.0 // 夹具进度条积木预期最大值
    static let invalidSchemaVersion: Int = 2 // 非法 Schema 版本号负例
    static let invalidCSPProfile: String = "allow_network" // 非法沙箱 CSP 策略负例
    static let sampleSandboxHash: String = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef" // 合法 64 位十六进制哈希示例

    static let windowMinX: Double = 100.0 // 标准主屏测试窗口左下角 X 坐标
    static let windowMinY: Double = 50.0 // 标准主屏测试窗口左下角 Y 坐标
    static let windowWidth: Double = 1440.0 // 标准主屏测试窗口宽度
    static let windowHeight: Double = 900.0 // 标准主屏测试窗口高度
    static let secondaryMinX: Double = -1920.0 // 副屏负偏移窗口左下角 X 坐标
    static let secondaryMinY: Double = 120.0 // 副屏偏移窗口左下角 Y 坐标
    static let secondaryWidth: Double = 1920.0 // 副屏窗口宽度
    static let secondaryHeight: Double = 1080.0 // 副屏窗口高度
    static let interiorScreenX: Double = 420.0 // 窗口内部测试点屏幕 X 坐标
    static let interiorScreenY: Double = 750.0 // 窗口内部测试点屏幕 Y 坐标
    static let expectedInteriorViewportX: Double = 320.0 // 窗口内部测试点预期视口 X 坐标
    static let expectedInteriorViewportY: Double = 200.0 // 窗口内部测试点预期视口 Y 坐标
    static let secondaryScreenX: Double = -1620.0 // 副屏测试点屏幕 X 坐标
    static let secondaryScreenY: Double = 1000.0 // 副屏测试点屏幕 Y 坐标
    static let expectedSecondaryViewportX: Double = 300.0 // 副屏测试点预期视口 X 坐标
    static let expectedSecondaryViewportY: Double = 200.0 // 副屏测试点预期视口 Y 坐标
    static let primaryRegionX: Double = 24.0 // 主交互热区视口起始 X 坐标
    static let primaryRegionY: Double = 40.0 // 主交互热区视口起始 Y 坐标
    static let primaryRegionWidth: Double = 320.0 // 主交互热区宽度
    static let primaryRegionHeight: Double = 240.0 // 主交互热区高度
    static let secondaryRegionX: Double = 960.0 // 第二交互热区视口起始 X 坐标
    static let secondaryRegionY: Double = 520.0 // 第二交互热区视口起始 Y 坐标
    static let secondaryRegionWidth: Double = 280.0 // 第二交互热区宽度
    static let secondaryRegionHeight: Double = 180.0 // 第二交互热区高度
    static let zeroDimension: Double = 0.0 // 零面积热区测试维度值
    static let outsideOffsetPx: Double = 1.0 // 紧邻热区或窗口外侧的最小偏移像素
    static let farOutsideCoordinate: Double = -500.0 // 远离窗口边界的屏幕测试坐标
    static let gapPointX: Double = 600.0 // 位于两块热区之间空白穿透区域的视口 X 坐标
    static let gapPointY: Double = 350.0 // 位于两块热区之间空白穿透区域的视口 Y 坐标

    static let initialClockSeconds: TimeInterval = 1_798_516_800.0 // 状态存储初始注入时钟秒数（2026-12-29T04:00:00Z）
    static let advancedClockSeconds: TimeInterval = 1_798_606_800.0 // 状态存储推进后注入时钟秒数（2026-12-30T05:00:00Z）
    static let initialClockMs: Int64 = 1_798_516_800_000 // 初始注入时钟对应的毫秒时间戳
    static let advancedClockMs: Int64 = 1_798_606_800_000 // 推进后注入时钟对应的毫秒时间戳
    static let testTimeZoneIdentifier: String = "Asia/Shanghai" // 状态存储确定性测试使用的时区标识
    static let initialClockIsoDate: String = "2026-12-29" // 初始注入时钟对应的上海时区日期字符串
    static let advancedClockIsoDate: String = "2026-12-30" // 推进后注入时钟对应的上海时区日期字符串
    static let expectedSeedWidgetCount: Int = 2 // M0 内存存储初始活跃组件数量
    static let unknownWidgetId: String = "w-nonexistent-999" // 验证未知组件错误码使用的不存在标识
    static let movedGridX: Int = 5 // 位置更新测试目标列坐标
    static let movedGridY: Int = 4 // 位置更新测试目标行坐标
    static let movedGridW: Int = 3 // 位置更新测试目标宽度
    static let movedGridH: Int = 2 // 位置更新测试目标高度
    static let outOfBoundsGridX: Int = 10 // 超出 12 列右边界的越界起始列
    static let outOfBoundsGridY: Int = 7 // 超出 8 行底边界的越界起始行
    static let outOfBoundsGridW: Int = 4 // 导致横向越界的网格宽度
    static let outOfBoundsGridH: Int = 3 // 导致纵向越界的网格高度
    static let expectedVersionAfterFirstMutation: Int = 2 // 组件首次变更后的预期版本号
    static let expectedVersionAfterSecondMutation: Int = 3 // 组件二次变更后的预期版本号
}
