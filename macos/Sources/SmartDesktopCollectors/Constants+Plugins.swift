// 扩展 CollectorsConstants 收口内置 Rust SDK、JSON 诊断、v2 协议、熔断窗口、KV、轮转日志与快照回滚常量。
import Foundation

/// 扩展本地采集器常量集合以统一管理 Rust 插件 SDK 缓存、双向协议 v2 与分层存储配额。
public extension CollectorsConstants {
    static let rustSDKCrateName: String = "sd_plugin_sdk" // 内置纯 std 微 SDK 的 Rust crate 名称
    static let rustSDKRlibFileName: String = "libsd_plugin_sdk.rlib" // 预编译与缓存的微 SDK rlib 文件名
    static let rustSDKABIMetadataFileName: String = "abi.json" // 随包预编译 rlib 的 ABI 元数据清单文件名
    static let rustSDKLibSourceFileName: String = "lib.rs" // 微 SDK 核心源码文件名
    static let rustSDKCacheDirName: String = ".sdk-cache" // 插件根目录下存放 SDK 缓存的隐藏目录名
    static let rustSDKCacheRlibDirName: String = "rlib" // SDK 缓存目录下存放按 commit 区分 rlib 的子目录名
    static let rustSDKCacheSrcDirName: String = "src" // SDK 缓存目录下存放 Cargo 离线镜像源码的子目录名
    static let rustSDKBundleSubpath: String = "rust-sdk/sd_plugin_sdk/src/lib.rs" // App Bundle 内置 SDK 源码相对路径
    static let rustSDKBundlePrebuiltSubpath: String = "rust-sdk/prebuilt" // App Bundle 预编译 rlib 相对目录路径
    static let rustSDKDevRepoSubpath: String = "tools/sd-plugin-sdk/src/lib.rs" // 开发态仓库内微 SDK 源码相对路径
    static let rustSDKHashPrefixLength: Int = 8 // SDK 源码与 rustc commit 缓存目录名截取哈希前缀长度
    static let rustSDKCompileErrorPreviewLength: Int = 300 // 编译内置微 SDK 失败时保留的 stderr 预览字符上限
    static let rustSDKMaxRepoAncestorDepth: Int = 10 // 开发态向上查找仓库根 tools 目录的最大层级数
    static let rustcVerboseVersionFlag: String = "-vV" // rustc 输出含 commit-hash 完整版本信息的参数
    static let rustcCommitHashPrefix: String = "commit-hash:" // rustc -vV 输出中提交哈希行的前缀标识
    static let rustcCrateTypeFlag: String = "--crate-type" // rustc 指定产物 crate 类型的参数名
    static let rustcCrateTypeRlib: String = "rlib" // rustc 编译静态 Rust 库产物类型值
    static let rustcCrateNameFlag: String = "--crate-name" // rustc 指定产物 crate 名称的参数名
    static let rustcExternFlag: String = "--extern" // rustc 链接外部预编译 rlib 依赖的参数名
    static let rustcErrorFormatFlag: String = "--error-format=json" // rustc 输出结构化 JSON 诊断的编译参数
    static let rustcMaxJSONDiagnostics: Int = 6 // 编译失败时从 JSON 诊断中最多提取的错误条目数
    static let rustcDiagnosticMaxChars: Int = 2_500 // 供 LLM 自愈消费的结构化诊断文本最大字符数
    static let rustcDiagnosticErrorLevel: String = "error" // rustc JSON 诊断中代表编译错误的级别标识

    static let pluginProtocolVersionV2: Int = 2 // 双向 NDJSON-RPC v2 通信协议版本号
    static let pluginProtocolVersionV2String: String = "2" // 注入插件子进程环境的 v2 协议版本字符串
    static let pluginMaxConcurrentCommands: Int = 8 // 单个运行中插件允许同时在途的双向指令并发硬上限
    static let pluginCommandBusyErrorCode: String = "PLUGIN_BUSY" // 超过并发在途命令上限时立即返回的错误标识
    static let pluginCommandTimeoutMinMs: Int = 500 // 双向指令允许的最小超时毫秒下限
    static let pluginCommandTimeoutMaxMs: Int = 30_000 // 双向指令允许的最大超时毫秒硬上限
    static let pluginCommandTimeoutDefaultMs: Int = 10_000 // 未显式指定超时时间时的默认双向指令超时毫秒数
    static let pluginHeartbeatIntervalSeconds: TimeInterval = 30.0 // v2 插件子进程周期心跳 ping 探测间隔秒数
    static let pluginHeartbeatMaxMissedPongs: Int = 2 // 连续缺失心跳 pong 响应触发假死告警与重启诊断的阈值
    static let nanosecondsPerMillisecond: UInt64 = 1_000_000 // 毫秒转换为纳秒的固定换算系数
    static let pluginEnvPluginIdKey: String = "SD_PLUGIN_ID" // 注入插件子进程环境的插件标识变量名
    static let pluginEnvProtocolVersionKey: String = "SD_PROTOCOL_VERSION" // 注入插件子进程环境的协议版本变量名
    static let pluginEnvPATHKey: String = "PATH" // 注入与补全插件子进程可执行搜索路径的环境变量键名
    static let pluginEnvPATHSeparator: String = ":" // POSIX PATH 环境变量条目拼接分隔符
    static let pluginEnvDefaultSystemPATHDirectories: [String] = [
        "/usr/bin",
        "/bin",
        "/usr/sbin",
        "/sbin",
    ] // 宿主环境缺失 PATH 时默认注入的 macOS 基础系统目录列表
    static let pluginEnvFallbackPATHDirectories: [String] = [
        "/opt/homebrew/bin",
        "/usr/local/bin",
        "/Applications/Orca.app/Contents/Resources/bin",
    ] // 面向 GUI 启动态追加补全的常见本机命令行工具目录列表
    static let pluginEnvWhitelistKeys: [String] = [
        "PATH",
        "HOME",
        "USER",
        "LANG",
        "LC_ALL",
        "TMPDIR",
    ] // 拉起插件子进程时仅保留的安全环境变量白名单键列表
    static let pluginStableWindowSeconds: TimeInterval = 60.0 // 插件需连续稳定运行满此时长才清零崩溃重试计数
    static let pluginShutdownFlushSeconds: TimeInterval = 1.0 // 休眠或停用发送 shutdown 帧后等待插件刷盘的秒数
    static let pluginShutdownReasonSleep: String = "system_sleep" // 系统休眠前下发给插件的优雅退出原因标识
    static let pluginShutdownReasonAppExit: String = "app_exit" // 应用退出前下发给插件的优雅退出原因标识
    static let pluginShutdownReasonDisabled: String = "disabled" // 用户停用或孤儿暂停时下发的退出原因标识
    static let pluginShutdownReasonRestart: String = "restart" // 插件重启或回滚前下发的退出原因标识
    static let pluginDropWarnMaxPerMinute: Int = 3 // 单个插件每分钟最多记录的非法或超长丢帧告警条数
    static let pluginDropWarnWindowSeconds: TimeInterval = 60.0 // 插件丢帧告警限流滑动统计窗口秒数

    static let pluginDataDirName: String = "data" // 插件目录下存放宿主代管 KV 数据的子目录名
    static let pluginKVFileName: String = "kv.json" // 插件宿主代管持久化 KV 文件名
    static let pluginKVMaxKeys: Int = 64 // 单个插件持久化 KV 允许保存的最大键数量
    static let pluginKVMaxKeyBytes: Int = 64 // 单个插件 KV 键名允许的最大 UTF-8 字节长度
    static let pluginKVMaxTotalBytes: Int = 65_536 // 单个插件持久化 KV 序列化后的最大字节上限
    static let pluginKVFlushDebounceMs: UInt64 = 500 // 宿主代管 KV 变更防抖落盘延迟毫秒数

    static let pluginLogsDirName: String = "logs" // 插件目录下存放轮转运行日志的子目录名
    static let pluginLogFileName: String = "plugin.log" // 插件当前活跃运行日志文件名
    static let pluginLogRotatedFileName: String = "plugin.log.1" // 插件上一代轮转归档日志文件名
    static let pluginLogSingleFileMaxBytes: Int = 262_144 // 单个日志文件触发轮转的字节上限（两份总计 512KB）
    static let pluginLogMaxLinesPerSecond: Int = 20 // 单个插件每秒允许写入运行日志的最大行数
    static let pluginLogMaxLineChars: Int = 1_024 // 单条运行日志允许保留的最大字符长度
    static let pluginDefaultLogReadLimit: Int = 100 // 读取插件运行日志默认返回的最新行数
    static let pluginLogAllowedLevels: Set<String> = ["debug", "info", "warn", "error"] // 插件日志帧允许的合法级别集合
    static let pluginNativeLogLabel: String = "Plugin" // 原生进程运行器输出限流丢帧告警日志的前缀标签
    static let pluginWasmLogLabel: String = "WASM plugin" // WASM 沙箱运行器输出限流丢帧告警日志的前缀标签
    static let pluginCommandFailedFallbackMessage: String = "Plugin command failed" // 插件命令响应缺少错误码与消息时的默认提示文案
    static let pluginResponseScalarValueKey: String = "value" // 非对象插件命令响应载荷包装为字典时的统一键名

    static let pluginSnapshotsDirName: String = "snapshots" // 插件目录下存放历史已批准版本快照的子目录名
    static let pluginMaxSnapshots: Int = 3 // 单个插件按 FIFO 最多保留的历史快照份数
    static let pluginSnapshotHashPrefixLength: Int = 8 // 快照目录名附加的源码哈希前缀字符长度
    static let pluginApprovedHashSeparator: String = ":" // SQLite approved_sha256 中拼接源码摘要与编译产物摘要的分隔符

    static let applicationSupportRelativePath: String = "Library/Application Support" // 用户主目录下应用支持目录相对路径
    static let bundledRustToolchainRelativePath: String = "Contents/Helpers/rust-toolchain" // 全量离线包内嵌便携工具链相对路径
    static let managedToolchainCurrentSymlinkName: String = "current" // 托管工具链激活版本的原子符号链接名称
    static let managedToolchainCargoTargetDirName: String = "cargo-target" // 托管工具链共享 Cargo 编译产物缓存目录名
    static let managedToolchainCargoHomeDirName: String = "cargo-home" // 托管工具链隔离 CARGO_HOME 缓存目录名
    static let managedToolchainVersionDirPrefix: String = "rust-" // 托管工具链按版本与架构落盘目录名称前缀
    static let managedToolchainStagingDirPrefix: String = ".staging-" // 托管工具链下载与验签阶段临时暂存目录前缀
    static let managedToolchainTempLinkPrefix: String = ".current-" // 原子切换 current 符号链接使用的临时软链前缀
    static let managedToolchainBackupDirPrefix: String = ".backup-" // 覆盖同版本托管目录前用于回滚的临时备份前缀
    static let managedToolchainExtractedDirName: String = "extracted" // 暂存目录内用于解压归档的子目录名
    static let customRustToolchainEnvKey: String = "SMARTDESKTOP_RUST_TOOLCHAIN_DIR" // 用户自定义便携或外部 Rust 工具链根目录环境变量键名
    static let portableToolchainBinDirName: String = "bin" // 便携工具链可执行文件子目录名
    static let portableToolchainLinkerBinaryName: String = "sd-darwin-ld" // 便携工具链自研无 CLT Darwin 链接驱动垫片文件名
    static let portableToolchainLLDBinaryName: String = "rust-lld" // 便携工具链内置 LLVM 链接器文件名
    static let portableToolchainLibDirName: String = "lib" // 便携工具链共享库与标准库根目录名
    static let portableToolchainRustlibDirName: String = "rustlib" // 便携工具链按目标三元组存放标准库与链接器的子目录名
    static let portableToolchainLLDTargetTriples: [String] = [
        "aarch64-apple-darwin",
        "arm64-apple-darwin",
        "x86_64-apple-darwin",
    ] // 便携工具链在 lib/rustlib 下查找 rust-lld 的目标三元组列表
    static let portableToolchainSDKStubDirName: String = "sdk-stub" // 便携工具链 Clean-room Darwin SDK 占位目录名
    static let portableToolchainLibSystemTBDSubpath: String = "sdk-stub/usr/lib/libSystem.tbd" // Clean-room MIT 最小 Darwin 符号表相对路径
    static let portableToolchainSDKDirName: String = "sd-sdk" // 便携工具链预编译微 SDK 与 ABI 元数据目录名
    static let portableToolchainSDKSourceSubpath: String = "sd-sdk/src/lib.rs" // 便携工具链随包微 SDK 源码镜像相对路径

    static let xcodeSelectExecutablePath: String = "/usr/bin/xcode-select" // 校验系统真实 Xcode CLT 路径的原生工具绝对路径
    static let xcodeSelectPrintPathFlag: String = "-p" // xcode-select 输出当前开发者目录路径的只读参数
    static let cltDirectClangSubpath: String = "usr/bin/clang" // 独立命令行工具目录下 clang 相对路径
    static let cltToolchainClangSubpath: String = "Toolchains/XcodeDefault.xctoolchain/usr/bin/clang" // Xcode 应用包内默认工具链 clang 相对路径
    static let rustVersionBannerMaxLength: Int = 128 // 工具链版本横幅文本允许保留的最大字符长度

    static let rustcSysrootFlag: String = "--sysroot" // rustc 指定便携工具链 sysroot 根目录的编译参数
    static let rustcCodegenFlag: String = "-C" // rustc 传递代码生成与链接器选项的参数标志
    static let rustcLinkerCodegenPrefix: String = "linker=" // rustc -C 指定自定义链接驱动的前缀
    static let cargoEnvRustcKey: String = "RUSTC" // Cargo 环境变量中指定 rustc 编译器绝对路径的键名
    static let cargoEnvArm64LinkerKey: String = "CARGO_TARGET_AARCH64_APPLE_DARWIN_LINKER" // Cargo 指定 Apple Silicon 链接器的环境变量键名
    static let cargoEnvX86LinkerKey: String = "CARGO_TARGET_X86_64_APPLE_DARWIN_LINKER" // Cargo 指定 Intel Mac 链接器的环境变量键名
    static let cargoEnvHomeKey: String = "CARGO_HOME" // Cargo 隔离主缓存目录的环境变量键名
    static let cargoEnvTargetDirKey: String = "CARGO_TARGET_DIR" // Cargo 共享编译产物缓存目录的环境变量键名
    static let rustupToolchainEnvKey: String = "RUSTUP_TOOLCHAIN" // 需从便携编译子进程环境中显式清除防污染的 rustup 变量键名
    static let sdkRootEnvironmentKey: String = "SDKROOT" // 便携编译注入以阻断 rustc 隐式调用 xcrun 的 SDK 根目录环境变量键名

    static let managedToolchainHTTPScheme: String = "https" // 托管工具链下载唯一允许的安全协议名
    static let managedToolchainTrustedHosts: Set<String> = [
        "github.com",
        "objects.githubusercontent.com",
        "release-assets.githubusercontent.com",
        "github-releases.githubusercontent.com",
    ] // 托管工具链下载信任边界允许的官方 HTTPS 主机域名白名单
    static let managedToolchainTarExecutablePath: String = "/usr/bin/tar" // 解压托管工具链压缩归档使用的系统 tar 绝对路径
    static let managedToolchainTarZstdFlag: String = "--zstd" // tar 启用 zstd 流式解压的参数标志
    static let managedToolchainTarExtractFlag: String = "-xf" // tar 从指定归档文件解包的参数标志
    static let managedToolchainTarChangeDirFlag: String = "-C" // tar 指定解压目标输出目录的参数标志
    static let managedToolchainZstdExtensions: [String] = [".tar.zst", ".zst"] // 识别需追加 --zstd 标志的压缩归档后缀列表
    static let managedToolchainSafeArchiveStem: String = "toolchain" // 托管工具链下载落盘使用的固定安全归档文件主干名
    static let managedToolchainAllowedArchiveExtensions: [String] = [
        ".tar.zst",
        ".tar.gz",
        ".tgz",
        ".tar.xz",
        ".tar",
        ".zst",
    ] // 托管工具链归档推导固定安全文件名允许匹配的压缩后缀白名单
    static let managedToolchainDefaultArchiveName: String = "toolchain.tar.zst" // 下载链接缺少有效文件名时使用的默认归档名
    static let managedToolchainExtractTimeoutSeconds: TimeInterval = 120.0 // 解压托管工具链归档的最大超时保护秒数
    static let managedToolchainDownloadTimeoutSeconds: TimeInterval = 300.0 // 流式下载托管工具链归档的最大请求超时秒数
    static let managedToolchainCryptoChunkSize: Int = 65_536 // 流式校验归档文件 SHA-256 每次读取的缓冲字节数
    static let managedToolchainKeepVersionsCount: Int = 1 // 托管工具链磁盘回收默认保留的最新版本目录数量
    static let managedToolchainSafeTokenRegex: String = "^[A-Za-z0-9._-]{1,64}$" // 校验工具链版本号与架构名防路径穿越的正则模式
    static let managedToolchainHTTPStatusOKMin: Int = 200 // 托管工具链下载接受的最小 HTTP 成功状态码
    static let managedToolchainHTTPStatusOKMax: Int = 299 // 托管工具链下载接受的最大 HTTP 成功状态码

    static let rustcTargetFlag: String = "--target" // rustc 指定交叉编译目标三元组的参数标志
    static let rustcWasmTargetTriple: String = "wasm32-wasip1" // WASM WASI 沙箱插件使用的目标三元组名称
    static let rustcCrateTypeCdylib: String = "cdylib" // 编译 WASM Reactor 动态模块使用的 crate 类型
    static let rustcPrintFlag: String = "--print" // rustc 查询编译器内置信息的参数标志
    static let rustcPrintSysrootArg: String = "sysroot" // rustc --print 查询活动 sysroot 目录的子参数
    static let rustStdRlibPrefix: String = "libstd-" // 校验目标标准库存在性时匹配的 libstd 文件名前缀
    static let rustRlibFileSuffix: String = ".rlib" // Rust 静态库产物文件扩展名后缀
    static let rustSDKWasmRlibFileName: String = "libsd_plugin_sdk_wasm32.rlib" // 预编译与缓存的 wasm32 微 SDK rlib 文件名
    static let rustSDKCacheWasmRlibDirName: String = "rlib-wasm32" // SDK 缓存目录下存放 wasm32 rlib 的子目录名
    static let pluginWasmFileExtension: String = "wasm" // WASM 沙箱插件编译产物文件扩展名
    static let pluginWasmPosixMode: Int = 0o644 // WASM 字节码产物文件使用的只读非可执行权限位

    static let wasmMemoryLimitBytes: Int = 33_554_432 // 单个 WASM 沙箱实例线性内存硬上限（32 MB）
    static let wasmTableElementLimit: Int = 10_000 // 单个 WASM 沙箱实例表元素增长硬上限
    static let wasmFuelBudgetPerStep: UInt64 = 50_000_000 // 单次 sd_wasm_step 调用分配的默认 Fuel 指令预算
    static let wasmStepTimeoutSeconds: TimeInterval = 5.0 // 单次常规 WASM step 调用的 Epoch 中断超时秒数
    static let wasmEpochMinTimeoutSeconds: TimeInterval = 0.05 // 允许设置的最小 Epoch 中断超时秒数下限
    static let wasmMaxInputBytes: Int = 65_536 // 单次写入 WASM 线性内存的输入 NDJSON 帧字节上限
    static let wasmMaxOutputBytes: Int = 524_288 // 单次读取 WASM 线性内存的多行 NDJSON 输出字节上限
    static let wasmExportMemoryName: String = "memory" // WASM 模块导出的默认线性内存名称
    static let wasmExportAllocName: String = "sd_wasm_alloc" // WASM Reactor ABI 导出的分配器函数名
    static let wasmExportDeallocName: String = "sd_wasm_dealloc" // WASM Reactor ABI 导出的释放器函数名
    static let wasmExportFreeOutputName: String = "sd_wasm_free_output" // WASM Reactor ABI 导出的输出缓冲释放函数名
    static let wasmExportStepName: String = "sd_wasm_step" // WASM Reactor ABI 导出的单步调度函数名
    static let wasmRunnerQueueLabelPrefix: String = "com.smartdesktop.wasm-plugin." // WASM 插件串行执行队列名称前缀
    static let wasmEpochQueueLabelPrefix: String = "com.smartdesktop.wasm-epoch." // WASM Epoch 定时中断队列名称前缀
    static let wasmWASIModuleName: String = "wasi_snapshot_preview1" // WASI Preview 1 宿主导入模块名称
    static let wasmWASIErrnoSuccess: UInt32 = 0 // WASI Preview 1 系统调用成功返回码
    static let wasmWASIErrnoROFS: UInt32 = 69 // WASI Preview 1 只读文件系统拒绝错误码（EROFS）
    static let wasmWASIStdoutFD: UInt32 = 1 // WASI 标准输出文件描述符编号
    static let wasmWASIStderrFD: UInt32 = 2 // WASI 标准错误输出文件描述符编号
    static let wasmWASIFirstPreopenFD: UInt32 = 3 // WASI 非 stdio 预打开与客体文件描述符起始编号
    static let wasmWASIFdWriteName: String = "fd_write" // WASI 文件描述符写入系统调用名称
    static let wasmWASIPathOpenName: String = "path_open" // WASI 目录相对打开文件或目录系统调用名称
    static let wasmWASIFdStatGetName: String = "fd_fdstat_get" // WASI 查询文件描述符权限位系统调用名称
    static let wasmWASIFdStatSetFlagsName: String = "fd_fdstat_set_flags" // WASI 修改文件描述符标志系统调用名称
    static let wasmWASIFdRenumberName: String = "fd_renumber" // WASI 重编号文件描述符系统调用名称
    static let wasmWASIFdStatStructBytes: Int = 24 // WASI fdstat 结构体固定字节长度
    static let wasmWASIFdStatRightsBaseOffset: Int = 8 // WASI fdstat 中 fs_rights_base 字段字节偏移量
    static let wasmWASIFdStatRightsInheritingOffset: Int = 16 // WASI fdstat 中 fs_rights_inheriting 字段字节偏移量
    static let wasmWASIPathOpenArgCount: Int = 9 // WASI path_open 系统调用固定参数个数
    static let wasmWASIPathOpenOFlagsIndex: Int = 4 // WASI path_open 参数中 oflags 索引位置
    static let wasmWASIPathOpenRightsBaseIndex: Int = 5 // WASI path_open 参数中 fs_rights_base 索引位置
    static let wasmWASIPathOpenRightsInheritingIndex: Int = 6 // WASI path_open 参数中 fs_rights_inheriting 索引位置
    static let wasmWASIPathOpenFDFlagsIndex: Int = 7 // WASI path_open 参数中 fdflags 索引位置
    static let wasmWASIMutatingSyscalls: Set<String> = [
        "path_create_directory",
        "path_unlink_file",
        "path_remove_directory",
        "path_rename",
        "path_symlink",
        "path_link",
        "path_filestat_set_times",
        "fd_pwrite",
        "fd_allocate",
        "fd_filestat_set_size",
        "fd_filestat_set_times",
    ] // 只读 WASM 沙箱中无条件返回 EROFS 的全部写与变更类 WASI 系统调用集合
    static let wasmWASIMutatingOFlagsMask: UInt32 = (1 << 0) | (1 << 3) // WASI path_open 禁止的 oflags 掩码（CREAT | TRUNC）
    static let wasmWASIMutatingFDFlagsMask: UInt32 = 1 << 0 // WASI 禁止的 fdflags 掩码（APPEND）
    static let wasmWASIMutatingRightsMask: UInt64 =
        (1 << 0)
            | (1 << 4)
            | (1 << 6)
            | (1 << 8)
            | (1 << 9)
            | (1 << 10)
            | (1 << 11)
            | (1 << 12)
            | (1 << 16)
            | (1 << 17)
            | (1 << 19)
            | (1 << 20)
            | (1 << 22)
            | (1 << 23)
            | (1 << 24)
            | (1 << 25)
            | (1 << 26) // WASI Preview 1 全部写与文件系统变更权限位掩码
    static let wasmDeniedExactPaths: Set<String> = [
        "/",
        "/var",
        "/private",
        "/private/var",
        "/var/folders",
        "/private/var/folders",
    ] // WASI 预打开目录严格拒绝直接挂载的根目录与宽泛临时根目录集合
    static let wasmDeniedPathPrefixes: [String] = [
        "/System",
        "/Library",
        "/etc",
        "/private/etc",
        "/usr",
        "/bin",
        "/sbin",
        "/dev",
        "/Volumes",
        "/var/db",
        "/var/root",
        "/var/log",
        "/var/run",
        "/var/spool",
        "/var/audit",
        "/var/vm",
        "/var/protected",
        "/private/var/db",
        "/private/var/root",
        "/private/var/log",
        "/private/var/run",
        "/private/var/spool",
        "/private/var/audit",
        "/private/var/vm",
        "/private/var/protected",
    ] // WASI 预打开目录严格拒绝挂载的系统敏感目录前缀列表
    static let wasmDeniedHomeSubpaths: [String] = [
        ".ssh",
        ".aws",
        ".gnupg",
        ".kube",
        "Library/Keychains",
        "Library/Cookies",
        "Library/LaunchAgents",
        "Library/Application Support/SmartDesktop",
    ] // WASI 预打开目录严格拒绝挂载的用户主目录敏感子路径列表
}
