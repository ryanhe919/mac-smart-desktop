// 无侵入只读探测本机 rustc 与 cargo 工具链路径及版本信息。
import Foundation
import SmartDesktopCore

/// 按安全目录顺序只读探测本机 Rust 编译器与 Cargo 可用性的探测器。
public struct RustToolchainDetector: Sendable {
    private let processRunner: any ProcessRunnerProtocol
    private let fileSystem: any FileSystemProtocol
    private let clock: any ClockProtocol
    private let homeDirectoryPath: String
    private let environment: [String: String]
    private let isExecutableOverride: (@Sendable (String) -> Bool)?

    /// 使用可注入进程执行器、文件系统、时钟、主目录与环境变量初始化工具链探测器。
    public init(
        processRunner: any ProcessRunnerProtocol = LocalProcessRunner(),
        fileSystem: any FileSystemProtocol = LocalFileSystem(),
        clock: any ClockProtocol = SystemClock(),
        homeDirectoryPath: String = FileManager.default.homeDirectoryForCurrentUser.path,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        isExecutable: (@Sendable (String) -> Bool)? = nil
    ) {
        self.processRunner = processRunner
        self.fileSystem = fileSystem
        self.clock = clock
        self.homeDirectoryPath = homeDirectoryPath
        self.environment = environment
        isExecutableOverride = isExecutable
    }

    /// 只读执行 rustc 与 cargo 版本探测并返回结构化工具链状态。
    public func detect() async -> RustToolchainStatus {
        let checkedAt = clock.nowTimestampMs()
        let rustcPath = locateBinary(named: CollectorsConstants.rustcBinaryName)
        let cargoPath = locateBinary(named: CollectorsConstants.cargoBinaryName)
        let rustcVersion = await probeVersion(at: rustcPath)
        let cargoVersion = await probeVersion(at: cargoPath)
        let isAvailable = rustcPath != nil && rustcVersion != nil
        return RustToolchainStatus(
            available: isAvailable,
            rustcPath: isAvailable ? rustcPath : nil,
            rustcVersion: isAvailable ? rustcVersion : nil,
            cargoPath: cargoVersion != nil ? cargoPath : nil,
            cargoVersion: cargoVersion,
            installHint: CoreConstants.rustupInstallHint,
            checkedAt: checkedAt
        )
    }

    /// 构造补充 ~/.cargo/bin、/opt/homebrew/bin 与 /usr/local/bin 的子进程环境变量。
    public func makeToolchainEnvironment() -> [String: String] {
        var env = environment
        let merged = candidateSearchDirectories()
        env[CollectorsConstants.pluginPathEnvironmentKey] = merged.joined(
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

    /// 生成去重后的工具链候选搜索目录有序列表。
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

    /// 判断候选路径是否存在且具备可执行权限。
    private func isUsableBinary(atPath path: String) -> Bool {
        if let isExecutableOverride {
            return isExecutableOverride(path)
        }
        return fileSystem.fileExists(atPath: path) && FileManager.default.isExecutableFile(atPath: path)
    }

    /// 对指定二进制执行只读 --version 命令并提取首行版本横幅。
    private func probeVersion(at executablePath: String?) async -> String? {
        guard let executablePath else {
            return nil
        }
        do {
            let output = try await processRunner.run(
                executablePath: executablePath,
                arguments: [CollectorsConstants.rustToolchainVersionFlag],
                workingDirectory: nil,
                stdinData: nil,
                environment: makeToolchainEnvironment(),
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
            return String(firstLine.prefix(128))
        } catch {
            return nil
        }
    }
}
