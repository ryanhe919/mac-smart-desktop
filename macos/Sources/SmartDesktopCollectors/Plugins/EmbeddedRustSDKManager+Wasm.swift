// 扩展 EmbeddedRustSDKManager 提供 wasm32-wasip1 目标微 SDK rlib 的预编译 ABI 核验与本地缓存编译。
import Foundation
import SmartDesktopCore

/// 为 EmbeddedRustSDKManager 扩展 wasm32-wasip1 目标的预编译复用与按指纹缓存编译能力。
public extension EmbeddedRustSDKManager {
    /// 优先复用便携工具链预编译 wasm32 rlib（核验 abi.json），否则按 (sdkHash8, commit8) 编译缓存。
    func ensureWasmSDKRlib(
        rustcPath: String,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        portableToolchain: ResolvedRustToolchain? = nil
    ) async throws -> URL {
        let commitHash = try await probeRustcCommitHash(rustcPath: rustcPath, environment: environment)
        let preferredSourceURL = locatePreferredSDKSourceURL(for: portableToolchain)
        let preferredSourceData = preferredSourceURL.flatMap { try? Data(contentsOf: $0) }
        let expectedSDKHash = preferredSourceData.map { sha256Hex(of: $0) }
        if let portable = portableToolchain,
           let prebuilt = verifiedPortableWasmPrebuiltRlibURL(
               from: portable,
               expectedCommit: commitHash,
               expectedSDKHash: expectedSDKHash
           ) {
            return prebuilt
        }
        guard let sourceURL = preferredSourceURL, let sdkHash = expectedSDKHash else {
            throw SmartDesktopError.pluginCompileFailed("未找到内置 sd_plugin_sdk 源码文件")
        }
        let rlibURL = cachedWasmRlibURL(sdkHash: sdkHash, commitHash: commitHash)
        if fileSystem.fileExists(atPath: rlibURL.path) {
            return rlibURL
        }
        try await compileWasmRlib(
            sourceURL: sourceURL,
            targetRlibURL: rlibURL,
            rustcPath: rustcPath,
            environment: environment,
            portableToolchain: portableToolchain
        )
        return rlibURL
    }

    /// 返回按 (sdkHash8, rustcCommit8) 隔离的 wasm32-wasip1 本地缓存 rlib 绝对路径。
    func cachedWasmRlibURL(sdkHash: String, commitHash: String) -> URL {
        let sdkPrefix = String(sdkHash.prefix(CollectorsConstants.rustSDKHashPrefixLength))
        let commitPrefix = String(commitHash.prefix(CollectorsConstants.rustSDKHashPrefixLength))
        return pluginsDirectoryURL
            .appendingPathComponent(CollectorsConstants.rustSDKCacheDirName, isDirectory: true)
            .appendingPathComponent(CollectorsConstants.rustSDKCacheWasmRlibDirName, isDirectory: true)
            .appendingPathComponent("\(sdkPrefix)-\(commitPrefix)", isDirectory: true)
            .appendingPathComponent(CollectorsConstants.rustSDKWasmRlibFileName, isDirectory: false)
    }

    /// 核验便携工具链随包预编译 libsd_plugin_sdk_wasm32.rlib 与 abi.json 的编译器提交与源码指纹一致性。
    private func verifiedPortableWasmPrebuiltRlibURL(
        from portableToolchain: ResolvedRustToolchain,
        expectedCommit: String,
        expectedSDKHash: String?
    ) -> URL? {
        guard let wasmRlibURL = portableToolchain.wasmSdkRlibURL,
              let abiURL = portableToolchain.abiURL,
              fileSystem.fileExists(atPath: wasmRlibURL.path),
              let abiData = try? Data(contentsOf: abiURL),
              let abi = try? JSONDecoder().decode(EmbeddedRustSDKABIMetadata.self, from: abiData),
              abi.rustcCommitHash == expectedCommit else {
            return nil
        }
        if let expectedSDKHash {
            return abi.sdkSha256 == expectedSDKHash ? wasmRlibURL : nil
        }
        return PluginSignalTopicValidator.isValidSHA256Hex(abi.sdkSha256) ? wasmRlibURL : nil
    }

    /// 调用 rustc --target wasm32-wasip1 将微 SDK 源码编译为 rlib 并原子落盘至缓存目录。
    private func compileWasmRlib(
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
        let args = buildWasmRlibCompileArguments(
            sourceURL: sourceURL,
            tempURL: tempURL,
            portableToolchain: portableToolchain
        )
        var effectiveEnv = environment
        if portableToolchain?.isPortable == true {
            effectiveEnv.removeValue(forKey: CollectorsConstants.rustupToolchainEnvKey)
        }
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
            throw SmartDesktopError.pluginCompileFailed("编译 wasm32 sd_plugin_sdk 失败：\(output.stderr.prefix(300))")
        }
        let fm = FileManager.default
        if fm.fileExists(atPath: targetRlibURL.path) {
            try fm.removeItem(at: targetRlibURL)
        }
        try fm.moveItem(at: tempURL, to: targetRlibURL)
    }

    /// 构造编译 wasm32-wasip1 微 SDK rlib 的 rustc 参数并在便携模式下仅注入 sysroot。
    private func buildWasmRlibCompileArguments(
        sourceURL: URL,
        tempURL: URL,
        portableToolchain: ResolvedRustToolchain?
    ) -> [String] {
        var args = [
            CollectorsConstants.rustcEditionFlag,
            CollectorsConstants.rustcEditionValue,
            CollectorsConstants.rustcTargetFlag,
            CollectorsConstants.rustcWasmTargetTriple,
            CollectorsConstants.rustcCrateTypeFlag,
            CollectorsConstants.rustcCrateTypeRlib,
            CollectorsConstants.rustcCrateNameFlag,
            CollectorsConstants.rustSDKCrateName,
            CollectorsConstants.rustcOptimizeFlag,
        ]
        if let portableToolchain,
           portableToolchain.isPortable,
           let sysrootURL = portableToolchain.sysrootURL {
            args.append(contentsOf: [
                CollectorsConstants.rustcSysrootFlag,
                sysrootURL.path,
            ])
        }
        args.append(contentsOf: [
            sourceURL.path,
            CollectorsConstants.rustcOutputFlag,
            tempURL.path,
        ])
        return args
    }
}
