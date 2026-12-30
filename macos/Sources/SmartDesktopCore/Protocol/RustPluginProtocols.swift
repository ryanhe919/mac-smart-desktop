// 定义解耦 SmartDesktopLLM 与 SmartDesktopCollectors 的 Rust 插件编译与宿主管理窄协议。
import Foundation

/// 封装单次 Rust 插件编译请求所需的清单元数据与可选单文件源码文本。
public struct RustPluginCompileRequest: Sendable, Equatable {
    public let manifest: RustPluginManifest
    public let rustSource: String?

    /// 使用插件静态清单与可选单文件源码初始化编译请求。
    public init(manifest: RustPluginManifest, rustSource: String? = nil) {
        self.manifest = manifest
        self.rustSource = rustSource
    }
}

/// 封装 Rust 插件编译成功后的清单、源码哈希、可执行产物路径与预览文本。
public struct RustPluginCompileOutput: Sendable, Equatable {
    public let manifest: RustPluginManifest
    public let sourceHash: String
    public let binaryURL: URL
    public let sourcePreview: String?

    /// 使用清单、SHA-256 哈希、二进制地址与可选预览源码初始化编译输出。
    public init(
        manifest: RustPluginManifest,
        sourceHash: String,
        binaryURL: URL,
        sourcePreview: String?
    ) {
        self.manifest = manifest
        self.sourceHash = sourceHash
        self.binaryURL = binaryURL
        self.sourcePreview = sourcePreview
    }
}

/// 抽象本机 Rust 工具链探测与插件编译的外部 I/O 协议供生成服务与测试注入。
public protocol RustPluginCompiling: Sendable {
    /// 只读探测本机 rustc 与 cargo 可用状态并返回结构化工具链状态。
    func detectToolchain() async -> RustToolchainStatus

    /// 落盘源码清单并编译单文件或 Cargo 插件，失败时抛出带脱敏 stderr 的领域错误。
    func compile(_ request: RustPluginCompileRequest) async throws -> RustPluginCompileOutput
}

/// 抽象 Rust 插件目录扫描、授权启动、启停、删除与休眠回收的宿主协议。
public protocol RustPluginHosting: Sendable {
    /// 返回当前宿主管理的本地 Rust 插件根目录地址。
    var pluginsDirectoryURL: URL { get }

    /// 返回最近一次或即时探测的本机 Rust 工具链状态。
    func currentToolchainStatus() async -> RustToolchainStatus

    /// 返回当前宿主注册管理的全部 Rust 插件摘要列表。
    func listPlugins() async -> [RustPluginSummary]

    /// 扫描本地插件目录、核验源码哈希并按需编译发现的本地插件。
    func scanLocalPlugins() async -> (plugins: [RustPluginSummary], toolchain: RustToolchainStatus)

    /// 注册刚编译完成的 Rust 插件并按自动批准开关决定保持待批准或立即拉起运行。
    func registerCompiledPlugin(
        _ output: RustPluginCompileOutput,
        autoApprove: Bool
    ) async throws -> RustPluginSummary

    /// 核验源码哈希后批准指定插件并立即启动子进程采集。
    func approvePlugin(id: String) async throws -> RustPluginSummary

    /// 切换已批准插件的启用或停用状态并同步子进程生命周期。
    func setPluginEnabled(id: String, enabled: Bool) async throws -> RustPluginSummary

    /// 优雅终止插件子进程并彻底删除其磁盘插件目录与内存注册状态。
    func removePlugin(id: String) async throws

    /// 联动系统休眠或全局暂停状态暂停或恢复已启用插件子进程。
    func setPaused(_ paused: Bool) async

    /// 在应用退出前按 SIGTERM 到 SIGKILL 顺序清理全部运行中的插件子进程。
    func stopAll() async
}
