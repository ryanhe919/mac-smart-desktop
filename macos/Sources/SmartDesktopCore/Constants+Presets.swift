// 扩展 SmartDesktopCore 常量集合以收口桌面方案包结构、安全上限、路径白名单与 ZIP 引擎常量。
import Foundation

/// 扩展 CoreConstants 统一管理 .sdpreset 归档契约、内存安检门与本地方案库常量。
public extension CoreConstants {
    static let presetFileExtension: String = "sdpreset" // 便携桌面方案归档文件的统一扩展名
    static let presetsDirectoryName: String = "Presets" // 应用支持目录下存储本地方案库的子目录名
    static let presetUTI: String = "com.smartdesktop.preset" // macOS 系统导出注册的方案包统一类型标识
    static let presetSchemaVersionCurrent: Int = 1 // 当前支持的方案包主清单 preset.json 契约版本号
    static let presetManifestEntryPath: String = "preset.json" // 方案包归档根目录下唯一事实源清单路径
    static let presetAssetsPathPrefix: String = "assets/" // 方案包内受控组件背景图资产目录前缀
    static let presetPluginsPathPrefix: String = "plugins/" // 方案包内纯文本 Rust 插件源码根目录前缀
    static let presetWallpaperPathPrefix: String = "wallpaper/" // 方案包内可选桌面壁纸目录前缀
    static let presetWallpaperEntryPrefix: String = "wallpaper/desktop." // 方案包内规范桌面壁纸条目路径前缀
    static let presetPluginManifestFileName: String = "manifest.json" // 方案包插件子目录下的静态元数据文件名
    static let presetPluginCargoTomlFileName: String = "Cargo.toml" // Cargo 插件源码哈希纳入校验的清单文件名
    static let presetPluginCargoLockFileName: String = "Cargo.lock" // Cargo 插件可选锁文件名
    static let presetPluginMainSourcePath: String = "src/main.rs" // 单文件 Rust 插件主入口源码相对路径
    static let presetPluginSourceDirName: String = "src" // 插件目录内存放源码文件的子目录名
    static let presetPluginSourcePrefix: String = "src/" // Cargo 插件源码文件必须归属的源码子目录前缀
    static let presetPluginRustExtension: String = ".rs" // Rust 插件纯文本源码文件扩展名后缀
    static let presetPluginRustFileExtension: String = "rs" // Rust 插件源码文件无点扩展名
    static let presetAppSupportFallbackRelativePath: String = "Library/Application Support" // 定位应用支持目录失败时的主目录回退相对路径

    static let presetMaxArchiveBytes: Int = 33_554_432 // 方案包压缩归档整体允许的最大字节上限（32 MB）
    static let presetMaxTotalUncompressedBytes: Int = 67_108_864 // 方案包累计解压字节上限（64 MB 防解压炸弹）
    static let presetMaxEntryCount: Int = 128 // 方案包归档允许包含的条目总数硬上限
    static let presetMaxSingleEntryBytes: Int = 16_777_216 // 方案包单个条目解压后的最大字节上限（16 MB）
    static let presetMaxManifestBytes: Int = 4_194_304 // 主清单 preset.json 允许的最大解压字节上限（4 MB）
    static let presetMinAssetBytes: Int = 64 // 方案包背景图资产条目允许的最小字节下限
    static let presetMaxAssetBytes: Int = 16_777_216 // 方案包背景图资产条目允许的最大字节上限（16 MB）
    static let presetMinWallpaperBytes: Int = 1_024 // 方案包可选壁纸允许的最小字节下限（1 KB）
    static let presetMaxWallpaperBytes: Int = 8_388_608 // 方案包可选壁纸允许的最大字节上限（8 MB）

    static let presetMinWidgetsCount: Int = 1 // 方案包必须包含的最少小组件数量
    static let presetMaxWidgetsCount: Int = 64 // 方案包允许包含的最多小组件数量
    static let presetMaxPluginsCount: Int = 32 // 方案包允许打包的最多 Rust 插件数量
    static let presetMaxAssetsCount: Int = 64 // 方案包允许打包的最多背景图资产数量
    static let presetMaxPluginSourceFiles: Int = 32 // 单个 Rust 插件条目允许声明的最多源码文件数
    static let presetMaxNameLength: Int = 80 // 方案展示名称与组件标题允许的最大字符长度
    static let presetMaxDescriptionLength: Int = 400 // 方案简介允许的最大字符长度
    static let presetMaxAuthorLength: Int = 64 // 方案可选署名允许的最大字符长度
    static let presetMaxTagsCount: Int = 8 // 方案可选分类标签数组允许的最大条目数
    static let presetMaxTagLength: Int = 24 // 单条方案分类标签允许的最大字符长度
    static let presetMaxSourceAppVersionLength: Int = 32 // 导出应用版本号字符串允许的最大长度
    static let presetMaxSandboxHTMLBytes: Int = 65_536 // 沙箱微组件原始 HTML 允许的最大 UTF-8 字节数
    static let presetMaxUserPromptLength: Int = 1_000 // 组件保留原始提示词允许的最大字符长度
    static let presetMinPriorityScore: Double = 0.0 // 组件优先级分值归一化闭区间下界
    static let presetMaxPriorityScore: Double = 1.0 // 组件优先级分值归一化闭区间上界
    static let presetGridMinColumns: Int = 4 // 方案布局网格允许的最小横向列数（对齐 events.schema.json）
    static let presetGridMaxColumns: Int = 32 // 方案布局网格允许的最大横向列数（对齐 events.schema.json）
    static let presetGridMinRows: Int = 4 // 方案布局网格允许的最小纵向行数（对齐 events.schema.json）
    static let presetGridMaxRows: Int = 24 // 方案布局网格允许的最大纵向行数（对齐 events.schema.json）
    static let presetGridMinCellGapPx: Int = 0 // 方案布局网格允许的最小单元格间距像素
    static let presetGridMaxCellGapPx: Int = 64 // 方案布局网格允许的最大单元格间距像素
    static let presetGridMinSafePaddingPx: Int = 0 // 方案布局网格允许的最小安全留白像素
    static let presetGridMaxSafePaddingPx: Int = 128 // 方案布局网格允许的最大安全留白像素
    static let presetMaxIdLength: Int = 64 // 方案标识允许的最大字符长度
    static let presetIdMaxIndexedStemLength: Int = 58 // 方案标识追加数字去重后缀前保留的最大主干长度
    static let presetIdDisambiguationMin: Int = 2 // 方案与组件标识重名去重后缀起始序号
    static let presetIdDisambiguationMax: Int = 999 // 方案与组件标识重名去重后缀上限序号
    static let presetASCIIDigitMin: UInt32 = 48 // ASCII 数字零的 Unicode 标量值下界
    static let presetASCIIDigitMax: UInt32 = 57 // ASCII 数字九的 Unicode 标量值上界
    static let presetASCIILowerMin: UInt32 = 97 // ASCII 小写字母 a 的 Unicode 标量值下界
    static let presetASCIILowerMax: UInt32 = 122 // ASCII 小写字母 z 的 Unicode 标量值上界
    static let presetWidgetKeyMaxBaseLength: Int = 120 // 方案内组件键追加去重后缀前保留的最大基础长度
    static let presetWidgetKeyFallbackPrefix: String = "pw-" // 组件原始标识无法清洗为合法键时的回退前缀
    static let presetWidgetKeyUUIDSuffixLength: Int = 6 // 组件键冲突兜底截取的短 UUID 字符长度
    static let presetWidgetKeyAllowedChars: String =
        "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-" // 方案组件键允许保留的 ASCII 字符集合

    static let presetIdRegexPattern: String = "^[a-zA-Z0-9][a-zA-Z0-9_-]{0,63}$" // 方案唯一标识与文件名主干正则
    static let presetWidgetKeyRegexPattern: String = "^[a-zA-Z0-9][a-zA-Z0-9._-]{0,127}$" // 方案内组件稳定键正则
    static let presetAssetEntryRegexPattern: String =
        "^assets/[a-z0-9_-]{8,64}\\.(png|jpg|jpeg|webp)$" // 归档内预模糊背景图资产白名单路径正则
    static let presetRawAssetEntryRegexPattern: String =
        "^assets/\\.raw-[a-f0-9]{16}\\.png$" // 归档内低清未模糊原图缓存白名单路径正则
    static let presetRawAssetFilenameRegexPattern: String =
        "^\\.raw-[a-f0-9]{16}\\.png$" // 受控资产目录下低清未模糊原图缓存文件名正则
    static let presetPluginSourceFileRegexPattern: String =
        "^(Cargo\\.(toml|lock)|src/([a-zA-Z0-9_-]+/)*[a-zA-Z0-9_-]+\\.rs)$" // 插件目录内允许打包的纯文本源码路径正则
    static let presetWallpaperEntryRegexPattern: String =
        "^wallpaper/desktop\\.(png|jpg|jpeg|webp)$" // 归档内可选桌面壁纸规范路径正则
    static let presetCargoSectionPackage: String = "package" // Cargo.toml 必需基础包元数据节名
    static let presetCargoSectionDependencies: String = "dependencies" // Cargo.toml 运行时依赖节名
    static let presetCargoSectionSDKDependency: String = "dependencies.sd_plugin_sdk" // Cargo.toml 内置离线 SDK 独立依赖节名
    static let presetCargoSectionBin: String = "bin" // Cargo.toml 可执行入口声明节名
    static let presetCargoSectionProfileRelease: String = "profile.release" // Cargo.toml 发布编译优化配置节名
    static let presetCargoSectionProfileDev: String = "profile.dev" // Cargo.toml 开发编译配置节名
    static let presetCargoBackslash: String = "\\" // Cargo.toml 禁止出现以防 Unicode/引号转义绕过的反斜杠字符
    static let presetCargoAllowedSections: Set<String> = [
        "package",
        "dependencies",
        "dependencies.sd_plugin_sdk",
        "bin",
        "profile.release",
        "profile.dev",
    ] // 导入 Cargo.toml 审计允许出现的闭合节白名单
    static let presetCargoSDKCrateName: String = "sd_plugin_sdk" // 导入 Cargo 插件唯一允许依赖的本地离线微 SDK 名称
    static let presetCargoAllowedSDKPath: String = "../.sdk-cache/src/sd_plugin_sdk" // 导入 Cargo 插件允许引用内置离线 SDK 镜像的唯一相对路径
    static let presetCargoKeyPath: String = "path" // Cargo.toml 路径指定键名
    static let presetCargoKeyName: String = "name" // Cargo.toml 目标名称键名
    static let presetCargoKeyRequiredFeatures: String = "required-features" // Cargo.toml 可执行入口可选特性键名
    static let presetCargoGloballyForbiddenKeys: Set<String> = [
        "build",
        "proc-macro",
        "proc_macro",
        "build-dependencies",
        "dev-dependencies",
        "git",
        "branch",
        "tag",
        "rev",
        "registry",
        "registry-index",
        "workspace",
        "patch",
        "replace",
        "links",
    ] // 导入 Cargo.toml 在任意位置均严禁出现的构建脚本、宏、外链与工作区危险指令键集合
    static let presetCargoPackageAllowedKeys: Set<String> = [
        "name",
        "version",
        "edition",
        "description",
        "authors",
        "license",
        "publish",
    ] // Cargo.toml [package] 节严格允许的基础元数据键白名单集合
    static let presetCargoProfileAllowedKeys: Set<String> = [
        "opt-level",
        "lto",
        "codegen-units",
        "strip",
        "panic",
    ] // Cargo.toml [profile.release]/[profile.dev] 节严格允许的编译优化键白名单集合
    static let presetCargoMultilineDoubleQuote: String = "\"\"\"" // Cargo.toml 审计拒绝的多行双引号定界符
    static let presetCargoMultilineSingleQuote: String = "'''" // Cargo.toml 审计拒绝的多行单引号定界符
    static let presetAllowedAssetMimeTypes: Set<String> = [
        "image/webp",
        "image/png",
        "image/jpeg",
    ] // 方案包背景图资产与壁纸允许声明的栅格图片 MIME 白名单
    static let presetAllowedChromeSchemes: Set<String> = [
        "http",
        "https",
    ] // 方案包声明式动作中 open_in_chrome 仅允许的安全 URL 协议集合
    static let presetImportedWidgetIdPrefix: String = "w-preset-" // 导入方案时为本地签发新组件标识使用的前缀
    static let presetDefaultIdPrefix: String = "preset-" // 未提供合法 ASCII 方案标识时自动生成的前缀
    static let presetShortUUIDLength: Int = 8 // 自动生成组件或方案标识后缀截取的短十六进制长度
    static let presetSHA256ByteHexFormat: String = "%02x" // SHA-256 摘要单字节转小写十六进制格式化模板

    static let zipLocalFileHeaderSignature: UInt32 = 0x0403_4B50 // ZIP 本地文件头四字节固定签名
    static let zipCentralDirectorySignature: UInt32 = 0x0201_4B50 // ZIP 中央目录条目头四字节固定签名
    static let zipEndOfCentralDirectorySignature: UInt32 = 0x0605_4B50 // ZIP 中央目录结束记录四字节固定签名
    static let zipLocalFileHeaderFixedLength: Int = 30 // ZIP 本地文件头固定字节长度
    static let zipCentralDirectoryFixedLength: Int = 46 // ZIP 中央目录条目固定字节长度
    static let zipEndOfCentralDirectoryMinLength: Int = 22 // ZIP 中央目录结束记录最小字节长度
    static let zipMaxCommentLength: Int = 65_535 // ZIP 归档尾注允许的最大字节数
    static let zipVersionMadeByUnix: UInt16 = 0x0314 // 写入 ZIP 归档声明的 Unix 2.0 创建者版本字段
    static let zipVersionNeeded: UInt16 = 20 // 写入与解压 Deflate 所需的 ZIP 2.0 规范版本号
    static let zipFlagEncrypted: UInt16 = 0x0001 // ZIP 常规标志位中指示传统加密的掩码
    static let zipFlagDataDescriptor: UInt16 = 0x0008 // ZIP 常规标志位中指示尾随数据描述符的掩码
    static let zipFlagStrongEncrypted: UInt16 = 0x0040 // ZIP 常规标志位中指示强加密的掩码
    static let zipFlagUTF8: UInt16 = 0x0800 // ZIP 常规标志位中声明 UTF-8 文件名编码的掩码
    static let zipMethodStore: UInt16 = 0 // ZIP 无压缩原样存储方法编号
    static let zipMethodDeflate: UInt16 = 8 // ZIP 标准 Raw Deflate 压缩方法编号
    static let zipDefaultDosDate: UInt16 = 0x0021 // 确定性 ZIP 条目默认 DOS 日期（1980-01-01）
    static let zipDefaultDosTime: UInt16 = 0x0000 // 确定性 ZIP 条目默认 DOS 时间（00:00:00）
    static let zipPosixRegularFileAttrs: UInt32 = 0x81A4_0000 // ZIP 外部属性标记常规只读可写文件权限 0o100644
    static let zipPosixModeShift: UInt32 = 16 // ZIP 外部属性中 POSIX 文件模式位段的右移位数
    static let zipPosixFileTypeMask: UInt32 = 0o170000 // POSIX 文件类型位段提取掩码
    static let zipPosixSymlinkMode: UInt32 = 0o120000 // POSIX 符号链接文件类型模式值
    static let zipZip64Sentinel32: UInt32 = 0xFFFF_FFFF // ZIP64 三十二位溢出哨兵值
    static let zipZip64Sentinel16: UInt16 = 0xFFFF // ZIP64 十六位溢出哨兵值
    static let zipZlibChunkBytes: Int = 65_536 // Darwin zlib 流式压缩与解压使用的单次缓冲区字节数
    static let zipZlibDeflateMemLevel: Int32 = 8 // Darwin zlib deflateInit2 默认内存级别参数
    static let zipMaxControlCharByte: UInt8 = 0x1F // 路径校验拦截的 ASCII 控制字符上界字节值
    static let zipDeleteControlByte: UInt8 = 0x7F // 路径校验拦截的 ASCII DEL 控制字符字节值
    static let zipStoreOnlyExtensions: Set<String> = [
        "png",
        "jpg",
        "jpeg",
        "webp",
    ] // 已自带压缩算法、打包时优先采用 Store 原样存储的图片扩展名集合
    static let presetForbiddenPluginBinaryMagics: [[UInt8]] = [
        [0xFE, 0xED, 0xFA, 0xCE],
        [0xFE, 0xED, 0xFA, 0xCF],
        [0xCE, 0xFA, 0xED, 0xFE],
        [0xCF, 0xFA, 0xED, 0xFE],
        [0xCA, 0xFE, 0xBA, 0xBE],
        [0xBE, 0xBA, 0xFE, 0xCA],
        [0x00, 0x61, 0x73, 0x6D],
    ] // 扫描 plugins/ 目录严禁夹带的 Mach-O（32/64/Fat）与 WASM 魔数字节头清单
}
