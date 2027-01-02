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
    public static let toolchainMissingPill: String = "未就绪" // 工具链缺失状态胶囊
    public static let toolchainSourceBundled: String = "内置离线" // 内置离线工具链来源徽章文案
    public static let toolchainSourceManaged: String = "自动托管" // 静默托管工具链来源徽章文案
    public static let toolchainSourceCustom: String = "自定义" // 自定义路径工具链来源徽章文案
    public static let toolchainSourceSystem: String = "系统" // 系统环境工具链来源徽章文案
    public static let toolchainSourceUnavailable: String = "未就绪" // 未就绪工具链来源徽章文案
    public static let toolchainWasmReadyTag: String = "WASM 沙箱就绪" // 工具链支持 wasm32-wasip1 目标时的微标签文案
    public static let toolchainRedetectButton: String = "重新探测" // 手动触发重新探测工具链按钮文案
    public static let toolchainRedetectingButton: String = "探测中…" // 正在探测工具链按钮文案
    public static let toolchainManagedCacheTitle: String = "托管工具链与编译缓存" // 托管工具链磁盘占用行标题
    public static let toolchainManagedCacheEmpty: String = "未占用本地托管空间（0 MB）" // 无托管缓存占用占位说明
    public static let toolchainCleanCacheButton: String = "清理托管缓存" // 清理托管工具链及缓存按钮文案
    public static let toolchainCleaningCacheButton: String = "清理中…" // 正在清理托管缓存按钮文案
    public static let toolchainCacheCleanedNotice: String = "已清理本地托管 Rust 工具链及共享 Cargo 缓存。" // 清理成功反馈文案
    public static let toolchainRedetectedReadyNotice: String = "工具链重新探测完成，当前编译环境已就绪。" // 重新探测就绪提示
    public static let toolchainRedetectedMissingNotice: String = "工具链重新探测完成，当前未发现可用的 Rust 编译环境。" // 重新探测缺失提示
    public static let toolchainDiskUsageMBFormat: String = "已占用 %.1f MB" // 托管工具链兆字节占用格式化模板
    public static let toolchainDiskUsageKBFormat: String = "已占用 %.0f KB" // 托管工具链千字节占用格式化模板
    public static let toolchainDiskUsageBytesPerKB: Double = 1_024.0 // 字节转千字节分母常数
    public static let toolchainDiskUsageBytesPerMB: Double = 1_048_576.0 // 字节转兆字节分母常数
    public static let toolchainDiagnosticSymbol: String = "exclamationmark.triangle.fill" // 工具链诊断提示行警告图标名
    public static let toolchainMissingHint: String =
        "SmartDesktop 不会私自下载工具链。请在终端执行以下命令安装 rustup 后点击「重新探测」：" // 缺失说明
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
    public static let engineWasmBadge: String = "WASM 沙箱" // 插件运行在 WasmKit WASI 沙箱中的紧凑徽章文案
    public static let engineNativeBadge: String = "原生进程" // 插件运行在原生 Mach-O 子进程中的紧凑徽章文案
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
    public static let removeConfirmTitleFormat: String = "确认移除插件「%@」？" // 移除 Rust 插件二次确认弹窗标题模板
    public static let removeConfirmMessage: String = "将停止运行、彻底删除插件磁盘源码目录，并同步移除所有绑定该插件的桌面小组件，此操作不可撤销。" // 移除 Rust 插件二次确认说明
    public static let removeConfirmAction: String = "确认移除" // 移除 Rust 插件二次确认破坏性按钮文案
    public static let cleanCacheConfirmTitle: String = "确认清理托管 Rust 工具链缓存？" // 清理托管工具链缓存二次确认弹窗标题
    public static let cleanCacheConfirmMessage: String = "将删除本地托管工具链与共享 Cargo 编译缓存以释放磁盘空间；下次编译插件时可能需要重新准备环境。" // 清理托管工具链缓存二次确认说明
    public static let cleanCacheConfirmAction: String = "确认清理" // 清理托管工具链缓存二次确认破坏性按钮文案
    public static let errorExpandButton: String = "展开全文" // 插件错误详情展开完整内容按钮文案
    public static let errorCollapseButton: String = "收起" // 插件错误详情收起按钮文案
    public static let errorCopyButton: String = "复制错误" // 插件错误详情一键复制按钮文案
    public static let errorCopiedButton: String = "已复制" // 插件错误详情复制完成反馈文案
}
