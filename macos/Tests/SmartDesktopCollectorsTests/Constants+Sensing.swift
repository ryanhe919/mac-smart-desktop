// 扩展 CollectorsTestConstants 收口采集器热度衰减、深度二发现、噪声过滤与 diff 去重测试常量。
import Foundation

/// 扩展采集器测试常量以覆盖热度衰减、受控深度扫描、ps 框架识别与多采集器 diff 去重。
extension CollectorsTestConstants {
    static let sensingNowSeconds: TimeInterval = 1_798_606_800.0 // 采集器确定性测试基准时刻秒数
    static let sensingNowMs: Int64 = 1_798_606_800_000 // 采集器确定性测试基准毫秒时间戳
    static let sensingThirtyDaysMs: Int64 = 2_592_000_000 // 三十天沉睡仓库回溯毫秒差
    static let sensingTwoDaysMs: Int64 = 172_800_000 // 两天活跃干净仓库回溯毫秒差
    static let sensingOneHourMs: Int64 = 3_600_000 // 一小时内活跃仓库回溯毫秒差
    static let sensingStaleCommitSeconds: Int64 = 1_798_000_000 // 较旧的提交秒级时间戳用于验证真实 mtime 提升
    static let sensingFreshIndexSeconds: TimeInterval = 1_798_605_000.0 // 较新的 .git/index 磁盘修改秒数
    static let sensingFreshDirtySeconds: TimeInterval = 1_798_606_000.0 // 最新的脏文件磁盘修改秒数
    static let sensingFreshDirtyMs: Int64 = 1_798_606_000_000 // 脏文件最新修改对应的预期毫秒时间戳
    static let sensingClockAdvanceSeconds: TimeInterval = 120.0 // Chrome 二次轮询推进的两分钟时钟偏移秒数
    static let sensingChromeInitialMs: Int64 = 1_798_606_800_000 // Chrome 首次轮询记录的初始访问毫秒时间戳
    static let sensingChromeAdvancedMs: Int64 = 1_798_606_920_000 // Chrome 推进两分钟后的访问毫秒时间戳

    static let depthWorkspacePrefix: String = "sd-depth-git-test-" // 深度二仓库发现临时工作区前缀
    static let depthGroupDirName: String = "team-group" // 第一层非仓库分组目录名称
    static let depthLevel1RepoName: String = "root-repo" // 深度一直接命中的仓库名称
    static let depthLevel2RepoName: String = "nested-repo" // 深度二分组下命中的仓库名称
    static let depthSubmoduleRepoName: String = "inside-subrepo" // 已命中 .git 后不应继续下钻的子仓库目录
    static let depthIgnoredDirName: String = "node_modules" // 应被忽略跳过的依赖目录名称
    static let depthIgnoredRepoName: String = "ignored-pkg" // 位于忽略目录内不应被发现的仓库名称
    static let depthLevel3DirName: String = "too-deep-group" // 超出深度二上限的第三层分组目录名称
    static let depthLevel3RepoName: String = "too-deep-repo" // 超出深度二上限不应被发现的仓库名称
    static let depthDirtyRelativePath: String = "Sources/ActiveEdit.swift" // 采样真实 mtime 的脏文件相对路径

    static let noiseProcessName: String = "ControlCenter" // 无项目归属时应被过滤的 macOS 系统噪声进程名
    static let noiseProcessPid: Int = 50_101 // 系统噪声进程模拟进程号
    static let noiseProcessPort: Int = 5000 // 系统噪声进程模拟监听端口
    static let linkedProcessPid: Int = 50_202 // 关联已知项目的开发服务模拟进程号
    static let linkedProcessPort: Int = 6006 // 关联已知项目的 Storybook 监听端口
    static let unlinkedFrameworkPid: Int = 50_303 // 未关联项目但带框架参数的开发进程号
    static let unlinkedFrameworkPort: Int = 4321 // 未关联项目的 Astro 监听端口
    static let unlinkedLowPort: Int = 3001 // 验证项目优先排序的较小未关联端口号
    static let linkedHighPort: Int = 8888 // 验证项目优先排序的较大已关联端口号

    static let psStorybookArgs: String = "node /repo/node_modules/.bin/storybook dev -p 6006" // Storybook 命令行参数样本
    static let psAstroArgs: String = "node /repo/node_modules/.bin/astro dev --port 4321" // Astro 命令行参数样本
    static let psNuxtArgs: String = "node /repo/node_modules/.bin/nuxi dev" // Nuxt 命令行参数样本
    static let psFastAPIArgs: String = "python3 -m fastapi dev app/main.py" // FastAPI 命令行参数样本
    static let psDjangoArgs: String = "python3 manage.py runserver 8000" // Django 命令行参数样本
    static let psFlaskArgs: String = "python3 -m flask run" // Flask 命令行参数样本
    static let psRailsArgs: String = "ruby bin/rails server" // Rails 命令行参数样本
    static let psCargoArgs: String = "cargo run --bin server" // Cargo 命令行参数样本

    static let chromeTabBgTitle: String = "Background Docs" // 验证后台标签访问时间戳保真的标题
    static let chromeTabBgURL: String = "https://docs.swift.org/background" // 验证后台标签访问时间戳保真的链接
    static let chromeTabFrontTitle: String = "Active Pull Request" // 验证前台激活切换刷新时间戳的标题
    static let chromeTabFrontURL: String = "https://github.com/org/SmartDesktop/pull/99" // 验证前台激活切换刷新时间戳的链接
}
