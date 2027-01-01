// 提供线程安全环形缓冲诊断记录器，维护采集器健康、脱敏通信、模型路由与排版决策日志。
import Foundation

/// 线程安全维护有限容量环形缓冲的开发者可观测性诊断记录器。
public final class DiagnosticsRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private let maxBridgeMessages: Int
    private let maxLLMRoutes: Int
    private let maxLayoutDecisions: Int
    private let maxVisualReviews: Int

    private var collectorsById: [String: CollectorHealthSnapshot] = [:]
    private var bridgeMessages: [BridgeMessageLogEntry] = []
    private var llmRoutes: [LLMRoutingLogEntry] = []
    private var layoutDecisions: [LayoutDecisionLogEntry] = []
    private var visualReviews: [VisualReviewLogEntry] = []

    /// 使用四类环形缓冲容量上限初始化开发者诊断记录器。
    public init(
        maxBridgeMessages: Int = CoreConstants.diagnosticsMaxBridgeMessages,
        maxLLMRoutes: Int = CoreConstants.diagnosticsMaxLLMRoutes,
        maxLayoutDecisions: Int = CoreConstants.diagnosticsMaxLayoutDecisions,
        maxVisualReviews: Int = CoreConstants.diagnosticsMaxVisualReviews
    ) {
        self.maxBridgeMessages = max(1, maxBridgeMessages)
        self.maxLLMRoutes = max(1, maxLLMRoutes)
        self.maxLayoutDecisions = max(1, maxLayoutDecisions)
        self.maxVisualReviews = max(1, maxVisualReviews)
    }

    /// 更新指定本地感知采集器的最新运行健康快照。
    public func updateCollectorHealth(_ snapshot: CollectorHealthSnapshot) {
        lock.withLock {
            collectorsById[snapshot.collectorId] = snapshot
        }
    }

    /// 追加一条脱敏跨端 Bridge 通信记录并按上限裁剪最旧条目。
    public func recordBridgeMessage(
        direction: BridgeDirection,
        kind: String,
        name: String,
        ok: Bool,
        durationMs: Int? = nil,
        timestampMs: Int64
    ) {
        let entry = BridgeMessageLogEntry(
            direction: direction,
            kind: kind,
            name: name,
            ok: ok,
            durationMs: durationMs,
            timestampMs: timestampMs
        )
        lock.withLock {
            Self.appendCapped(entry, to: &bridgeMessages, limit: maxBridgeMessages)
        }
    }

    /// 追加一条大模型网关路由命中与耗时记录并按上限裁剪最旧条目。
    public func recordLLMRoute(
        taskKind: String,
        providerId: String,
        model: String,
        succeeded: Bool,
        durationMs: Int,
        usedFallback: Bool,
        errorCode: String? = nil,
        timestampMs: Int64
    ) {
        let entry = LLMRoutingLogEntry(
            taskKind: taskKind,
            providerId: providerId,
            model: model,
            succeeded: succeeded,
            durationMs: max(0, durationMs),
            usedFallback: usedFallback,
            errorCode: errorCode,
            timestampMs: timestampMs
        )
        lock.withLock {
            Self.appendCapped(entry, to: &llmRoutes, limit: maxLLMRoutes)
        }
    }

    /// 追加一条自动规划与排版决策日志并按上限裁剪最旧条目。
    public func recordLayoutDecision(
        trigger: String,
        activeCount: Int,
        archivedCount: Int,
        lockedCount: Int,
        summary: String,
        timestampMs: Int64
    ) {
        let entry = LayoutDecisionLogEntry(
            trigger: trigger,
            activeCount: activeCount,
            archivedCount: archivedCount,
            lockedCount: lockedCount,
            summary: summary,
            timestampMs: timestampMs
        )
        lock.withLock {
            Self.appendCapped(entry, to: &layoutDecisions, limit: maxLayoutDecisions)
        }
    }

    /// 追加一条脱敏可视化审校评分记录并按环形容量上限裁剪最旧条目。
    public func recordVisualReview(
        target: String,
        rounds: Int,
        overallScore: Int,
        geometryScore: Int,
        visionScore: Int?,
        passed: Bool,
        providerUsed: String,
        summary: String,
        timestampMs: Int64
    ) {
        let entry = VisualReviewLogEntry(
            target: target,
            rounds: max(1, rounds),
            overallScore: overallScore,
            geometryScore: geometryScore,
            visionScore: visionScore,
            passed: passed,
            providerUsed: providerUsed,
            summary: summary,
            timestampMs: timestampMs
        )
        lock.withLock {
            Self.appendCapped(entry, to: &visualReviews, limit: maxVisualReviews)
        }
    }

    /// 读取当前全部五类诊断数据的线程安全只读快照。
    public func snapshot() -> DiagnosticsSnapshot {
        lock.withLock {
            let sortedCollectors = collectorsById.values.sorted { $0.collectorId < $1.collectorId }
            return DiagnosticsSnapshot(
                collectors: sortedCollectors,
                bridgeMessages: bridgeMessages,
                llmRoutes: llmRoutes,
                layoutDecisions: layoutDecisions,
                visualReviews: visualReviews
            )
        }
    }

    /// 将当前诊断快照、可选签名健康状态与运行日志格式化为不含密钥与敏感正文的可复制排查摘要文本。
    public func exportRedactedSummary(
        runtimeLogs: [AppLogEntry] = [],
        logFilePath: String? = nil,
        signingStatusSummary: String? = nil
    ) -> String {
        let snap = snapshot()
        var lines = ["SmartDesktop Diagnostics Summary"]
        if let signingStatusSummary, !signingStatusSummary.isEmpty {
            lines.append("\(CoreConstants.diagnosticsSigningHealthPrefix)\(signingStatusSummary)")
        }
        if let logFilePath, !logFilePath.isEmpty {
            lines.append("Log File: \(logFilePath)")
        }
        lines.append(contentsOf: formatCollectorLines(snap.collectors))
        lines.append(contentsOf: formatBridgeLines(snap.bridgeMessages))
        lines.append(contentsOf: formatLLMLines(snap.llmRoutes))
        lines.append(contentsOf: formatLayoutLines(snap.layoutDecisions))
        lines.append(contentsOf: formatVisualReviewLines(snap.visualReviews))
        if !runtimeLogs.isEmpty {
            lines.append(contentsOf: formatRuntimeLogLines(runtimeLogs))
        }
        return lines.joined(separator: "\n")
    }

    /// 将单条记录追加至环形数组并在超出容量上限时移除最旧首元素。
    private static func appendCapped<T>(_ element: T, to buffer: inout [T], limit: Int) {
        buffer.append(element)
        if buffer.count > limit {
            buffer.removeFirst(buffer.count - limit)
        }
    }

    /// 格式化采集器健康状态分段文本行列表。
    private func formatCollectorLines(_ collectors: [CollectorHealthSnapshot]) -> [String] {
        var lines = ["\n[Collectors (\(collectors.count))]"]
        for item in collectors {
            let refresh = item.lastRefreshMs.map(String.init) ?? "-"
            let errSuffix = item.lastError.map { " err=\($0)" } ?? ""
            let stateText = "\(item.status.rawValue) enabled=\(item.enabled)"
            lines.append("- \(item.collectorId): \(stateText) items=\(item.itemCount) lastMs=\(refresh)\(errSuffix)")
        }
        return lines
    }

    /// 格式化脱敏 Bridge 通信记录分段文本行列表。
    private func formatBridgeLines(_ messages: [BridgeMessageLogEntry]) -> [String] {
        var lines = ["\n[Bridge Messages (\(messages.count))]"]
        for item in messages {
            let dur = item.durationMs.map { "\($0)ms" } ?? "-"
            let meta = "ok=\(item.ok) dur=\(dur) ts=\(item.timestampMs)"
            lines.append("- [\(item.direction.rawValue)] \(item.kind) \(item.name) \(meta)")
        }
        return lines
    }

    /// 格式化大模型路由与耗时记录分段文本行列表。
    private func formatLLMLines(_ routes: [LLMRoutingLogEntry]) -> [String] {
        var lines = ["\n[LLM Routing (\(routes.count))]"]
        for item in routes {
            let errSuffix = item.errorCode.map { " err=\($0)" } ?? ""
            let header = "\(item.taskKind) -> \(item.providerId)/\(item.model)"
            lines.append("- \(header) ok=\(item.succeeded) fb=\(item.usedFallback) \(item.durationMs)ms\(errSuffix)")
        }
        return lines
    }

    /// 格式化自动规划与排版决策记录分段文本行列表。
    private func formatLayoutLines(_ decisions: [LayoutDecisionLogEntry]) -> [String] {
        var lines = ["\n[Layout Decisions (\(decisions.count))]"]
        for item in decisions {
            let counts = "active=\(item.activeCount) locked=\(item.lockedCount) archived=\(item.archivedCount)"
            lines.append("- \(item.trigger): \(counts) | \(item.summary) ts=\(item.timestampMs)")
        }
        return lines
    }

    /// 格式化脱敏可视化审校评分记录分段文本行列表。
    private func formatVisualReviewLines(_ reviews: [VisualReviewLogEntry]) -> [String] {
        var lines = ["\n[Visual Reviews (\(reviews.count))]"]
        for item in reviews {
            let vision = item.visionScore.map(String.init) ?? "-"
            let meta = "score=\(item.overallScore)/100 geo=\(item.geometryScore) vis=\(vision)"
            let status = "pass=\(item.passed) rounds=\(item.rounds) provider=\(item.providerUsed)"
            lines.append("- \(item.target): \(meta) \(status) | \(item.summary) ts=\(item.timestampMs)")
        }
        return lines
    }

    /// 格式化近期脱敏运行日志分段文本行列表。
    private func formatRuntimeLogLines(_ logs: [AppLogEntry]) -> [String] {
        let bounded = logs.suffix(CoreConstants.appLogDefaultExportLimit)
        var lines = ["\n[Runtime Logs (\(bounded.count))]"]
        for entry in bounded {
            lines.append("- \(AppLogStore.formatLine(for: entry))")
        }
        return lines
    }
}
