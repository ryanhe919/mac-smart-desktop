// 定时轻量探测本机监听 TCP 开发端口并关联进程工作目录、框架与归属项目。
import AppKit
import Foundation
import OSLog
import SmartDesktopCore

/// 周期轮询本机监听端口并在息屏或暂停时自动休眠的本地服务雷达采集器。
public final class DevPortCollector: SignalCollector, @unchecked Sendable {
    public let collectorId: String = CollectorsConstants.collectorIdDevPort

    private let processRunner: any ProcessRunnerProtocol
    private let pollIntervalSeconds: TimeInterval
    private let logger = AppLogger.logger(for: .collectors)
    private let lock = NSLock()

    private var knownProjects: [ProjectSignalItem]
    private var emitHandler: (@Sendable (CollectorSignal) -> Void)?
    private var pollTask: Task<Void, Never>?
    private var sleepObservers: [any NSObjectProtocol] = []
    private var isPaused: Bool = false
    private var isScreenAsleep: Bool = false
    private var isRunning: Bool = false

    /// 使用子进程执行器、初始项目列表与轮询间隔秒数初始化端口雷达采集器。
    public init(
        processRunner: any ProcessRunnerProtocol = LocalProcessRunner(),
        initialProjects: [ProjectSignalItem] = [],
        pollIntervalSeconds: TimeInterval = CollectorsConstants.devPortPollIntervalSeconds
    ) {
        self.processRunner = processRunner
        self.knownProjects = initialProjects
        self.pollIntervalSeconds = max(1.0, pollIntervalSeconds)
    }

    /// 代理调用纯函数解析 lsof 监听端口输出便于单元测试直接验证。
    public static func parseListeningSocketsOutput(_ output: String) -> [ListeningSocketRecord] {
        DevPortParser.parseListeningSocketsOutput(output)
    }

    /// 代理调用纯函数根据进程名、端口与工作目录推断常见本地开发框架名称。
    public static func inferFramework(processName: String, port: Int, cwd: String?) -> String? {
        DevPortParser.inferFramework(processName: processName, port: port, cwd: cwd)
    }

    /// 启动息屏感知监听与 8 秒周期端口轮询任务。
    public func start(emit: @escaping @Sendable (CollectorSignal) -> Void) async {
        lock.withLock {
            emitHandler = emit
            isRunning = true
        }
        installSleepObservers()
        await refreshNow()
        startPollingLoop()
    }

    /// 停止周期轮询任务并移除全部系统息屏与唤醒观察者。
    public func stop() async {
        let resources = lock.withLock { () -> (Task<Void, Never>?, [any NSObjectProtocol]) in
            isRunning = false
            emitHandler = nil
            let task = pollTask
            let observers = sleepObservers
            pollTask = nil
            sleepObservers = []
            return (task, observers)
        }
        resources.0?.cancel()
        let center = NSWorkspace.shared.notificationCenter
        for observer in resources.1 {
            center.removeObserver(observer)
        }
    }

    /// 同步最新已知项目列表以便实时将监听进程目录归属到对应项目。
    public func updateKnownProjects(_ projects: [ProjectSignalItem]) {
        lock.withLock { knownProjects = projects }
    }

    /// 切换采集器暂停状态，暂停期间自动跳过端口探测轮询。
    public func setPaused(_ paused: Bool) {
        lock.withLock { isPaused = paused }
    }

    /// 立即采集一次本机监听 TCP 端口与进程工作目录并向事件总线发布结果。
    public func refreshNow() async {
        let context = lock.withLock { () -> ([ProjectSignalItem], (@Sendable (CollectorSignal) -> Void)?, Bool) in
            (knownProjects, emitHandler, isRunning && !isPaused && !isScreenAsleep)
        }
        guard context.2, let emit = context.1 else {
            return
        }
        let items = await scanListeningPorts(knownProjects: context.0)
        emit(.portsUpdated(items))
    }

    /// 执行只读 lsof 查询并组装包含框架推断与归属项目信息的端口信号列表。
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
        return sockets.prefix(CollectorsConstants.maxDevPortsCount).map { socket in
            let cwd = cwdByPid[socket.pid]
            let matchedProject = DevPortParser.matchProject(cwd: cwd, projects: knownProjects)
            let framework = DevPortParser.inferFramework(
                processName: socket.processName,
                port: socket.port,
                cwd: cwd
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

    /// 启动按固定间隔循环刷新的可取消后台轮询协程。
    private func startPollingLoop() {
        let sleepNanos = UInt64(pollIntervalSeconds * Double(CollectorsConstants.nanosecondsPerSecond))
        let task = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: sleepNanos)
                guard !Task.isCancelled, let self else {
                    break
                }
                await self.refreshNow()
            }
        }
        let previous = lock.withLock { () -> Task<Void, Never>? in
            let old = pollTask
            pollTask = task
            return old
        }
        previous?.cancel()
    }

    /// 监听息屏、休眠与唤醒通知，在屏幕休眠时自动停跑端口轮询。
    private func installSleepObservers() {
        let center = NSWorkspace.shared.notificationCenter
        let sleepNames: [NSNotification.Name] = [
            NSWorkspace.screensDidSleepNotification,
            NSWorkspace.willSleepNotification,
        ]
        let wakeNames: [NSNotification.Name] = [
            NSWorkspace.screensDidWakeNotification,
            NSWorkspace.didWakeNotification,
        ]
        var created: [any NSObjectProtocol] = []
        for name in sleepNames {
            created.append(center.addObserver(forName: name, object: nil, queue: nil) { [weak self] _ in
                self?.lock.withLock { self?.isScreenAsleep = true }
            })
        }
        for name in wakeNames {
            created.append(center.addObserver(forName: name, object: nil, queue: nil) { [weak self] _ in
                self?.lock.withLock { self?.isScreenAsleep = false }
                Task { [weak self] in
                    await self?.refreshNow()
                }
            })
        }
        let previous = lock.withLock { () -> [any NSObjectProtocol] in
            let old = sleepObservers
            sleepObservers = created
            return old
        }
        for observer in previous {
            center.removeObserver(observer)
        }
    }
}
