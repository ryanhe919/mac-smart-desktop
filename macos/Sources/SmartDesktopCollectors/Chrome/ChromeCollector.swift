// 在用户显式开启时只读采集运行中 Google Chrome 近期标签页、保真访问时间并息屏暂停。
import AppKit
import Foundation
import OSLog
import SmartDesktopCore

/// 默认关闭且支持前台激活优先、访问时间戳保真、信号去重与息屏暂停的 Chrome 采集器。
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
    private var sleepObservers: [any NSObjectProtocol] = []
    private var visitedAtByURL: [String: Int64] = [:]
    private var lastFrontActiveURL: String?
    private var lastEmittedTabs: [ChromeTabSignalItem]?
    private var isPaused: Bool = false
    private var isScreenAsleep: Bool = false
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
        knownProjects = initialProjects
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
        parseAnnotatedTabsOutput(output, knownProjects: knownProjects, nowMs: nowMs).map(\.item)
    }

    /// 启动息屏暂停监听与低频轮询并立即执行一次受控的 Chrome 标签页只读采集。
    public func start(emit: @escaping @Sendable (CollectorSignal) -> Void) async {
        lock.withLock {
            emitHandler = emit
            isRunning = true
            lastEmittedTabs = nil
        }
        installSleepObservers()
        await refreshNow()
        startPollingLoop()
    }

    /// 停止低频轮询协程、移除息屏休眠监听并清理回调句柄。
    public func stop() async {
        let resources = lock.withLock { () -> (Task<Void, Never>?, [any NSObjectProtocol]) in
            isRunning = false
            emitHandler = nil
            lastEmittedTabs = nil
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

    /// 同步最新活跃项目列表以实时维护端口与仓库链接到项目的关联规则。
    public func updateKnownProjects(_ projects: [ProjectSignalItem]) {
        lock.withLock { knownProjects = projects }
    }

    /// 切换采集器暂停状态，暂停期间不发起任何 Chrome AppleScript 查询。
    public func setPaused(_ paused: Bool) {
        lock.withLock { isPaused = paused }
    }

    /// 仅当 Chrome 运行且未息屏时读取标签、维护真实访问时间并在变化时发布至事件总线。
    public func refreshNow() async {
        let context = lock.withLock { () -> ([ProjectSignalItem], (@Sendable (CollectorSignal) -> Void)?, Bool) in
            (knownProjects, emitHandler, isRunning && !isPaused && !isScreenAsleep)
        }
        guard context.2, let emit = context.1 else {
            return
        }
        let items: [ChromeTabSignalItem]
        if isChromeRunningProvider() {
            items = await queryChromeTabs(knownProjects: context.0)
        } else {
            lock.withLock {
                visitedAtByURL.removeAll()
                lastFrontActiveURL = nil
            }
            items = []
        }
        let shouldEmit = lock.withLock { () -> Bool in
            guard lastEmittedTabs != items else {
                return false
            }
            lastEmittedTabs = items
            return true
        }
        if shouldEmit {
            emit(.chromeTabsUpdated(items))
        }
    }

    /// 通过受控子进程执行只读 AppleScript 并结合访问时间内存表组装保真标签列表。
    private func queryChromeTabs(knownProjects: [ProjectSignalItem]) async -> [ChromeTabSignalItem] {
        do {
            let output = try await processRunner.run(
                executablePath: CollectorsConstants.osascriptExecutablePath,
                arguments: ["-e", CollectorsConstants.chromeAppleScript],
                currentDirectoryURL: nil,
                timeoutSeconds: CollectorsConstants.chromeAppleScriptTimeoutSeconds
            )
            guard !output.timedOut, output.exitCode == 0 else {
                return []
            }
            let nowMs = clock.nowTimestampMs()
            let annotated = Self.parseAnnotatedTabsOutput(
                output.stdout,
                knownProjects: knownProjects,
                nowMs: nowMs
            )
            return applyTrackedVisitedTimestamps(to: annotated, nowMs: nowMs)
        } catch {
            logger.debug("Chrome tab query failed: \(error.localizedDescription, privacy: .public)")
            return []
        }
    }

    /// 仅对新出现或刚切换激活的前台标签刷新 lastVisitedAt，后台休眠标签保持原始访问时间。
    private func applyTrackedVisitedTimestamps(
        to annotated: [AnnotatedChromeTab],
        nowMs: Int64
    ) -> [ChromeTabSignalItem] {
        lock.withLock {
            let currentURLs = Set(annotated.map(\.item.url))
            visitedAtByURL = visitedAtByURL.filter { currentURLs.contains($0.key) }
            let frontURL = annotated.first(where: \.isFrontActive)?.item.url
            let frontSwitched = frontURL != nil && frontURL != lastFrontActiveURL
            lastFrontActiveURL = frontURL
            return annotated.map { entry in
                let timestamp = resolveTrackedTimestampLocked(
                    for: entry,
                    frontSwitched: frontSwitched,
                    nowMs: nowMs
                )
                return ChromeTabSignalItem(
                    id: entry.item.id,
                    title: entry.item.title,
                    url: entry.item.url,
                    domain: entry.item.domain,
                    projectId: entry.item.projectId,
                    lastVisitedAt: timestamp
                )
            }
        }
    }

    /// 在持锁状态下按新增或前台切换规则解析单条标签的保真访问时间戳。
    private func resolveTrackedTimestampLocked(
        for entry: AnnotatedChromeTab,
        frontSwitched: Bool,
        nowMs: Int64
    ) -> Int64 {
        let url = entry.item.url
        if let existing = visitedAtByURL[url], !(entry.isFrontActive && frontSwitched) {
            return existing
        }
        visitedAtByURL[url] = nowMs
        return nowMs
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
                await refreshNow()
            }
        }
        let previous = lock.withLock { () -> Task<Void, Never>? in
            let old = pollTask
            pollTask = task
            return old
        }
        previous?.cancel()
    }

    /// 注册息屏、休眠与唤醒通知，在屏幕休眠期间自动暂停 Chrome 标签轮询。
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

    /// 解析 AppleScript 返回文本为附带前台激活标记的脱敏标签列表。
    private static func parseAnnotatedTabsOutput(
        _ output: String,
        knownProjects: [ProjectSignalItem],
        nowMs: Int64
    ) -> [AnnotatedChromeTab] {
        var results: [AnnotatedChromeTab] = []
        var seenUrls: Set<String> = []
        for rawLine in output.split(whereSeparator: \.isNewline) {
            guard let (rawTitle, rawURL, isFrontActive) = splitTabLine(String(rawLine)),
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
            let item = ChromeTabSignalItem(
                id: stableTabId(for: parsed.normalizedURL),
                title: title,
                url: parsed.normalizedURL,
                domain: parsed.host,
                projectId: projectId,
                lastVisitedAt: nowMs
            )
            results.append(AnnotatedChromeTab(item: item, isFrontActive: isFrontActive))
            if results.count >= CollectorsConstants.chromeMaxTabsCount {
                break
            }
        }
        return results
    }

    /// 按分隔符切分单行 AppleScript 输出为修剪后的标题、链接及可选前台激活标记。
    private static func splitTabLine(_ line: String) -> (title: String, rawURL: String, isFrontActive: Bool)? {
        let separator: Character = line.contains(CollectorsConstants.chromeTabFieldSeparator)
            ? CollectorsConstants.chromeTabFieldSeparator
            : CollectorsConstants.chromeTabFallbackSeparator
        let parts = line.split(separator: separator, maxSplits: 2, omittingEmptySubsequences: false)
        guard parts.count >= 2 else {
            return nil
        }
        let title = String(parts[0]).trimmingCharacters(in: .whitespacesAndNewlines)
        let rawURL = String(parts[1]).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !rawURL.isEmpty else {
            return nil
        }
        let flag = parts.count == 3 ? String(parts[2]).trimmingCharacters(in: .whitespacesAndNewlines) : ""
        return (title, rawURL, flag == CollectorsConstants.chromeFrontActiveFlag)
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

/// 封装解析后的标签信号条目及其是否来自前台窗口当前激活标签的标记。
private struct AnnotatedChromeTab {
    let item: ChromeTabSignalItem
    let isFrontActive: Bool
}
