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
        let expectedSDKHash = preferredSourceData.map { CoreHashing.sha256Hex(of: $0) }
        if let portable = portableToolchain,
           let prebuilt = verifiedPrebuiltRlib(
               rlibURL: portable.wasmSdkRlibURL,
               abiURL: portable.abiURL,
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
        var effectiveEnv = environment
        if portableToolchain?.isPortable == true {
            effectiveEnv.removeValue(forKey: CollectorsConstants.rustupToolchainEnvKey)
        }
        try await compileAndInstallRlib(
            targetRlibURL: rlibURL,
            rustcPath: rustcPath,
            arguments: buildWasmRlibCompileArguments(sourceURL: sourceURL, portableToolchain: portableToolchain),
            environment: effectiveEnv,
            errorLabel: "编译 wasm32 sd_plugin_sdk 失败"
        )
        return rlibURL
    }

    /// 返回按 (sdkHash8, rustcCommit8) 隔离的 wasm32-wasip1 本地缓存 rlib 绝对路径。
    func cachedWasmRlibURL(sdkHash: String, commitHash: String) -> URL {
        cachedRlibURL(
            sdkHash: sdkHash,
            commitHash: commitHash,
            cacheSubdirName: CollectorsConstants.rustSDKCacheWasmRlibDirName,
            fileName: CollectorsConstants.rustSDKWasmRlibFileName
        )
    }

    /// 构造编译 wasm32-wasip1 微 SDK rlib 的 rustc 参数并在便携模式下仅注入 sysroot。
    private func buildWasmRlibCompileArguments(
        sourceURL: URL,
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
        args.append(sourceURL.path)
        return args
    }
}
