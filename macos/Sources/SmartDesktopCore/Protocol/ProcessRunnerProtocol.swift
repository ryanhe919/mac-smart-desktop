// 定义不经 Shell 拼接的安全子进程执行协议及向后兼容默认扩展实现。
import Foundation

/// 封装外部系统二进制单次执行的退出码、标准输出、标准错误与超时标志。
public struct ProcessOutput: Sendable, Equatable {
    public let exitCode: Int32
    public let stdout: String
    public let stderr: String
    public let timedOut: Bool

    /// 使用退出码、标准输出、标准错误与超时标志初始化子进程输出模型。
    public init(exitCode: Int32, stdout: String, stderr: String, timedOut: Bool = false) {
        self.exitCode = exitCode
        self.stdout = stdout
        self.stderr = stderr
        self.timedOut = timedOut
    }

    /// 优先按严格 UTF-8 解码字节序列并在遇到非法字节时以标准替换字符容错解码。
    public static func decodeUTF8Lossy(_ bytes: some Sequence<UInt8>) -> String {
        if let valid = String(bytes: bytes, encoding: .utf8) {
            return valid
        }
        var iterator = bytes.makeIterator()
        var codec = UTF8()
        var scalars = String.UnicodeScalarView()
        let replacement = Unicode.UTF8.decode(Unicode.UTF8.encodedReplacementCharacter)
        while true {
            switch codec.decode(&iterator) {
            case let .scalarValue(scalar):
                scalars.append(scalar)
            case .emptyInput:
                return String(scalars)
            case .error:
                scalars.append(replacement)
            }
        }
    }
}

/// 抽象异步带超时直接执行系统二进制文件的外部进程依赖接口。
public protocol ProcessRunnerProtocol: Sendable {
    /// 直接启动指定绝对路径二进制文件并异步返回其输出与超时状态。
    func run(
        executablePath: String,
        arguments: [String],
        currentDirectoryURL: URL?,
        timeoutSeconds: TimeInterval
    ) async throws -> ProcessOutput

    /// 支持独立工作目录、可选标准输入载荷与子进程环境变量的直调执行接口。
    func run(
        executablePath: String,
        arguments: [String],
        workingDirectory: URL?,
        stdinData: Data?,
        environment: [String: String]?,
        timeoutSeconds: TimeInterval
    ) async throws -> ProcessOutput

    /// 支持实时逐行消费标准输出并最终返回完整子进程输出的流式直调执行接口。
    func runStreaming(
        executablePath: String,
        arguments: [String],
        workingDirectory: URL?,
        stdinData: Data?,
        environment: [String: String]?,
        timeoutSeconds: TimeInterval,
        onStdoutLine: @escaping @Sendable (String) -> Void
    ) async throws -> ProcessOutput
}

/// 为子进程执行协议提供默认参数重载及向后兼容扩展实现。
public extension ProcessRunnerProtocol {
    /// 使用默认工作目录与默认超时秒数执行指定系统二进制文件。
    func run(
        executablePath: String,
        arguments: [String],
        currentDirectoryURL: URL? = nil,
        timeoutSeconds: TimeInterval = CoreConstants.defaultProcessTimeoutSeconds
    ) async throws -> ProcessOutput {
        try await run(
            executablePath: executablePath,
            arguments: arguments,
            currentDirectoryURL: currentDirectoryURL,
            timeoutSeconds: timeoutSeconds
        )
    }

    /// 默认将扩展执行接口转发至基础四参数实现以保持既有测试桩兼容。
    func run(
        executablePath: String,
        arguments: [String],
        workingDirectory: URL?,
        stdinData: Data?,
        environment: [String: String]?,
        timeoutSeconds: TimeInterval
    ) async throws -> ProcessOutput {
        try await run(
            executablePath: executablePath,
            arguments: arguments,
            currentDirectoryURL: workingDirectory,
            timeoutSeconds: timeoutSeconds
        )
    }

    /// 默认将流式执行接口委托给非流式执行并逐行派发标准输出以保持既有测试桩零破坏。
    func runStreaming(
        executablePath: String,
        arguments: [String],
        workingDirectory: URL?,
        stdinData: Data?,
        environment: [String: String]?,
        timeoutSeconds: TimeInterval,
        onStdoutLine: @escaping @Sendable (String) -> Void
    ) async throws -> ProcessOutput {
        let output = try await run(
            executablePath: executablePath,
            arguments: arguments,
            workingDirectory: workingDirectory,
            stdinData: stdinData,
            environment: environment,
            timeoutSeconds: timeoutSeconds
        )
        let rawLines = output.stdout.utf8.split(
            separator: CoreConstants.processNewlineByte,
            omittingEmptySubsequences: false
        )
        let count = rawLines.count
        for (index, segment) in rawLines.enumerated() {
            if index == count - 1, segment.isEmpty {
                continue
            }
            let trimmed = segment.last == CoreConstants.processCarriageReturnByte
                ? segment.dropLast()
                : segment
            onStdoutLine(ProcessOutput.decodeUTF8Lossy(trimmed))
        }
        return output
    }

    /// 提供省略环境变量与使用默认超时的工作目录及标准输入便捷执行重载。
    func run(
        executablePath: String,
        arguments: [String],
        workingDirectory: URL?,
        stdinData: Data? = nil,
        timeoutSeconds: TimeInterval = CoreConstants.defaultProcessTimeoutSeconds
    ) async throws -> ProcessOutput {
        try await run(
            executablePath: executablePath,
            arguments: arguments,
            workingDirectory: workingDirectory,
            stdinData: stdinData,
            environment: nil,
            timeoutSeconds: timeoutSeconds
        )
    }
}
