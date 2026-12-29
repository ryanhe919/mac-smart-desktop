// 定义 SmartDesktopCollectorsTests 单元与集成测试使用的夹具、端口、路径与信号常量。
import Foundation

/// 本地感知采集器测试模块使用的统一常量集合。
enum CollectorsTestConstants {
    static let gitTempWorkspacePrefix: String = "smartdesktop-git-collector-test-" // 真实 Git 集成测试临时工作区前缀
    static let gitRepoFolderName: String = "demo-service" // 真实临时 Git 仓库子目录名称
    static let gitDefaultBranch: String = "main" // 真实临时 Git 仓库初始化分支名称
    static let gitUserName: String = "SmartDesktop QA" // 临时 Git 仓库提交作者名称
    static let gitUserEmail: String = "qa@smartdesktop.local" // 临时 Git 仓库提交作者邮箱
    static let gitInitialCommitMessage: String = "feat(core): bootstrap demo service" // 临时 Git 仓库初始提交主题
    static let gitCommittedFileName: String = "README.md" // 临时 Git 仓库已提交并二次修改的文件名
    static let gitUntrackedFileName: String = "NOTES.txt" // 临时 Git 仓库新增未跟踪的文件名
    static let gitExpectedDirtyCount: Int = 2 // 临时 Git 仓库制造两处未提交改动后的预期脏文件数

    static let gitSampleStatusBranch: String = "feat/m1-collectors" // Git 状态解析单测样例分支名
    static let gitSampleAheadCount: Int = 3 // Git 状态解析单测领先提交计数
    static let gitSampleDirtyCount: Int = 4 // Git 状态解析单测未提交条目总数
    static let gitDetachedFullOid: String = "9f8e7d6c5b4a3210fedcba9876543210abcdef12" // 游离头状态解析测试完整哈希
    static let gitDetachedShortOid: String = "9f8e7d6" // 游离头状态解析测试预期 7 位短哈希
    static let gitSampleLogSeconds: Int64 = 1_798_516_800 // Git 日志解析单测 Unix 秒级时间戳
    static let gitSampleLogMs: Int64 = 1_798_516_800_000 // Git 日志解析单测预期毫秒时间戳
    static let gitSampleLogMessage: String = "fix(port): deduplicate ipv4 and ipv6 sockets" // Git 日志解析单测预期提交主题

    static let lsofVitePort: Int = 5173 // 端口解析测试 Vite 监听端口号
    static let lsofUvicornPort: Int = 8080 // 端口解析测试 FastAPI/Uvicorn 监听端口号
    static let lsofOllamaPort: Int = 11_434 // 端口解析测试 Ollama 监听端口号
    static let lsofDockerPort: Int = 5432 // 端口解析测试 Docker 监听端口号
    static let lsofNodePort: Int = 9000 // 端口解析测试 Node 运行时监听端口号
    static let lsofGoPort: Int = 8090 // 端口解析测试 Go 运行时监听端口号
    static let lsofVitePid: Int = 42_108 // 端口解析测试 Vite 进程号
    static let lsofUvicornPid: Int = 43_819 // 端口解析测试 Uvicorn 进程号
    static let lsofOllamaPid: Int = 1_824 // 端口解析测试 Ollama 进程号
    static let parentProjectId: String = "proj-monorepo" // 最长前缀匹配测试父级工作区项目标识
    static let nestedProjectId: String = "proj-monorepo-api" // 最长前缀匹配测试嵌套子服务项目标识
    static let siblingProjectId: String = "proj-monorepo-extra" // 防前缀误匹配测试兄弟目录项目标识
    static let parentProjectRoot: String = "/Users/dev/Projects/monorepo" // 父级项目根目录路径
    static let nestedProjectRoot: String = "/Users/dev/Projects/monorepo/services/api" // 嵌套子服务根目录路径
    static let siblingProjectRoot: String = "/Users/dev/Projects/monorepo2" // 同前缀兄弟目录路径
    static let nestedServiceCwd: String = "/Users/dev/Projects/monorepo/services/api/src/" // 落在嵌套子服务下的工作目录路径
    static let siblingServiceCwd: String = "/Users/dev/Projects/monorepo2/cmd" // 落在兄弟项目下的工作目录路径

    static let inboxTempDirPrefix: String = "smartdesktop-inbox-test-" // 收件箱采集器临时目录前缀
    static let inboxDownloadsDirName: String = "Downloads" // 模拟下载目录名称
    static let inboxCustomShotsDirName: String = "Shots" // 模拟自定义截图目录名称
    static let inboxDesktopDirName: String = "Desktop" // 模拟桌面目录名称
    static let inboxEnglishShotName: String = "Screenshot 2026-12-29 at 10.00.00.png" // 英文系统截图测试文件名
    static let inboxChineseShotName: String = "截屏2026-12-29 10.05.00.png" // 中文系统截图测试文件名
    static let inboxCustomShotName: String = "architecture-diagram.webp" // 自定义截图目录无前缀图片文件名
    static let inboxDownloadPdfName: String = "design-spec.pdf" // 下载目录常规文档测试文件名
    static let inboxIgnoredPartialName: String = "archive.zip.crdownload" // 应被忽略的未完成下载临时文件名
    static let inboxIgnoredDesktopDocName: String = "plain-notes.txt" // 桌面目录非截图应被忽略的文件名
    static let inboxOverflowFileCount: Int = 12 // 验证倒序截断前 10 条时生成的总文件数
    static let inboxExpectedTruncatedCount: Int = 10 // 收件箱截断后的预期最大返回条数
    static let inboxBaseTimestampSeconds: TimeInterval = 1_798_500_000.0 // 收件箱确定性文件时间基准秒数
    static let inboxFileStepSeconds: TimeInterval = 60.0 // 收件箱文件递增时间间隔秒数
    static let fallbackTimestampMs: Int64 = 1_798_516_800_000 // 测试统一兜底毫秒时间戳

    static let iTermSessionPathA: String = "/Users/dev/Projects/SmartDesktop" // iTerm2 会话解析测试首条路径
    static let iTermSessionPathB: String = "/Users/dev/Projects/telemetry-api" // iTerm2 会话解析测试次条路径
    static let busExpectedDeliveredCount: Int = 2 // 事件总线恢复后预期送达单订阅者的信号条数
    static let sampleBundleId: String = "com.apple.dt.Xcode" // 事件总线活跃应用信号样例包标识
    static let sampleAppName: String = "Xcode" // 事件总线活跃应用信号样例名称
}
