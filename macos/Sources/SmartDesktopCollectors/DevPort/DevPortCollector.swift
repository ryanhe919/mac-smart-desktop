// 定时轻量探测本机监听 TCP 开发端口、过滤系统噪声并经 diff 去重后推送给事件总线。
import Foundation
import OSLog
import SmartDesktopCore

/// 周期轮询本机监听端口并在息屏、暂停或结果未变时跳过冗余广播的本地服务雷达采集器。
public final class DevPortCollector: SignalCollector, @unchecked Sendable {
    public let collectorId: String = CollectorsConstants.collectorIdDevPort

    private let processRunner: any ProcessRunnerProtocol
    private let loop: PeriodicCollectorLoop
    private let logger = AppLogger.logger(for: .collectors)
    private let lock = NSLock()

    private var knownProjects: [ProjectSignalItem]
    private var emitHandler: (@Sendable (CollectorSignal) -> Void)?
    private var lastEmittedPorts: [DevPortSignalItem]?

    /// 使用子进程执行器、初始项目列表与轮询间隔秒数初始化端口雷达采集器。
    public init(
        processRunner: any ProcessRunnerProtocol = LocalProcessRunner(),
        initialProjects: [ProjectSignalItem] = [],
        pollIntervalSeconds: TimeInterval = CollectorsConstants.devPortPollIntervalSeconds
    ) {
        self.processRunner = processRunner
        knownProjects = initialProjects
        loop = PeriodicCollectorLoop(pollIntervalSeconds: max(1.0, pollIntervalSeconds))
    }

    /// 启动息屏感知监听与 8 秒周期端口轮询任务。
    public func start(emit: @escaping @Sendable (CollectorSignal) -> Void) async {
        lock.withLock {
            emitHandler = emit
            lastEmittedPorts = nil
        }
        await loop.start { [weak self] in
            await self?.refreshNow()
        }
    }

    /// 停止周期轮询任务并移除全部系统息屏与唤醒观察者。
    public func stop() async {
        loop.stop()
        lock.withLock {
            emitHandler = nil
            lastEmittedPorts = nil
        }
    }

    /// 同步最新已知项目列表以便实时将监听进程目录归属到对应项目。
    public func updateKnownProjects(_ projects: [ProjectSignalItem]) {
        lock.withLock { knownProjects = projects }
    }

    /// 切换采集器暂停状态，暂停期间自动跳过端口探测轮询。
    public func setPaused(_ paused: Bool) {
        loop.setPaused(paused)
    }

    /// 立即采集一次本机监听 TCP 端口并在结果与上次发射不一致时向事件总线发布。
    public func refreshNow() async {
        guard loop.isActive else {
            return
        }
        let context = lock.withLock { () -> ([ProjectSignalItem], (@Sendable (CollectorSignal) -> Void)?) in
            (knownProjects, emitHandler)
        }
        guard let emit = context.1 else {
            return
        }
        let items = await scanListeningPorts(knownProjects: context.0)
        let shouldEmit = lock.withLock { () -> Bool in
            guard lastEmittedPorts != items else {
                return false
            }
            lastEmittedPorts = items
            return true
        }
        if shouldEmit {
            emit(.portsUpdated(items))
        }
    }

    /// 执行只读 lsof 与批量 ps 命令行查询，过滤系统噪声并按项目与框架优先级排序截断。
    public func scanListeningPorts(knownProjects: [ProjectSignalItem]) async -> [DevPortSignalItem] {
        guard let listenStdout = await runLsof(arguments: CollectorsConstants.lsofListenArgs) else {
            return []
        }
        let sockets = DevPortParser.parseListeningSocketsOutput(listenStdout)
        guard !sockets.isEmpty else {
            return []
        }
        let uniquePids = Array(Set(sockets.map(\.pid))).sorted()
        let cwdByPid = await fetchWorkingDirectories(for: uniquePids)
        let inspectPids = Array(
            Set(
                sockets
                    .filter { DevPortParser.shouldInspectCommandArgs(processName: $0.processName) }
                    .map(\.pid)
            )
        ).sorted()
        let argsByPid = await fetchCommandArguments(for: inspectPids)
        let items = sockets.compactMap { socket -> DevPortSignalItem? in
            let cwd = cwdByPid[socket.pid]
            let matchedProject = DevPortParser.matchProject(cwd: cwd, projects: knownProjects)
            if matchedProject == nil, DevPortParser.isSystemNoiseProcess(socket.processName) {
                return nil
            }
            let framework = DevPortParser.inferFramework(
                processName: socket.processName,
                port: socket.port,
                cwd: cwd,
                commandArgs: argsByPid[socket.pid]
            )
            return DevPortSignalItem(
                port: socket.port,
                pid: socket.pid,
                processName: socket.processName,
                framework: framework,
                url: "\(CollectorsConstants.localhostURLPrefix)\(socket.port)",
                cwd: cwd,
                projectId: matchedProject?.id,
                projectName: matchedProject?.name
            )
        }
        return DevPortParser.prioritizeAndLimit(items, maxCount: CollectorsConstants.maxDevPortsCount)
    }

    /// 批量查询监听进程号对应的当前工作目录映射以降低子进程开销。
    private func fetchWorkingDirectories(for pids: [Int]) async -> [Int: String] {
        guard !pids.isEmpty else {
            return [:]
        }
        let pidList = pids.map(String.init).joined(separator: ",")
        let args = ["-a", "-p", pidList, "-d", "cwd", "-Fn"]
        guard let stdout = await runLsof(arguments: args) else {
            return [:]
        }
        return DevPortParser.parseProcessCwdOutput(stdout)
    }

    /// 通过单次批量 /bin/ps 查询通用运行时进程的完整命令行参数用于精准识别开发框架。
    private func fetchCommandArguments(for pids: [Int]) async -> [Int: String] {
        guard !pids.isEmpty else {
            return [:]
        }
        let pidList = pids.map(String.init).joined(separator: ",")
        do {
            let output = try await processRunner.run(
                executablePath: CollectorsConstants.psExecutablePath,
                arguments: ["-o", "pid=,args=", "-p", pidList],
                currentDirectoryURL: nil,
                timeoutSeconds: CollectorsConstants.psCommandTimeoutSeconds
            )
            guard !output.timedOut, output.exitCode == 0 else {
                return [:]
            }
            return DevPortParser.parseProcessArgsOutput(output.stdout)
        } catch {
            logger.debug("ps execution failed: \(error.localizedDescription, privacy: .public)")
            return [:]
        }
    }

    /// 直接调用系统 lsof 二进制并在超时或异常时返回空值。
    private func runLsof(arguments: [String]) async -> String? {
        do {
            let output = try await processRunner.run(
                executablePath: CollectorsConstants.lsofExecutablePath,
                arguments: arguments,
                currentDirectoryURL: nil,
                timeoutSeconds: CollectorsConstants.lsofCommandTimeoutSeconds
            )
            guard !output.timedOut else {
                return nil
            }
            return output.stdout
        } catch {
            logger.debug("lsof execution failed: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }
}
