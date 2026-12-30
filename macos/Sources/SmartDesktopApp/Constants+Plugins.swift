// 扩展 SmartDesktopApp 常量收口 Rust 插件设置分页文案、徽章配色与 Bridge 提示常量。
import Foundation

/// 扩展 AppConstants 集中管理 Rust 插件桥接提示与退出清理等待超时常量。
public extension AppConstants {
    static let bridgePluginHostUnavailableMessage: String =
        "Rust 插件宿主服务尚未初始化，请重启应用后重试。" // 未注入插件宿主时的 RPC 错误文案
    static let pluginTerminateWaitSeconds: TimeInterval = 2.5 // 应用退出时等待全部插件子进程优雅终止的最大阻塞秒数
}

/// 定义原生设置窗口「Rust 插件」分页的全部标题、状态标签、安全提示与按钮文本常量。
public enum RustPluginSettingsText {
    public static let tabTitle: String = "Rust 插件" // 设置侧边栏 Rust 插件分页标题
    public static let tabSubtitle: String = "本机 Rust 工具链状态、AI 插件授权策略与已安装原生采集插件" // 顶栏副标题
    public static let tabSymbol: String = "hammer.fill" // Rust 插件分页 SF Symbol 图标名
    public static let tabGradient: (UInt32, UInt32) = (0xF97316, 0xC2410C) // Rust 橙铜渐变方标色对
    public static let toolbarScan: String = "扫描插件" // 顶栏右侧快速扫描本地插件按钮标题

    public static let toolchainSection: String = "本机 Rust 工具链" // 工具链状态分区标题
    public static let toolchainReadyTitle: String = "Rust 工具链已就绪" // 工具链可用标题
    public static let toolchainMissingTitle: String = "未检测到 Rust 编译器（rustc）" // 工具链缺失标题
    public static let toolchainReadyPill: String = "已就绪" // 工具链可用状态胶囊
    public static let toolchainMissingPill: String = "未安装" // 工具链缺失状态胶囊
    public static let toolchainMissingHint: String =
        "SmartDesktop 不会私自下载工具链。请在终端执行以下命令安装 rustup 后点击「扫描本地插件」：" // 缺失说明
    public static let copyInstallCmd: String = "复制安装命令" // 复制 rustup 命令按钮
    public static let copiedInstallCmd: String = "已复制命令" // 已复制提示
    public static let rustcLabel: String = "rustc" // rustc 版本行标签
    public static let cargoLabel: String = "cargo" // cargo 版本行标签
    public static let notDetected: String = "未检测到" // 单项二进制缺失占位

    public static let policySection: String = "安全与授权策略" // 授权策略分区标题
    public static let autoApproveTitle: String = "自动批准并运行 AI 编译的 Rust 插件" // 开发者自动批准开关标题
    public static let autoApproveSubtitle: String =
        "默认关闭（推荐）。开启后，AI 生成并通过静态安全审计与编译的新插件将跳过人工源码预览直接启动运行。" // 自动批准安全说明
    public static let autoApproveWarningTag: String = "开发者选项" // 自动批准微标签

    public static let listSection: String = "已安装 Rust 插件" // 插件列表分区标题
    public static let scanButton: String = "扫描本地插件" // 扫描按钮文案
    public static let scanningButton: String = "扫描中…" // 扫描进行中文案
    public static let openDirButton: String = "打开插件目录" // 打开插件目录按钮文案
    public static let emptyTitle: String = "暂无已安装的 Rust 插件" // 空列表主标题
    public static let emptySubtitle: String =
        "可在智能指令栏或对话助手中让 AI 自动编写系统监控插件，或将本地 Rust 插件目录放入 Plugins 后点击扫描。" // 空列表说明

    public static let sourceAI: String = "AI 编译" // AI 生成插件来源微标签
    public static let sourceLocal: String = "本地插件" // 本地导入插件来源微标签
    public static let buildRustc: String = "rustc" // 单文件构建微标签
    public static let buildCargo: String = "cargo" // Cargo 项目构建微标签
    public static let statusPending: String = "待批准" // 待批准状态胶囊文案
    public static let statusRunning: String = "运行中" // 运行中状态胶囊文案
    public static let statusStopped: String = "已停用" // 已停用状态胶囊文案
    public static let statusCompileError: String = "编译失败" // 编译失败状态胶囊文案
    public static let statusRuntimeError: String = "运行异常" // 运行熔断状态胶囊文案

    public static let permMetrics: String = "系统指标" // 权限标签：系统指标
    public static let permFilesystem: String = "只读文件" // 权限标签：只读文件路径
    public static let permLocalhost: String = "仅回环网络" // 权限标签：仅回环网络
    public static let permSubprocess: String = "只读诊断子进程" // 权限标签：只读诊断子进程
    public static let permNone: String = "无额外系统权限" // 权限标签：无额外权限

    public static let actionApprove: String = "批准并运行" // 批准按钮标题
    public static let actionEnable: String = "启用" // 启用按钮标题
    public static let actionDisable: String = "停用" // 停用按钮标题
    public static let actionRemove: String = "移除" // 删除按钮标题
    public static let scanDoneFormat: String = "扫描完成，当前共发现 %d 个 Rust 插件。" // 扫描成功提示模板
}
