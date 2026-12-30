// 定义 SmartDesktopCollectors 本地信号采集模块的全部去抖、轮询、命令与规则常量。
import Foundation

/// 本地感知采集模块使用的统一常量集合。
public enum CollectorsConstants {
    public static let gitDebounceSeconds: TimeInterval = 3.0 // 项目仓库文件变更去抖秒数
    public static let devPortPollIntervalSeconds: TimeInterval = 8.0 // 本机监听开发端口轮询间隔秒数
    public static let iTerm2PollIntervalSeconds: TimeInterval = 30.0 // iTerm2 会话低频采集间隔秒数
    public static let chromeMinIntervalSeconds: TimeInterval = 10.0 // Chrome 标签采集最小间隔秒数
    public static let inboxDebounceSeconds: TimeInterval = 1.0 // 下载与截图收件箱变更去抖秒数
    public static let fsEventLatencySeconds: CFTimeInterval = 0.4 // FSEvents 内核事件聚合延迟秒数
    public static let gitCommandTimeoutSeconds: TimeInterval = 5.0 // 单个仓库 Git 状态与日志命令超时秒数
    public static let lsofCommandTimeoutSeconds: TimeInterval = 5.0 // lsof 监听端口与进程目录查询超时秒数
    public static let iTermAppleScriptTimeoutSeconds: TimeInterval = 3.0 // iTerm2 会话查询脚本超时秒数
    public static let nanosecondsPerSecond: UInt64 = 1_000_000_000 // 异步任务休眠秒转纳秒系数

    public static let gitExecutablePath: String = "/usr/bin/git" // 系统 Git 二进制绝对路径
    public static let lsofExecutablePath: String = "/usr/sbin/lsof" // 系统 lsof 二进制绝对路径
    public static let osascriptExecutablePath: String = "/usr/bin/osascript" // 系统 AppleScript 执行器绝对路径
    public static let gitStatusArgs: [String] = ["status", "--porcelain=v2", "--branch"] // Git 机器可读状态命令参数
    public static let gitLogArgs: [String] = ["log", "-1", "--format=%ct%x1f%s"] // Git 最近一次提交时间与摘要参数
    public static let lsofListenArgs: [String] = [
        "-iTCP",
        "-sTCP:LISTEN",
        "-P",
        "-n",
        "-F",
        "pcn",
    ] // lsof 监听 TCP 套接字查询参数
    public static let gitLogFieldSeparator: Character = "\u{001F}" // Git 日志时间与消息字段分隔符
    public static let gitBranchHeadPrefix: String = "# branch.head " // Git v2 分支头行前缀
    public static let gitBranchOidPrefix: String = "# branch.oid " // Git v2 提交哈希行前缀
    public static let gitBranchAbPrefix: String = "# branch.ab " // Git v2 领先与落后计数行前缀
    public static let gitDetachedHeadToken: String = "(detached)" // Git v2 游离头指针标识文本
    public static let gitDirtyPrefixes: [String] = ["1 ", "2 ", "u ", "? "] // Git v2 表示工作区未提交变更的行前缀
    public static let gitAheadPrefix: String = "+" // Git v2 领先提交计数前缀符号

    public static let collectorIdProjectGit: String = "collector.project_git" // 项目与 Git 采集器标识
    public static let collectorIdDevPort: String = "collector.dev_port" // 本地端口雷达采集器标识
    public static let collectorIdInbox: String = "collector.inbox" // 下载与截图收件箱采集器标识
    public static let collectorIdActiveApp: String = "collector.active_app" // 活跃应用切换采集器标识
    public static let collectorIdITerm2: String = "collector.iterm2" // iTerm2 会话采集器标识
    public static let collectorIdChrome: String = "collector.chrome" // Chrome 近期标签页采集器标识
    public static let fsWatcherQueuePrefix: String = "com.smartdesktop.fsevents." // 目录监听器串行队列前缀
    public static let iTerm2BundleId: String = "com.googlecode.iterm2" // iTerm2 应用包标识
    public static let chromeBundleId: String = "com.google.Chrome" // Google Chrome 应用包标识
    public static let chromeAppleScriptTimeoutSeconds: TimeInterval = 3.0 // Chrome 标签查询脚本超时秒数
    public static let chromeTabFieldSeparator: Character = "\u{001F}" // Chrome 标签标题与链接输出字段分隔符
    public static let chromeTabFallbackSeparator: Character = "\t" // Chrome 标签输出兼容制表符分隔符
    public static let chromeAllowedSchemes: Set<String> = ["http", "https"] // Chrome 标签采集允许的 URL 协议集合
    public static let chromeMaxTabsCount: Int = 12 // Chrome 标签信号最多去重保留的近期标签条数
    public static let chromeTabIdPrefix: String = "tab-" // Chrome 标签稳定标识前缀
    public static let chromeLocalhostHosts: Set<String> = ["localhost", "127.0.0.1", "::1"] // 本地开发服务器主机名集合
    public static let chromeGitHosts: [String] = ["github.com", "gitlab.com", "bitbucket.org"] // 代码托管平台主机名列表
    public static let chromeMinProjectNameLength: Int = 3 // 标题匹配项目名称所需的最小字符长度
    public static let chromeFrontActiveFlag: String = "1" // Chrome 前台窗口当前激活标签附加标记字段
    public static let chromePrivacyDomainBlacklist: [String] = [
        "1password.com",
        "bitwarden.com",
        "lastpass.com",
        "dashlane.com",
        "keepass.info",
        "icloud.com",
        "accounts.google.com",
        "mail.google.com",
        "login.microsoftonline.com",
        "login.live.com",
        "appleid.apple.com",
        "id.apple.com",
        "okta.com",
        "auth0.com",
        "chase.com",
        "bankofamerica.com",
        "wellsfargo.com",
        "citibank.com",
        "hsbc.com",
        "paypal.com",
        "stripe.com",
        "alipay.com",
        "pay.weixin.qq.com",
        "icbc.com.cn",
        "cmbchina.com",
        "ccb.com",
        "abchina.com",
        "boc.cn",
    ] // Chrome 标签采集严格屏蔽的银行、支付、密码管理器与隐私认证黑名单域名列表
    public static let chromePrivacyHostLabels: Set<String> = [
        "login",
        "signin",
        "auth",
        "oauth",
        "sso",
        "bank",
        "ebank",
        "pay",
        "payment",
        "payments",
        "checkout",
        "wallet",
        "vault",
        "passwords",
    ] // Chrome 标签采集过滤银行支付与登录鉴权子域名标签集合
    public static let chromeAppleScript: String = """
    tell application "Google Chrome"
        set sep to character id 31
        set outputLines to {}
        try
            if (count of windows) > 0 then
                set ft to active tab of front window
                set fTitle to title of ft
                if fTitle is missing value then set fTitle to ""
                set fURL to URL of ft
                if fURL is not missing value and fURL is not "" then
                    set end of outputLines to (fTitle & sep & fURL & sep & "1")
                end if
            end if
        end try
        repeat with w in windows
            try
                set at to active tab of w
                set aTitle to title of at
                if aTitle is missing value then set aTitle to ""
                set aURL to URL of at
                if aURL is not missing value and aURL is not "" then
                    set end of outputLines to (aTitle & sep & aURL)
                end if
            end try
        end repeat
        repeat with w in windows
            repeat with t in tabs of w
                try
                    set tabTitle to title of t
                    if tabTitle is missing value then set tabTitle to ""
                    set tabURL to URL of t
                    if tabURL is not missing value and tabURL is not "" then
                        set end of outputLines to (tabTitle & sep & tabURL)
                    end if
                end try
            end repeat
        end repeat
        set AppleScript's text item delimiters to linefeed
        return outputLines as text
    end tell
    """ // 优先读取前台窗口激活标签、其余窗口活跃标签及常规标签的只读 Google Chrome AppleScript 模板
    public static let iTerm2AppleScript: String = """
    tell application "iTerm2"
        set outputLines to {}
        try
            if (count of windows) > 0 then
                set curPath to variable named "path" of current session of current tab of current window
                if curPath is not missing value and curPath is not "" then
                    set end of outputLines to curPath
                end if
            end if
        end try
        repeat with w in windows
            repeat with t in tabs of w
                repeat with s in sessions of t
                    try
                        set p to variable named "path" of s
                        if p is not missing value and p is not "" then
                            set end of outputLines to p
                        end if
                    end try
                end repeat
            end repeat
        end repeat
        set AppleScript's text item delimiters to linefeed
        return outputLines as text
    end tell
    """ // 优先采集当前窗口活跃会话目录再汇总其余会话目录的 iTerm2 只读 AppleScript 模板

    public static let defaultIgnoredDirectories: [String] = [
        ".git/objects",
        "node_modules",
        ".build",
        "DerivedData",
        "dist",
        ".venv",
    ] // 文件系统事件监听默认忽略的高噪目录片段列表
    public static let maxProjectsCount: Int = 12 // 活跃项目信号最多保留的项目条数
    public static let maxDevPortsCount: Int = 16 // 本地监听端口雷达最多保留的端口条数
    public static let maxInboxItemsCount: Int = 10 // 临时收件浮岛最多保留的近期文件条数
    public static let maxGitDiscoveryDepth: Int = 2 // 工作区 Git 仓库受控发现的最大下钻目录深度
    public static let maxDirtyFilesToStat: Int = 12 // 单个仓库采样真实 mtime 的脏文件数量上限
    public static let maxConcurrentGitInspections: Int = 4 // 多仓库并发执行只读 Git 检查的最大并发度
    public static let maxTrackedFSEventPaths: Int = 192 // FSEvents 路径时间戳内存表触发裁剪的上限条数
    public static let retainedFSEventPaths: Int = 96 // FSEvents 路径时间戳内存表裁剪后保留的最新条数
    public static let gitIndexFileName: String = "index" // Git 暂存区索引文件名用于读取最近活跃 mtime
    public static let gitPorcelainRegularSpaceCount: Int = 8 // porcelain v2 普通变更行路径前的空格分隔数
    public static let gitPorcelainRenameSpaceCount: Int = 9 // porcelain v2 重命名变更行路径前的空格分隔数
    public static let gitPorcelainUnmergedSpaceCount: Int = 10 // porcelain v2 冲突变更行路径前的空格分隔数
    public static let millisecondsPerHour: Double = 3_600_000.0 // 单小时对应的毫秒数用于热度时间衰减
    public static let heatHalfLifeHours: Double = 72.0 // 项目活跃热度衰减半衰期小时数
    public static let heatChangeHalfLifeHours: Double = 96.0 // 未提交与未推送改动热度加分的衰减半衰期小时数
    public static let heatBaseWeight: Double = 0.72 // 时间衰减在项目综合热度中的基础权重
    public static let heatDirtyBonus: Double = 0.18 // 存在未提交改动时叠加的热度加分
    public static let heatAheadBonus: Double = 0.10 // 存在未推送提交时叠加的热度加分
    public static let heatMinScore: Double = 0.05 // 项目综合活跃热度的最低下限分
    public static let heatMaxScore: Double = 1.0 // 项目综合活跃热度的最高上限分
    public static let heatRoundingScale: Double = 100.0 // 项目热度保留两位小数的舍入系数

    public static let psExecutablePath: String = "/bin/ps" // 系统进程命令行参数批量查询工具绝对路径
    public static let psCommandTimeoutSeconds: TimeInterval = 3.0 // 批量 ps 命令参数查询超时秒数
    public static let localhostURLPrefix: String = "http://localhost:" // 本地监听服务默认拼接 URL 前缀
    public static let lsofEscapedSpace: String = "\\x20" // lsof 字段输出中转义空格的编码表示
    public static let lsofPidFieldPrefix: Character = "p" // lsof -F 进程标识字段前缀字符
    public static let lsofCommandFieldPrefix: Character = "c" // lsof -F 进程名字段前缀字符
    public static let lsofNameFieldPrefix: Character = "n" // lsof -F 套接字或路径字段前缀字符
    public static let frameworkNameOllama: String = "Ollama" // Ollama 本地大模型服务框架名
    public static let frameworkNameUvicorn: String = "Uvicorn" // Uvicorn ASGI 服务框架名
    public static let frameworkNameDocker: String = "Docker" // Docker 容器运行时服务框架名
    public static let frameworkNameVite: String = "Vite" // Vite 前端构建开发服务框架名
    public static let frameworkNameNextJS: String = "Next.js" // Next.js 全栈框架名
    public static let frameworkNameNuxt: String = "Nuxt" // Nuxt 全栈框架名
    public static let frameworkNameAstro: String = "Astro" // Astro 静态与岛屿架构框架名
    public static let frameworkNameStorybook: String = "Storybook" // Storybook 组件开发服务框架名
    public static let frameworkNameFastAPI: String = "FastAPI" // FastAPI Python 接口框架名
    public static let frameworkNameDjango: String = "Django" // Django Python 全栈框架名
    public static let frameworkNameFlask: String = "Flask" // Flask Python 轻量 Web 框架名
    public static let frameworkNameRails: String = "Rails" // Ruby on Rails Web 框架名
    public static let frameworkNameCargo: String = "Cargo" // Rust Cargo 开发服务框架名
    public static let frameworkNameNode: String = "Node" // Node.js 运行时服务框架名
    public static let frameworkNamePython: String = "Python" // Python 服务运行时框架名
    public static let frameworkNameGo: String = "Go" // Go 语言服务运行时框架名
    public static let frameworkNameSwift: String = "Swift" // Swift 服务端框架名
    public static let ollamaDefaultPort: Int = 11_434 // Ollama 服务默认监听端口号
    public static let viteHintPorts: Set<Int> = [5173, 4173, 5174] // 常见 Vite 开发服务器端口号集合
    public static let nextHintPorts: Set<Int> = [3000, 3001] // 常见 Next.js 开发服务器端口号集合
    public static let nodeProcessKeywords: [String] = ["node", "bun", "deno"] // Node 生态进程名关键字列表
    public static let pythonProcessKeywords: [String] = ["python", "gunicorn", "flask", "django"] // Python 生态进程名关键字列表
    public static let dockerProcessKeywords: [String] = ["docker", "vpnkit", "orbstack", "colima"] // Docker 生态进程名关键字列表
    public static let goProcessKeywords: [String] = ["go", "air", "dlv"] // Go 生态进程名关键字列表
    public static let swiftProcessKeywords: [String] = ["swift", "vapor", "hummingbird"] // Swift 生态进程名关键字列表
    public static let genericArgInspectProcessKeywords: [String] = [
        "node",
        "bun",
        "deno",
        "python",
        "ruby",
        "cargo",
        "go",
    ] // 需要通过批量 ps 命令行参数精细识别框架的通用运行时进程关键字列表
    public static let systemNoiseProcessNames: Set<String> = [
        "controlcenter",
        "rapportd",
        "airplayxpchelper",
        "mdnsresponder",
        "sharingd",
        "spotify",
        "identityservicesd",
        "bluetoothd",
        "remoted",
        "mediaremoted",
        "apsd",
        "cloudd",
        "bird",
        "commcenter",
        "coreaudiod",
        "windowserver",
        "loginwindow",
        "siri",
    ] // 未关联代码项目时过滤的 macOS 系统常驻与媒体后台噪声进程小写名集合

    public static let downloadsRelativePath: String = "Downloads" // 用户默认下载目录相对路径
    public static let desktopRelativePath: String = "Desktop" // 系统截图默认保存目录相对路径
    public static let screenCaptureDefaultsSuite: String = "com.apple.screencapture" // macOS 截图偏好配置域
    public static let screenCaptureLocationKey: String = "location" // macOS 截图保存路径偏好键名
    public static let inboxIdPrefix: String = "inbox-" // 收件箱条目稳定标识前缀
    public static let screenshotNamePrefixes: [String] = [
        "screenshot",
        "screen shot",
        "截屏",
        "屏幕快照",
    ] // 用于识别系统截图文件的小写文件名前缀列表
    public static let imageFileExtensions: Set<String> = [
        "png",
        "jpg",
        "jpeg",
        "webp",
        "heic",
        "gif",
        "tiff",
    ] // 判定截图或图片文件的扩展名集合
    public static let ignoredInboxFileNames: Set<String> = [
        ".DS_Store",
        ".localized",
    ] // 收件箱扫描忽略的系统辅助文件名集合
    public static let ignoredInboxExtensions: Set<String> = [
        "download",
        "crdownload",
        "part",
        "tmp",
    ] // 收件箱扫描忽略的未完成临时下载扩展名集合

    public static let rustcBinaryName: String = "rustc" // 本机 Rust 编译器可执行文件名
    public static let cargoBinaryName: String = "cargo" // 本机 Cargo 构建工具可执行文件名
    public static let rustCargoRelativeBin: String = ".cargo/bin" // 用户主目录下 rustup 默认工具链相对路径
    public static let rustToolchainSearchDirs: [String] = [
        "/opt/homebrew/bin",
        "/usr/local/bin",
    ] // macOS .app 环境下补充探测 Rust 工具链的标准系统目录
    public static let rustToolchainVersionFlag: String = "--version" // 工具链只读探测使用的版本参数
    public static let rustToolchainProbeTimeoutSeconds: TimeInterval = 5.0 // 探测 rustc/cargo 版本的超时秒数
    public static let rustCompileTimeoutSeconds: TimeInterval = 30.0 // 单文件 rustc 编译超时保护秒数
    public static let cargoCompileTimeoutSeconds: TimeInterval = 90.0 // 本地 Cargo 项目发布构建超时秒数
    public static let rustcEditionFlag: String = "--edition" // rustc 指定 Rust 版本标志名
    public static let rustcEditionValue: String = "2021" // 插件默认编译采用的 Rust 2021 版本
    public static let rustcOptimizeFlag: String = "-O" // rustc 开启发布级优化标志
    public static let rustcOutputFlag: String = "-o" // rustc 指定输出二进制路径标志
    public static let cargoBuildSubcommand: String = "build" // Cargo 编译子命令名
    public static let cargoReleaseFlag: String = "--release" // Cargo 发布优化构建标志
    public static let cargoManifestPathFlag: String = "--manifest-path" // Cargo 指定清单文件路径标志
    public static let pluginManifestFileName: String = "manifest.json" // 插件目录元数据清单文件名
    public static let pluginSourceHashFileName: String = "source.sha256" // 插件审计源码哈希记录文件名
    public static let pluginStateFileName: String = "plugin-state.json" // 插件授权与启停本地持久化状态文件名
    public static let pluginSourceDirName: String = "src" // 插件目录存放 Rust 源码的子目录名
    public static let pluginMainSourceFileName: String = "main.rs" // 单文件插件入口源码文件名
    public static let pluginBinDirName: String = "bin" // 插件目录存放编译产物可执行文件的子目录名
    public static let pluginCargoManifestFileName: String = "Cargo.toml" // Cargo 形态插件的包清单文件名
    public static let pluginCargoTargetDirName: String = "target" // Cargo 构建默认产物根目录名
    public static let pluginCargoReleaseDirName: String = "release" // Cargo 发布构建产物子目录名
    public static let pluginTempBinarySuffix: String = ".tmp" // 编译产物原子替换前使用的临时后缀
    public static let pluginRustFileExtension: String = "rs" // Rust 源码文件扩展名
    public static let pluginExecutablePosixMode: Int = 0o755 // 编译产物二进制文件赋予的可执行权限位
    public static let pluginMaxNDJSONLineBytes: Int = 65_536 // 插件标准输出单行 NDJSON 帧允许的最大字节上限
    public static let pluginMaxRestartAttempts: Int = 3 // 插件子进程异常退出后指数退避自动重启的最大次数
    public static let pluginRestartBaseDelaySeconds: TimeInterval = 1.0 // 插件崩溃指数退避重启的基础等待秒数
    public static let pluginShutdownGraceSeconds: TimeInterval = 2.0 // 停止插件子进程发送 SIGTERM 后等待退出的宽限秒数
    public static let pluginShutdownPollIntervalMs: UInt64 = 50 // 等待插件子进程退出时的短轮询间隔毫秒数
    public static let pluginTokenBucketBurst: Double = 2.0 // 插件信号令牌桶允许的最大突发帧数容量
    public static let pluginSHA256ByteHexFormat: String = "%02x" // SHA-256 单字节小写两位十六进制格式化模板
    public static let pluginPathEnvironmentKey: String = "PATH" // 子进程可执行文件搜索路径环境变量键名
    public static let pluginPathSeparator: String = ":" // POSIX PATH 环境变量分隔符
    public static let pluginNewlineByte: UInt8 = 0x0A // NDJSON 行分隔换行符字节值
    public static let pluginCarriageReturnByte: UInt8 = 0x0D // NDJSON 可选回车符字节值
    public static let pluginIgnoredCargoExtensions: Set<String> = [
        "d",
        "rlib",
        "rmeta",
        "dylib",
        "a",
    ] // 查找 Cargo 发布二进制产物时跳过的非可执行扩展名集合
}
