// 定义基于 Foundation Process 的安全本地子进程执行器与流式标准输出行读取实现。
import Foundation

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
        try await executeProcess(
            executablePath: executablePath,
            arguments: arguments,
            workingDirectory: workingDirectory,
            stdinData: stdinData,
            environment: environment,
            timeoutSeconds: timeoutSeconds,
            onStdoutLine: nil
        )
    }

    /// 以实时增量块读取与逐行 UTF-8 回调异步直调目标系统二进制并返回完整进程输出。
    public func runStreaming(
        executablePath: String,
        arguments: [String],
        workingDirectory: URL?,
        stdinData: Data?,
        environment: [String: String]?,
        timeoutSeconds: TimeInterval,
        onStdoutLine: @escaping @Sendable (String) -> Void
    ) async throws -> ProcessOutput {
        try await executeProcess(
            executablePath: executablePath,
            arguments: arguments,
            workingDirectory: workingDirectory,
            stdinData: stdinData,
            environment: environment,
            timeoutSeconds: timeoutSeconds,
            onStdoutLine: onStdoutLine
        )
    }

    /// 统一配置、启动并监控子进程生命周期与可选实时行级标准输出读取。
    private func executeProcess(
        executablePath: String,
        arguments: [String],
        workingDirectory: URL?,
        stdinData: Data?,
        environment: [String: String]?,
        timeoutSeconds: TimeInterval,
        onStdoutLine: (@Sendable (String) -> Void)?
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
                    onStdoutLine: onStdoutLine,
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

    /// 启动子进程并并发回收双管道数据、写入标准输入与可选超时定时器，确保预取消与启动竞态安全收口。
    private func startProcess(
        _ process: Process,
        stdoutPipe: Pipe,
        stderrPipe: Pipe,
        stdinPipe: Pipe?,
        stdinData: Data?,
        timeoutSeconds: TimeInterval,
        state: ProcessExecutionState,
        onStdoutLine: (@Sendable (String) -> Void)?,
        continuation: CheckedContinuation<ProcessOutput, Error>
    ) {
        if Task.isCancelled || state.isCancelled {
            state.markCancelledBeforeLaunch()
            try? stdinPipe?.fileHandleForWriting.close()
            continuation.resume(returning: state.buildOutput(exitCode: CoreConstants.processTimedOutExitCode))
            return
        }
        let queue = DispatchQueue.global(qos: .utility)
        let group = DispatchGroup()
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
        if Task.isCancelled || state.isCancelled {
            state.markTimedOutAndTerminate(process, queue: queue)
        }
        scheduleStdinWrite(stdinPipe: stdinPipe, stdinData: stdinData, queue: queue)
        schedulePipeReads(
            stdoutPipe: stdoutPipe, stderrPipe: stderrPipe, group: group,
            queue: queue, state: state, onStdoutLine: onStdoutLine
        )
        let timeoutWork = scheduleTimeoutIfNeeded(
            for: process, timeoutSeconds: timeoutSeconds, state: state, queue: queue
        )
        group.notify(queue: queue) {
            timeoutWork?.cancel()
            state.cancelForceKill()
            continuation.resume(returning: state.buildOutput(exitCode: process.terminationStatus))
        }
    }

    /// 当超时秒数为有限正数时安排强杀定时器，非正或非有限值时跳过定时等待自然退出。
    private func scheduleTimeoutIfNeeded(
        for process: Process,
        timeoutSeconds: TimeInterval,
        state: ProcessExecutionState,
        queue: DispatchQueue
    ) -> DispatchWorkItem? {
        guard timeoutSeconds.isFinite, timeoutSeconds > 0 else {
            return nil
        }
        let work = DispatchWorkItem { state.markTimedOutAndTerminate(process, queue: queue) }
        queue.asyncAfter(deadline: .now() + timeoutSeconds, execute: work)
        return work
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

    /// 在后台并发排空标准输出与标准错误管道，并在需要时实时按行回调标准输出。
    private func schedulePipeReads(
        stdoutPipe: Pipe,
        stderrPipe: Pipe,
        group: DispatchGroup,
        queue: DispatchQueue,
        state: ProcessExecutionState,
        onStdoutLine: (@Sendable (String) -> Void)?
    ) {
        group.enter()
        queue.async {
            if let onStdoutLine {
                let data = Self.readStreamingStdout(from: stdoutPipe.fileHandleForReading, onLine: onStdoutLine)
                state.storeStdout(data)
            } else {
                state.storeStdout(stdoutPipe.fileHandleForReading.readDataToEndOfFile())
            }
            group.leave()
        }
        group.enter()
        queue.async {
            let data = stderrPipe.fileHandleForReading.readDataToEndOfFile()
            state.storeStderr(data)
            group.leave()
        }
    }

    /// 增量块读取标准输出管道、实时按 LF 切分并冲刷 EOF 尾行，同时累积完整字节返回。
    private static func readStreamingStdout(
        from handle: FileHandle,
        onLine: @Sendable (String) -> Void
    ) -> Data {
        var fullData = Data()
        var lineBuffer = Data()
        while let chunk = try? handle.read(upToCount: CoreConstants.processStreamReadChunkBytes), !chunk.isEmpty {
            fullData.append(chunk)
            lineBuffer.append(chunk)
            flushCompleteLines(from: &lineBuffer, onLine: onLine)
        }
        if !lineBuffer.isEmpty {
            emitDecodedLine(lineBuffer, onLine: onLine)
        }
        return fullData
    }

    /// 从行缓冲中提取全部以换行符结束的完整字节行并即时派发至行回调。
    private static func flushCompleteLines(
        from buffer: inout Data,
        onLine: @Sendable (String) -> Void
    ) {
        while let newlineIndex = buffer.firstIndex(of: CoreConstants.processNewlineByte) {
            let lineData = buffer.subdata(in: buffer.startIndex ..< newlineIndex)
            let nextStart = buffer.index(after: newlineIndex)
            buffer.removeSubrange(buffer.startIndex ..< nextStart)
            emitDecodedLine(lineData, onLine: onLine)
        }
    }

    /// 剥离行尾可选回车字节、按 UTF-8 容错解码并回调单行输出文本。
    private static func emitDecodedLine(
        _ rawLine: Data,
        onLine: @Sendable (String) -> Void
    ) {
        let trimmed: Data
        if rawLine.last == CoreConstants.processCarriageReturnByte {
            trimmed = rawLine.dropLast()
        } else {
            trimmed = rawLine
        }
        onLine(String(decoding: trimmed, as: UTF8.self))
    }
}

/// 以互斥锁隔离单个子进程执行过程中的双管道缓冲、取消超时标志与强杀任务句柄。
private final class ProcessExecutionState: @unchecked Sendable {
    private let lock = NSLock()
    private var stdoutData = Data()
    private var stderrData = Data()
    private var timedOut = false
    private var cancelled = false
    private var terminationIssued = false
    private var finished = false
    private var forceKillWork: DispatchWorkItem?

    /// 线程安全返回当前执行状态是否已收到取消或超时标记。
    var isCancelled: Bool {
        lock.withLock { cancelled }
    }

    /// 线程安全保存已读取完毕的标准输出字节缓冲。
    func storeStdout(_ data: Data) {
        lock.withLock { stdoutData = data }
    }

    /// 线程安全保存已读取完毕的标准错误字节缓冲。
    func storeStderr(_ data: Data) {
        lock.withLock { stderrData = data }
    }

    /// 在子进程尚未启动即被取消时记录取消、超时与终态标志以阻止后续终止逻辑误触。
    func markCancelledBeforeLaunch() {
        lock.withLock {
            cancelled = true
            timedOut = true
            finished = true
        }
    }

    /// 标记进程已取消或超时，并在进程运行且尚未发出终止信号时发送终止信号并安排强杀兜底。
    func markTimedOutAndTerminate(_ process: Process, queue: DispatchQueue = DispatchQueue.global(qos: .utility)) {
        let killWork = lock.withLock { () -> DispatchWorkItem? in
            guard !finished else {
                return nil
            }
            cancelled = true
            timedOut = true
            guard !terminationIssued, process.isRunning else {
                return nil
            }
            terminationIssued = true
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

    /// 根据收集到的管道缓冲与终止状态容错按 UTF-8 解码构造最终进程输出模型。
    func buildOutput(exitCode: Int32) -> ProcessOutput {
        lock.withLock {
            let stdoutText = String(decoding: stdoutData, as: UTF8.self)
            let stderrText = String(decoding: stderrData, as: UTF8.self)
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
