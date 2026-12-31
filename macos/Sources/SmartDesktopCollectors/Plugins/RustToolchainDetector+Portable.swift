// 扩展 RustToolchainDetector 提供便携五件套完整性校验、Xcode CLT 真实核验与版本探测。
import Foundation
import SmartDesktopCore

/// 封装通过五件套完整性校验的便携 Rust 工具链目录关键产物路径。
public struct PortableRustBundleLayout: Sendable, Equatable {
    public let rootURL: URL
    public let rustcURL: URL
    public let cargoURL: URL?
    public let linkerURL: URL
    public let lldURL: URL
    public let sdkRlibURL: URL
    public let sdkSourceURL: URL?
    public let abiURL: URL?
    public let wasmSdkRlibURL: URL?

    /// 使用便携工具链根目录与全部核验通过的关键组件地址初始化布局模型。
    public init(
        rootURL: URL,
        rustcURL: URL,
        cargoURL: URL?,
        linkerURL: URL,
        lldURL: URL,
        sdkRlibURL: URL,
        sdkSourceURL: URL?,
        abiURL: URL?,
        wasmSdkRlibURL: URL? = nil
    ) {
        self.rootURL = rootURL
        self.rustcURL = rustcURL
        self.cargoURL = cargoURL
        self.linkerURL = linkerURL
        self.lldURL = lldURL
        self.sdkRlibURL = sdkRlibURL
        self.sdkSourceURL = sdkSourceURL
        self.abiURL = abiURL
        self.wasmSdkRlibURL = wasmSdkRlibURL
    }
}

/// 为 RustToolchainDetector 扩展便携五件套校验、真实 CLT 链接器检查与子进程版本探测。
public extension RustToolchainDetector {
    /// 校验指定目录是否包含完整的便携五件套组件并返回标准布局对象。
    static func validatePortableBundle(
        at rootURL: URL,
        fileSystem: any FileSystemProtocol = LocalFileSystem(),
        isExecutable: (@Sendable (String) -> Bool)? = nil
    ) -> PortableRustBundleLayout? {
        let resolvedRoot = FileManager.default.fileExists(atPath: rootURL.path)
            ? rootURL.resolvingSymlinksInPath()
            : rootURL.standardizedFileURL
        let binDir = resolvedRoot.appendingPathComponent(CollectorsConstants.portableToolchainBinDirName, isDirectory: true)
        let rustcURL = binDir.appendingPathComponent(CollectorsConstants.rustcBinaryName, isDirectory: false)
        let linkerURL = binDir.appendingPathComponent(CollectorsConstants.portableToolchainLinkerBinaryName, isDirectory: false)
        let tbdURL = resolvedRoot.appendingPathComponent(CollectorsConstants.portableToolchainLibSystemTBDSubpath, isDirectory: false)
        let sdkDir = resolvedRoot.appendingPathComponent(CollectorsConstants.portableToolchainSDKDirName, isDirectory: true)
        let sdkRlibURL = sdkDir.appendingPathComponent(CollectorsConstants.rustSDKRlibFileName, isDirectory: false)
        guard isExecutableBinary(atPath: rustcURL.path, fileSystem: fileSystem, override: isExecutable),
              isExecutableBinary(atPath: linkerURL.path, fileSystem: fileSystem, override: isExecutable),
              let lldURL = locatePortableLLD(in: resolvedRoot, fileSystem: fileSystem, isExecutable: isExecutable),
              fileSystem.fileExists(atPath: tbdURL.path),
              fileSystem.fileExists(atPath: sdkRlibURL.path) else {
            return nil
        }
        let cargoCandidate = binDir.appendingPathComponent(CollectorsConstants.cargoBinaryName, isDirectory: false)
        let cargoURL = isExecutableBinary(atPath: cargoCandidate.path, fileSystem: fileSystem, override: isExecutable)
            ? cargoCandidate
            : nil
        let sdkSourceCandidate = resolvedRoot.appendingPathComponent(
            CollectorsConstants.portableToolchainSDKSourceSubpath,
            isDirectory: false
        )
        let sdkSourceURL = fileSystem.fileExists(atPath: sdkSourceCandidate.path) ? sdkSourceCandidate : nil
        let abiCandidate = sdkDir.appendingPathComponent(CollectorsConstants.rustSDKABIMetadataFileName, isDirectory: false)
        let abiURL = fileSystem.fileExists(atPath: abiCandidate.path) ? abiCandidate : nil
        let wasmRlibCandidate = sdkDir.appendingPathComponent(CollectorsConstants.rustSDKWasmRlibFileName, isDirectory: false)
        let wasmSdkRlibURL = fileSystem.fileExists(atPath: wasmRlibCandidate.path) ? wasmRlibCandidate : nil
        return PortableRustBundleLayout(
            rootURL: resolvedRoot,
            rustcURL: rustcURL,
            cargoURL: cargoURL,
            linkerURL: linkerURL,
            lldURL: lldURL,
            sdkRlibURL: sdkRlibURL,
            sdkSourceURL: sdkSourceURL,
            abiURL: abiURL,
            wasmSdkRlibURL: wasmSdkRlibURL
        )
    }

    /// 校验给定 sysroot 目录下是否已安装 wasm32-wasip1 目标的标准库 libstd-*.rlib。
    static func hasWasm32Wasip1Target(
        in sysrootURL: URL,
        fileSystem: any FileSystemProtocol = LocalFileSystem()
    ) -> Bool {
        let targetLibDir = sysrootURL
            .appendingPathComponent(CollectorsConstants.portableToolchainLibDirName, isDirectory: true)
            .appendingPathComponent(CollectorsConstants.portableToolchainRustlibDirName, isDirectory: true)
            .appendingPathComponent(CollectorsConstants.rustcWasmTargetTriple, isDirectory: true)
            .appendingPathComponent(CollectorsConstants.portableToolchainLibDirName, isDirectory: true)
        guard fileSystem.directoryExists(atPath: targetLibDir.path),
              let entries = try? fileSystem.contentsOfDirectory(at: targetLibDir, includingHidden: false) else {
            return false
        }
        return entries.contains { entry in
            let name = entry.lastPathComponent
            return name.hasPrefix(CollectorsConstants.rustStdRlibPrefix)
                && name.hasSuffix(CollectorsConstants.rustRlibFileSuffix)
        }
    }
}

/// 为 RustToolchainDetector 提供内部 CLT 校验、环境隔离与只读版本探测辅助实现。
extension RustToolchainDetector {
    /// 调用 xcode-select -p 并核验开发者目录真实存在且包含可执行 clang 以根除 B5 假阳性。
    func hasValidSystemCLT(environment: [String: String]) async -> Bool {
        do {
            let output = try await processRunner.run(
                executablePath: CollectorsConstants.xcodeSelectExecutablePath,
                arguments: [CollectorsConstants.xcodeSelectPrintPathFlag],
                workingDirectory: nil,
                stdinData: nil,
                environment: environment,
                timeoutSeconds: CollectorsConstants.rustToolchainProbeTimeoutSeconds
            )
            guard !output.timedOut, output.exitCode == 0 else {
                return false
            }
            let devDir = output.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !devDir.isEmpty, fileSystem.directoryExists(atPath: devDir) else {
                return false
            }
            let baseURL = URL(fileURLWithPath: devDir, isDirectory: true)
            let directClang = baseURL.appendingPathComponent(CollectorsConstants.cltDirectClangSubpath).path
            let xcodeClang = baseURL.appendingPathComponent(CollectorsConstants.cltToolchainClangSubpath).path
            return isUsableBinary(atPath: directClang) || isUsableBinary(atPath: xcodeClang)
        } catch {
            return false
        }
    }

    /// 为探测便携工具链构造将便携 bin 置顶且移除 RUSTUP_TOOLCHAIN 的干净环境。
    func portableProbeEnvironment(for rootURL: URL) -> [String: String] {
        var env = makeToolchainEnvironment()
        let portableBin = rootURL
            .appendingPathComponent(CollectorsConstants.portableToolchainBinDirName, isDirectory: true)
            .path
        let existingPath = env[CollectorsConstants.pluginPathEnvironmentKey] ?? ""
        env[CollectorsConstants.pluginPathEnvironmentKey] = existingPath.isEmpty
            ? portableBin
            : "\(portableBin)\(CollectorsConstants.pluginPathSeparator)\(existingPath)"
        env.removeValue(forKey: CollectorsConstants.rustupToolchainEnvKey)
        return env
    }

    /// 判断候选路径是否存在且具备可执行权限。
    func isUsableBinary(atPath path: String) -> Bool {
        Self.isExecutableBinary(atPath: path, fileSystem: fileSystem, override: isExecutableOverride)
    }

    /// 调用 rustc --print sysroot 并校验返回的 sysroot 目录下是否存在 wasm32-wasip1 标准库。
    func probeWasmTargetAvailable(rustcPath: String, environment: [String: String]) async -> Bool {
        do {
            let output = try await processRunner.run(
                executablePath: rustcPath,
                arguments: [
                    CollectorsConstants.rustcPrintFlag,
                    CollectorsConstants.rustcPrintSysrootArg,
                ],
                workingDirectory: nil,
                stdinData: nil,
                environment: environment,
                timeoutSeconds: CollectorsConstants.rustToolchainProbeTimeoutSeconds
            )
            guard !output.timedOut, output.exitCode == 0 else {
                return false
            }
            let sysrootPath = output.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !sysrootPath.isEmpty, fileSystem.directoryExists(atPath: sysrootPath) else {
                return false
            }
            let sysrootURL = URL(fileURLWithPath: sysrootPath, isDirectory: true)
            return Self.hasWasm32Wasip1Target(in: sysrootURL, fileSystem: fileSystem)
        } catch {
            return false
        }
    }

    /// 对指定二进制执行只读 --version 命令并提取首行版本横幅。
    func probeVersion(at executablePath: String?, environment: [String: String]) async -> String? {
        guard let executablePath else {
            return nil
        }
        do {
            let output = try await processRunner.run(
                executablePath: executablePath,
                arguments: [CollectorsConstants.rustToolchainVersionFlag],
                workingDirectory: nil,
                stdinData: nil,
                environment: environment,
                timeoutSeconds: CollectorsConstants.rustToolchainProbeTimeoutSeconds
            )
            guard !output.timedOut, output.exitCode == 0 else {
                return nil
            }
            let firstLine = output.stdout
                .split(whereSeparator: \.isNewline)
                .first
                .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
            guard let firstLine, !firstLine.isEmpty else {
                return nil
            }
            return String(firstLine.prefix(CollectorsConstants.rustVersionBannerMaxLength))
        } catch {
            return nil
        }
    }

    /// 在便携工具链的 bin 与 lib/rustlib 目标目录下定位可执行的 rust-lld 文件。
    private static func locatePortableLLD(
        in rootURL: URL,
        fileSystem: any FileSystemProtocol,
        isExecutable: (@Sendable (String) -> Bool)?
    ) -> URL? {
        let directCandidate = rootURL
            .appendingPathComponent(CollectorsConstants.portableToolchainBinDirName, isDirectory: true)
            .appendingPathComponent(CollectorsConstants.portableToolchainLLDBinaryName, isDirectory: false)
        if isExecutableBinary(atPath: directCandidate.path, fileSystem: fileSystem, override: isExecutable) {
            return directCandidate
        }
        let rustlibDir = rootURL
            .appendingPathComponent(CollectorsConstants.portableToolchainLibDirName, isDirectory: true)
            .appendingPathComponent(CollectorsConstants.portableToolchainRustlibDirName, isDirectory: true)
        for triple in CollectorsConstants.portableToolchainLLDTargetTriples {
            let tripleCandidate = rustlibDir
                .appendingPathComponent(triple, isDirectory: true)
                .appendingPathComponent(CollectorsConstants.portableToolchainBinDirName, isDirectory: true)
                .appendingPathComponent(CollectorsConstants.portableToolchainLLDBinaryName, isDirectory: false)
            if isExecutableBinary(atPath: tripleCandidate.path, fileSystem: fileSystem, override: isExecutable) {
                return tripleCandidate
            }
        }
        return nil
    }

    /// 统一校验指定路径是否存在且可执行并兼容测试注入回调。
    private static func isExecutableBinary(
        atPath path: String,
        fileSystem: any FileSystemProtocol,
        override: (@Sendable (String) -> Bool)?
    ) -> Bool {
        if let override {
            return override(path)
        }
        return fileSystem.fileExists(atPath: path) && FileManager.default.isExecutableFile(atPath: path)
    }
}
