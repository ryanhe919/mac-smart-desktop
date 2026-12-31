// 按四级优先级链解析便携内置、静默托管、自定义与系统 Rust 工具链并校验真实 Xcode CLT。
import Foundation
import SmartDesktopCore

/// 按 Bundled、Managed、Custom 与 System 四级优先级解析本机可用 Rust 工具链的探测器。
public struct RustToolchainDetector: Sendable {
    let processRunner: any ProcessRunnerProtocol
    let fileSystem: any FileSystemProtocol
    let clock: any ClockProtocol
    let homeDirectoryPath: String
    let environment: [String: String]
    let isExecutableOverride: (@Sendable (String) -> Bool)?
    let bundledToolchainDirectoryURL: URL?
    let managedToolchainDirectoryURL: URL?
    let customToolchainDirectoryURL: URL?

    /// 使用可注入进程执行器、文件系统、时钟、主目录、环境变量及三级目录覆盖初始化探测器。
    public init(
        processRunner: any ProcessRunnerProtocol = LocalProcessRunner(),
        fileSystem: any FileSystemProtocol = LocalFileSystem(),
        clock: any ClockProtocol = SystemClock(),
        homeDirectoryPath: String = FileManager.default.homeDirectoryForCurrentUser.path,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        isExecutable: (@Sendable (String) -> Bool)? = nil,
        bundledToolchainDirectoryURL: URL? = Self.defaultBundledToolchainDirectoryURL(),
        managedToolchainDirectoryURL: URL? = nil,
        customToolchainDirectoryURL: URL? = nil
    ) {
        self.processRunner = processRunner
        self.fileSystem = fileSystem
        self.clock = clock
        self.homeDirectoryPath = homeDirectoryPath
        self.environment = environment
        isExecutableOverride = isExecutable
        self.bundledToolchainDirectoryURL = bundledToolchainDirectoryURL
        self.managedToolchainDirectoryURL = managedToolchainDirectoryURL
        self.customToolchainDirectoryURL = customToolchainDirectoryURL
    }

    /// 返回当前应用包内嵌便携工具链的默认目录路径。
    public static func defaultBundledToolchainDirectoryURL() -> URL {
        Bundle.main.bundleURL
            .appendingPathComponent(CollectorsConstants.bundledRustToolchainRelativePath, isDirectory: true)
    }

    /// 返回指定用户主目录下托管工具链根目录 ~/Library/Application Support/SmartDesktop/Toolchain。
    public static func defaultToolchainBaseDirectoryURL(
        homeDirectoryPath: String = FileManager.default.homeDirectoryForCurrentUser.path
    ) -> URL {
        URL(fileURLWithPath: homeDirectoryPath, isDirectory: true)
            .appendingPathComponent(CollectorsConstants.applicationSupportRelativePath, isDirectory: true)
            .appendingPathComponent(CoreConstants.applicationSupportDirectoryName, isDirectory: true)
            .appendingPathComponent(CoreConstants.rustToolchainDirectoryName, isDirectory: true)
    }

    /// 返回指定用户主目录下托管工具链当前激活符号链接 current 目录地址。
    public static func defaultManagedToolchainDirectoryURL(
        homeDirectoryPath: String = FileManager.default.homeDirectoryForCurrentUser.path
    ) -> URL {
        defaultToolchainBaseDirectoryURL(homeDirectoryPath: homeDirectoryPath)
            .appendingPathComponent(CollectorsConstants.managedToolchainCurrentSymlinkName, isDirectory: true)
    }

    /// 按四级优先级解析完整 Rust 工具链状态以及便携 sysroot、链接器与预编译 SDK 路径。
    public func resolveToolchain() async -> ResolvedRustToolchain {
        let checkedAt = clock.nowTimestampMs()
        if let bundledURL = bundledToolchainDirectoryURL,
           let bundled = await resolvePortableTier(at: bundledURL, source: .bundled, checkedAt: checkedAt) {
            return bundled
        }
        let managedURL = managedToolchainDirectoryURL
            ?? Self.defaultManagedToolchainDirectoryURL(homeDirectoryPath: homeDirectoryPath)
        if let managed = await resolvePortableTier(at: managedURL, source: .managed, checkedAt: checkedAt) {
            return managed
        }
        var customMissingCLT = false
        if let customURL = effectiveCustomDirectoryURL() {
            if let portableCustom = await resolvePortableTier(at: customURL, source: .custom, checkedAt: checkedAt) {
                return portableCustom
            }
            if let nonPortableCustom = await resolveNonPortableCustomTier(
                at: customURL,
                checkedAt: checkedAt,
                missingCLT: &customMissingCLT
            ) {
                return nonPortableCustom
            }
        }
        return await resolveSystemTier(checkedAt: checkedAt, priorMissingCLT: customMissingCLT)
    }

    /// 复用四级解析链执行只读探测并返回跨端契约定义的 Rust 工具链状态。
    public func detect() async -> RustToolchainStatus {
        await resolveToolchain().status
    }

    /// 构造补充标准工具链目录并在命中便携工具链时隔离 RUSTUP_TOOLCHAIN 的子进程环境变量。
    public func makeToolchainEnvironment(for resolved: ResolvedRustToolchain? = nil) -> [String: String] {
        var env = environment
        var dirs = candidateSearchDirectories()
        if let resolved, resolved.isPortable, let sysrootURL = resolved.sysrootURL {
            let portableBin = sysrootURL
                .appendingPathComponent(CollectorsConstants.portableToolchainBinDirName, isDirectory: true)
                .path
            dirs.removeAll { $0 == portableBin }
            dirs.insert(portableBin, at: 0)
            env.removeValue(forKey: CollectorsConstants.rustupToolchainEnvKey)
        }
        env[CollectorsConstants.pluginPathEnvironmentKey] = dirs.joined(
            separator: CollectorsConstants.pluginPathSeparator
        )
        return env
    }

    /// 按 PATH、~/.cargo/bin、/opt/homebrew/bin、/usr/local/bin 顺序查找首个可用二进制。
    public func locateBinary(named binaryName: String) -> String? {
        for directory in candidateSearchDirectories() {
            let candidate = URL(fileURLWithPath: directory, isDirectory: true)
                .appendingPathComponent(binaryName)
                .path
            if isUsableBinary(atPath: candidate) {
                return candidate
            }
        }
        return nil
    }

    /// 校验便携目录五件套并探测其 rustc 与可选 cargo 版本以构造便携解析结果。
    private func resolvePortableTier(
        at rootURL: URL,
        source: RustToolchainSource,
        checkedAt: Int64
    ) async -> ResolvedRustToolchain? {
        guard let layout = Self.validatePortableBundle(
            at: rootURL,
            fileSystem: fileSystem,
            isExecutable: isExecutableOverride
        ) else {
            return nil
        }
        let probeEnv = portableProbeEnvironment(for: layout.rootURL)
        guard let rustcVersion = await probeVersion(at: layout.rustcURL.path, environment: probeEnv) else {
            return nil
        }
        let cargoVersion = await probeVersion(at: layout.cargoURL?.path, environment: probeEnv)
        let wasmAvailable = Self.hasWasm32Wasip1Target(in: layout.rootURL, fileSystem: fileSystem)
        let status = RustToolchainStatus(
            available: true,
            rustcPath: layout.rustcURL.path,
            rustcVersion: rustcVersion,
            cargoPath: cargoVersion != nil ? layout.cargoURL?.path : nil,
            cargoVersion: cargoVersion,
            installHint: CoreConstants.rustupInstallHint,
            checkedAt: checkedAt,
            source: source,
            diagnostic: nil,
            wasmTargetAvailable: wasmAvailable
        )
        return ResolvedRustToolchain(
            status: status,
            sysrootURL: layout.rootURL,
            linkerURL: layout.linkerURL,
            sdkRlibURL: layout.sdkRlibURL,
            sdkSourceURL: layout.sdkSourceURL,
            abiURL: layout.abiURL,
            wasmTargetAvailable: wasmAvailable,
            wasmSdkRlibURL: layout.wasmSdkRlibURL
        )
    }

    /// 解析不包含便携五件套的自定义工具链目录并强制执行真实 Xcode CLT 链接器校验。
    private func resolveNonPortableCustomTier(
        at customURL: URL,
        checkedAt: Int64,
        missingCLT: inout Bool
    ) async -> ResolvedRustToolchain? {
        guard let rustcPath = locateCustomBinary(named: CollectorsConstants.rustcBinaryName, in: customURL) else {
            return nil
        }
        let env = makeToolchainEnvironment()
        guard let rustcVersion = await probeVersion(at: rustcPath, environment: env) else {
            return nil
        }
        guard await hasValidSystemCLT(environment: env) else {
            missingCLT = true
            return nil
        }
        let cargoPath = locateCustomBinary(named: CollectorsConstants.cargoBinaryName, in: customURL)
        let cargoVersion = await probeVersion(at: cargoPath, environment: env)
        let wasmAvailable = await probeWasmTargetAvailable(rustcPath: rustcPath, environment: env)
        let status = RustToolchainStatus(
            available: true,
            rustcPath: rustcPath,
            rustcVersion: rustcVersion,
            cargoPath: cargoVersion != nil ? cargoPath : nil,
            cargoVersion: cargoVersion,
            installHint: CoreConstants.rustupInstallHint,
            checkedAt: checkedAt,
            source: .custom,
            diagnostic: nil,
            wasmTargetAvailable: wasmAvailable
        )
        return ResolvedRustToolchain(status: status, wasmTargetAvailable: wasmAvailable)
    }

    /// 解析系统环境工具链并在检测到 rustc 时强制核验 xcode-select 与真实 clang 可执行性。
    private func resolveSystemTier(checkedAt: Int64, priorMissingCLT: Bool) async -> ResolvedRustToolchain {
        let env = makeToolchainEnvironment()
        let rustcPath = locateBinary(named: CollectorsConstants.rustcBinaryName)
        let cargoPath = locateBinary(named: CollectorsConstants.cargoBinaryName)
        let rustcVersion = await probeVersion(at: rustcPath, environment: env)
        let cargoVersion = await probeVersion(at: cargoPath, environment: env)
        if let rustcPath, let rustcVersion {
            guard await hasValidSystemCLT(environment: env) else {
                let status = RustToolchainStatus.unavailable(
                    checkedAt: checkedAt,
                    source: RustToolchainSource.none,
                    diagnostic: CoreConstants.rustToolchainMissingCLTDiagnostic
                )
                return ResolvedRustToolchain(status: status)
            }
            let wasmAvailable = await probeWasmTargetAvailable(rustcPath: rustcPath, environment: env)
            let status = RustToolchainStatus(
                available: true,
                rustcPath: rustcPath,
                rustcVersion: rustcVersion,
                cargoPath: cargoVersion != nil ? cargoPath : nil,
                cargoVersion: cargoVersion,
                installHint: CoreConstants.rustupInstallHint,
                checkedAt: checkedAt,
                source: .system,
                diagnostic: nil,
                wasmTargetAvailable: wasmAvailable
            )
            return ResolvedRustToolchain(status: status, wasmTargetAvailable: wasmAvailable)
        }
        let diagnostic = priorMissingCLT ? CoreConstants.rustToolchainMissingCLTDiagnostic : nil
        let status = RustToolchainStatus(
            available: false,
            rustcPath: nil,
            rustcVersion: nil,
            cargoPath: cargoVersion != nil ? cargoPath : nil,
            cargoVersion: cargoVersion,
            installHint: CoreConstants.rustupInstallHint,
            checkedAt: checkedAt,
            source: RustToolchainSource.none,
            diagnostic: diagnostic
        )
        return ResolvedRustToolchain(status: status)
    }

    /// 读取构造注入或环境变量 SMARTDESKTOP_RUST_TOOLCHAIN_DIR 指定的自定义工具链目录。
    private func effectiveCustomDirectoryURL() -> URL? {
        if let customToolchainDirectoryURL {
            return customToolchainDirectoryURL
        }
        let raw = environment[CollectorsConstants.customRustToolchainEnvKey]?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let raw, !raw.isEmpty else {
            return nil
        }
        return URL(fileURLWithPath: raw, isDirectory: true)
    }

    /// 在自定义工具链目录的 bin 子目录或根目录查找指定可执行二进制路径。
    private func locateCustomBinary(named binaryName: String, in customURL: URL) -> String? {
        let binCandidate = customURL
            .appendingPathComponent(CollectorsConstants.portableToolchainBinDirName, isDirectory: true)
            .appendingPathComponent(binaryName)
            .path
        if isUsableBinary(atPath: binCandidate) {
            return binCandidate
        }
        let directCandidate = customURL.appendingPathComponent(binaryName).path
        return isUsableBinary(atPath: directCandidate) ? directCandidate : nil
    }

    /// 生成去重后的系统工具链候选搜索目录有序列表。
    private func candidateSearchDirectories() -> [String] {
        let envPath = environment[CollectorsConstants.pluginPathEnvironmentKey] ?? ""
        let pathParts = envPath
            .split(separator: Character(CollectorsConstants.pluginPathSeparator))
            .map(String.init)
        let cargoBin = URL(fileURLWithPath: homeDirectoryPath, isDirectory: true)
            .appendingPathComponent(CollectorsConstants.rustCargoRelativeBin, isDirectory: true)
            .path
        var result: [String] = []
        for entry in pathParts + [cargoBin] + CollectorsConstants.rustToolchainSearchDirs {
            let trimmed = entry.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty, !result.contains(trimmed) {
                result.append(trimmed)
            }
        }
        return result
    }
}
