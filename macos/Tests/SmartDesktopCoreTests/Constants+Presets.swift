// 扩展 CoreTestConstants 定义桌面方案包 ZIP 引擎、契约校验、布局适配与本地方案库测试常量。
import Foundation

/// 扩展核心测试常量以收口 ADR-0013 桌面方案归档与本地方案库测试夹具常量。
extension CoreTestConstants {
    static let presetFixtureRelativePath: String = "shared/fixtures/preset-bundle.fixture.json" // 共享方案包确定性夹具相对路径
    static let presetTempDirPrefix: String = "smartdesktop-preset-core-test-" // 方案核心测试临时目录前缀
    static let presetUnzipExecutablePath: String = "/usr/bin/unzip" // 系统原生 unzip 互操作校验工具路径
    static let presetPythonExecutablePath: String = "/usr/bin/python3" // 系统 Python zipfile 互操作校验工具路径
    static let presetSampleId: String = "dev-focus-core-v1" // 方案包核心测试主方案标识
    static let presetSecondId: String = "writing-zen-v2" // 本地方案库排序测试次方案标识
    static let presetSampleName: String = "核心测试桌面方案" // 方案包核心测试主方案名称
    static let presetSecondName: String = "写作专注方案" // 本地方案库次方案展示名称
    static let presetRenamedName: String = "重命名后的极简方案" // 本地方案库重命名测试目标名称
    static let presetSampleAppVersion: String = "0.4.4" // 方案包测试来源应用版本号
    static let presetOlderTimestampMs: Int64 = 1_798_516_800_000 // 本地方案库排序测试较早毫秒时间戳
    static let presetNewerTimestampMs: Int64 = 1_798_517_900_000 // 本地方案库排序测试较新毫秒时间戳
    static let presetRenamedTimestampMs: Int64 = 1_798_518_500_000 // 本地方案库重命名测试目标毫秒时间戳
    static let presetSampleAssetRef: String = "a1b2c3d4e5f60708_b22.webp" // 方案包测试受控预模糊背景图资产标识
    static let presetSampleAssetArchivePath: String = "assets/a1b2c3d4e5f60708_b22.webp" // 方案包测试预模糊背景图归档路径
    static let presetSampleRawArchivePath: String = "assets/.raw-a1b2c3d4e5f60708.png" // 方案包测试低清未模糊原图归档路径
    static let presetSampleWallpaperArchivePath: String = "wallpaper/desktop.png" // 方案包测试桌面壁纸归档路径
    static let presetSamplePluginId: String = "gpu-thermal" // 方案包测试 Rust 插件标识
    static let presetSamplePluginDir: String = "plugins/gpu-thermal" // 方案包测试插件归档相对目录
    static let presetSamplePluginManifestPath: String = "plugins/gpu-thermal/manifest.json" // 方案包测试插件清单归档路径
    static let presetSamplePluginMainPath: String = "plugins/gpu-thermal/src/main.rs" // 方案包测试插件主源码归档路径
    static let presetSamplePluginTopic: String = "plugin.gpu-thermal.metrics" // 方案包测试插件信号主题
    static let presetSampleRustSource: String = "fn main() {\n    println!(\"{\\\"tempC\\\":54}\");\n}\n" // 合法纯文本 Rust 插件源码样本
    static let presetSampleExtraAssetPath: String = "assets/b2c3d4e5f6070809_b18.png" // 构造归档夹带未声明额外文件使用的白名单路径
    static let presetSampleSandboxHTML: String = "<div class=\"sd-widget-root\"><span>Thermal 54C</span></div>" // 合法沙箱卡片测试 HTML 片段
    static let presetZipRepeatCount: Int = 256 // 构造可压缩重复文本触发 Deflate 压缩的重复次数
    static let presetZipSymlinkExternalAttrs: UInt32 = 0o120777 << 16 // 构造恶意 POSIX 符号链接条目的 ZIP 外部属性
    static let presetZipEntryOverflowCount: Int = 129 // 超过 128 条目上限的恶意 ZIP 条目总数
    static let presetZipSingleBombBytes: Int = 16_777_217 // 超过 16 MB 单文件上限的解压炸弹字节数
    static let presetZipManifestBombBytes: Int = 4_194_305 // 超过 4 MB preset.json 上限的解压炸弹字节数
    static let presetZipTotalBombEntryBytes: Int = 14_000_000 // 构造累计 70 MB 超过 64 MB 总解压炸弹的单条目字节数
    static let presetZipTotalBombEntryCount: Int = 5 // 构造累计 70 MB 总解压炸弹的条目数量
    static let presetZipValidAssetPaddingBytes: Int = 256 // 构造合法最小图像样本的字节长度
    static let presetZipValidWallpaperBytes: Int = 2_048 // 构造合法桌面壁纸样本的字节长度（>= 1 KB）
    static let presetZipMachOLittleEndianMagic: [UInt8] = [0xCF, 0xFA, 0xED, 0xFE, 0x0C, 0x00, 0x00, 0x01] // 64 位小端 Mach-O 二进制魔数测试字节
    static let presetZipMachOFatMagic: [UInt8] = [0xCA, 0xFE, 0xBA, 0xBE, 0x00, 0x00, 0x00, 0x02] // Universal Fat Mach-O 二进制魔数测试字节
    static let presetZipWasmMagic: [UInt8] = [0x00, 0x61, 0x73, 0x6D, 0x01, 0x00, 0x00, 0x00] // WebAssembly 二进制模块魔数测试字节
    static let presetZipBadPaths: [String] = [
        "/preset.json",
        "assets/../preset.json",
        "assets\\a1b2c3d4e5f60708_b22.webp",
        "assets/bad\u{0000}file.png",
        "assets/ctrl\u{0007}file.png",
        "evil.txt",
        "plugins/gpu-thermal/bin/gpu-thermal",
        "plugins/gpu-thermal/data/kv.json",
        "wallpaper/hack.png",
    ] // 应被 PresetZipArchive 路径安检拦截的非法穿越、控制字符与白名单外路径列表
    static let presetTargetSmallGridCols: Int = 8 // 跨网格适配测试目标窄桌面列数
    static let presetTargetSmallGridRows: Int = 6 // 跨网格适配测试目标窄桌面行数
    static let presetInvalidIdTraversals: [String] = [
        "../escape",
        "sub/preset",
        ".hidden",
        "",
    ] // 应被 LocalPresetLibraryStore 拒绝的非法 presetId 负例列表
    static let presetSQLiteFileName: String = "preset-state.db" // DesktopStateService 方案事务测试磁盘 SQLite 文件名
    static let presetBadJavascriptURL: String = "javascript:alert(1)" // 积木组件 SafeAction 非法 javascript 协议负例
    static let presetBadFileURL: String = "file:///etc/passwd" // 积木组件 SafeAction 非法 file 协议负例
    static let presetCargoPluginId: String = "cargo-telemetry" // Cargo 插件安全回归测试标识
    static let presetCargoPluginDir: String = "plugins/cargo-telemetry" // Cargo 插件测试归档目录
    static let presetCargoPluginManifestPath: String = "plugins/cargo-telemetry/manifest.json" // Cargo 插件清单归档路径
    static let presetCargoPluginTomlPath: String = "plugins/cargo-telemetry/Cargo.toml" // Cargo 插件 Cargo.toml 归档路径
    static let presetCargoPluginMainPath: String = "plugins/cargo-telemetry/src/main.rs" // Cargo 插件主源码归档路径
    static let presetCargoPluginHelperRelPath: String = "src/helper.rs" // 插件辅助源码相对路径
    static let presetCargoPluginTopic: String = "plugin.cargo-telemetry.metrics" // Cargo 插件信号主题
    static let presetCargoHelperRustSource: String = "pub fn value() -> i32 { 42 }\n" // 辅助纯文本 Rust 源码样本
    static let presetCargoZeroDepToml: String = """
    [package]
    name = "cargo_telemetry"
    version = "0.1.0"
    edition = "2021"

    [dependencies]

    [[bin]]
    name = "cargo-telemetry"
    path = "src/main.rs"

    [profile.release]
    opt-level = 2
    """ // 合法零外部依赖 Cargo.toml 测试样本
    static let presetCargoSDKInlineToml: String = """
    [package]
    name = "cargo_telemetry"
    version = "0.1.0"
    edition = "2021"

    [dependencies]
    sd_plugin_sdk = { path = "../.sdk-cache/src/sd_plugin_sdk" }
    """ // 合法内联表引用内置 sd_plugin_sdk 离线镜像的 Cargo.toml 样本
    static let presetCargoSDKDottedToml: String = """
    [package]
    name = "cargo_telemetry"
    version = "0.1.0"
    edition = "2021"

    [dependencies]
    sd_plugin_sdk.path = "../.sdk-cache/src/sd_plugin_sdk"
    """ // 合法点分键引用内置 sd_plugin_sdk 离线镜像的 Cargo.toml 样本
    static let presetCargoSDKTableToml: String = """
    [package]
    name = "cargo_telemetry"
    version = "0.1.0"
    edition = "2021"

    [dependencies.sd_plugin_sdk]
    path = "../.sdk-cache/src/sd_plugin_sdk"
    """ // 合法子节引用内置 sd_plugin_sdk 离线镜像的 Cargo.toml 样本
    static let presetCargoForbiddenManifests: [String] = [
        "[package]\nname = \"evil\"\nversion = \"0.1.0\"\nbuild = \"build.rs\"\n",
        "[package]\nname = \"evil\"\nversion = \"0.1.0\"\n[build-dependencies]\ncc = \"1.0\"\n",
        "[package]\nname = \"evil\"\nversion = \"0.1.0\"\n[dependencies]\nsd_plugin_sdk = { git = \"https://example.com/sdk.git\" }\n",
        "[package]\nname = \"evil\"\nversion = \"0.1.0\"\n[dependencies]\nsd_plugin_sdk = { path = \"/etc/evil\" }\n",
        "[package]\nname = \"evil\"\nversion = \"0.1.0\"\n[dependencies]\nlocal_evil = { path = \"../other\" }\n",
        "[package]\nname = \"evil\"\nversion = \"0.1.0\"\n[lib]\nproc-macro = true\n",
        "[package]\nname = \"evil\"\nversion = \"0.1.0\"\n[dependencies]\nserde = \"1.0\"\n",
        "[package]\nname = \"evil\"\nversion = \"0.1.0\"\n[[bin]]\nname = \"evil\"\npath = \"../escape.rs\"\n",
    ] // 必须被 Cargo.toml 零信任审计拒绝的危险指令、宏、外链与外部依赖负例集合
    static let presetZipCaseLowerPath: String = "plugins/gpu-thermal/src/helper.rs" // 大小写冲突测试小写插件源码路径
    static let presetZipCaseUpperPath: String = "plugins/gpu-thermal/src/Helper.rs" // 大小写冲突测试大写插件源码路径
    static let presetZipDuplicateErrorFragment: String = "Duplicate archive entry" // 大小写不敏感重复条目拒绝错误关键字
    static let presetZipSlicePrefixLength: Int = 17 // 构造非零 startIndex Data 子切片使用的前置偏移字节数
    static let presetZipSliceSuffixLength: Int = 9 // 构造非零 startIndex Data 子切片使用的尾随填充字节数
    static let presetGridLowColumns: Int = 3 // 低于最小列数下界的非法网格列数
    static let presetGridHighColumns: Int = 33 // 超出最大列数上界的非法网格列数
    static let presetGridLowRows: Int = 3 // 低于最小行数下界的非法网格行数
    static let presetGridHighRows: Int = 25 // 超出最大行数上界的非法网格行数
    static let presetGridLowCellGap: Int = -1 // 低于间距下界的非法网格像素间距
    static let presetGridHighCellGap: Int = 65 // 超出间距上界的非法网格像素间距
    static let presetGridLowSafePadding: Int = -1 // 低于留白下界的非法网格安全留白
    static let presetGridHighSafePadding: Int = 129 // 超出留白上界的非法网格安全留白
    static let presetGridZeroCoverage: Double = 0.0 // 低于开区间下界的非法网格覆盖率
    static let presetGridOverCoverage: Double = 1.05 // 超出闭区间上界的非法网格覆盖率
    static let presetUnknownKeyName: String = "unexpectedForgedField" // 未知字段拒绝测试统一注入键名
    static let presetMismatchedManifestVersion: String = "9.9.9" // manifest.json 版本号不一致负例值
    static let presetMismatchedManifestIntervalMs: Int = 9_999 // manifest.json 轮询间隔不一致负例值
    static let presetExportResultOpenedKey: String = "opened" // PresetExportWidgetsResult 编码核验 JSON 键名
    static let presetSectionKeyMetadata: String = "metadata" // preset.json 元数据子对象键名
    static let presetSectionKeyLayout: String = "layout" // preset.json 布局子对象键名
    static let presetSectionKeyWallpaper: String = "wallpaper" // preset.json 壁纸子对象键名
    static let presetSectionKeyAssets: String = "assets" // preset.json 背景图资产数组键名
    static let presetZipPaddingBytePrefix: UInt8 = 0xAA // 构造非零 startIndex 子切片的前置填充字节
    static let presetZipPaddingByteSuffix: UInt8 = 0xBB // 构造非零 startIndex 子切片的尾随填充字节
    static let presetCRC32InitialMask: UInt32 = 0xFFFF_FFFF // IEEE CRC-32 计算初始异或掩码
    static let presetCRC32Polynomial: UInt32 = 0xEDB8_8320 // IEEE CRC-32 反射多项式常量
    static let presetCargoPluginName: String = "Cargo Telemetry" // Cargo 插件回归测试展示名称
    static let presetCargoPluginDesc: String = "Cargo test plugin" // Cargo 插件回归测试描述文本
    static let presetRegressionWidgetKey: String = "pw-regression-note" // 核心回归测试最小声明式组件键
    static let presetRegressionWidgetTitle: String = "Note" // 核心回归测试最小声明式组件标题
    static let presetRegressionNotePlaceholder: String = "Notes" // 核心回归测试速记便签占位文本
    static let presetWidgetsJSONKey: String = "widgets" // 方案清单顶层小组件数组 JSON 键名
    static let presetSizeHintJSONKey: String = "sizeHint" // 方案小组件条目尺寸档位 JSON 键名
    static let presetXLWidgetKey: String = "pw-xl-dashboard" // 超大尺寸跨分支集成测试组件稳定键
    static let presetXLWidgetId: String = "w-preset-xl-imported" // 超大尺寸方案导入落位测试组件标识
    static let presetXLAnchorId: String = "w-preset-xl-corner-anchor" // 超大尺寸合并模式角落锁定锚点组件标识
    static let presetXLAnchorCol: Int = 10 // 合并模式角落锚点在 12 列网格中的起始列索引
    static let presetXLAnchorRow: Int = 6 // 合并模式角落锚点在 8 行网格中的起始行索引
    static let presetXLWideTargetCols: Int = 16 // 超大尺寸跨网格放大适配测试目标宽屏列数
    static let presetXLWideTargetRows: Int = 10 // 超大尺寸跨网格放大适配测试目标宽屏行数
}
