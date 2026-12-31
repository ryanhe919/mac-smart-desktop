// 提供 Stage 2 便携工具链五件套夹具构建、离线 .tar.gz 打包与可控进程桩辅助函数。
import CryptoKit
import Foundation
import SmartDesktopCollectors
import SmartDesktopCore

/// 枚举便携 Rust 工具链五件套必需组件以便逐项缺失降级测试。
enum PortableBundleComponent: CaseIterable, Sendable {
    case rustc
    case linker
    case lld
    case libSystemTbd
    case sdkRlib
}

/// 创建隔离的 Stage 2 工具链与安装器临时根目录。
func makeStage2TempRoot() throws -> URL {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(
        "\(CollectorsTestConstants.stage2TempPrefix)\(UUID().uuidString)",
        isDirectory: true
    )
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir
}

/// 在指定路径写入脚本并按需赋予可执行权限位。
func writeMockExecutableFile(at url: URL, executable: Bool = true) throws {
    try FileManager.default.createDirectory(
        at: url.deletingLastPathComponent(),
        withIntermediateDirectories: true
    )
    try CollectorsTestConstants.pluginMockShellScript.write(to: url, atomically: true, encoding: .utf8)
    let mode = executable
        ? CollectorsTestConstants.pluginExecutableMode
        : CollectorsTestConstants.pluginNonExecutableMode
    try FileManager.default.setAttributes([.posixPermissions: mode], ofItemAtPath: url.path)
}

/// 在目标目录创建标准便携 Rust 五件套布局并支持按需省略单个组件或嵌入 ABI 元数据。
@discardableResult
func seedPortableToolchainBundle(
    at rootURL: URL,
    includeCargo: Bool = true,
    includeSDKSource: Bool = true,
    abiMetadata: EmbeddedRustSDKABIMetadata? = nil,
    omitting omitted: PortableBundleComponent? = nil,
    lldUnderTriple: Bool = false
) throws -> URL {
    try FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true)
    let binDir = rootURL.appendingPathComponent(CollectorsConstants.portableToolchainBinDirName, isDirectory: true)
    if omitted != .rustc {
        try writeMockExecutableFile(at: binDir.appendingPathComponent(CollectorsConstants.rustcBinaryName))
    }
    if includeCargo {
        try writeMockExecutableFile(at: binDir.appendingPathComponent(CollectorsConstants.cargoBinaryName))
    }
    if omitted != .linker {
        try writeMockExecutableFile(at: binDir.appendingPathComponent(CollectorsConstants.portableToolchainLinkerBinaryName))
    }
    if omitted != .lld {
        let lldURL = lldUnderTriple
            ? rootURL
            .appendingPathComponent(CollectorsConstants.portableToolchainLibDirName, isDirectory: true)
            .appendingPathComponent(CollectorsConstants.portableToolchainRustlibDirName, isDirectory: true)
            .appendingPathComponent(CollectorsTestConstants.stage2PortableArm64Triple, isDirectory: true)
            .appendingPathComponent(CollectorsConstants.portableToolchainBinDirName, isDirectory: true)
            .appendingPathComponent(CollectorsConstants.portableToolchainLLDBinaryName)
            : binDir.appendingPathComponent(CollectorsConstants.portableToolchainLLDBinaryName)
        try writeMockExecutableFile(at: lldURL)
    }
    try seedPortableSDKStubAndRlib(
        in: rootURL,
        includeSDKSource: includeSDKSource,
        abiMetadata: abiMetadata,
        omitted: omitted
    )
    return rootURL
}

/// 写入便携工具链的 sdk-stub 符号表、预编译微 SDK rlib 及可选源码与 abi.json 元数据。
private func seedPortableSDKStubAndRlib(
    in rootURL: URL,
    includeSDKSource: Bool,
    abiMetadata: EmbeddedRustSDKABIMetadata?,
    omitted: PortableBundleComponent?
) throws {
    if omitted != .libSystemTbd {
        let tbdURL = rootURL.appendingPathComponent(CollectorsConstants.portableToolchainLibSystemTBDSubpath)
        try FileManager.default.createDirectory(at: tbdURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try CollectorsTestConstants.stage2FakeTBDContent.write(to: tbdURL, atomically: true, encoding: .utf8)
    }
    let sdkDir = rootURL.appendingPathComponent(CollectorsConstants.portableToolchainSDKDirName, isDirectory: true)
    if omitted != .sdkRlib {
        let rlibURL = sdkDir.appendingPathComponent(CollectorsConstants.rustSDKRlibFileName)
        try FileManager.default.createDirectory(at: sdkDir, withIntermediateDirectories: true)
        try Data(CollectorsTestConstants.stage2FakeRlibContent.utf8).write(to: rlibURL)
    }
    if includeSDKSource {
        let srcURL = rootURL.appendingPathComponent(CollectorsConstants.portableToolchainSDKSourceSubpath)
        try FileManager.default.createDirectory(at: srcURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try CollectorsTestConstants.stage2FakeSDKSourceContent.write(to: srcURL, atomically: true, encoding: .utf8)
    }
    if let abiMetadata {
        let abiURL = sdkDir.appendingPathComponent(CollectorsConstants.rustSDKABIMetadataFileName)
        try FileManager.default.createDirectory(at: sdkDir, withIntermediateDirectories: true)
        try JSONEncoder().encode(abiMetadata).write(to: abiURL)
    }
}

/// 使用系统 tar 命令将给定目录离线打包为 .tar.gz 归档并返回其 SHA-256 摘要。
func createOfflineTarGzArchive(from sourceDirectory: URL, archiveURL: URL) async throws -> String {
    let parentDir = sourceDirectory.deletingLastPathComponent()
    let folderName = sourceDirectory.lastPathComponent
    let runner = LocalProcessRunner()
    let output = try await runner.run(
        executablePath: CollectorsConstants.managedToolchainTarExecutablePath,
        arguments: [
            CollectorsTestConstants.stage2TarCreateGzFlag,
            archiveURL.path,
            CollectorsConstants.managedToolchainTarChangeDirFlag,
            parentDir.path,
            folderName,
        ],
        workingDirectory: parentDir,
        stdinData: nil,
        environment: nil,
        timeoutSeconds: CollectorsTestConstants.stage2TarTimeoutSeconds
    )
    guard !output.timedOut, output.exitCode == 0 else {
        throw SmartDesktopError.actionFailed("创建离线测试 tar.gz 归档失败：\(output.stderr)")
    }
    return try ManagedToolchainInstaller.computeFileSHA256(at: archiveURL)
}

/// 计算指定文本的 64 位小写十六进制 SHA-256 摘要供 ABI 匹配测试使用。
func computeStage2SHA256Hex(_ text: String) -> String {
    let digest = SHA256.hash(data: Data(text.utf8))
    return digest.map { String(format: CollectorsConstants.pluginSHA256ByteHexFormat, $0) }.joined()
}
