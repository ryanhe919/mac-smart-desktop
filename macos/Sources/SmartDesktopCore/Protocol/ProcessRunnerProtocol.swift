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
        let timeoutWork = DispatchWorkItem { state.markTimedOutAndTerminate(process, queue: queue) }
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
            state.cancelForceKill()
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

/// 以互斥锁隔离单个子进程执行过程中的双管道缓冲、超时标志与强杀任务句柄。
private final class ProcessExecutionState: @unchecked Sendable {
    private let lock = NSLock()
    private var stdoutData = Data()
    private var stderrData = Data()
    private var timedOut = false
    private var finished = false
    private var forceKillWork: DispatchWorkItem?

    /// 线程安全保存已读取完毕的标准输出字节缓冲。
    func storeStdout(_ data: Data) {
        lock.withLock { stdoutData = data }
    }

    /// 线程安全保存已读取完毕的标准错误字节缓冲。
    func storeStderr(_ data: Data) {
        lock.withLock { stderrData = data }
    }

    /// 在进程仍在运行时标记超时、发送终止信号并在宽限后安排强杀兜底。
    func markTimedOutAndTerminate(_ process: Process, queue: DispatchQueue = DispatchQueue.global(qos: .utility)) {
        let killWork = lock.withLock { () -> DispatchWorkItem? in
            guard !finished, !timedOut, process.isRunning else {
                return nil
            }
            timedOut = true
            let work = DispatchWorkItem { [weak self] in
                self?.forceKillIfRunning(process)
            }
            forceKillWork = work
            return work
        }
        guard let killWork else {
            return
        }
        process.terminate()
        if process.isRunning {
            queue.asyncAfter(deadline: .now() + CoreConstants.processKillGraceSeconds, execute: killWork)
        } else {
            cancelForceKill()
        }
    }

    /// 进程退出回收时取消待执行的强杀任务并防止后续再安排强杀。
    func cancelForceKill() {
        let pending = lock.withLock { () -> DispatchWorkItem? in
            finished = true
            let work = forceKillWork
            forceKillWork = nil
            return work
        }
        pending?.cancel()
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

    /// 宽限期满后若子进程仍在运行则发送 SIGKILL 强行终止。
    private func forceKillIfRunning(_ process: Process) {
        let pid = lock.withLock { () -> pid_t? in
            guard !finished, process.isRunning else {
                return nil
            }
            forceKillWork = nil
            let identifier = process.processIdentifier
            return identifier > 0 ? identifier : nil
        }
        if let pid {
            _ = kill(pid, SIGKILL)
        }
    }
}
