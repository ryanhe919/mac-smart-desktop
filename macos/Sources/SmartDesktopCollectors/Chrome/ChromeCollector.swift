// 在用户显式开启时只读采集运行中 Google Chrome 近期标签页并按隐私规则关联本地项目。
import AppKit
import Foundation
import OSLog
import SmartDesktopCore

/// 默认关闭且仅在 Chrome 运行时经只读 AppleScript 感知近期标签并过滤隐私域名的采集器。
public final class ChromeCollector: SignalCollector, @unchecked Sendable {
    public let collectorId: String = CollectorsConstants.collectorIdChrome

    private let processRunner: any ProcessRunnerProtocol
    private let isChromeRunningProvider: @Sendable () -> Bool
    private let clock: any ClockProtocol
    private let pollIntervalSeconds: TimeInterval
    private let logger = AppLogger.logger(for: .collectors)
    private let lock = NSLock()

    private var knownProjects: [ProjectSignalItem]
    private var emitHandler: (@Sendable (CollectorSignal) -> Void)?
    private var pollTask: Task<Void, Never>?
    private var isPaused: Bool = false
    private var isRunning: Bool = false

    /// 使用子进程执行器、Chrome 运行探测闭包、时钟、初始项目列表与轮询间隔初始化采集器。
    public init(
        processRunner: any ProcessRunnerProtocol = LocalProcessRunner(),
        isChromeRunningProvider: @escaping @Sendable () -> Bool = ChromeCollector.isChromeCurrentlyRunning,
        clock: any ClockProtocol = SystemClock(),
        initialProjects: [ProjectSignalItem] = [],
        pollIntervalSeconds: TimeInterval = CollectorsConstants.chromeMinIntervalSeconds
    ) {
        self.processRunner = processRunner
        self.isChromeRunningProvider = isChromeRunningProvider
        self.clock = clock
        self.knownProjects = initialProjects
        self.pollIntervalSeconds = max(CollectorsConstants.chromeMinIntervalSeconds, pollIntervalSeconds)
    }

    /// 检测本机当前运行进程中是否存在活跃的 Google Chrome 应用实例。
    public static func isChromeCurrentlyRunning() -> Bool {
        NSWorkspace.shared.runningApplications.contains {
            $0.bundleIdentifier == CollectorsConstants.chromeBundleId
        }
    }

    /// 判断给定主机名是否命中银行、支付、密码管理器或登录鉴权隐私黑名单规则。
    public static func isPrivacyDomain(_ host: String) -> Bool {
        let lowerHost = host.lowercased()
        guard !lowerHost.isEmpty else {
            return true
        }
        let matchesBlacklist = CollectorsConstants.chromePrivacyDomainBlacklist.contains { blocked in
            lowerHost == blocked || lowerHost.hasSuffix(".\(blocked)")
        }
        if matchesBlacklist {
            return true
        }
        let labels = lowerHost.split(separator: ".").map(String.init)
        return labels.contains { CollectorsConstants.chromePrivacyHostLabels.contains($0) }
    }

    /// 解析 AppleScript 返回的标签页文本，过滤非法协议与隐私域名并自动关联项目后去重截断。
    public static func parseTabsOutput(
        _ output: String,
        knownProjects: [ProjectSignalItem],
        nowMs: Int64
    ) -> [ChromeTabSignalItem] {
        var results: [ChromeTabSignalItem] = []
        var seenUrls: Set<String> = []
        for rawLine in output.split(whereSeparator: \.isNewline) {
            guard let (rawTitle, rawURL) = splitTabLine(String(rawLine)),
                  let parsed = sanitizeValidHTTPURL(rawURL),
                  seenUrls.insert(parsed.normalizedURL).inserted else {
                continue
            }
            let title = rawTitle.isEmpty ? parsed.host : rawTitle
            let projectId = matchProjectId(
                title: title,
                host: parsed.host,
                port: parsed.port,
                pathSegments: parsed.pathSegments,
                knownProjects: knownProjects
            )
            results.append(
                ChromeTabSignalItem(
                    id: stableTabId(for: parsed.normalizedURL),
                    title: title,
                    url: parsed.normalizedURL,
                    domain: parsed.host,
                    projectId: projectId,
                    lastVisitedAt: nowMs
                )
            )
            if results.count >= CollectorsConstants.chromeMaxTabsCount {
                break
            }
        }
        return results
    }

    /// 启动低频轮询并立即执行一次受控的 Chrome 近期标签页只读采集。
    public func start(emit: @escaping @Sendable (CollectorSignal) -> Void) async {
        lock.withLock {
            emitHandler = emit
            isRunning = true
        }
        await refreshNow()
        startPollingLoop()
    }

    /// 停止低频轮询协程并清理回调句柄。
    public func stop() async {
        let currentTask = lock.withLock { () -> Task<Void, Never>? in
            isRunning = false
            emitHandler = nil
            let task = pollTask
            pollTask = nil
            return task
        }
        currentTask?.cancel()
    }

    /// 同步最新活跃项目列表以实时维护端口与仓库链接到项目的关联规则。
    public func updateKnownProjects(_ projects: [ProjectSignalItem]) {
        lock.withLock { knownProjects = projects }
    }

    /// 切换采集器暂停状态，暂停期间不发起任何 Chrome AppleScript 查询。
    public func setPaused(_ paused: Bool) {
        lock.withLock { isPaused = paused }
    }

    /// 仅当 Chrome 正在运行时读取各窗口近期标签并经脱敏关联后发布至事件总线。
    public func refreshNow() async {
        let context = lock.withLock { () -> ([ProjectSignalItem], (@Sendable (CollectorSignal) -> Void)?, Bool) in
            (knownProjects, emitHandler, isRunning && !isPaused)
        }
        guard context.2, let emit = context.1 else {
            return
        }
        guard isChromeRunningProvider() else {
            emit(.chromeTabsUpdated([]))
            return
        }
        let items = await queryChromeTabs(knownProjects: context.0)
        emit(.chromeTabsUpdated(items))
    }

    /// 通过受控子进程执行只读 AppleScript 并调用纯解析函数生成标签信号列表。
    private func queryChromeTabs(knownProjects: [ProjectSignalItem]) async -> [ChromeTabSignalItem] {
        do {
            let output = try await processRunner.run(
                executablePath: CollectorsConstants.osascriptExecutablePath,
                arguments: ["-e", CollectorsConstants.chromeAppleScript],
                currentDirectoryURL: nil,
                timeoutSeconds: CollectorsConstants.chromeAppleScriptTimeoutSeconds
            )
            guard !output.timedOut && output.exitCode == 0 else {
                return []
            }
            return Self.parseTabsOutput(
                output.stdout,
                knownProjects: knownProjects,
                nowMs: clock.nowTimestampMs()
            )
        } catch {
            logger.debug("Chrome tab query failed: \(error.localizedDescription, privacy: .public)")
            return []
        }
    }

    /// 启动按低频间隔执行 Chrome 标签采集的可取消后台轮询任务。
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

    /// 按分隔符切分单行 AppleScript 输出为修剪后的标题与原始链接文本。
    private static func splitTabLine(_ line: String) -> (title: String, rawURL: String)? {
        let separator: Character = line.contains(CollectorsConstants.chromeTabFieldSeparator)
            ? CollectorsConstants.chromeTabFieldSeparator
            : CollectorsConstants.chromeTabFallbackSeparator
        let parts = line.split(separator: separator, maxSplits: 1, omittingEmptySubsequences: false)
        guard parts.count == 2 else {
            return nil
        }
        let title = String(parts[0]).trimmingCharacters(in: .whitespacesAndNewlines)
        let rawURL = String(parts[1]).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !rawURL.isEmpty else {
            return nil
        }
        return (title, rawURL)
    }

    /// 校验 http 或 https 协议、过滤隐私黑名单域名并剥离敏感查询参数与片段。
    private static func sanitizeValidHTTPURL(_ rawURL: String) -> SanitizedTabURL? {
        guard var components = URLComponents(string: rawURL),
              let scheme = components.scheme?.lowercased(),
              CollectorsConstants.chromeAllowedSchemes.contains(scheme),
              let rawHost = components.host?.lowercased(),
              !rawHost.isEmpty,
              !isPrivacyDomain(rawHost) else {
            return nil
        }
        components.scheme = scheme
        components.host = rawHost
        components.user = nil
        components.password = nil
        components.query = nil
        components.fragment = nil
        guard let normalized = components.string else {
            return nil
        }
        let pathSegments = components.path
            .split(separator: "/")
            .map { String($0).lowercased() }
        return SanitizedTabURL(
            normalizedURL: normalized,
            host: rawHost,
            port: components.port,
            pathSegments: pathSegments
        )
    }

    /// 按本地活跃端口、代码托管路径段与技术文档标题三级优先级关联项目唯一标识。
    private static func matchProjectId(
        title: String,
        host: String,
        port: Int?,
        pathSegments: [String],
        knownProjects: [ProjectSignalItem]
    ) -> String? {
        if let port, CollectorsConstants.chromeLocalhostHosts.contains(host),
           let byPort = knownProjects.first(where: { $0.activePorts.contains(port) }) {
            return byPort.id
        }
        let isGitHost = CollectorsConstants.chromeGitHosts.contains { gitHost in
            host == gitHost || host.hasSuffix(".\(gitHost)")
        }
        if isGitHost, !pathSegments.isEmpty {
            let matchedByRepo = knownProjects
                .filter { pathSegments.contains($0.name.lowercased()) }
                .max { $0.name.count < $1.name.count }
            if let matchedByRepo {
                return matchedByRepo.id
            }
        }
        let lowerTitle = title.lowercased()
        let matchedByTitle = knownProjects
            .filter { project in
                project.name.count >= CollectorsConstants.chromeMinProjectNameLength
                    && lowerTitle.contains(project.name.lowercased())
            }
            .max { $0.name.count < $1.name.count }
        return matchedByTitle?.id
    }

    /// 基于规范化链接计算跨刷新稳定的 64 位 FNV-1a 标签唯一标识。
    private static func stableTabId(for normalizedURL: String) -> String {
        var hash = CoreConstants.fnvOffsetBasis64
        for byte in normalizedURL.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* CoreConstants.fnvPrime64
        }
        return "\(CollectorsConstants.chromeTabIdPrefix)\(String(format: CoreConstants.projectIdHexFormat, hash))"
    }
}

/// 封装通过协议与隐私域名过滤后的规范化标签链接组成部分。
private struct SanitizedTabURL {
    let normalizedURL: String
    let host: String
    let port: Int?
    let pathSegments: [String]
}
