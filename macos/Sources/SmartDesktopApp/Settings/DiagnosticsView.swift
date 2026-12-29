// 渲染开发者诊断设置分页，实时展示采集器健康、脱敏 Bridge 消息、LLM 路由与排版决策。
import SmartDesktopCore
import SwiftUI

/// 渲染 SmartDesktop 开发者可观测性诊断面板并支持刷新与一键复制脱敏排查摘要。
struct DiagnosticsView: View {
    let viewModel: SettingsViewModel

    /// 纵向排布操作栏与五组 Apple Liquid Glass 诊断状态卡片。
    var body: some View {
        VStack(alignment: .leading, spacing: AppConstants.settingsSectionSpacing) {
            actionBar
            collectorsCard
            visualReviewsCard
            bridgeCard
            llmCard
            layoutCard
        }
        .onAppear {
            viewModel.refreshDiagnostics()
        }
    }

    /// 渲染诊断面板顶部刷新、复制脱敏摘要按钮及操作反馈提示行。
    private var actionBar: some View {
        VStack(alignment: .leading, spacing: AppConstants.settingsAISmallSpacing) {
            HStack(spacing: AppConstants.settingsRowSpacing) {
                Button(AppConstants.diagnosticsRefreshButton) {
                    viewModel.refreshDiagnostics()
                }
                .controlSize(.small)
                Button(AppConstants.diagnosticsCopySummaryButton) {
                    viewModel.copyRedactedDiagnosticsSummary()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                Spacer()
            }
            if let notice = viewModel.diagnosticsNotice {
                Text(notice)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    /// 渲染全部本地感知采集器启用状态、最近刷新时间与条目数的诊断卡片。
    private var collectorsCard: some View {
        VStack(alignment: .leading, spacing: AppConstants.settingsRowSpacing) {
            Text(AppConstants.diagnosticsSectionCollectors)
                .font(.headline)
            if viewModel.diagnostics.collectors.isEmpty {
                emptyHintText
            } else {
                ForEach(viewModel.diagnostics.collectors) { item in
                    collectorRow(item)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(SettingsGlassCardModifier())
    }

    /// 渲染最近五十条不含敏感载荷的双向 Bridge 通信记录卡片。
    private var bridgeCard: some View {
        VStack(alignment: .leading, spacing: AppConstants.settingsRowSpacing) {
            Text(AppConstants.diagnosticsSectionBridge)
                .font(.headline)
            if viewModel.diagnostics.bridgeMessages.isEmpty {
                emptyHintText
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: AppConstants.settingsAISmallSpacing) {
                        ForEach(Array(viewModel.diagnostics.bridgeMessages.reversed())) { entry in
                            bridgeRow(entry)
                        }
                    }
                }
                .frame(maxHeight: AppConstants.diagnosticsListMaxHeight)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(SettingsGlassCardModifier())
    }

    /// 渲染最近三十条四通道大模型路由命中、降级切换与响应耗时卡片。
    private var llmCard: some View {
        VStack(alignment: .leading, spacing: AppConstants.settingsRowSpacing) {
            Text(AppConstants.diagnosticsSectionLLM)
                .font(.headline)
            if viewModel.diagnostics.llmRoutes.isEmpty {
                emptyHintText
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: AppConstants.settingsAISmallSpacing) {
                        ForEach(Array(viewModel.diagnostics.llmRoutes.reversed())) { entry in
                            llmRouteRow(entry)
                        }
                    }
                }
                .frame(maxHeight: AppConstants.diagnosticsListMaxHeight)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(SettingsGlassCardModifier())
    }

    /// 渲染最近二十条 AI 布局与组件可视化审校评分、轮次、通道与精炼结论卡片。
    private var visualReviewsCard: some View {
        VStack(alignment: .leading, spacing: AppConstants.settingsRowSpacing) {
            Text(AppConstants.diagnosticsSectionVisualReviews)
                .font(.headline)
            if viewModel.diagnostics.visualReviews.isEmpty {
                emptyHintText
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: AppConstants.settingsRowSpacing) {
                        ForEach(Array(viewModel.diagnostics.visualReviews.reversed())) { entry in
                            visualReviewRow(entry)
                        }
                    }
                }
                .frame(maxHeight: AppConstants.diagnosticsListMaxHeight)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(SettingsGlassCardModifier())
    }

    /// 渲染最近三十条 AutoPlanner 与 LayoutSolver 决策日志卡片。
    private var layoutCard: some View {
        VStack(alignment: .leading, spacing: AppConstants.settingsRowSpacing) {
            Text(AppConstants.diagnosticsSectionLayout)
                .font(.headline)
            if viewModel.diagnostics.layoutDecisions.isEmpty {
                emptyHintText
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: AppConstants.settingsAISmallSpacing) {
                        ForEach(Array(viewModel.diagnostics.layoutDecisions.reversed())) { entry in
                            layoutDecisionRow(entry)
                        }
                    }
                }
                .frame(maxHeight: AppConstants.diagnosticsListMaxHeight)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(SettingsGlassCardModifier())
    }

    /// 渲染单个采集器健康状态圆点、标识、条数与最近刷新时刻行。
    private func collectorRow(_ item: CollectorHealthSnapshot) -> some View {
        HStack(spacing: AppConstants.settingsRowSpacing) {
            Circle()
                .fill(collectorStatusColor(item.status))
                .frame(width: AppConstants.settingsAIHealthDotSize, height: AppConstants.settingsAIHealthDotSize)
            Text(item.collectorId)
                .font(.system(.caption, design: .monospaced))
            Spacer()
            Text("\(item.itemCount) · \(formatTimestamp(item.lastRefreshMs))")
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(.secondary)
        }
    }

    /// 渲染单条脱敏 Bridge 通信方向、类型、方法或主题名与耗时行。
    private func bridgeRow(_ entry: BridgeMessageLogEntry) -> some View {
        let durationText = entry.durationMs.map { "\($0)ms" } ?? "-"
        return HStack(spacing: AppConstants.settingsAISmallSpacing) {
            Circle()
                .fill(entry.ok ? Color.green : Color.red)
                .frame(width: AppConstants.settingsAIHealthDotSize, height: AppConstants.settingsAIHealthDotSize)
            Text(entry.direction.rawValue.uppercased())
                .font(.system(.caption2, design: .monospaced).weight(.semibold))
                .foregroundStyle(.secondary)
            Text(entry.name)
                .font(.system(.caption, design: .monospaced))
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer()
            Text("\(entry.kind) · \(durationText)")
                .font(.system(.caption2, design: .monospaced))
                .foregroundStyle(.secondary)
        }
    }

    /// 渲染单条大模型路由任务、提供者、降级标记与毫秒耗时行。
    private func llmRouteRow(_ entry: LLMRoutingLogEntry) -> some View {
        let routeTag = entry.usedFallback ? AppConstants.diagnosticsFallbackTag : AppConstants.diagnosticsPrimaryTag
        return HStack(spacing: AppConstants.settingsAISmallSpacing) {
            Circle()
                .fill(entry.succeeded ? Color.green : Color.orange)
                .frame(width: AppConstants.settingsAIHealthDotSize, height: AppConstants.settingsAIHealthDotSize)
            Text("\(entry.taskKind) → \(entry.providerId)")
                .font(.system(.caption, design: .monospaced))
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer()
            Text("\(routeTag) · \(entry.durationMs)ms")
                .font(.system(.caption2, design: .monospaced))
                .foregroundStyle(.secondary)
        }
    }

    /// 渲染单条可视化审校的绿琥珀得分徽章、轮次、通道与精炼审校结论行。
    private func visualReviewRow(_ entry: VisualReviewLogEntry) -> some View {
        let badgeColor = entry.passed ? Color.green : Color.orange
        let scoreText = String(format: AppConstants.diagnosticsVisualScoreFormat, entry.overallScore)
        let roundsText = String(format: AppConstants.diagnosticsVisualRoundsFormat, entry.rounds)
        let visionText = entry.visionScore.map(String.init) ?? "-"
        let breakdown = String(format: AppConstants.diagnosticsVisualBreakdownFormat, entry.geometryScore, visionText)
        return VStack(alignment: .leading, spacing: AppConstants.diagnosticsRowDetailSpacing) {
            HStack(spacing: AppConstants.settingsAISmallSpacing) {
                Text(scoreText)
                    .font(.system(.caption2, design: .monospaced).weight(.semibold))
                    .foregroundStyle(badgeColor)
                    .padding(.horizontal, AppConstants.settingsAIBadgeHorizontalPadding)
                    .padding(.vertical, AppConstants.settingsAIBadgeVerticalPadding)
                    .background(badgeColor.opacity(AppConstants.diagnosticsVisualBadgeOpacity), in: Capsule())
                Text(entry.target)
                    .font(.system(.caption, design: .monospaced).weight(.medium))
                    .lineLimit(1)
                Text("\(roundsText) · \(entry.providerUsed)")
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer()
                Text(formatTimestamp(entry.timestampMs))
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
            Text("\(breakdown) — \(entry.summary)")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(AppConstants.diagnosticsSummaryLineLimit)
        }
    }

    /// 渲染单条自动规划触发原因、时间与结构化摘要行。
    private func layoutDecisionRow(_ entry: LayoutDecisionLogEntry) -> some View {
        VStack(alignment: .leading, spacing: AppConstants.diagnosticsRowDetailSpacing) {
            HStack {
                Text(entry.trigger)
                    .font(.system(.caption, design: .monospaced).weight(.medium))
                Spacer()
                Text(formatTimestamp(entry.timestampMs))
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
            Text(entry.summary)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
    }

    /// 渲染诊断分区无数据时的统一次要占位文本。
    private var emptyHintText: some View {
        Text(AppConstants.diagnosticsEmptyHint)
            .font(.footnote)
            .foregroundStyle(.secondary)
    }

    /// 将采集器健康状态枚举映射为对应的状态指示圆点颜色。
    private func collectorStatusColor(_ status: CollectorHealthStatus) -> Color {
        switch status {
        case .running:
            .green
        case .paused:
            .orange
        case .disabled:
            .secondary
        case .error:
            .red
        }
    }

    /// 将可选毫秒时间戳格式化为等宽短时间文本，空值返回短横线占位。
    private func formatTimestamp(_ timestampMs: Int64?) -> String {
        guard let timestampMs, timestampMs > 0 else {
            return "-"
        }
        let date = Date(timeIntervalSince1970: Double(timestampMs) / CoreConstants.millisecondsPerSecond)
        let formatter = DateFormatter()
        formatter.dateFormat = AppConstants.diagnosticsTimeFormat
        return formatter.string(from: date)
    }
}
