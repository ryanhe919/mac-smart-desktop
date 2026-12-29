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

    static let chromeSmartDesktopId: String = "proj-smartdesktop" // Chrome 关联测试主项目标识
    static let chromeSmartDesktopName: String = "SmartDesktop" // Chrome 关联测试主项目名称
    static let chromeSmartDesktopRoot: String = "/Users/dev/Projects/SmartDesktop" // Chrome 关联测试主项目路径
    static let chromeTelemetryId: String = "proj-telemetry" // Chrome 关联测试次项目标识
    static let chromeTelemetryName: String = "telemetry-api" // Chrome 关联测试次项目名称
    static let chromeTelemetryRoot: String = "/Users/dev/Projects/telemetry-api" // Chrome 关联测试次项目路径
    static let chromeShortNameId: String = "proj-go" // 验证标题最小长度门槛的两字符项目标识
    static let chromeShortName: String = "go" // 验证标题最小长度门槛的两字符项目名
    static let chromeShortNameRoot: String = "/Users/dev/Projects/go" // 验证标题最小长度门槛的项目路径
    static let chromeBlockedHosts: [String] = [
        "chase.com",
        "online.chase.com",
        "icbc.com.cn",
        "paypal.com",
        "stripe.com",
        "alipay.com",
        "pay.weixin.qq.com",
        "1password.com",
        "vault.1password.com",
        "bitwarden.com",
        "accounts.google.com",
        "login.internal.dev",
        "auth.company.io",
        "sso.enterprise.org",
        "oauth.service.net",
        "ebank.demo.cn",
        "checkout.shop.example",
        "wallet.crypto.example",
        "passwords.browser.example",
    ] // 验证银行、支付、密码管理器与登录鉴权子域全部被拦截的黑名单主机列表
    static let chromeAllowedHosts: [String] = [
        "github.com",
        "docs.swift.org",
        "localhost",
        "developer.apple.com",
    ] // 验证正常开发与文档主机放行的白名单主机列表
    static let chromeBlockedSchemeURLs: [String] = [
        "chrome://extensions",
        "chrome-extension://abcdef/popup.html",
        "file:///etc/passwd",
        "javascript:alert(1)",
        "about:blank",
        "ftp://files.example.com/archive.tar.gz",
    ] // 验证非 http/https 非法协议全部被拦截的标签链接列表
    static let chromeLocalhostTabURL: String = "http://user:pass@localhost:5173/canvas?token=secret#panel" // 含凭据、查询串与片段的本地端口标签链接
    static let chromeExpectedLocalhostURL: String = "http://localhost:5173/canvas" // 脱敏规范化后的本地端口标签链接
    static let chromeLoopbackTabURL: String = "http://127.0.0.1:8080/health?verbose=1" // 验证 127.0.0.1 端口归属的本地标签链接
    static let chromeExpectedLoopbackURL: String = "http://127.0.0.1:8080/health" // 脱敏规范化后的 127.0.0.1 标签链接
    static let chromeGitHubTabURL: String = "https://github.com/org/SmartDesktop/pull/42?w=1" // 验证 GitHub 仓库路径归属项目的标签链接
    static let chromeExpectedGitHubURL: String = "https://github.com/org/SmartDesktop/pull/42" // 脱敏规范化后的 GitHub 标签链接
    static let chromeGitLabTabURL: String = "https://gitlab.com/team/telemetry-api/-/issues/9" // 验证 GitLab 仓库路径归属项目的标签链接
    static let chromeDocsTabTitle: String = "SmartDesktop Architecture Guide" // 验证技术文档标题归属项目的标签标题
    static let chromeDocsTabURL: String = "https://docs.swift.org/swift-book/guide" // 验证技术文档标题归属项目的标签链接
    static let chromeUnrelatedTitle: String = "Going Forward With Swift 6" // 验证短项目名不误匹配且无关页面返回空归属的标题
    static let chromeUnrelatedURL: String = "https://developer.apple.com/documentation/swift" // 无项目归属的常规文档标签链接
    static let chromeBulkTabCount: Int = 16 // 验证去重后最多截断 12 条时构造的唯一标签总数
    static let chromeDuplicateURLA: String = "https://DOCS.swift.org/guide?page=1" // 验证规范化去重的首个重复链接样本
    static let chromeDuplicateURLB: String = "https://docs.swift.org/guide#section2" // 验证规范化去重的次个重复链接样本
    static let chromeExpectedDedupURL: String = "https://docs.swift.org/guide" // 规范化去重后预期唯一保留的链接
    static let chromeExpectedCapCount: Int = 12 // Chrome 标签解析最多去重保留的条数上限
}
