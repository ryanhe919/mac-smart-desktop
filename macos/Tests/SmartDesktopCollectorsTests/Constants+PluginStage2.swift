// 扩展 CollectorsTestConstants 收口 Stage 2 四级工具链解析、托管安装器与便携编译验证常量。
import Foundation

/// 扩展采集器测试常量以统一管理 ADR-0010 便携工具链与离网托管安装器测试夹具。
extension CollectorsTestConstants {
    static let stage2TempPrefix: String = "smartdesktop-stage2-toolchain-" // Stage 2 工具链与安装器临时测试目录前缀
    static let stage2BundledDirName: String = "bundled-toolchain" // 测试用内嵌便携工具链子目录名称
    static let stage2ManagedDirName: String = "managed-toolchain" // 测试用托管便携工具链子目录名称
    static let stage2CustomDirName: String = "custom-toolchain" // 测试用自定义便携工具链子目录名称
    static let stage2NonPortableCustomDirName: String = "custom-nonportable" // 测试用非便携自定义工具链子目录名称
    static let stage2MissingCLTDirPath: String = "/nonexistent/smartdesktop/clt-dir" // 模拟 xcode-select 返回不存在开发者目录的路径
    static let stage2XcodeSelectExitMissing: Int32 = 2 // 模拟未安装 Xcode CLT 时 xcode-select -p 返回的非零退出码
    static let stage2PollutedRustupToolchain: String = "nightly-polluted-test" // 用于验证便携环境显式清除的污染 RUSTUP_TOOLCHAIN 值
    static let stage2PortableRustcBanner: String = "rustc 1.85.0-portable (111111111 2025-02-01)" // 模拟便携 rustc --version 横幅
    static let stage2PortableCargoBanner: String = "cargo 1.85.0-portable (222222222 2025-02-01)" // 模拟便携 cargo --version 横幅
    static let stage2ManagedVersionV1: String = "1.84.0" // 托管安装器首版安装及回收测试版本号
    static let stage2ManagedVersionV2: String = "1.85.0" // 托管安装器升级原子切换测试版本号
    static let stage2ManagedVersionV3: String = "1.86.0" // 托管安装器多版本磁盘回收测试最新版本号
    static let stage2ManagedArchArm64: String = "arm64" // 托管安装器测试目标架构标识
    static let stage2TrustedReleaseBaseURL: String = "https://github.com/smartdesktop/toolchain/releases/download/v1/" // 受信任 GitHub Releases 基础地址
    static let stage2TrustedObjectURL: String = "https://objects.githubusercontent.com/smartdesktop/rust-1.85.0.tar.gz" // 受信任 objects.githubusercontent.com 样例地址
    static let stage2TrustedReleaseAssetURL: String = "https://release-assets.githubusercontent.com/smartdesktop/rust-1.85.0.tar.gz" // 受信任 release-assets.githubusercontent.com 样例地址
    static let stage2TrustedGHReleasesURL: String = "https://github-releases.githubusercontent.com/smartdesktop/rust-1.85.0.tar.gz" // 受信任 github-releases.githubusercontent.com 样例地址
    static let stage2HTTPDowngradeURL: String = "http://github.com/smartdesktop/toolchain/releases/download/v1/rust.tar.gz" // 应被拦截的 HTTP 降级地址
    static let stage2UntrustedHostURL: String = "https://evil.example.com/smartdesktop/rust.tar.gz" // 应被拦截的非白名单域名地址
    static let stage2SpoofedHostURL: String = "https://github.com.evil.com/smartdesktop/rust.tar.gz" // 应被拦截的伪造子域名地址
    static let stage2FileSchemeURL: String = "file:///tmp/rust.tar.gz" // 应被拦截的本地 file 协议地址
    static let stage2ArchiveNameV1: String = "rust-1.84.0-arm64.tar.gz" // 首版托管工具链测试归档文件名
    static let stage2ArchiveNameV2: String = "rust-1.85.0-arm64.tar.gz" // 次版托管工具链测试归档文件名
    static let stage2ArchiveNameBroken: String = "rust-broken.tar.gz" // 缺五件套托管工具链测试归档文件名
    static let stage2WrongSHA256: String = "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff" // 故意不匹配的 64 位小写 SHA-256 摘要
    static let stage2TarCreateGzFlag: String = "-czf" // 打包离线测试 .tar.gz 归档的 tar 参数标志
    static let stage2TarTimeoutSeconds: TimeInterval = 30.0 // 离线打包测试 .tar.gz 归档的超时秒数
    static let stage2FakeTBDContent: String = "--- !tapi-tbd\ntbd-version: 4\n...\n" // 测试便携包占位 libSystem.tbd 内容
    static let stage2FakeRlibContent: String = "mock-prebuilt-sdk-rlib-bytes" // 测试便携包预编译 libsd_plugin_sdk.rlib 占位字节
    static let stage2FakeSDKSourceContent: String = "pub fn sdk_marker() -> &'static str { \"portable-v1\" }\n" // 测试便携包随附微 SDK 源码内容
    static let stage2CargoCachePayload: String = "shared-cargo-cache-artifact-bytes-0123456789" // 用于校验磁盘用量统计的共享 Cargo 缓存样本字节
    static let stage2PruneOldestDateOffset: TimeInterval = -3_600.0 // 回收测试最旧版本目录修改时间偏移秒数
    static let stage2PruneMiddleDateOffset: TimeInterval = -1_800.0 // 回收测试中间版本目录修改时间偏移秒数
    static let stage2PruneNewestDateOffset: TimeInterval = -60.0 // 回收测试最新版本目录修改时间偏移秒数
    static let stage2PruneOrphanStagingName: String = ".staging-orphan-leftover" // 回收测试残余暂存目录名称
    static let stage2PruneOrphanBackupName: String = ".backup-orphan-leftover" // 回收测试残余备份目录名称
    static let stage2ABIMatchCommit: String = "abcdef1234567890abcdef1234567890abcdef12" // 与便携包 abi.json 匹配的 rustc commit-hash
    static let stage2ABIMismatchCommit: String = "9999999999999999999999999999999999999999" // 与便携包 abi.json 失配的 rustc commit-hash
    static let stage2PortableSDKPluginSource: String = "use sd_plugin_sdk::JsonValue;\nfn main() { let _ = JsonValue::Null; }\n" // 引用内置微 SDK 的便携单文件测试源码
    static let stage2PortableArm64Triple: String = "aarch64-apple-darwin" // 校验 rustlib 目标三元组下 rust-lld 定位的架构标识
}
