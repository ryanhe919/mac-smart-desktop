// 扩展 AgentToolExecutor 实现列表查询、详情读取、单组件特写与整桌离屏视觉取图四类只读工具。
import Foundation
import SmartDesktopCore

/// 为 AgentToolExecutor 扩展四个只读感知与离屏视觉取图原子工具实现。
extension AgentToolExecutor {
    /// 匹配并执行四个只读与离屏视觉取图工具，未命中时返回 nil 交由后续分组分发。
    func executeReadToolIfMatched(
        call: AgentPlannedToolCall,
        context: inout AgentTurnExecutionContext
    ) async -> AgentToolExecutionOutput? {
        switch call.arguments {
        case let .listWidgets(includeArchived):
            await executeListWidgets(call: call, includeArchived: includeArchived)
        case let .getWidgetDetail(widgetId):
            await executeGetWidgetDetail(call: call, widgetId: widgetId)
        case let .captureWidgetSnapshot(widgetId):
            await executeCaptureWidgetSnapshot(call: call, widgetId: widgetId, context: &context)
        case .captureDesktopSnapshot:
            await executeCaptureDesktopSnapshot(call: call)
        default:
            nil
        }
    }

    /// 工具 1：返回当前活跃组件与可选历史抽屉组件的轻量目录索引。
    private func executeListWidgets(
        call: AgentPlannedToolCall,
        includeArchived: Bool
    ) async -> AgentToolExecutionOutput {
        let snapshot = await loadSnapshot()
        var lines = ["Active widgets (\(snapshot.widgets.count)):"]
        for widget in snapshot.widgets {
            lines.append(formatWidgetCatalogLine(widget))
        }
        if includeArchived {
            lines.append("Archived widgets (\(snapshot.archivedWidgets.count)):")
            for widget in snapshot.archivedWidgets {
                lines.append(formatWidgetCatalogLine(widget))
            }
        }
        let summaryText = includeArchived
            ? "已查询 \(snapshot.widgets.count) 个活跃组件与 \(snapshot.archivedWidgets.count) 个历史抽屉组件"
            : "已查询 \(snapshot.widgets.count) 个活跃组件"
        return AgentToolExecutionOutput(
            summary: makeSummary(
                callId: call.callId,
                tool: call.tool,
                status: .completed,
                summary: summaryText,
                affectedWidgetIds: []
            ),
            observationForModel: clampedObservation(lines.joined(separator: "\n"))
        )
    }

    /// 工具 2：读取单个组件的脱敏规格、沙箱源码摘要、能力白名单、私有状态、原始提示词及绑定 Rust 插件源码。
    private func executeGetWidgetDetail(
        call: AgentPlannedToolCall,
        widgetId: String
    ) async -> AgentToolExecutionOutput {
        let snapshot = await loadSnapshot()
        let widget = snapshot.widgets.first { $0.id == widgetId }
            ?? snapshot.archivedWidgets.first { $0.id == widgetId }
        guard let widget else {
            return makeFailedOutput(
                call: call,
                errorKind: LLMConstants.agentErrorKindNotFound,
                summary: "未找到组件 \(widgetId)"
            )
        }
        var detailText = formatRedactedWidgetDetail(widget)
        let pluginBundle: RustPluginSourceBundle?
        if let pluginId = widget.pluginId, !pluginId.isEmpty {
            pluginBundle = await rustPluginGenerationService?.readPluginSourceForInspection(pluginId: pluginId)
        } else {
            pluginBundle = nil
        }
        if let pluginBundle {
            detailText += "\n" + formatRedactedPluginSourceBundle(pluginBundle)
        }
        let observation = pluginBundle == nil ? clampedObservation(detailText) : detailText
        let summaryText = pluginBundle == nil
            ? "已读取组件「\(widget.title)」的详细配置"
            : "已读取组件「\(widget.title)」的详细配置与绑定 Rust 插件源码"
        return AgentToolExecutionOutput(
            summary: makeSummary(
                callId: call.callId,
                tool: call.tool,
                status: .completed,
                summary: summaryText,
                affectedWidgetIds: [widget.id]
            ),
            observationForModel: observation
        )
    }

    /// 工具 3：通过离屏验证器截取单个活跃组件特写图与 DOM 体检报告并暂存供下一步消费。
    private func executeCaptureWidgetSnapshot(
        call: AgentPlannedToolCall,
        widgetId: String,
        context: inout AgentTurnExecutionContext
    ) async -> AgentToolExecutionOutput {
        let snapshot = await loadSnapshot()
        guard let widget = snapshot.widgets.first(where: { $0.id == widgetId }) else {
            return makeFailedOutput(
                call: call,
                errorKind: LLMConstants.agentErrorKindNotFound,
                summary: "活跃桌面中未找到组件 \(widgetId)"
            )
        }
        let capture = await visualVerifier?.verify(snapshot: snapshot, targetWidgetId: widget.id) ?? .unavailable
        let attachment = capture.pngData.map {
            LLMImageAttachment(data: $0, filename: LLMConstants.agentWidgetSnapshotFilename)
        }
        if let attachment {
            context.lastCapturedWidgetImage = (widgetId: widget.id, image: attachment)
        }
        return buildWidgetCaptureOutput(call: call, widget: widget, capture: capture, attachment: attachment)
    }

    /// 组装单组件特写离屏截图与 DOM 体检报告的工具输出载荷。
    private func buildWidgetCaptureOutput(
        call: AgentPlannedToolCall,
        widget: WidgetInstance,
        capture: VisualCaptureResult,
        attachment: LLMImageAttachment?
    ) -> AgentToolExecutionOutput {
        let domReport = formatDOMIssues(capture.domIssues)
        let imageStatus = attachment == nil ? "unavailable(metadata-only)" : "attached(\(capture.pngData?.count ?? 0)B)"
        let safeTitle = redactor.redactText(widget.title)
        let observation = "[capture_widget_snapshot] widgetId=\(widget.id) title=\"\(safeTitle)\" "
            + "grid=(\(widget.grid.x),\(widget.grid.y),\(widget.grid.w),\(widget.grid.h)) "
            + "image=\(imageStatus) latencyMs=\(capture.captureLatencyMs)\n"
            + "DOM issues (\(capture.domIssues.count)): \(domReport)"
        let summaryText = attachment == nil
            ? "已体检「\(widget.title)」（离线无图降级，DOM 缺陷 \(capture.domIssues.count) 项）"
            : "已截取「\(widget.title)」特写图（DOM 缺陷 \(capture.domIssues.count) 项）"
        return AgentToolExecutionOutput(
            summary: makeSummary(
                callId: call.callId,
                tool: call.tool,
                status: .completed,
                summary: summaryText,
                affectedWidgetIds: [widget.id]
            ),
            observationForModel: clampedObservation(observation),
            capturedImage: attachment,
            capturedWidgetId: widget.id
        )
    }

    /// 工具 4：截取整桌离屏 PNG 图像、扫描全桌 DOM 缺陷并计算五维布局美学分。
    private func executeCaptureDesktopSnapshot(call: AgentPlannedToolCall) async -> AgentToolExecutionOutput {
        let snapshot = await loadSnapshot()
        let capture = await visualVerifier?.verify(snapshot: snapshot, targetWidgetId: nil) ?? .unavailable
        let report = aestheticEvaluator.evaluate(grid: snapshot.grid, widgets: snapshot.widgets)
        let attachment = capture.pngData.map {
            LLMImageAttachment(data: $0, filename: LLMConstants.agentDesktopSnapshotFilename)
        }
        let domReport = formatDOMIssues(capture.domIssues)
        let geoIssues = report.issues.isEmpty ? "none" : report.issues.joined(separator: "; ")
        let imageStatus = attachment == nil ? "unavailable(geometry-only)" : "attached(\(capture.pngData?.count ?? 0)B)"
        let observation = """
        [capture_desktop_snapshot] visualScore=\(report.overallScore)/100 passed=\(report.passed) \
        align=\(report.alignmentScore) breathe=\(report.breathingScore) balance=\(report.balanceScore) \
        cohesion=\(report.cohesionScore) proportion=\(report.proportionScore) \
        image=\(imageStatus) latencyMs=\(capture.captureLatencyMs)
        Geometry issues: \(geoIssues)
        DOM issues (\(capture.domIssues.count)): \(domReport)
        """
        let summaryText = "已评估当前桌面视觉（评分 \(report.overallScore)/100，DOM 缺陷 \(capture.domIssues.count) 项）"
        return AgentToolExecutionOutput(
            summary: makeSummary(
                callId: call.callId,
                tool: call.tool,
                status: .completed,
                summary: summaryText,
                affectedWidgetIds: []
            ),
            observationForModel: clampedObservation(observation),
            capturedImage: attachment,
            visualScore: report.overallScore
        )
    }

    /// 将单个组件格式化为列表查询工具使用的精简目录条目。
    private func formatWidgetCatalogLine(_ widget: WidgetInstance) -> String {
        let safeTitle = redactor.redactText(widget.title)
        let rect = widget.grid
        return "- id=\(widget.id) title=\"\(safeTitle)\" status=\(widget.status.rawValue) "
            + "locked=\(widget.locked) mode=\(widget.renderMode.rawValue) "
            + "size=\(widget.sizeHint.rawValue) grid=(\(rect.x),\(rect.y),\(rect.w),\(rect.h))"
    }

    /// 组装单个组件的脱敏完整配置、能力白名单、状态与负载文本。
    private func formatRedactedWidgetDetail(_ widget: WidgetInstance) -> String {
        let encoder = JSONEncoder()
        let capsJSON = encodeCompactJSON(widget.capabilities, using: encoder)
        let stateJSON = redactor.redactText(encodeCompactJSON(widget.state, using: encoder))
        let safePrompt = widget.userPrompt.map { redactor.redactText($0) } ?? "none"
        let payloadBody: String
        switch widget.payload {
        case let .schema(spec):
            payloadBody = "spec=" + redactor.redactText(encodeCompactJSON(spec, using: encoder))
        case let .sandbox(bundle):
            let redactedHTML = redactor.redactText(bundle.html)
            payloadBody = "sandboxHtml=" + String(redactedHTML.prefix(LLMConstants.agentMaxDetailHTMLChars))
        }
        let rect = widget.grid
        let pluginLine = widget.pluginId.map { " pluginId=\($0)" } ?? ""
        return """
        id=\(widget.id) title="\(redactor.redactText(widget.title))" status=\(widget.status.rawValue) \
        locked=\(widget.locked) mode=\(widget.renderMode.rawValue) size=\(widget.sizeHint.rawValue) \
        grid=(\(rect.x),\(rect.y),\(rect.w),\(rect.h))\(pluginLine)
        userPrompt=\(safePrompt)
        capabilities=\(capsJSON)
        state=\(stateJSON)
        \(payloadBody)
        """
    }

    /// 脱敏格式化绑定 Rust 插件的清单摘要与限长截断的 src/main.rs 源码文本。
    private func formatRedactedPluginSourceBundle(_ bundle: RustPluginSourceBundle) -> String {
        let encoder = JSONEncoder()
        let manifest = bundle.manifest
        let commandsList = (manifest.commands ?? []).map(\.name).joined(separator: ",")
        let permsJSON = encodeCompactJSON(manifest.permissions, using: encoder)
        let redactedSource = redactor.redactText(bundle.rustSource)
        let boundedSource = String(redactedSource.prefix(LLMConstants.agentMaxDetailRustSourceChars))
        return """
        pluginManifest=id:\(manifest.id) buildKind:\(manifest.buildKind.rawValue) \
        intervalMs:\(manifest.intervalMs) topics:[\(manifest.topics.joined(separator: ","))] \
        commands:[\(commandsList)] permissions:\(permsJSON)
        pluginRustSource=\n\(boundedSource)
        """
    }

    /// 将离屏 DOM 缺陷数组格式化为紧凑单行诊断描述。
    private func formatDOMIssues(_ issues: [DOMVisualIssue]) -> String {
        guard !issues.isEmpty else {
            return "none"
        }
        return issues.map { "\($0.widgetId):\($0.kind.rawValue)(\($0.detail))" }.joined(separator: "; ")
    }

    /// 将任意可编码对象序列化为紧凑 UTF-8 JSON 字符串。
    private func encodeCompactJSON(_ value: some Encodable, using encoder: JSONEncoder) -> String {
        guard let data = try? encoder.encode(value),
              let text = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return text
    }
}
