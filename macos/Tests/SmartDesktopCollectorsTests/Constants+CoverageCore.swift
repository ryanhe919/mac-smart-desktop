// 定义覆盖率深化测试中协调器、活跃应用与本地感知采集器用例共用的常量集合。
import Foundation

/// 覆盖率深化测试模块共用的本地采集器与协调器常量定义。
enum CoverageCollectorTestConstants {
    static let clockBaseSeconds: TimeInterval = 1_798_600_000.0 // 测试固定时钟基准秒级时间戳
    static let clockBaseMs: Int64 = 1_798_600_000_000 // 测试固定时钟基准毫秒时间戳
    static let tempWorkspacePrefixA: String = "sd-cov-coord-a-" // 协调器首个临时工作区目录前缀
    static let tempWorkspacePrefixB: String = "sd-cov-coord-b-" // 协调器热重载切换临时工作区目录前缀
    static let repoFolderAlpha: String = "alpha-app" // 协调器测试首个仓库目录名
    static let repoFolderBeta: String = "beta-service" // 协调器热重载测试第二个仓库目录名
    static let sampleProjectId: String = "proj-cov-alpha" // 协调器已知项目同步测试项目标识
    static let sampleProjectName: String = "alpha-app" // 协调器已知项目同步测试项目名称
    static let sampleProjectRoot: String = "/Users/dev/Projects/alpha-app" // 协调器已知项目同步测试项目路径
    static let sampleDevPort: Int = 5178 // 协调器端口关联测试端口号
    static let sampleDevPid: Int = 55_102 // 协调器端口关联测试进程号
    static let sampleITermPath: String = "/Users/dev/Projects/alpha-app" // 协调器 iTerm2 模拟会话路径
    static let sampleChromeTitle: String = "alpha-app Local Dev" // 协调器 Chrome 模拟标签标题
    static let sampleChromeURL: String = "http://localhost:5178/dashboard" // 协调器 Chrome 模拟标签链接
    static let sampleChromeLine: String = "alpha-app Local Dev\thttp://localhost:5178/dashboard\t1\n" // 协调器 Chrome osascript 模拟输出
    static let sampleGitStatusOut: String = "# branch.head main\n1 .M N... 100644 100644 100644 a b README.md\n" // 协调器 Git 状态模拟输出
    static let sampleGitLogOut: String = "1798599000\u{1F}feat: coordinator snapshot\n" // 协调器 Git 日志模拟输出
    static let sampleLsofListenOut: String = "p55102\ncnode\nn127.0.0.1:5178\n" // 协调器 lsof 监听端口模拟输出
    static let sampleLsofCwdOut: String = "p55102\nfcwd\nn/Users/dev/Projects/alpha-app\n" // 协调器 lsof 工作目录模拟输出
    static let samplePsOut: String = "55102 /usr/local/bin/node /Users/dev/Projects/alpha-app/node_modules/.bin/vite\n" // 协调器 ps 命令行模拟输出
    static let expectedAllCollectorsCount: Int = 6 // 协调器管理的本地采集器总数
    static let expectedAllTopicsCount: Int = 5 // 全开偏好下 scheduledTopics 预期返回主题总数
    static let asyncWaitStepNs: UInt64 = 20_000_000 // 异步事件流等待轮询单步纳秒间隔
    static let asyncWaitMaxSteps: Int = 50 // 异步事件流等待最大轮询步数
    static let invalidNotificationPayload: String = "not-a-running-application" // 验证活跃应用观察者忽略非法通知载荷的样本值
    static let missingRootPath: String = "/nonexistent/smartdesktop-cov-missing-dir" // 不存在目录路径测试样本
    static let watcherTempPrefix: String = "sd-cov-watcher-" // 目录监控测试临时目录前缀
    static let watcherDebounceMs: Int = 40 // 目录监控测试去抖窗口毫秒数
    static let watcherWaitNs: UInt64 = 180_000_000 // 目录监控事件落盘后等待回调纳秒数
    static let watcherSampleFileA: String = "event-a.txt" // 目录监控首个写入测试文件名
    static let watcherSampleFileB: String = "event-b.txt" // 目录监控第二个写入测试文件名
    static let watcherSampleContent: String = "watcher payload" // 目录监控测试写入正文
    static let gitTempPrefix: String = "sd-cov-git-" // Git 采集器异常路径测试临时目录前缀
    static let inboxTempPrefix: String = "sd-cov-inbox-" // 收件箱异常路径测试临时目录前缀
    static let inboxSymlinkTargetName: String = "real-report.pdf" // 收件箱符号链接测试真实目标文件名
    static let inboxSymlinkName: String = "alias-report.pdf" // 收件箱符号链接文件名
    static let inboxHiddenFileName: String = ".hidden-secret.png" // 收件箱隐藏文件测试文件名
    static let inboxDirectoryEntryName: String = "nested-folder" // 收件箱应被跳过的子目录名
    static let inboxZeroByteFileName: String = "empty-note.txt" // 收件箱零字节文件测试文件名
    static let gitTimeoutStderr: String = "git timed out" // 模拟 git 子进程超时 stderr 文本
    static let gitErrorStderr: String = "fatal: not a git repository" // 模拟损坏仓库 git stderr 文本
    static let gitEmptyRepoStderr: String = "fatal: your current branch 'main' does not have any commits yet" // 模拟空仓库 git log stderr 文本
    static let sampleTimeoutErrorDomain: String = "SmartDesktopCoverageTestError" // 模拟子进程抛错测试错误域
    static let sampleTimeoutErrorCode: Int = 9001 // 模拟子进程抛错测试错误码
    static let sampleFsErrorCode: Int = 9002 // 模拟文件系统抛错测试错误码
    static let pathSeparator: String = "/" // 临时目录前缀边界校验使用的路径分隔符
}
