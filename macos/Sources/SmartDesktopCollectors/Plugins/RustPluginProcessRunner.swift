// 管理单个已批准 Rust 插件子进程的直调启动、NDJSON 单一信任边界解析、限流与优雅终止。
import Foundation
import OSLog
import SmartDesktopCore

/// 为单个插件流提供基于令牌桶算法的最小推送间隔限流器。
struct PluginSignalRateLimiter {
    private let minIntervalSeconds: Double
    private let capacity: Double
    private var tokens: Double
    private var lastRefillTime: TimeInterval

    /// 按名义采样间隔（下限 500ms）与初始时间戳构造令牌桶限流器。
    init(intervalMs: Int, nowSeconds: TimeInterval) {
        let clampedMs = max(CoreConstants.pluginMinIntervalMs, intervalMs)
        minIntervalSeconds = Double(clampedMs) / CoreConstants.millisecondsPerSecond
        capacity = CollectorsConstants.pluginTokenBucketBurst
        tokens = capacity
        lastRefillTime = nowSeconds
    }

    /// 在当前时刻尝试消耗一个令牌，返回是否允许透传当前信号帧。
    mutating func allow(at nowSeconds: TimeInterval) -> Bool {
        let elapsed = max(0, nowSeconds - lastRefillTime)
        lastRefillTime = nowSeconds
        tokens = min(capacity, tokens + elapsed / minIntervalSeconds)
        guard tokens >= 1.0 else {
            return false
        }
        tokens -= 1.0
        return true
    }
}

/// 在单一信任边界解析并校验单行插件 NDJSON 遥测帧。
public enum PluginNDJSONBoundaryParser {
    /// 一次性校验单行字节上限、JSON 结构、插件主题归属前缀与 manifest 白名单。
    public static func parseLine(
        _ lineData: Data,
        pluginId: String,
        allowedTopics: Set<String>
    ) -> PluginSignalData? {
        guard !lineData.isEmpty,
              lineData.count <= CollectorsConstants.pluginMaxNDJSONLineBytes,
              let frame = try? JSONDecoder().decode(PluginSignalData.self, from: lineData),
              PluginSignalTopicValidator.isTopic(frame.topic, ownedBy: pluginId),
              allowedTopics.contains(frame.topic) else {
            return nil
        }
        return frame
    }
}

/// 隔离单个运行中 Rust 插件子进程的管道读取、错误缓冲与安全进程回收。
final class RustPluginProcessRunner: @unchecked Sendable {
    let pluginId: String
    private let binaryURL: URL
    private let workingDirectory: URL
    private let allowedTopics: Set<String>
    private let intervalMs: Int
    private let homeDirectoryPath: String
    private let onSignal: @Sendable (PluginSignalData) -> Void
    private let onExit: @Sendable (Int32, String?, Bool) -> Void
    private let logger = AppLogger.logger(for: .collectors)

    private let lock = NSLock()
    private var process: Process?
    private var stdoutPipe: Pipe?
    private var stderrPipe: Pipe?
    private var stdoutBuffer = Data()
    private var discardingOversizedLine = false
    private var stderrTail = ""
    private var rateLimiter: PluginSignalRateLimiter
    private var stoppedIntentionally = false

    /// 使用插件二进制地址、工作目录、白名单主题、采样间隔与信号退出回调初始化进程运行器。
    init(
        pluginId: String,
        binaryURL: URL,
        workingDirectory: URL,
        allowedTopics: Set<String>,
        intervalMs: Int,
        homeDirectoryPath: String = FileManager.default.homeDirectoryForCurrentUser.path,
        onSignal: @escaping @Sendable (PluginSignalData) -> Void,
        onExit: @escaping @Sendable (Int32, String?, Bool) -> Void
    ) {
        self.pluginId = pluginId
        self.binaryURL = binaryURL
        self.workingDirectory = workingDirectory
        self.allowedTopics = allowedTopics
        self.intervalMs = intervalMs
        self.homeDirectoryPath = homeDirectoryPath
        self.onSignal = onSignal
        self.onExit = onExit
        rateLimiter = PluginSignalRateLimiter(intervalMs: intervalMs, nowSeconds: Date().timeIntervalSince1970)
    }

    /// 直接拉起编译产物二进制并挂载非阻塞 stdout/stderr 管道读取回调。
    func start() throws {
        let configured = makeConfiguredProcess()
        lock.withLock {
            process = configured.process
            stdoutPipe = configured.stdoutPipe
            stderrPipe = configured.stderrPipe
            stoppedIntentionally = false
            stdoutBuffer.removeAll(keepingCapacity: false)
            discardingOversizedLine = false
            stderrTail = ""
            rateLimiter = PluginSignalRateLimiter(intervalMs: intervalMs, nowSeconds: Date().timeIntervalSince1970)
        }
        attachProcessHandlers(
            process: configured.process,
            stdoutPipe: configured.stdoutPipe,
            stderrPipe: configured.stderrPipe
        )
        do {
            try configured.process.run()
        } catch {
            configured.stdoutPipe.fileHandleForReading.readabilityHandler = nil
            configured.stderrPipe.fileHandleForReading.readabilityHandler = nil
            configured.process.terminationHandler = nil
            lock.withLock {
                process = nil
                stdoutPipe = nil
                stderrPipe = nil
            }
            throw error
        }
    }

    /// 构造配置好二进制路径、工作目录与空标准输入的插件子进程及管道对。
    private func makeConfiguredProcess() -> (process: Process, stdoutPipe: Pipe, stderrPipe: Pipe) {
        let proc = Process()
        let outPipe = Pipe()
        let errPipe = Pipe()
        proc.executableURL = binaryURL
        proc.arguments = []
        proc.currentDirectoryURL = workingDirectory
        proc.standardInput = FileHandle.nullDevice
        proc.standardOutput = outPipe
        proc.standardError = errPipe
        return (proc, outPipe, errPipe)
    }

    /// 为插件子进程绑定 stdout/stderr 非阻塞管道读取与退出回调。
    private func attachProcessHandlers(process proc: Process, stdoutPipe outPipe: Pipe, stderrPipe errPipe: Pipe) {
        outPipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let chunk = handle.availableData
            if chunk.isEmpty {
                handle.readabilityHandler = nil
                return
            }
            self?.ingestStdoutChunk(chunk)
        }
        errPipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let chunk = handle.availableData
            if chunk.isEmpty {
                handle.readabilityHandler = nil
                return
            }
            self?.ingestStderrChunk(chunk)
        }
        proc.terminationHandler = { [weak self] terminated in
            self?.handleTermination(exitCode: terminated.terminationStatus)
        }
    }

    /// 按 SIGTERM → 2s 宽限等待 → SIGKILL 顺序优雅终止当前运行中的插件子进程。
    func stopGracefully() async {
        let target: Process? = lock.withLock {
            stoppedIntentionally = true
            stdoutPipe?.fileHandleForReading.readabilityHandler = nil
            stderrPipe?.fileHandleForReading.readabilityHandler = nil
            return process
        }
        guard let target, target.isRunning else {
            return
        }
        target.terminate()
        let deadline = Date().addingTimeInterval(CollectorsConstants.pluginShutdownGraceSeconds)
        while target.isRunning, Date() < deadline {
            try? await Task.sleep(nanoseconds: CollectorsConstants.pluginShutdownPollIntervalMs * 1_000_000)
        }
        if target.isRunning {
            let pid = target.processIdentifier
            if pid > 0 {
                _ = kill(pid, SIGKILL)
            }
        }
    }

    /// 逐块切分 stdout NDJSON 行并在超 64KB 时丢弃整行以防内存膨胀。
    private func ingestStdoutChunk(_ chunk: Data) {
        let completedLines = lock.withLock { () -> [Data] in
            var lines: [Data] = []
            for byte in chunk {
                if byte == CollectorsConstants.pluginNewlineByte {
                    if !discardingOversizedLine, !stdoutBuffer.isEmpty {
                        lines.append(stdoutBuffer)
                    }
                    stdoutBuffer.removeAll(keepingCapacity: true)
                    discardingOversizedLine = false
                } else if !discardingOversizedLine {
                    if stdoutBuffer.count < CollectorsConstants.pluginMaxNDJSONLineBytes {
                        if byte != CollectorsConstants.pluginCarriageReturnByte {
                            stdoutBuffer.append(byte)
                        }
                    } else {
                        discardingOversizedLine = true
                        stdoutBuffer.removeAll(keepingCapacity: false)
                        logger.warning("Dropped oversized NDJSON frame from plugin '\(self.pluginId, privacy: .public)'")
                    }
                }
            }
            return lines
        }
        for line in completedLines {
            processValidatedLine(line)
        }
    }

    /// 在单一信任边界校验解析 NDJSON 帧并执行令牌桶限流后向上层转发。
    private func processValidatedLine(_ lineData: Data) {
        guard let frame = PluginNDJSONBoundaryParser.parseLine(
            lineData,
            pluginId: pluginId,
            allowedTopics: allowedTopics
        ) else {
            return
        }
        let nowSeconds = Date().timeIntervalSince1970
        let allowed = lock.withLock { rateLimiter.allow(at: nowSeconds) }
        guard allowed else {
            return
        }
        onSignal(frame)
    }

    /// 追加并截断保留最近 500 字符脱敏标准错误摘要供诊断与熔断展示。
    private func ingestStderrChunk(_ chunk: Data) {
        guard let text = String(data: chunk, encoding: .utf8), !text.isEmpty else {
            return
        }
        lock.withLock {
            let combined = stderrTail + text
            if combined.count > CoreConstants.pluginMaxLastErrorLength {
                stderrTail = String(combined.suffix(CoreConstants.pluginMaxLastErrorLength))
            } else {
                stderrTail = combined
            }
        }
    }

    /// 清理管道回调并向宿主汇报进程退出码、脱敏错误摘要及是否为主动停止。
    private func handleTermination(exitCode: Int32) {
        let info = lock.withLock { () -> (String?, Bool) in
            stdoutPipe?.fileHandleForReading.readabilityHandler = nil
            stderrPipe?.fileHandleForReading.readabilityHandler = nil
            process = nil
            stdoutPipe = nil
            stderrPipe = nil
            let sanitized = stderrTail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? nil
                : RustPluginCompiler.sanitizeCompilerError(stderrTail, homeDirectoryPath: homeDirectoryPath)
            return (sanitized, stoppedIntentionally)
        }
        onExit(exitCode, info.0, info.1)
    }
}
