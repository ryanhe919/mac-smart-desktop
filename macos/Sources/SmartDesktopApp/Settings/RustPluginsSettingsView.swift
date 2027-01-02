// 渲染原生设置窗口的「Rust 插件」分页主体、工具链管理卡、破坏性操作二次确认与授权策略。
import SmartDesktopCore
import SwiftUI

/// 渲染遵循 OhMyMac 液态玻璃分组卡片规范的 Rust 插件与工具链管理视图。
struct RustPluginsSettingsView: View {
    let viewModel: SettingsViewModel

    @State var pendingRemovePlugin: RustPluginSummary?
    @State var isConfirmingCleanCache: Bool = false
    @State var expandedErrorPluginIds: Set<String> = []
    @State var copiedErrorPluginId: String?
    @Environment(\.sdReducedTransparency) private var reducedTransparency

    /// 按工具链状态、授权策略与已安装插件列表三段式排布设置详情并挂载破坏性操作二次确认。
    var body: some View {
        VStack(alignment: .leading, spacing: SettingsMetrics.section.gap) {
            toolchainSection
            approvalPolicySection
            installedPluginsSection
        }
        .alert(
            pendingRemovePlugin.map { String(format: RustPluginSettingsText.removeConfirmTitleFormat, $0.name) } ?? "",
            isPresented: Binding(
                get: { pendingRemovePlugin != nil },
                set: { if !$0 { pendingRemovePlugin = nil } }
            ),
            presenting: pendingRemovePlugin
        ) { target in
            Button(SettingsText.cancelButton, role: .cancel) {
                pendingRemovePlugin = nil
            }
            Button(RustPluginSettingsText.removeConfirmAction, role: .destructive) {
                viewModel.removePlugin(id: target.id)
                pendingRemovePlugin = nil
            }
        } message: { _ in
            Text(RustPluginSettingsText.removeConfirmMessage)
        }
        .alert(RustPluginSettingsText.cleanCacheConfirmTitle, isPresented: $isConfirmingCleanCache) {
            Button(SettingsText.cancelButton, role: .cancel) {}
            Button(RustPluginSettingsText.cleanCacheConfirmAction, role: .destructive) {
                viewModel.cleanManagedToolchainCache()
            }
        } message: {
            Text(RustPluginSettingsText.cleanCacheConfirmMessage)
        }
    }

    /// 返回当前是否存在任意工具链或插件忙态操作以便互斥禁用按钮。
    var isAnyPluginOperationBusy: Bool {
        viewModel.pluginBusyId != nil
            || viewModel.isScanningPlugins
            || viewModel.isRedetectingToolchain
            || viewModel.isCleaningManagedToolchain
    }

    /// 渲染本机 Rust 工具链来源徽章、可用态、就近提示、诊断提示、托管磁盘占用与重新探测操作卡片。
    private var toolchainSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsSectionHeader(RustPluginSettingsText.toolchainSection) {
                Button {
                    viewModel.redetectRustToolchain()
                } label: {
                    Label(
                        viewModel.isRedetectingToolchain
                            ? RustPluginSettingsText.toolchainRedetectingButton
                            : RustPluginSettingsText.toolchainRedetectButton,
                        systemImage: "arrow.clockwise"
                    )
                }
                .buttonStyle(SettingsGlassPillButtonStyle(variant: .compactSecondary))
                .disabled(isAnyPluginOperationBusy)
            }
            SettingsGroupCard {
                VStack(alignment: .leading, spacing: 0) {
                    toolchainHeaderRow
                    if let notice = viewModel.toolchainNotice, !notice.isEmpty {
                        SettingsInsetDivider(hasIcon: false)
                        inlineNoticeBannerRow(text: notice, isError: viewModel.toolchainNoticeIsError)
                    }
                    if let diagnostic = viewModel.rustToolchain.diagnostic, !diagnostic.isEmpty {
                        SettingsInsetDivider(hasIcon: false)
                        toolchainDiagnosticRow(diagnostic)
                    }
                    SettingsInsetDivider(hasIcon: false)
                    if viewModel.rustToolchain.available {
                        toolchainVersionRow(
                            label: RustPluginSettingsText.rustcLabel,
                            version: viewModel.rustToolchain.rustcVersion,
                            path: viewModel.rustToolchain.rustcPath
                        )
                        SettingsInsetDivider(hasIcon: false)
                        toolchainVersionRow(
                            label: RustPluginSettingsText.cargoLabel,
                            version: viewModel.rustToolchain.cargoVersion,
                            path: viewModel.rustToolchain.cargoPath
                        )
                    } else {
                        missingToolchainInstallRow
                    }
                    SettingsInsetDivider(hasIcon: false)
                    managedToolchainCacheRow
                }
            }
        }
    }

    /// 渲染工具链总览状态行、来源层级微标签徽章、WASM 沙箱就绪微标签与语义状态胶囊。
    private var toolchainHeaderRow: some View {
        let ready = viewModel.rustToolchain.available
        let sourceBadge = toolchainSourceBadge(for: viewModel.rustToolchain)
        let wasmReady = viewModel.rustToolchain.wasmTargetAvailable == true
        return SettingsRow(
            iconSymbol: RustPluginSettingsText.tabSymbol,
            iconGradient: SettingsBadgeGradient(RustPluginSettingsText.tabGradient),
            title: ready ? RustPluginSettingsText.toolchainReadyTitle : RustPluginSettingsText.toolchainMissingTitle,
            microTag: sourceBadge.label,
            microTagTone: sourceBadge.tone
        ) {
            HStack(spacing: 6) {
                if wasmReady {
                    SettingsMicroTag(text: RustPluginSettingsText.toolchainWasmReadyTag, tone: .granted)
                }
                StatusPillBadge(
                    text: ready ? RustPluginSettingsText.toolchainReadyPill : RustPluginSettingsText.toolchainMissingPill,
                    tone: ready ? .granted : .warning
                )
            }
        }
    }

    /// 渲染工具链操作结果的语义化翡翠绿或珊瑚红内联反馈行。
    func inlineNoticeBannerRow(text: String, isError: Bool) -> some View {
        let color = isError ? SettingsTheme.dangerCoral : SettingsTheme.safeEmerald
        let symbol = isError ? PresetSettingsText.symbolWarningTriangle : PresetSettingsText.symbolCheckCircle
        return HStack(alignment: .top, spacing: 7) {
            Image(systemName: symbol)
                .font(.system(size: SettingsMetrics.font.mono, weight: .semibold))
                .foregroundStyle(color)
                .padding(.top, 1)
            Text(text)
                .font(.system(size: SettingsMetrics.font.sub))
                .foregroundStyle(isError ? SettingsTheme.dangerCoral : SettingsTheme.ink)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, SettingsMetrics.row.hPad)
        .padding(.vertical, SettingsMetrics.row.vPad)
    }

    /// 渲染工具链缺失链接器或不可用时的结构化诊断警告行。
    private func toolchainDiagnosticRow(_ diagnostic: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: RustPluginSettingsText.toolchainDiagnosticSymbol)
                .font(.system(size: SettingsMetrics.font.sub, weight: .semibold))
                .foregroundStyle(SettingsTheme.brewAmber)
                .padding(.top, 1)
            Text(diagnostic)
                .font(.system(size: SettingsMetrics.font.sub))
                .foregroundStyle(SettingsTheme.ink)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, SettingsMetrics.row.hPad)
        .padding(.vertical, SettingsMetrics.cardPad.compactV)
    }

    /// 渲染本地托管工具链与共享 Cargo 缓存的磁盘占用明细及带二次确认的一键清理按钮行。
    private var managedToolchainCacheRow: some View {
        let hasCachedBytes = viewModel.managedToolchainDiskUsageBytes > 0
        return SettingsRow(
            iconSymbol: nil,
            iconGradient: nil,
            title: RustPluginSettingsText.toolchainManagedCacheTitle,
            subtitle: viewModel.formattedManagedToolchainDiskUsage,
            subtitleMonospaced: true
        ) {
            Button(
                viewModel.isCleaningManagedToolchain
                    ? RustPluginSettingsText.toolchainCleaningCacheButton
                    : RustPluginSettingsText.toolchainCleanCacheButton
            ) {
                isConfirmingCleanCache = true
            }
            .buttonStyle(SettingsGlassPillButtonStyle(variant: .compactDestructive))
            .disabled(!hasCachedBytes || isAnyPluginOperationBusy)
        }
    }

    /// 将当前工具链解析层级与可用状态映射为中文来源徽章文案与语义配色档位。
    private func toolchainSourceBadge(for status: RustToolchainStatus) -> (label: String, tone: StatusPillTone) {
        guard status.available else {
            return (RustPluginSettingsText.toolchainSourceUnavailable, .warning)
        }
        switch status.source {
        case .bundled:
            return (RustPluginSettingsText.toolchainSourceBundled, .granted)
        case .managed:
            return (RustPluginSettingsText.toolchainSourceManaged, .granted)
        case .custom:
            return (RustPluginSettingsText.toolchainSourceCustom, .neutral)
        case .system, .some(.none), nil:
            return (RustPluginSettingsText.toolchainSourceSystem, .neutral)
        }
    }

    /// 渲染单行 rustc 或 cargo 版本横幅与缩写路径。
    private func toolchainVersionRow(label: String, version: String?, path: String?) -> some View {
        SettingsRow(
            iconSymbol: nil,
            iconGradient: nil,
            title: label,
            subtitle: path.map { viewModel.abbreviatedHomePath($0) } ?? RustPluginSettingsText.notDetected,
            subtitleMonospaced: true
        ) {
            Text(version ?? RustPluginSettingsText.notDetected)
                .font(.system(size: SettingsMetrics.font.mono, design: .monospaced))
                .foregroundStyle(SettingsTheme.detail)
                .lineLimit(1)
        }
    }

    /// 渲染未检测到 rustc 时的无侵入说明、field 柔底等宽安装命令块与一键复制按钮。
    private var missingToolchainInstallRow: some View {
        let boxShape = RoundedRectangle(cornerRadius: SettingsMetrics.commandBoxCornerRadius, style: .continuous)
        let copied = viewModel.isInstallHintCopied
        return VStack(alignment: .leading, spacing: 10) {
            Text(RustPluginSettingsText.toolchainMissingHint)
                .font(.system(size: SettingsMetrics.font.sub))
                .foregroundStyle(SettingsTheme.detail)
            HStack(spacing: 10) {
                Text(viewModel.rustToolchain.installHint)
                    .font(.system(size: SettingsMetrics.font.mono, design: .monospaced))
                    .foregroundStyle(SettingsTheme.ink)
                    .textSelection(.enabled)
                    .lineLimit(2)
                Spacer(minLength: 8)
                Button {
                    viewModel.copyRustInstallHint()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: copied ? "checkmark.circle.fill" : "doc.on.doc")
                            .foregroundStyle(copied ? SettingsTheme.safeEmerald : SettingsTheme.ink)
                        Text(copied ? RustPluginSettingsText.copiedInstallCmd : RustPluginSettingsText.copyInstallCmd)
                    }
                }
                .buttonStyle(SettingsGlassPillButtonStyle(variant: .compactSecondary))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(reducedTransparency ? SettingsTheme.field : SettingsTheme.soft, in: boxShape)
            .overlay(boxShape.strokeBorder(SettingsTheme.edge, lineWidth: SettingsMetrics.divider.thickness))
        }
        .padding(.horizontal, SettingsMetrics.row.hPad)
        .padding(.vertical, SettingsMetrics.cardPad.compactV)
    }

    /// 渲染开发者自动批准开关与安全边界说明卡片。
    private var approvalPolicySection: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsSectionHeader(RustPluginSettingsText.policySection)
            SettingsGroupCard {
                SettingsRow(
                    iconSymbol: "checkmark.shield.fill",
                    iconGradient: SettingsBadgeGradient(SettingsColors.grads.perm),
                    title: RustPluginSettingsText.autoApproveTitle,
                    microTag: RustPluginSettingsText.autoApproveWarningTag,
                    microTagTone: .warning,
                    subtitle: RustPluginSettingsText.autoApproveSubtitle
                ) {
                    Toggle(
                        RustPluginSettingsText.autoApproveTitle,
                        isOn: Binding(
                            get: { viewModel.preferences.autoApproveAIPlugins },
                            set: { viewModel.setAutoApproveAIPlugins($0) }
                        )
                    )
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
                }
            }
        }
    }
}
