// 扩展 RustPluginCompiler 负责便携工具链参数注入、Cargo 隔离环境构造与缺失诊断错误生成。
import Foundation
import SmartDesktopCore

/// 为 RustPluginCompiler 扩展便携 sysroot、无 CLT 链接驱动及 Cargo 共享缓存环境装配能力。
extension RustPluginCompiler {
    /// 构造单文件 rustc 子进程环境并在命中便携工具链时注入 SDKROOT 以彻底阻断 xcrun 调用。
    func makeSingleFileEnvironment(for resolvedToolchain: ResolvedRustToolchain) -> [String: String] {
        var env = detector.makeToolchainEnvironment(for: resolvedToolchain)
        if let sdkStubPath = Self.portableSDKStubPath(for: resolvedToolchain) {
            env[CollectorsConstants.sdkRootEnvironmentKey] = sdkStubPath
        }
        return env
    }

    /// 返回便携工具链对应的 sdk-stub 绝对路径供编译环境注入 SDKROOT。
    static func portableSDKStubPath(for resolvedToolchain: ResolvedRustToolchain) -> String? {
        guard resolvedToolchain.isPortable, let sysrootURL = resolvedToolchain.sysrootURL else {
            return nil
        }
        return sysrootURL
            .appendingPathComponent(CollectorsConstants.portableToolchainSDKStubDirName, isDirectory: true)
            .path
    }

    /// 构造便携或系统工具链编译单文件原生插件时的基础 rustc 参数列表。
    func baseSingleFileRustcArguments(for resolvedToolchain: ResolvedRustToolchain) -> [String] {
        var args = [
            CollectorsConstants.rustcEditionFlag,
            CollectorsConstants.rustcEditionValue,
            CollectorsConstants.rustcOptimizeFlag,
            CollectorsConstants.rustcErrorFormatFlag,
        ]
        if resolvedToolchain.isPortable,
           let sysrootURL = resolvedToolchain.sysrootURL,
           let linkerURL = resolvedToolchain.linkerURL {
            args.append(contentsOf: [
                CollectorsConstants.rustcSysrootFlag,
                sysrootURL.path,
                CollectorsConstants.rustcCodegenFlag,
                "\(CollectorsConstants.rustcLinkerCodegenPrefix)\(linkerURL.path)",
            ])
        }
        return args
    }

    /// 构造编译单文件 wasm32-wasip1 Reactor 插件时的基础 rustc 参数列表。
    func baseWasmSingleFileRustcArguments(for resolvedToolchain: ResolvedRustToolchain) -> [String] {
        var args = [
            CollectorsConstants.rustcEditionFlag,
            CollectorsConstants.rustcEditionValue,
            CollectorsConstants.rustcTargetFlag,
            CollectorsConstants.rustcWasmTargetTriple,
            CollectorsConstants.rustcCrateTypeFlag,
            CollectorsConstants.rustcCrateTypeCdylib,
            CollectorsConstants.rustcOptimizeFlag,
            CollectorsConstants.rustcErrorFormatFlag,
        ]
        if resolvedToolchain.isPortable,
           let sysrootURL = resolvedToolchain.sysrootURL {
            args.append(contentsOf: [
                CollectorsConstants.rustcSysrootFlag,
                sysrootURL.path,
            ])
        }
        return args
    }

    /// 构造 Cargo 子进程环境并在命中便携工具链时注入 RUSTC、双架构链接器、共享缓存与去污染设置。
    func makeCargoEnvironment(
        for resolvedToolchain: ResolvedRustToolchain
    ) -> (environment: [String: String], targetDirectoryURL: URL?) {
        var env = detector.makeToolchainEnvironment(for: resolvedToolchain)
        guard resolvedToolchain.isPortable,
              let rustcPath = resolvedToolchain.status.rustcPath,
              let linkerURL = resolvedToolchain.linkerURL else {
            return (env, nil)
        }
        let toolchainBaseDir = RustToolchainDetector.defaultToolchainBaseDirectoryURL(
            homeDirectoryPath: homeDirectoryPath
        )
        let cargoHome = toolchainBaseDir.appendingPathComponent(
            CollectorsConstants.managedToolchainCargoHomeDirName,
            isDirectory: true
        )
        let cargoTarget = toolchainBaseDir.appendingPathComponent(
            CollectorsConstants.managedToolchainCargoTargetDirName,
            isDirectory: true
        )
        try? fileSystem.createDirectory(at: cargoHome)
        try? fileSystem.createDirectory(at: cargoTarget)
        env[CollectorsConstants.cargoEnvRustcKey] = rustcPath
        env[CollectorsConstants.cargoEnvArm64LinkerKey] = linkerURL.path
        env[CollectorsConstants.cargoEnvX86LinkerKey] = linkerURL.path
        env[CollectorsConstants.cargoEnvHomeKey] = cargoHome.path
        env[CollectorsConstants.cargoEnvTargetDirKey] = cargoTarget.path
        if let sdkStubPath = Self.portableSDKStubPath(for: resolvedToolchain) {
            env[CollectorsConstants.sdkRootEnvironmentKey] = sdkStubPath
        }
        env.removeValue(forKey: CollectorsConstants.rustupToolchainEnvKey)
        return (env, cargoTarget)
    }

    /// 在给定 release 目录内查找插件标识对应的可执行产物或首个合法可执行二进制。
    func findExecutableInReleaseDirectory(_ releaseDir: URL, pluginId: String) -> URL? {
        let directCandidate = releaseDir.appendingPathComponent(pluginId, isDirectory: false)
        if FileManager.default.isExecutableFile(atPath: directCandidate.path) {
            return directCandidate
        }
        let entries = (try? fileSystem.contentsOfDirectory(at: releaseDir, includingHidden: false)) ?? []
        for entry in entries.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
            let ext = entry.pathExtension.lowercased()
            if CollectorsConstants.pluginIgnoredCargoExtensions.contains(ext) {
                continue
            }
            if !fileSystem.directoryExists(atPath: entry.path),
               FileManager.default.isExecutableFile(atPath: entry.path) {
                return entry
            }
        }
        return nil
    }

    /// 根据工具链探测状态与可选诊断文案生成面向用户的缺失工具链错误。
    func missingToolchainError(for status: RustToolchainStatus, toolDisplayName: String) -> SmartDesktopError {
        if let diagnostic = status.diagnostic, !diagnostic.isEmpty {
            return SmartDesktopError.rustToolchainMissing(diagnostic)
        }
        return SmartDesktopError.rustToolchainMissing(
            "本机未安装 \(toolDisplayName) 工具链，请先安装：\(status.installHint)"
        )
    }
}
