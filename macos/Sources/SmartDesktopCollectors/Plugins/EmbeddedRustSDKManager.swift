// 管理内置纯 std Rust 微 SDK 的源码定位、ABI 校验、按 rustc commit 缓存预编译 rlib 与源码镜像。
import CryptoKit
import Foundation
import SmartDesktopCore

/// 映射随包预编译 libsd_plugin_sdk.rlib 配套 abi.json 的编译器与源码指纹模型。
public struct EmbeddedRustSDKABIMetadata: Codable, Sendable, Equatable {
    public let rustcCommitHash: String
    public let sdkSha256: String

    /// 使用 rustc 提交哈希与 SDK 源码 SHA-256 摘要初始化 ABI 元数据。
    public init(rustcCommitHash: String, sdkSha256: String) {
        self.rustcCommitHash = rustcCommitHash
        self.sdkSha256 = sdkSha256
    }
}

/// 并发安全地定位、镜像并按 (sdkHash8, rustcCommit8) 缓存编译内置 sd_plugin_sdk rlib。
public actor EmbeddedRustSDKManager {
    private let pluginsDirectoryURL: URL
    private let processRunner: any ProcessRunnerProtocol
    private let fileSystem: any FileSystemProtocol
    private let sdkSourceOverrideURL: URL?
    private let prebuiltDirectoryOverrideURL: URL?

    /// 使用插件根目录、进程执行器、文件系统及可选源码或预编译目录覆盖初始化 SDK 管理器。
    public init(
        pluginsDirectoryURL: URL = RustPluginCompiler.defaultPluginsDirectoryURL(),
        processRunner: any ProcessRunnerProtocol = LocalProcessRunner(),
        fileSystem: any FileSystemProtocol = LocalFileSystem(),
        sdkSourceOverrideURL: URL? = nil,
        prebuiltDirectoryOverrideURL: URL? = nil
    ) {
        self.pluginsDirectoryURL = pluginsDirectoryURL
        self.processRunner = processRunner
        self.fileSystem = fileSystem
        self.sdkSourceOverrideURL = sdkSourceOverrideURL
        self.prebuiltDirectoryOverrideURL = prebuiltDirectoryOverrideURL
    }

    /// 判断给定的 Rust 插件源码是否引用了内置微 SDK crate。
    public static func sourceReferencesSDK(_ rustSource: String) -> Bool {
        rustSource.contains(CollectorsConstants.rustSDKCrateName)
    }

    /// 从 rustc -vV 输出中提取编译器精确 commit-hash 字段值。
    public static func parseRustcCommitHash(from verboseVersionOutput: String) -> String? {
        for rawLine in verboseVersionOutput.split(whereSeparator: \.isNewline) {
            let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.hasPrefix(CollectorsConstants.rustcCommitHashPrefix) {
                let value = trimmed
                    .dropFirst(CollectorsConstants.rustcCommitHashPrefix.count)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                return value.isEmpty ? nil : value
            }
        }
        return nil
    }

    /// 按优先级定位内置 sd_plugin_sdk 源码文件 lib.rs 的绝对路径。
    public func locateSDKSourceURL() -> URL? {
        if let overrideURL = sdkSourceOverrideURL, fileSystem.fileExists(atPath: overrideURL.path) {
            return overrideURL
        }
        if let bundleURL = Bundle.main.resourceURL?
            .appendingPathComponent(CollectorsConstants.rustSDKBundleSubpath),
           fileSystem.fileExists(atPath: bundleURL.path) {
            return bundleURL
        }
        return locateDevRepoSDKSourceURL()
    }

    /// 校验预编译或本地缓存 rlib，缺失或 ABI 不匹配时自动编译缓存并镜像源码供 Cargo 使用。
    public func prepareRlib(
        rustcPath: String,
        environment: [String: String],
        portableToolchain: ResolvedRustToolchain? = nil
    ) async throws -> URL {
        let commitHash = try await probeRustcCommitHash(rustcPath: rustcPath, environment: environment)
        let preferredSourceURL = locatePreferredSDKSourceURL(for: portableToolchain)
        let preferredSourceData = preferredSourceURL.flatMap { try? Data(contentsOf: $0) }
        if let preferredSourceURL, let preferredSourceData {
            try? mirrorSDKSourceIfNeeded(from: preferredSourceURL, sourceData: preferredSourceData)
        }
        let expectedSDKHash = preferredSourceData.map { sha256Hex(of: $0) }
        if let portable = portableToolchain,
           let portablePrebuilt = verifiedPortablePrebuiltRlibURL(
               from: portable,
               expectedCommit: commitHash,
               expectedSDKHash: expectedSDKHash
           ) {
            return portablePrebuilt
        }
        guard let sourceURL = preferredSourceURL, let sdkHash = expectedSDKHash else {
            throw SmartDesktopError.pluginCompileFailed("未找到内置 sd_plugin_sdk 源码文件")
        }
        if let prebuilt = verifiedPrebuiltRlibURL(expectedCommit: commitHash, expectedSDKHash: sdkHash) {
            return prebuilt
        }
        let rlibURL = cachedRlibURL(sdkHash: sdkHash, commitHash: commitHash)
        if fileSystem.fileExists(atPath: rlibURL.path) {
            return rlibURL
        }
        try await compileRlib(
            sourceURL: sourceURL,
            targetRlibURL: rlibURL,
            rustcPath: rustcPath,
            environment: environment,
            portableToolchain: portableToolchain
        )
        return rlibURL
    }

    /// 返回按 (sdkHash8, rustcCommit8) 隔离的本地缓存 rlib 文件绝对地址。
    public func cachedRlibURL(sdkHash: String, commitHash: String) -> URL {
        let sdkPrefix = String(sdkHash.prefix(CollectorsConstants.rustSDKHashPrefixLength))
        let commitPrefix = String(commitHash.prefix(CollectorsConstants.rustSDKHashPrefixLength))
        return pluginsDirectoryURL
            .appendingPathComponent(CollectorsConstants.rustSDKCacheDirName, isDirectory: true)
            .appendingPathComponent(CollectorsConstants.rustSDKCacheRlibDirName, isDirectory: true)
            .appendingPathComponent("\(sdkPrefix)-\(commitPrefix)", isDirectory: true)
            .appendingPathComponent(CollectorsConstants.rustSDKRlibFileName, isDirectory: false)
    }

    /// 返回镜像至插件缓存目录的 Cargo 离线微 SDK 目录地址。
    public func mirroredSDKDirectoryURL() -> URL {
        pluginsDirectoryURL
            .appendingPathComponent(CollectorsConstants.rustSDKCacheDirName, isDirectory: true)
            .appendingPathComponent(CollectorsConstants.rustSDKCacheSrcDirName, isDirectory: true)
            .appendingPathComponent(CollectorsConstants.rustSDKCrateName, isDirectory: true)
    }

    /// 将内置 SDK 源码与 Cargo.toml 镜像至 Plugins/.sdk-cache/src/sd_plugin_sdk/ 供离线 Cargo 引用。
    private func mirrorSDKSourceIfNeeded(from sourceURL: URL, sourceData: Data) throws {
        let targetRoot = mirroredSDKDirectoryURL()
        let targetSrcDir = targetRoot.appendingPathComponent(CollectorsConstants.pluginSourceDirName, isDirectory: true)
        try fileSystem.createDirectory(at: targetSrcDir)
        let targetLibURL = targetSrcDir.appendingPathComponent(CollectorsConstants.rustSDKLibSourceFileName)
        if (try? Data(contentsOf: targetLibURL)) != sourceData {
            try sourceData.write(to: targetLibURL, options: .atomic)
        }
        let targetCargoURL = targetRoot.appendingPathComponent(CollectorsConstants.pluginCargoManifestFileName)
        let sourceCargoURL = sourceURL
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent(CollectorsConstants.pluginCargoManifestFileName)
        if fileSystem.fileExists(atPath: sourceCargoURL.path) {
            let cargoData = try Data(contentsOf: sourceCargoURL)
            if (try? Data(contentsOf: targetCargoURL)) != cargoData {
                try cargoData.write(to: targetCargoURL, options: .atomic)
            }
        } else if !fileSystem.fileExists(atPath: targetCargoURL.path) {
            try defaultSDKCargoToml().write(to: targetCargoURL, atomically: true, encoding: .utf8)
        }
    }

    /// 优先选择便携工具链随包微 SDK 源码并回退至默认定位策略。
    private func locatePreferredSDKSourceURL(for portableToolchain: ResolvedRustToolchain?) -> URL? {
        if let portableSource = portableToolchain?.sdkSourceURL,
           fileSystem.fileExists(atPath: portableSource.path) {
            return portableSource
        }
        return locateSDKSourceURL()
    }

    /// 核验便携工具链随包预编译 libsd_plugin_sdk.rlib 与 abi.json 的编译器提交哈希一致性。
    private func verifiedPortablePrebuiltRlibURL(
        from portableToolchain: ResolvedRustToolchain,
        expectedCommit: String,
        expectedSDKHash: String?
    ) -> URL? {
        guard let rlibURL = portableToolchain.sdkRlibURL,
              let abiURL = portableToolchain.abiURL,
              fileSystem.fileExists(atPath: rlibURL.path),
              let abiData = try? Data(contentsOf: abiURL),
              let abi = try? JSONDecoder().decode(EmbeddedRustSDKABIMetadata.self, from: abiData),
              abi.rustcCommitHash == expectedCommit else {
            return nil
        }
        if let expectedSDKHash {
            return abi.sdkSha256 == expectedSDKHash ? rlibURL : nil
        }
        return PluginSignalTopicValidator.isValidSHA256Hex(abi.sdkSha256) ? rlibURL : nil
    }

    /// 核验随包预编译 rlib 及其 abi.json 与当前编译器 commit-hash 及源码摘要是否完全匹配。
    private func verifiedPrebuiltRlibURL(expectedCommit: String, expectedSDKHash: String) -> URL? {
        let prebuiltDir = prebuiltDirectoryOverrideURL
            ?? Bundle.main.resourceURL?.appendingPathComponent(
                CollectorsConstants.rustSDKBundlePrebuiltSubpath,
                isDirectory: true
            )
        guard let prebuiltDir else {
            return nil
        }
        let rlibURL = prebuiltDir.appendingPathComponent(CollectorsConstants.rustSDKRlibFileName)
        let abiURL = prebuiltDir.appendingPathComponent(CollectorsConstants.rustSDKABIMetadataFileName)
        guard fileSystem.fileExists(atPath: rlibURL.path),
              let abiData = try? Data(contentsOf: abiURL),
              let abi = try? JSONDecoder().decode(EmbeddedRustSDKABIMetadata.self, from: abiData),
              abi.rustcCommitHash == expectedCommit,
              abi.sdkSha256 == expectedSDKHash else {
            return nil
        }
        return rlibURL
    }

    /// 执行 rustc -vV 获取当前工具链的精确 commit-hash。
    private func probeRustcCommitHash(
        rustcPath: String,
        environment: [String: String]
    ) async throws -> String {
        let output = try await processRunner.run(
            executablePath: rustcPath,
            arguments: [CollectorsConstants.rustcVerboseVersionFlag],
            workingDirectory: nil,
            stdinData: nil,
            environment: environment,
            timeoutSeconds: CollectorsConstants.rustToolchainProbeTimeoutSeconds
        )
        guard !output.timedOut, output.exitCode == 0 else {
            throw SmartDesktopError.pluginCompileFailed("无法探测 rustc -vV 版本指纹")
        }
        if let parsed = Self.parseRustcCommitHash(from: output.stdout) {
            return parsed
        }
        return sha256Hex(of: Data(output.stdout.utf8))
    }

    /// 调用 rustc 将内置 SDK 编译为 rlib 并原子移动至缓存目录。
    private func compileRlib(
        sourceURL: URL,
        targetRlibURL: URL,
        rustcPath: String,
        environment: [String: String],
        portableToolchain: ResolvedRustToolchain?
    ) async throws {
        let cacheDir = targetRlibURL.deletingLastPathComponent()
        try fileSystem.createDirectory(at: cacheDir)
        let tempURL = targetRlibURL.appendingPathExtension(
            String(CollectorsConstants.pluginTempBinarySuffix.dropFirst())
        )
        try? FileManager.default.removeItem(at: tempURL)
        let args = buildRlibCompileArguments(
            sourceURL: sourceURL,
            tempURL: tempURL,
            portableToolchain: portableToolchain
        )
        let effectiveEnv = buildRlibCompileEnvironment(base: environment, portableToolchain: portableToolchain)
        let output = try await processRunner.run(
            executablePath: rustcPath,
            arguments: args,
            workingDirectory: cacheDir,
            stdinData: nil,
            environment: effectiveEnv,
            timeoutSeconds: CollectorsConstants.rustCompileTimeoutSeconds
        )
        guard !output.timedOut, output.exitCode == 0 else {
            try? FileManager.default.removeItem(at: tempURL)
            throw SmartDesktopError.pluginCompileFailed("编译内置 sd_plugin_sdk 失败：\(output.stderr.prefix(300))")
        }
        let fm = FileManager.default
        if fm.fileExists(atPath: targetRlibURL.path) {
            try fm.removeItem(at: targetRlibURL)
        }
        try fm.moveItem(at: tempURL, to: targetRlibURL)
    }

    /// 构造便携回退编译微 SDK rlib 的子进程环境并注入 SDKROOT 与清除 RUSTUP_TOOLCHAIN。
    private func buildRlibCompileEnvironment(
        base: [String: String],
        portableToolchain: ResolvedRustToolchain?
    ) -> [String: String] {
        guard let portableToolchain,
              let sdkStubPath = RustPluginCompiler.portableSDKStubPath(for: portableToolchain) else {
            return base
        }
        var env = base
        env[CollectorsConstants.sdkRootEnvironmentKey] = sdkStubPath
        env.removeValue(forKey: CollectorsConstants.rustupToolchainEnvKey)
        return env
    }

    /// 构造编译内置微 SDK rlib 所需的 rustc 参数并在命中便携工具链时注入 sysroot 与链接器。
    private func buildRlibCompileArguments(
        sourceURL: URL,
        tempURL: URL,
        portableToolchain: ResolvedRustToolchain?
    ) -> [String] {
        var args = [
            CollectorsConstants.rustcEditionFlag,
            CollectorsConstants.rustcEditionValue,
            CollectorsConstants.rustcCrateTypeFlag,
            CollectorsConstants.rustcCrateTypeRlib,
            CollectorsConstants.rustcCrateNameFlag,
            CollectorsConstants.rustSDKCrateName,
            CollectorsConstants.rustcOptimizeFlag,
        ]
        if let portableToolchain,
           portableToolchain.isPortable,
           let sysrootURL = portableToolchain.sysrootURL,
           let linkerURL = portableToolchain.linkerURL {
            args.append(contentsOf: [
                CollectorsConstants.rustcSysrootFlag,
                sysrootURL.path,
                CollectorsConstants.rustcCodegenFlag,
                "\(CollectorsConstants.rustcLinkerCodegenPrefix)\(linkerURL.path)",
            ])
        }
        args.append(contentsOf: [
            sourceURL.path,
            CollectorsConstants.rustcOutputFlag,
            tempURL.path,
        ])
        return args
    }

    /// 在开发态从当前工作目录与源码文件路径向上探测仓库内的 tools/sd-plugin-sdk/src/lib.rs。
    private func locateDevRepoSDKSourceURL() -> URL? {
        let roots = [
            URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true),
            URL(fileURLWithPath: #filePath, isDirectory: false).deletingLastPathComponent(),
        ]
        for start in roots {
            if let found = searchUpwardForDevSDK(startingAt: start) {
                return found
            }
        }
        return nil
    }

    /// 从指定起始目录逐级向上查找开发态微 SDK 源码文件。
    private func searchUpwardForDevSDK(startingAt directory: URL) -> URL? {
        var current = directory.standardizedFileURL
        for _ in 0 ..< CollectorsConstants.rustSDKMaxRepoAncestorDepth {
            let candidate = current.appendingPathComponent(CollectorsConstants.rustSDKDevRepoSubpath)
            if fileSystem.fileExists(atPath: candidate.path) {
                return candidate
            }
            let parent = current.deletingLastPathComponent()
            if parent.path == current.path {
                break
            }
            current = parent
        }
        return nil
    }

    /// 返回内置微 SDK 离线镜像兜底使用的标准零依赖 Cargo.toml 文本。
    private func defaultSDKCargoToml() -> String {
        """
        [package]
        name = "\(CollectorsConstants.rustSDKCrateName)"
        version = "0.1.0"
        edition = "\(CollectorsConstants.rustcEditionValue)"

        [lib]
        name = "\(CollectorsConstants.rustSDKCrateName)"
        path = "\(CollectorsConstants.pluginSourceDirName)/\(CollectorsConstants.rustSDKLibSourceFileName)"
        """
    }

    /// 计算输入字节序列的 64 位小写十六进制 SHA-256 摘要。
    private func sha256Hex(of data: Data) -> String {
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: CollectorsConstants.pluginSHA256ByteHexFormat, $0) }.joined()
    }
}
