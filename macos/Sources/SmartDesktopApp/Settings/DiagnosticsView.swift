// 渲染开发者诊断设置分页，包含四枚 Bento KPI 指标卡、三段式筛选器与等宽分类日志流。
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

/// 渲染对标 Apple System Settings 美学的开发者可观测性诊断面板。
struct DiagnosticsView: View {
    let viewModel: SettingsViewModel

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.sdReducedTransparency) private var reducedTransparency

    private let kpiColumns = Array(
        repeating: GridItem(.flexible(), spacing: SettingsMetrics.grid.gap),
        count: 4
    )

    @MainActor private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = SettingsText.diag.timeFmt
        return formatter
    }()

    /// 纵向排布四枚 Bento KPI 卡片、通栏三段式分类筛选器与等宽脱敏日志流卡片。
    var body: some View {
        VStack(alignment: .leading, spacing: SettingsMetrics.section.gap) {
            kpiGrid
            DiagnosticsSegmentControl(selection: categoryBinding)
            logStreamCard
        }
        .onAppear {
            viewModel.refreshDiagnostics()
        }
    }

    /// 渲染顶部四列等宽采集器在线、Bridge 通信、LLM 调用与最新审校得分 Bento 指标卡。
    private var kpiGrid: some View {
        let snap = viewModel.diagnostics
        let totalCollectors = snap.collectors.isEmpty ? 6 : snap.collectors.count
        let latestReview = snap.visualReviews.last
        let scoreColor: Color = latestReview.map {
            $0.overallScore >= SettingsMetrics.diag.pass
                ? Color(rgbHex: SettingsColors.statusDot.green)
                : Color(rgbHex: SettingsColors.statusDot.amber)
        } ?? .primary
        return LazyVGrid(columns: kpiColumns, spacing: SettingsMetrics.grid.gap) {
            kpiCard(
                title: SettingsText.diag.kCol, value: "\(viewModel.onlineCollectorCount)/\(totalCollectors)",
                unit: nil, symbol: "dot.radiowaves.left.and.right",
                iconColor: Color(rgbHex: SettingsColors.statusDot.green), valueColor: .primary
            )
            kpiCard(
                title: SettingsText.diag.kBr, value: "\(snap.bridgeMessages.count)", unit: nil,
                symbol: "arrow.left.arrow.right", iconColor: Color(rgbHex: SettingsColors.grads.perm.0),
                valueColor: .primary
            )
            kpiCard(
                title: SettingsText.diag.kLLM, value: "\(snap.llmRoutes.count)", unit: nil,
                symbol: "sparkles", iconColor: Color(rgbHex: SettingsColors.grads.ai.0), valueColor: .primary
            )
            kpiCard(
                title: SettingsText.diag.kRev,
                value: latestReview.map { "\($0.overallScore)" } ?? SettingsText.diag.none,
                unit: latestReview == nil ? nil : SettingsText.diag.unit, symbol: "checkmark.seal.fill",
                iconColor: latestReview == nil ? Color(rgbHex: SettingsColors.grads.diag.0) : scoreColor,
                valueColor: scoreColor
            )
        }
    }

    /// 渲染单枚高度 74pt 带语义小图标与 22pt 等宽数字的 Bento KPI 卡片。
    private func kpiCard(
        title: String,
        value: String,
        unit: String?,
        symbol: String,
        iconColor: Color,
        valueColor: Color
    ) -> some View {
        SettingsGroupCard {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 5) {
                    Image(systemName: symbol)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(iconColor)
                    Text(title)
                        .font(.system(size: SettingsMetrics.font.mono, weight: .medium))
                        .foregroundStyle(.secondary)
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
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: SettingsMetrics.grid.kpiH, alignment: .topLeading)
        }
    }

    /// 渲染按当前分段筛选器组装的等宽清晰诊断日志分组卡片。
    private var logStreamCard: some View {
        let rows = currentLogRows
        return SettingsGroupCard {
            if rows.isEmpty {
                VStack {
                    Text(SettingsText.diag.empty)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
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

    /// 渲染单条带毫秒时间戳、等宽大写分类标签、主摘要、右对齐指标与可复制次行的日志。
    private func logRowView(_ row: DiagnosticsLogRowItem) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .center, spacing: 8) {
                Text(formatTimestamp(row.timestampMs))
                    .font(.system(size: SettingsMetrics.font.mono, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                categoryBadge(text: row.tag, tone: row.tagTone)
                Text(row.summary)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 8)
                Text(row.trailingMetric)
                    .font(.system(size: SettingsMetrics.font.mono, weight: .medium, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            if let detail = row.detail, !detail.isEmpty {
                Text(detail)
                    .font(.system(size: SettingsMetrics.font.mono, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .textSelection(.enabled)
            }
        }
        .padding(.vertical, SettingsMetrics.diag.logV)
        .padding(.horizontal, SettingsMetrics.diag.logH)
    }

    /// 渲染高度 17pt 圆角 4pt 的等宽大写诊断分类微标签。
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

    /// 根据当前三段筛选分类聚合对应诊断记录并按时间倒序排列。
    private var currentLogRows: [DiagnosticsLogRowItem] {
        switch viewModel.diagnosticsCategory {
        case .overviewAndReview:
            return buildOverviewAndReviewRows()
        case .bridgeAndLLM:
            return buildBridgeAndLLMRows()
        case .layout:
            return buildLayoutRows()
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

    /// 创建绑定至开发者诊断三段筛选分类的双向绑定。
    private var categoryBinding: Binding<DiagnosticsCategory> {
        Binding(
            get: { viewModel.diagnosticsCategory },
            set: { viewModel.diagnosticsCategory = $0 }
        )
    }
}

/// 渲染与卡片等宽铺满的三等分 Apple 风格诊断分类分段控制器。
private struct DiagnosticsSegmentControl: View {
    @Binding var selection: DiagnosticsCategory

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.sdReducedTransparency) private var reducedTransparency
    @Environment(\.sdReducedMotion) private var reducedMotion

    /// 排布三枚等宽自适应分段按钮及高对比选中滑块胶囊。
    var body: some View {
        let trackShape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        HStack(spacing: 2) {
            ForEach(DiagnosticsCategory.allCases) { category in
                segmentButton(for: category)
            }
        }
        .padding(2)
        .frame(maxWidth: .infinity)
        .frame(height: SettingsMetrics.btn.stdH)
        .background(trackFill, in: trackShape)
        .overlay(trackShape.strokeBorder(trackStroke, lineWidth: SettingsMetrics.divider.thickness))
    }

    /// 渲染单个等宽分段选项及其选中高亮浮层与无障碍选中语义。
    private func segmentButton(for category: DiagnosticsCategory) -> some View {
        let isSelected = selection == category
        let pillShape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        let shadowColor: Color = isSelected && !reducedTransparency
            ? Color.black.opacity(colorScheme == .dark ? 0.25 : 0.08)
            : .clear
        return Button {
            if reducedMotion {
                selection = category
            } else {
                withAnimation(.easeInOut(duration: 0.16)) {
                    selection = category
                }
            }
        } label: {
            Text(category.displayName)
                .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(isSelected ? selectedFill : Color.clear, in: pillShape)
                .overlay(
                    pillShape.strokeBorder(
                        isSelected ? selectedStroke : Color.clear,
                        lineWidth: SettingsMetrics.divider.thickness
                    )
                )
                .shadow(color: shadowColor, radius: 1.5, y: 0.5)
                .contentShape(pillShape)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// 计算分段器底槽填充色。
    private var trackFill: Color {
        if reducedTransparency {
            return Color(rgbHex: colorScheme == .dark ? SettingsColors.surfaceD.btn : SettingsColors.surfaceL.btn)
        }
        return colorScheme == .dark
            ? Color.white.opacity(0.08)
            : Color(rgbHex: SettingsColors.slateInk, opacity: 0.07)
    }

    /// 计算分段器底槽外描边色。
    private var trackStroke: Color {
        let alpha = reducedTransparency ? 0.20 : 0.08
        return colorScheme == .dark
            ? Color.white.opacity(alpha)
            : Color(rgbHex: SettingsColors.slateInk, opacity: alpha)
    }

    /// 计算当前选中分段滑块背景色。
    private var selectedFill: Color {
        if reducedTransparency {
            return Color(rgbHex: colorScheme == .dark ? SettingsColors.surfaceD.card : SettingsColors.surfaceL.card)
        }
        return colorScheme == .dark ? Color.white.opacity(0.16) : Color.white
    }

    /// 计算当前选中分段滑块描边色。
    private var selectedStroke: Color {
        colorScheme == .dark
            ? Color.white.opacity(0.18)
            : Color(rgbHex: SettingsColors.slateInk, opacity: 0.10)
    }
}
