// 渲染开发者诊断设置分页，包含四枚 GlassSurfaceCard KPI 指标卡、胶囊分段栏与等宽分类日志流。
import SmartDesktopCore
import SwiftUI

/// 封装开发者诊断日志流中统一展示的单条结构化日志行数据。
private struct DiagnosticsLogRowItem: Identifiable {
    let id: String
    let timestampMs: Int64?
    let tag: String
    let tagTone: StatusPillTone
    let summary: String
    let trailingMetric: String
    let detail: String?
}

/// 渲染对标 OhMyMac 液态玻璃美学的开发者可观测性诊断面板。
struct DiagnosticsView: View {
    let viewModel: SettingsViewModel

    @State private var expandedRowIds: Set<String> = []
    @State private var copiedRowId: String?
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.sdReducedTransparency) private var reducedTransparency

    private let kpiColumns = [
        GridItem(.adaptive(minimum: SettingsMetrics.diagAdaptiveKPIMinWidth), spacing: SettingsMetrics.grid.gap),
    ]

    @MainActor private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = SettingsText.diag.timeFmt
        return formatter
    }()

    /// 纵向排布诊断操作反馈、自适应 Bento KPI 网格、四段筛选器、运行日志筛选条与可展开日志流卡片。
    var body: some View {
        VStack(alignment: .leading, spacing: SettingsMetrics.section.gap) {
            if let notice = viewModel.diagnosticsNotice, !notice.isEmpty {
                diagnosticsNoticeBanner(notice)
            }
            kpiGrid
            SettingsGlassSegmentedBar(
                selection: categoryBinding,
                options: DiagnosticsCategory.allCases,
                fullWidth: true,
                title: { $0.displayName },
                icon: { categorySymbol(for: $0) }
            )
            if viewModel.diagnosticsCategory == .runtimeLogs {
                runtimeLogsToolbar
            }
            logStreamCard
        }
        .onAppear {
            guard !viewModel.consumeTabAppearRefreshGuard(for: .diagnostics) else {
                return
            }
            viewModel.refreshDiagnostics()
        }
    }

    /// 渲染复制脱敏诊断摘要后展示的翡翠绿确认反馈提示条。
    private func diagnosticsNoticeBanner(_ text: String) -> some View {
        SettingsGlassSurfaceCard(
            padding: 10,
            cornerRadius: SettingsMetrics.glassSurfaceCardRadius,
            tint: SettingsTheme.safeEmerald
        ) {
            HStack(spacing: 8) {
                Image(systemName: PresetSettingsText.symbolCheckCircle)
                    .foregroundStyle(SettingsTheme.safeEmerald)
                Text(text)
                    .font(.system(size: SettingsMetrics.font.sub))
                    .foregroundStyle(SettingsTheme.ink)
                Spacer(minLength: 0)
            }
        }
    }

    /// 返回指定诊断分类对应的 SF Symbol 图标名。
    private func categorySymbol(for category: DiagnosticsCategory) -> String {
        switch category {
        case .overviewAndReview: SettingsText.diagCategorySymbols.overview
        case .bridgeAndLLM: SettingsText.diagCategorySymbols.comm
        case .layout: SettingsText.diagCategorySymbols.layout
        case .runtimeLogs: SettingsText.diagCategorySymbols.runtimeLogs
        }
    }

    /// 渲染运行日志分类顶部的统计摘要与仅看告警与错误切换开关。
    private var runtimeLogsToolbar: some View {
        HStack(spacing: 10) {
            Text(String(format: SettingsText.diagRuntimeLogsCountFormat, viewModel.diagnostics.runtimeLogs.count))
                .font(.system(size: SettingsMetrics.font.mono, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(SettingsTheme.detail)
            Spacer(minLength: 8)
            Toggle(SettingsText.diagErrorsOnlyLabel, isOn: errorsOnlyBinding)
                .toggleStyle(.switch)
                .controlSize(.mini)
                .font(.system(size: SettingsMetrics.font.mono, weight: .medium))
                .foregroundStyle(SettingsTheme.ink)
        }
        .padding(.horizontal, 4)
    }

    /// 渲染顶部四列等宽采集器在线、Bridge 通信、LLM 调用与最新审校得分 Bento 指标卡。
    private var kpiGrid: some View {
        let snap = viewModel.diagnostics
        let totalCollectors = snap.collectors.isEmpty ? 6 : snap.collectors.count
        let latestReview = snap.visualReviews.last
        let scoreColor: Color = latestReview.map {
            $0.overallScore >= SettingsMetrics.diag.pass
                ? SettingsTheme.safeEmerald
                : SettingsTheme.brewAmber
        } ?? SettingsTheme.ink
        return LazyVGrid(columns: kpiColumns, spacing: SettingsMetrics.grid.gap) {
            kpiCard(
                title: SettingsText.diag.kCol, value: "\(viewModel.onlineCollectorCount)/\(totalCollectors)",
                unit: nil, symbol: "dot.radiowaves.left.and.right",
                iconColor: SettingsTheme.safeEmerald, valueColor: SettingsTheme.ink
            )
            kpiCard(
                title: SettingsText.diag.kBr, value: "\(snap.bridgeMessages.count)", unit: nil,
                symbol: "arrow.left.arrow.right", iconColor: SettingsTheme.accentBlue,
                valueColor: SettingsTheme.ink
            )
            kpiCard(
                title: SettingsText.diag.kLLM, value: "\(snap.llmRoutes.count)", unit: nil,
                symbol: "sparkles", iconColor: SettingsTheme.caskViolet, valueColor: SettingsTheme.ink
            )
            kpiCard(
                title: SettingsText.diag.kRev,
                value: latestReview.map { "\($0.overallScore)" } ?? SettingsText.diag.none,
                unit: latestReview == nil ? nil : SettingsText.diag.unit, symbol: "checkmark.seal.fill",
                iconColor: latestReview == nil ? SettingsTheme.brewAmber : scoreColor,
                valueColor: scoreColor
            )
        }
    }

    /// 渲染单枚对齐 OhMyMac GlassSurfaceCard 的 Bento 指标卡片。
    private func kpiCard(
        title: String,
        value: String,
        unit: String?,
        symbol: String,
        iconColor: Color,
        valueColor: Color
    ) -> some View {
        SettingsGlassSurfaceCard(
            padding: 13,
            cornerRadius: SettingsMetrics.glassSurfaceCardRadius,
            tint: iconColor
        ) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 5) {
                    Image(systemName: symbol)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(iconColor)
                    Text(title)
                        .font(.system(size: SettingsMetrics.font.mono, weight: .medium))
                        .foregroundStyle(SettingsTheme.detail)
                        .lineLimit(1)
                }
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text(value)
                        .font(.system(size: 22, weight: .semibold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(valueColor)
                        .lineLimit(1)
                    if let unit {
                        Text(unit)
                            .font(.system(size: SettingsMetrics.font.sub, design: .monospaced))
                            .foregroundStyle(SettingsTheme.detail)
                    }
                }
            }
            .frame(maxWidth: .infinity, minHeight: SettingsMetrics.grid.kpiH - 26, alignment: .topLeading)
        }
    }

    /// 渲染按当前分段筛选器组装的等宽清晰诊断日志分组卡片。
    private var logStreamCard: some View {
        let rows = currentLogRows
        let emptyMessage = viewModel.diagnosticsCategory == .runtimeLogs
            ? SettingsText.diagRuntimeLogsEmpty
            : SettingsText.diag.empty
        return SettingsGroupCard {
            if rows.isEmpty {
                VStack {
                    Text(emptyMessage)
                        .font(.system(size: SettingsMetrics.font.sub))
                        .foregroundStyle(SettingsTheme.detail)
                }
                .frame(maxWidth: .infinity, minHeight: SettingsMetrics.diag.minH)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { idx, row in
                        if idx > 0 {
                            SettingsInsetDivider(hasIcon: false)
                        }
                        logRowView(row)
                    }
                }
                .frame(minHeight: SettingsMetrics.diag.minH, alignment: .topLeading)
            }
        }
    }

    /// 渲染单条支持点击展开全文与一键复制的等宽结构化诊断日志行。
    private func logRowView(_ row: DiagnosticsLogRowItem) -> some View {
        let isExpanded = expandedRowIds.contains(row.id)
        let isCopied = copiedRowId == row.id
        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .center, spacing: 8) {
                Text(formatTimestamp(row.timestampMs))
                    .font(.system(size: SettingsMetrics.font.mono, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(SettingsTheme.detail)
                categoryBadge(text: row.tag, tone: row.tagTone)
                Text(row.summary)
                    .font(.system(size: SettingsMetrics.font.sub, weight: .medium))
                    .foregroundStyle(SettingsTheme.ink)
                    .lineLimit(isExpanded ? nil : 1)
                    .truncationMode(.tail)
                Spacer(minLength: 8)
                Text(row.trailingMetric)
                    .font(.system(size: SettingsMetrics.font.mono, weight: .medium, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(SettingsTheme.detail)
                Button(isExpanded ? SettingsText.diagCollapseLabel : SettingsText.diagExpandLabel) {
                    toggleExpandedRow(row.id)
                }
                .buttonStyle(SettingsGlassPillButtonStyle(variant: .link))
            }
            if let detail = row.detail, !detail.isEmpty {
                Text(detail)
                    .font(.system(size: SettingsMetrics.font.mono, design: .monospaced))
                    .foregroundStyle(SettingsTheme.detail)
                    .lineLimit(isExpanded ? nil : 2)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
            if isExpanded {
                HStack {
                    Spacer()
                    Button(isCopied ? SettingsText.diagCopiedRowButton : SettingsText.diagCopyRowButton) {
                        copyLogRow(row)
                    }
                    .buttonStyle(SettingsGlassPillButtonStyle(variant: .compactSecondary))
                }
            }
        }
        .padding(.vertical, SettingsMetrics.diag.logV)
        .padding(.horizontal, SettingsMetrics.diag.logH)
        .contentShape(Rectangle())
        .onTapGesture {
            toggleExpandedRow(row.id)
        }
    }

    /// 切换指定诊断日志行的展开或收起状态。
    private func toggleExpandedRow(_ id: String) {
        if expandedRowIds.contains(id) {
            expandedRowIds.remove(id)
        } else {
            expandedRowIds.insert(id)
        }
    }

    /// 将单条日志的时间戳、分类标签、主摘要与完整详情拼接后复制至剪贴板。
    private func copyLogRow(_ row: DiagnosticsLogRowItem) {
        let base = "[\(formatTimestamp(row.timestampMs))] [\(row.tag)] \(row.summary) (\(row.trailingMetric))"
        let full = row.detail.map { "\(base)\n\($0)" } ?? base
        viewModel.onCopyToClipboard?(full)
        copiedRowId = row.id
    }

    /// 渲染高度 18pt 圆角 4pt 的等宽大写诊断分类微标签。
    private func categoryBadge(text: String, tone: StatusPillTone) -> some View {
        let pal = tone.palette
        let alpha = tone.opacities
        let isDark = colorScheme == .dark
        let bg = reducedTransparency
            ? Color(rgbHex: isDark ? pal.rtDBg : pal.rtLBg)
            : Color(rgbHex: isDark ? pal.dBg : pal.lBg, opacity: isDark ? alpha.dBg : alpha.lBg)
        let txt = reducedTransparency
            ? Color(rgbHex: isDark ? pal.rtDTxt : pal.rtLTxt)
            : Color(rgbHex: isDark ? pal.dTxt : pal.lTxt)
        return Text(text)
            .font(.system(size: 10, weight: .semibold, design: .monospaced))
            .foregroundStyle(txt)
            .padding(.horizontal, 5)
            .frame(height: SettingsMetrics.btn.microH)
            .background(bg, in: RoundedRectangle(cornerRadius: SettingsMetrics.diag.tagR, style: .continuous))
    }

    /// 根据当前四段筛选分类聚合对应诊断记录并按时间倒序排列。
    private var currentLogRows: [DiagnosticsLogRowItem] {
        switch viewModel.diagnosticsCategory {
        case .overviewAndReview:
            return buildOverviewAndReviewRows()
        case .bridgeAndLLM:
            return buildBridgeAndLLMRows()
        case .layout:
            return buildLayoutRows()
        case .runtimeLogs:
            return buildRuntimeLogRows()
        }
    }

    /// 组装可视化审校日志与本地采集器实时健康记录列表。
    private func buildOverviewAndReviewRows() -> [DiagnosticsLogRowItem] {
        let reviews = viewModel.diagnostics.visualReviews.reversed().map { entry in
            let visionText = entry.visionScore.map(String.init) ?? SettingsText.diag.none
            return DiagnosticsLogRowItem(
                id: "review-\(entry.id.uuidString)",
                timestampMs: entry.timestampMs,
                tag: SettingsText.diag.tRev,
                tagTone: entry.passed ? .granted : .warning,
                summary: "\(entry.target) · \(entry.rounds) 轮 · \(entry.providerUsed)",
                trailingMetric: "\(entry.overallScore)\(SettingsText.diag.unit)",
                detail: "几何 \(entry.geometryScore) · 视觉 \(visionText) — \(entry.summary)"
            )
        }
        let collectors = viewModel.diagnostics.collectors.map { item in
            DiagnosticsLogRowItem(
                id: "col-\(item.collectorId)",
                timestampMs: item.lastRefreshMs,
                tag: SettingsText.diag.tCol,
                tagTone: collectorTone(item.status),
                summary: item.collectorId,
                trailingMetric: "\(item.itemCount) · \(item.status.rawValue)",
                detail: item.lastError
            )
        }
        return reviews + collectors
    }

    /// 组装 Bridge 通信与大模型路由日志并按最新时间倒序混排。
    private func buildBridgeAndLLMRows() -> [DiagnosticsLogRowItem] {
        let bridge = viewModel.diagnostics.bridgeMessages.map { entry in
            DiagnosticsLogRowItem(
                id: "br-\(entry.id.uuidString)",
                timestampMs: entry.timestampMs,
                tag: SettingsText.diag.tBr,
                tagTone: entry.ok ? .granted : .danger,
                summary: "\(entry.direction.rawValue.uppercased()) \(entry.name)",
                trailingMetric: entry.durationMs.map { "\($0) ms" } ?? SettingsText.diag.none,
                detail: entry.kind
            )
        }
        let llm = viewModel.diagnostics.llmRoutes.map { entry in
            let routeLabel = entry.usedFallback ? SettingsText.diag.fb : SettingsText.diag.pri
            return DiagnosticsLogRowItem(
                id: "llm-\(entry.id.uuidString)",
                timestampMs: entry.timestampMs,
                tag: SettingsText.diag.tLLM,
                tagTone: entry.succeeded ? .granted : .warning,
                summary: "\(entry.taskKind) → \(entry.providerId)",
                trailingMetric: "\(entry.durationMs) ms",
                detail: "\(routeLabel) · \(entry.model)\(entry.errorCode.map { " · \($0)" } ?? "")"
            )
        }
        return (bridge + llm).sorted { ($0.timestampMs ?? 0) > ($1.timestampMs ?? 0) }
    }

    /// 组装自动规划与排版求解决策日志列表。
    private func buildLayoutRows() -> [DiagnosticsLogRowItem] {
        viewModel.diagnostics.layoutDecisions.reversed().map { entry in
            DiagnosticsLogRowItem(
                id: "lay-\(entry.id.uuidString)",
                timestampMs: entry.timestampMs,
                tag: SettingsText.diag.tLay,
                tagTone: .neutral,
                summary: entry.trigger,
                trailingMetric: "\(entry.activeCount) 活跃 / \(entry.lockedCount) 锁",
                detail: entry.summary
            )
        }
    }

    /// 组装按时间倒序排列的统一持久化运行日志列表并按需筛选仅保留警告与错误。
    private func buildRuntimeLogRows() -> [DiagnosticsLogRowItem] {
        let filtered = viewModel.diagnostics.runtimeLogs.reversed().filter { entry in
            !viewModel.diagnosticsErrorsOnly || entry.level.priority >= AppLogLevel.warn.priority
        }
        return filtered.map { entry in
            DiagnosticsLogRowItem(
                id: "log-\(entry.id.uuidString)",
                timestampMs: entry.timestampMs,
                tag: entry.level.uppercaseTag,
                tagTone: logLevelTone(entry.level),
                summary: "[\(entry.category.rawValue)] \(entry.message)",
                trailingMetric: entry.category.rawValue,
                detail: entry.detail
            )
        }
    }

    /// 将运行日志严重级别映射为对应的状态胶囊语义色档。
    private func logLevelTone(_ level: AppLogLevel) -> StatusPillTone {
        switch level {
        case .error: .danger
        case .warn: .warning
        case .info: .granted
        case .debug: .neutral
        }
    }

    /// 将采集器健康状态映射为对应的语义微标签色档。
    private func collectorTone(_ status: CollectorHealthStatus) -> StatusPillTone {
        switch status {
        case .running: .granted
        case .paused: .warning
        case .disabled: .neutral
        case .error: .danger
        }
    }

    /// 将毫秒级时间戳格式化为带毫秒的等宽时间字符串。
    private func formatTimestamp(_ timestampMs: Int64?) -> String {
        guard let timestampMs, timestampMs > 0 else {
            return SettingsText.diag.none
        }
        let date = Date(timeIntervalSince1970: Double(timestampMs) / CoreConstants.millisecondsPerSecond)
        return Self.timeFormatter.string(from: date)
    }

    /// 创建绑定至开发者诊断四段筛选分类的双向绑定。
    private var categoryBinding: Binding<DiagnosticsCategory> {
        Binding(
            get: { viewModel.diagnosticsCategory },
            set: { viewModel.diagnosticsCategory = $0 }
        )
    }

    /// 创建绑定至运行日志仅看警告与错误筛选开关的双向绑定。
    private var errorsOnlyBinding: Binding<Bool> {
        Binding(
            get: { viewModel.diagnosticsErrorsOnly },
            set: { viewModel.diagnosticsErrorsOnly = $0 }
        )
    }
}
