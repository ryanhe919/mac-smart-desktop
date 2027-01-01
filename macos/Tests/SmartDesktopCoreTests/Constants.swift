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
    static let expectedErrorCodeCount: Int = 19 // 跨端共享机器可读错误码枚举总数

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

    static let hitRegionSampleId: String = "w-project-pods" // 热区扩展字段测试稳定标识
    static let hitRegionWidgetCornerRadius: Double = 22.0 // 小组件热区同步圆角半径
    static let hitRegionMenuCornerRadius: Double = 14.0 // 右键菜单热区同步圆角半径
    static let hitRegionZeroCornerRadius: Double = 0.0 // 透明拦截层零圆角半径
    static let hitRegionNegativeCornerRadius: Double = -1.0 // 非法负值热区圆角负例
    static let hitRegionOverMaxCornerRadius: Double = 10_000.0 // 超出 9999 上限的非法热区圆角负例
    static let hitRegionInvalidGlassStyle: String = "frosted" // 非法热区原生玻璃样式字符串负例
    static let hitRegionOverlongIdLength: Int = 129 // 超出 128 字符上限的非法热区标识长度
    static let hitRegionValidUpperTintHex: String = "#0A84FF" // 合法大写六位十六进制微染色正例
    static let hitRegionValidLowerTintHex: String = "#30d158" // 合法小写六位十六进制微染色正例
    static let hitRegionInvalidShortHex: String = "#FFF" // 非法三位简写十六进制微染色负例
    static let hitRegionInvalidLongHex: String = "#0A84FFFF" // 非法八位含透明通道十六进制微染色负例
    static let hitRegionInvalidMissingHashHex: String = "0A84FF" // 缺少井号前缀的非法十六进制微染色负例
    static let hitRegionInvalidNonHexChars: String = "#GGGGGG" // 含非十六进制字符的非法微染色负例
    static let hitRegionInvalidTrailingNewlineHex: String = "#0A84FF\n" // 尾随换行符的非法微染色负例

    static let discoveryTempPrefix: String = "smartdesktop-discovery-test-" // 项目目录扫描临时目录前缀
    static let discoveryMissingDirName: String = "definitely-missing-workspace" // 验证缺失目录回退的不存在子目录名
    static let discoveryNormalRepoName: String = "alpha-app" // 常规 Git 分支测试项目目录名
    static let discoveryDetachedRepoName: String = "beta-detached" // 游离 HEAD 测试项目目录名
    static let discoveryWorktreeRepoName: String = "gamma-worktree" // Git 工作树测试项目目录名
    static let discoveryPlainDirName: String = "delta-plain" // 非 Git 普通目录测试项目名
    static let discoveryHiddenDirName: String = ".hidden-cache" // 应被目录扫描忽略的隐藏目录名
    static let discoveryLooseFileName: String = "README.md" // 应被目录扫描忽略的顶层普通文件名
    static let discoveryWorktreeMetaDirName: String = ".wt-store" // 存放工作树外部 Git 元数据的隐藏目录名
    static let discoveryNormalBranch: String = "feat/liquid-glass" // 常规 Git 仓库测试分支名
    static let discoveryWorktreeBranch: String = "release/v1" // 工作树 Git 仓库测试分支名
    static let discoveryDetachedFullHash: String = "a1b2c3d4e5f60718293a4b5c6d7e8f9012345678" // 游离 HEAD 40 位完整提交哈希
    static let discoveryDetachedShortHash: String = "a1b2c3d" // 游离 HEAD 截断 7 位短哈希预期值
    static let discoveryExpectedProjectCount: Int = 4 // 临时工作区扫描预期返回的有效项目总数
    static let discoveryFallbackTimestampMs: Int64 = 1_798_516_850_000 // 目录回退种子项目测试毫秒时间戳
    static let discoveryNormalAgeOffsetSeconds: TimeInterval = 300.0 // 常规仓库修改时间相对基准偏移秒数
    static let discoveryDetachedAgeOffsetSeconds: TimeInterval = 200.0 // 游离仓库修改时间相对基准偏移秒数
    static let discoveryWorktreeAgeOffsetSeconds: TimeInterval = 100.0 // 工作树仓库修改时间相对基准偏移秒数
    static let discoveryPlainAgeOffsetSeconds: TimeInterval = 10.0 // 普通目录修改时间相对基准偏移秒数
    static let discoveryExpectedSecondHeat: Double = 0.88 // 排序第二项目的预期初始活跃热度分

    static let updatedNoteContent: String = "updated liquid glass note" // 私有状态持久化测试写入便签正文
    static let updatedNoteExtraFlagKey: String = "pinned" // 私有状态持久化测试附加布尔字段键名

    static let sqliteTempDirPrefix: String = "smartdesktop-sqlite-test-" // SQLite 持久化测试临时目录前缀
    static let sqliteTempFileName: String = "state-test.db" // SQLite 磁盘持久化测试数据库文件名
    static let expectedWalMode: String = "wal" // 磁盘 SQLite 启用预写日志模式后的预期返回值
    static let expectedM1SeedWidgetCount: Int = 5 // DesktopStateService 冷启动种入的默认核心组件数量
    static let expectedAfterArchiveActiveCount: Int = 4 // 收纳一张组件后的预期活跃组件数
    static let expectedAfterArchiveArchivedCount: Int = 1 // 收纳一张组件后的预期归档组件数
    static let persistedNoteContent: String = "swift test\npnpm --dir canvas test\n# persisted" // 模拟重启持久化测试写入的便签文本
    static let restartedGridX: Int = 5 // 模拟重启持久化测试拖拽后的目标列坐标
    static let restartedGridY: Int = 5 // 模拟重启持久化测试拖拽后的目标行坐标
    static let restartedGridW: Int = 3 // 模拟重启持久化测试拖拽后的网格宽度
    static let restartedGridH: Int = 2 // 模拟重启持久化测试拖拽后的网格高度
    static let customWorkspaceRootA: String = "/tmp/sd-workspace-a" // 偏好持久化测试主工作区路径
    static let customWorkspaceRootB: String = "/tmp/sd-workspace-b" // 偏好持久化测试扩展工作区路径
    static let customPreferredEditor: String = "cursor" // 偏好持久化测试默认代码编辑器标识
    static let repoProjectAlphaId: String = "proj-alpha" // 项目仓储测试首个项目唯一标识
    static let repoProjectBetaId: String = "proj-beta" // 项目仓储测试次个项目唯一标识
    static let repoProjectGammaId: String = "proj-gamma" // 项目仓储测试第三个项目唯一标识
    static let repoProjectAlphaPath: String = "/tmp/projects/alpha" // 项目仓储测试首个项目路径
    static let repoProjectBetaPath: String = "/tmp/projects/beta" // 项目仓储测试次个项目路径
    static let repoProjectGammaPath: String = "/tmp/projects/gamma" // 项目仓储测试第三个项目路径
    static let repoProjectHeatHigh: Double = 0.95 // 项目仓储测试高热度分值
    static let repoProjectHeatLow: Double = 0.42 // 项目仓储测试低热度分值
    static let repoProjectPreferredIde: String = "com.microsoft.VSCode" // 项目仓储测试自定义编辑器标识
    static let activityRetentionTestDays: Int64 = 15 // 超过 14 天滚动清理窗口的过期活动天数
    static let activityFreshAgeDays: Int64 = 2 // 保留窗口内的近期活动天数
    static let activityFetchLimit: Int = 10 // 活动仓储查询测试条数上限
    static let briefCloudModelId: String = "gemini-2.5-flash" // 上下文快照测试云端模型标识
    static let briefLocalModelId: String = "qwen2.5-coder:7b" // 上下文快照测试本地模型标识
    static let sandboxWidgetId: String = "w-test-sandbox" // 仓储往返测试沙箱小组件唯一标识
    static let sandboxWidgetHTML: String = "<div>sandbox</div>" // 仓储往返测试沙箱组件 HTML 片段

    static let layoutMaxBudgetCells: Int = 36 // 默认 12×8 网格 38% 覆盖率对应的最大占用单元格预算
    static let layoutCenterColMin: Int = 4 // 默认 12 列网格中央视觉留白区起始列索引
    static let layoutCenterColMax: Int = 7 // 默认 12 列网格中央视觉留白区结束列索引
    static let layoutCenterRowMin: Int = 2 // 默认 8 行网格中央视觉留白区起始行索引
    static let layoutCenterRowMax: Int = 5 // 默认 8 行网格中央视觉留白区结束行索引
    static let layoutLockedCount: Int = 2 // 锁定锚点铁律测试固定锁定的锚点组件数量
    static let layoutCandidateCount: Int = 8 // 锁定锚点铁律测试注入的高优先级未锁定候选数量
    static let layoutHighPriority: Double = 0.98 // 高优先级未锁定测试候选优先级分
    static let layoutMediumPriority: Double = 0.72 // 防抖动测试原有活跃组件基础优先级分
    static let layoutSlightlyHigherPriority: Double = 0.80 // 防抖动测试低于保位加分阈值的新候选优先级分
    static let layoutClearlyHigherPriority: Double = 0.95 // 防抖动测试超过保位加分阈值的新候选优先级分
    static let layoutLowPriority: Double = 0.25 // 空间紧张测试优先被腾挪的最低分未锁定组件优先级
    static let layoutMidPriority: Double = 0.60 // 空间紧张测试保留的中等分未锁定组件优先级
    static let layoutCompactGridCols: Int = 6 // 紧凑空间腾挪测试网格列数
    static let layoutCompactGridRows: Int = 4 // 紧凑空间腾挪测试网格行数
    static let layoutSmallSpan: Int = 2 // 标准小型小组件测试网格跨度
    static let layoutMediumWidth: Int = 4 // 标准中型小组件测试网格宽度
    static let layoutLargeHeight: Int = 4 // 标准大型小组件测试网格高度
    static let briefSamplePortNumber: Int = 5173 // 上下文简报测试项目关联端口
    static let briefUnlinkedPortNumber: Int = 11_434 // 上下文简报测试无归属项目端口
    static let briefInboxFileSize: Int64 = 524_288 // 上下文简报测试收件箱文件字节大小

    static let autoPlanBaseTimeMs: Int64 = 1_798_516_800_000 // 自动规划状态机与热度衰减测试基准毫秒时间戳
    static let autoPlanOneDayMs: Int64 = 86_400_000 // 自动规划单日毫秒偏移量
    static let autoPlanShortSleepMs: Int64 = 7_199_999 // 低于两小时阈值应拦截的长休眠毫秒数
    static let autoPlanLongSleepMs: Int64 = 7_200_000 // 恰好达到两小时阈值应放行的长休眠毫秒数
    static let autoPlanUnderStabilityMs: Int64 = 299_999 // 低于五分钟稳定期应抑制抖动的毫秒数
    static let autoPlanUnderCooldownMs: Int64 = 1_799_999 // 低于三十分钟冷却窗应拦截的毫秒数
    static let autoPlanExtremeDirtyCount: Int = 999 // 验证项目热度上界钳制的极端未提交改动数
    static let autoPlanExtremeInteractions: Int = 999 // 验证项目热度上界钳制的极端交互次数
    static let autoPlanOverflowUnlockedCount: Int = 10 // 验证全自动重排溢出退入历史抽屉时注入的未锁定组件总数
    static let autoPlanProjectAId: String = "proj-auto-a" // 自动规划主项目切换测试原主项目标识
    static let autoPlanProjectBId: String = "proj-auto-b" // 自动规划主项目切换测试新候选项目标识
    static let autoPlanProjectCId: String = "proj-auto-c" // 自动规划主项目切换测试抖动打断候选标识
    static let chromeLinkedURLBatch: [String] = [
        "https://github.com/smartdesktop/SmartDesktop",
        "https://github.com/smartdesktop/SmartDesktop/pulls",
        "https://docs.swift.org/swift-book",
        "https://developer.apple.com/documentation/appkit",
        "https://webkit.org/blog",
        "https://github.com/smartdesktop/SmartDesktop",
    ] // 验证每项目最多关联四条去重链接时输入的六条含重复 Chrome 链接
    static let diagnosticsBridgeOverflowCount: Int = 72 // 验证 Bridge 50 条环形缓冲裁剪写入的消息总数
    static let diagnosticsLLMOverflowCount: Int = 48 // 验证 LLM 30 条环形缓冲裁剪写入的路由总数
    static let diagnosticsLayoutOverflowCount: Int = 46 // 验证 Layout 30 条环形缓冲裁剪写入的决策总数
    static let diagnosticsConcurrentTasks: Int = 8 // 诊断记录器多线程并发写入安全测试协程数
    static let diagnosticsConcurrentOpsPerTask: Int = 25 // 诊断记录器单协程并发写入循环次数
    static let legacyM1PrefsJSON: String = """
    {
      "workspaceRoots": ["/tmp/sd-legacy-m1"],
      "preferredEditorId": "com.microsoft.VSCode",
      "enableProjectGit": true,
      "enableDevPorts": true,
      "enableInbox": true,
      "enableActiveApp": false,
      "enableITerm2": false,
      "hudHotKeyPreset": "option_space"
    }
    """ // 缺失 ai、enableChrome 与 hasCompletedOnboarding 的旧版 M1 偏好 JSON 夹具
    static let legacyM2PrefsJSON: String = """
    {
      "workspaceRoots": ["/tmp/sd-legacy-m2"],
      "preferredEditorId": "cursor",
      "enableProjectGit": true,
      "enableDevPorts": false,
      "enableInbox": true,
      "enableActiveApp": true,
      "enableITerm2": true,
      "hudHotKeyPreset": "command_shift_space",
      "ai": {
        "routeMode": "local_only",
        "primaryCLI": "codex",
        "localProtocol": "ollama",
        "localBaseURL": "http://127.0.0.1:11434",
        "localModel": "qwen2.5-coder:7b",
        "geminiFastModel": "gemini-2.5-flash",
        "geminiProModel": "gemini-2.5-pro"
      }
    }
    """ // 含 ai 但缺失 enableChrome 与 hasCompletedOnboarding 的旧版 M2 偏好 JSON 夹具

    static let aestheticGoldenMinScore: Int = 90 // 4-4-4 黄金 Bento 基准布局预期的最低五维美学总分
    static let aestheticHardBlockerCap: Int = 65 // 命中越界重叠超覆屏或重度侵中硬缺陷时的总分上限
    static let aestheticRightRailX: Int = 8 // 12 列网格 4-4-4 黄金右轨标准起始列索引
    static let aestheticRightHalfX: Int = 10 // 12 列网格右轨双联方砖右半起始列索引
    static let aestheticSawtoothMidX: Int = 9 // 构造右轨锯齿错位用例的中间卡片起始列
    static let aestheticCenterInvadeX: Int = 4 // 构造中央呼吸区重度侵入用例的起始列
    static let aestheticCenterInvadeY: Int = 2 // 构造中央呼吸区重度侵入用例的起始行
    static let aestheticSlitX: Int = 1 // 距离画布左缘留出一格不可用孤缝的起始列
    static let aestheticSlenderWidth: Int = 6 // 构造细长宽高比超过 2.5 倍测试卡片的网格宽度
    static let aestheticSlenderHeight: Int = 2 // 构造细长宽高比超过 2.5 倍测试卡片的网格高度
    static let aestheticOverCoverageWidth: Int = 5 // 构造超覆屏预算测试组合的单卡网格宽度
    static let aestheticOverCoverageHeight: Int = 4 // 构造超覆屏预算测试组合的单卡网格高度
    static let aiLayoutUpdatedAtMs: Int64 = 1_798_520_000_000 // AI 布局原子持久化测试使用的目标毫秒时间戳
    static let aiLayoutSQLiteDirPrefix: String = "smartdesktop-ai-layout-test-" // AI 布局持久化测试临时目录前缀
    static let aiLayoutSQLiteFileName: String = "ai-layout.db" // AI 布局持久化测试磁盘数据库文件名
    static let visualReviewOverflowCount: Int = 28 // 验证可视化审校 20 条环形缓冲裁剪写入的总条数
    static let visualReviewSampleGeoScore: Int = 92 // 可视化审校诊断测试样本确定性几何得分
    static let visualReviewSampleVisionScore: Int = 94 // 可视化审校诊断测试样本多模态视觉得分
    static let visualReviewSampleOverallScore: Int = 93 // 可视化审校诊断测试样本综合融合得分
    static let visualReviewSampleRounds: Int = 2 // 可视化审校诊断测试样本精修迭代轮次
    static let visualReviewProviderTag: String = "antigravity_cli" // 可视化审校诊断测试样本通道标识
    static let visualReviewSummaryPrefix: String = "visual-review-summary-" // 可视化审校诊断测试摘要前缀
    static let visualReviewRedactedHeader: String = "[Visual Reviews (20)]" // 脱敏诊断摘要中可视化审校分段标题预期值
    static let legacyOverCoverageWidgetCount: Int = 7 // 多组件存量覆屏兼容测试构造的活跃组件总数
    static let legacyOverCoverageCells: Int = 58 // 多组件存量覆屏基准桌面总占地格数
    static let legacyExpandedCells: Int = 60 // 撑大单张卡片后触发超存量预算硬阻断的占地格数
    static let legacyBottomRowY: Int = 5 // 七组件存量双轨底部组件起始行坐标
    static let legacyTallCardHeight: Int = 3 // 七组件存量右轨末张便签凑满五十八格的网格高度
    static let archiveSQLiteDirPrefix: String = "smartdesktop-ai-archive-test-" // AI 清理归档 SQLite 持久化测试临时目录前缀
    static let archiveSQLiteFileName: String = "ai-archive.db" // AI 清理归档持久化测试数据库文件名
    static let archiveUpdatedAtMs: Int64 = 1_798_525_000_000 // AI 清理归档原子提交使用的目标毫秒时间戳
    static let archiveUnknownWidgetId: String = "w-ghost-missing" // 应被安全归档筛选静默忽略的不存在组件标识
    static let archiveExpectedRetainedAfterTwoArchived: Int = 3 // 五组件中归档两张后的预期活跃组件数量
    static let archiveExpectedArchivedAfterTwoArchived: Int = 2 // 归档两张合法活跃组件后的预期历史收纳数量

    static let errorSampleUnavailableMsg: String = "Antigravity CLI timed out" // 验证 llmUnavailable 本地化描述的测试文案
    static let errorSampleInvalidOutputMsg: String = "JSON schema mismatch" // 验证 llmInvalidOutput 本地化描述的测试文案
    static let errorSampleWidgetNotFoundMsg: String = "Widget 'w-missing' not found" // 验证 widgetNotFound 本地化描述的测试文案
    static let errorSampleLayoutNoSpaceMsg: String = "No free grid cells available" // 验证 layoutNoSpace 本地化描述的测试文案
    static let shellExecutablePath: String = "/bin/sh" // 验证子进程强杀兜底使用的系统 Shell 绝对路径
    static let shellCommandFlag: String = "-c" // 执行内联命令的系统 Shell 参数标识
    static let shellIgnoreSigtermScript: String = "trap '' TERM; printf 'armed\\n'; exec /bin/sleep 30" // 忽略 SIGTERM 并以 exec 阻塞 30 秒用于验证 SIGKILL 兜底回收的脚本
    static let processArmedStdoutMarker: String = "armed" // 确认子进程已注册 SIGTERM 忽略处理器后输出的标准输出标记
    static let processShortTimeoutSeconds: TimeInterval = 0.8 // 验证子进程超时强杀使用的宽裕短超时秒数
    static let processForceKillMaxElapsedSeconds: TimeInterval = 8.0 // 忽略 SIGTERM 子进程被 SIGKILL 强杀回收的总耗时上限秒数
    static let processZeroTimeoutSeconds: TimeInterval = 0.0 // 验证 LocalProcessRunner 零超时禁用强杀定时器的超时入参
    static let shellShortWaitFinishScript: String = "/bin/sleep 0.25; printf 'completed-without-kill\\n'" // 短暂休眠后正常输出的测试子进程命令
    static let processZeroTimeoutStdoutMarker: String = "completed-without-kill" // 验证零超时子进程正常完成输出的预期标记文本
    static let briefFreshInboxAgeMs: Int64 = 3_600_000 // 验证规则简报纳入当日收件使用的一小时前相对时间差
}
