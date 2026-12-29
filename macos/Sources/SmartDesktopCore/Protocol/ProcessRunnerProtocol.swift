// 定义不经 Shell 拼接的安全子进程执行协议及带超时的本地进程实现。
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

/// 使用 Foundation Process 安全直调系统二进制并防管道死锁的本地进程执行器。
public struct LocalProcessRunner: ProcessRunnerProtocol {
    /// 初始化本地安全进程执行器。
    public init() {}

    /// 异步执行目标系统二进制文件，超时或取消时安全终止子进程并返回收集输出。
    public func run(
        executablePath: String,
        arguments: [String],
        currentDirectoryURL: URL?,
        timeoutSeconds: TimeInterval
    ) async throws -> ProcessOutput {
        try await run(
            executablePath: executablePath,
            arguments: arguments,
            workingDirectory: currentDirectoryURL,
            stdinData: nil,
            environment: nil,
            timeoutSeconds: timeoutSeconds
        )
    }

    /// 以独立工作目录、可选标准输入与环境变量异步直调目标系统二进制文件。
    public func run(
        executablePath: String,
        arguments: [String],
        workingDirectory: URL?,
        stdinData: Data?,
        environment: [String: String]?,
        timeoutSeconds: TimeInterval
    ) async throws -> ProcessOutput {
        let stdinPipe = stdinData == nil ? nil : Pipe()
        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        let process = configureProcess(
            executablePath: executablePath,
            arguments: arguments,
            workingDirectory: workingDirectory,
            stdinPipe: stdinPipe,
            stdoutPipe: stdoutPipe,
            stderrPipe: stderrPipe,
            environment: environment
        )
        let state = ProcessExecutionState()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                startProcess(
                    process,
                    stdoutPipe: stdoutPipe,
                    stderrPipe: stderrPipe,
                    stdinPipe: stdinPipe,
                    stdinData: stdinData,
                    timeoutSeconds: timeoutSeconds,
                    state: state,
                    continuation: continuation
                )
            }
        } onCancel: {
            state.markTimedOutAndTerminate(process)
        }
    }

    /// 配置直接指向目标二进制、工作目录、环境与标准输入输出管道的进程实例。
    private func configureProcess(
        executablePath: String,
        arguments: [String],
        workingDirectory: URL?,
        stdinPipe: Pipe?,
        stdoutPipe: Pipe,
        stderrPipe: Pipe,
        environment: [String: String]?
    ) -> Process {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executablePath)
        process.arguments = arguments
        process.currentDirectoryURL = workingDirectory
        if let environment {
            process.environment = environment
        }
        process.standardInput = stdinPipe ?? FileHandle.nullDevice
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe
        return process
    }

    /// 启动子进程并并发回收双管道数据、写入标准输入与超时定时器，确保续体仅恢复一次。
    private func startProcess(
        _ process: Process,
        stdoutPipe: Pipe,
        stderrPipe: Pipe,
        stdinPipe: Pipe?,
        stdinData: Data?,
        timeoutSeconds: TimeInterval,
        state: ProcessExecutionState,
        continuation: CheckedContinuation<ProcessOutput, Error>
    ) {
        let queue = DispatchQueue.global(qos: .utility)
        let group = DispatchGroup()
        let timeoutWork = DispatchWorkItem { state.markTimedOutAndTerminate(process) }
        group.enter()
        process.terminationHandler = { _ in group.leave() }
        do {
            try process.run()
        } catch {
            process.terminationHandler = nil
            try? stdinPipe?.fileHandleForWriting.close()
            group.leave()
            continuation.resume(throwing: error)
            return
        }
        scheduleStdinWrite(stdinPipe: stdinPipe, stdinData: stdinData, queue: queue)
        schedulePipeReads(stdoutPipe: stdoutPipe, stderrPipe: stderrPipe, group: group, queue: queue, state: state)
        queue.asyncAfter(deadline: .now() + max(0, timeoutSeconds), execute: timeoutWork)
        group.notify(queue: queue) {
            timeoutWork.cancel()
            continuation.resume(returning: state.buildOutput(exitCode: process.terminationStatus))
        }
    }

    /// 在后台安全写入可选标准输入载荷并及时关闭写端防止子进程挂起。
    private func scheduleStdinWrite(stdinPipe: Pipe?, stdinData: Data?, queue: DispatchQueue) {
        guard let stdinPipe, let stdinData else {
            return
        }
        queue.async {
            try? stdinPipe.fileHandleForWriting.write(contentsOf: stdinData)
            try? stdinPipe.fileHandleForWriting.close()
        }
    }

    /// 在后台并发排空标准输出与标准错误管道以杜绝大输出阻塞死锁。
    private func schedulePipeReads(
        stdoutPipe: Pipe,
        stderrPipe: Pipe,
        group: DispatchGroup,
        queue: DispatchQueue,
        state: ProcessExecutionState
    ) {
        group.enter()
        queue.async {
            let data = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
            state.storeStdout(data)
            group.leave()
        }
        group.enter()
        queue.async {
            let data = stderrPipe.fileHandleForReading.readDataToEndOfFile()
            state.storeStderr(data)
            group.leave()
        }
    }
}

/// 以互斥锁隔离单个子进程执行过程中的双管道缓冲与超时标志。
private final class ProcessExecutionState: @unchecked Sendable {
    private let lock = NSLock()
    private var stdoutData = Data()
    private var stderrData = Data()
    private var timedOut = false

    /// 线程安全保存已读取完毕的标准输出字节缓冲。
    func storeStdout(_ data: Data) {
        lock.withLock { stdoutData = data }
    }

    /// 线程安全保存已读取完毕的标准错误字节缓冲。
    func storeStderr(_ data: Data) {
        lock.withLock { stderrData = data }
    }

    /// 在进程仍在运行时标记超时并发送终止信号。
    func markTimedOutAndTerminate(_ process: Process) {
        let shouldTerminate = lock.withLock { () -> Bool in
            guard process.isRunning else {
                return false
            }
            timedOut = true
            return true
        }
        if shouldTerminate {
            process.terminate()
        }
    }

    /// 根据收集到的管道缓冲与终止状态构造最终进程输出模型。
    func buildOutput(exitCode: Int32) -> ProcessOutput {
        lock.withLock {
            let stdoutText = String(data: stdoutData, encoding: .utf8) ?? ""
            let stderrText = String(data: stderrData, encoding: .utf8) ?? ""
            let effectiveCode = timedOut ? CoreConstants.processTimedOutExitCode : exitCode
            return ProcessOutput(exitCode: effectiveCode, stdout: stdoutText, stderr: stderrText, timedOut: timedOut)
        }
    }
}
