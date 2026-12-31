// 渲染原生设置窗口的「Rust 插件」分页，展示工具链状态、自动批准开关与插件管理列表。
import SmartDesktopCore
import SwiftUI

/// 渲染遵循 OhMyMac 液态玻璃分组卡片规范的 Rust 插件与工具链管理视图。
struct RustPluginsSettingsView: View {
    let viewModel: SettingsViewModel

    @Environment(\.sdReducedTransparency) private var reducedTransparency

    /// 按工具链状态、授权策略与已安装插件列表三段式排布设置详情内容。
    var body: some View {
        VStack(alignment: .leading, spacing: SettingsMetrics.section.gap) {
            toolchainSection
            approvalPolicySection
            installedPluginsSection
        }
    }

    /// 渲染本机 Rust 工具链来源徽章、可用态、诊断提示、托管磁盘占用与重新探测操作卡片。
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
                .disabled(viewModel.isRedetectingToolchain)
            }
            SettingsGroupCard {
                VStack(alignment: .leading, spacing: 0) {
                    toolchainHeaderRow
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

    /// 渲染本地托管工具链与共享 Cargo 缓存的磁盘占用明细及一键清理按钮行。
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
                viewModel.cleanManagedToolchainCache()
            }
            .buttonStyle(SettingsGlassPillButtonStyle(variant: .compactDestructive))
            .disabled(!hasCachedBytes || viewModel.isCleaningManagedToolchain)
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
                        "",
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

    /// 渲染已安装插件列表及顶部「扫描本地插件」「打开插件目录」操作按钮组。
    private var installedPluginsSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsSectionHeader(RustPluginSettingsText.listSection) {
                HStack(spacing: 6) {
                    Button {
                        viewModel.openPluginsDirectory()
                    } label: {
                        Label(RustPluginSettingsText.openDirButton, systemImage: "folder")
                    }
                    .buttonStyle(SettingsGlassPillButtonStyle(variant: .compactSecondary))
                    Button {
                        viewModel.scanLocalPlugins()
                    } label: {
                        Label(
                            viewModel.isScanningPlugins
                                ? RustPluginSettingsText.scanningButton
                                : RustPluginSettingsText.scanButton,
                            systemImage: "arrow.clockwise"
                        )
                    }
                    .buttonStyle(SettingsGlassPillButtonStyle(variant: .compactSecondary))
                    .disabled(viewModel.isScanningPlugins)
                }
            }
            if let notice = viewModel.pluginNotice {
                Text(notice)
                    .font(.system(size: SettingsMetrics.font.sub))
                    .foregroundStyle(SettingsTheme.detail)
                    .padding(.leading, SettingsMetrics.section.headerLead)
                    .padding(.bottom, 6)
            }
            SettingsGroupCard {
                if viewModel.rustPlugins.isEmpty {
                    emptyPluginsView
                } else {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(viewModel.rustPlugins.enumerated()), id: \.element.id) { index, plugin in
                            if index > 0 {
                                SettingsInsetDivider(hasIcon: false)
                            }
                            pluginRowView(plugin)
                        }
                    }
                }
            }
        }
    }

    /// 渲染暂无插件时的居中微染玻璃气泡瓦片与引导空态视图。
    private var emptyPluginsView: some View {
        VStack(spacing: 8) {
            SettingsHeroIconTile(symbol: RustPluginSettingsText.tabSymbol, tint: SettingsTheme.brewAmber)
            Text(RustPluginSettingsText.emptyTitle)
                .font(.system(size: SettingsMetrics.font.body, weight: .semibold))
                .foregroundStyle(SettingsTheme.ink)
            Text(RustPluginSettingsText.emptySubtitle)
                .font(.system(size: SettingsMetrics.font.sub))
                .foregroundStyle(SettingsTheme.detail)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 460)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, SettingsMetrics.cardPad.emptyV)
        .padding(.horizontal, SettingsMetrics.row.hPad)
    }

    /// 渲染单个已注册 Rust 插件的元数据、状态胶囊、权限标签、错误信息与操作按钮。
    private func pluginRowView(_ plugin: RustPluginSummary) -> some View {
        let isBusy = viewModel.pluginBusyId == plugin.id
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(plugin.name)
                            .font(.system(size: SettingsMetrics.font.body, weight: .semibold))
                            .foregroundStyle(SettingsTheme.ink)
                            .lineLimit(1)
                        SettingsMicroTag(
                            text: plugin.source == .aiGenerated
                                ? RustPluginSettingsText.sourceAI
                                : RustPluginSettingsText.sourceLocal,
                            tone: plugin.source == .aiGenerated ? .neutral : .muted
                        )
                        SettingsMicroTag(
                            text: plugin.buildKind == .rustcSingle
                                ? RustPluginSettingsText.buildRustc
                                : RustPluginSettingsText.buildCargo,
                            tone: .muted
                        )
                        if let engine = plugin.executionEngine {
                            SettingsMicroTag(
                                text: engine == .wasm
                                    ? RustPluginSettingsText.engineWasmBadge
                                    : RustPluginSettingsText.engineNativeBadge,
                                tone: engine == .wasm ? .granted : .neutral
                            )
                        }
                    }
                    Text(plugin.description)
                        .font(.system(size: SettingsMetrics.font.sub))
                        .foregroundStyle(SettingsTheme.detail)
                        .lineLimit(2)
                }
                Spacer(minLength: 8)
                statusBadge(for: plugin.status)
            }
            pluginPermissionTagsRow(plugin.permissions)
            if let errorText = plugin.lastError, !errorText.isEmpty {
                Text(errorText)
                    .font(.system(size: SettingsMetrics.font.mono, design: .monospaced))
                    .foregroundStyle(SettingsTheme.dangerCoral)
                    .lineLimit(3)
            }
            pluginActionButtonsRow(plugin, isBusy: isBusy)
        }
        .padding(.horizontal, SettingsMetrics.row.hPad)
        .padding(.vertical, SettingsMetrics.row.vPad)
    }

    /// 渲染单插件声明权限的紧凑胶囊标签行。
    private func pluginPermissionTagsRow(_ perms: PluginPermissions) -> some View {
        let labels = permissionLabels(for: perms)
        return HStack(spacing: 6) {
            ForEach(labels, id: \.self) { label in
                SettingsMicroTag(text: label, tone: .neutral)
            }
            Spacer(minLength: 0)
        }
    }

    /// 渲染单插件对应的批准蓝宝石主胶囊、启停与移除快捷操作按钮行。
    private func pluginActionButtonsRow(_ plugin: RustPluginSummary, isBusy: Bool) -> some View {
        HStack(spacing: 8) {
            Text(plugin.id)
                .font(.system(size: SettingsMetrics.font.micro, design: .monospaced))
                .foregroundStyle(SettingsTheme.detail)
            Spacer()
            if plugin.approvalState != .approved {
                Button(RustPluginSettingsText.actionApprove) {
                    viewModel.approvePlugin(id: plugin.id)
                }
                .buttonStyle(SettingsGlassPillButtonStyle(variant: .compactProminent))
                .disabled(isBusy || plugin.status == .compileError)
            } else {
                Button(plugin.enabled ? RustPluginSettingsText.actionDisable : RustPluginSettingsText.actionEnable) {
                    viewModel.setPluginEnabled(id: plugin.id, enabled: !plugin.enabled)
                }
                .buttonStyle(SettingsGlassPillButtonStyle(variant: .compactSecondary))
                .disabled(isBusy)
            }
            Button(RustPluginSettingsText.actionRemove) {
                viewModel.removePlugin(id: plugin.id)
            }
            .buttonStyle(SettingsGlassPillButtonStyle(variant: .compactDestructive))
            .disabled(isBusy)
        }
    }

    /// 将插件运行态映射为语义状态胶囊视图。
    private func statusBadge(for status: PluginRuntimeStatus) -> some View {
        switch status {
        case .pendingApproval:
            StatusPillBadge(text: RustPluginSettingsText.statusPending, tone: .warning)
        case .running:
            StatusPillBadge(text: RustPluginSettingsText.statusRunning, tone: .granted)
        case .stopped:
            StatusPillBadge(text: RustPluginSettingsText.statusStopped, tone: .neutral)
        case .compileError:
            StatusPillBadge(text: RustPluginSettingsText.statusCompileError, tone: .danger)
        case .runtimeError:
            StatusPillBadge(text: RustPluginSettingsText.statusRuntimeError, tone: .danger)
        }
    }

    /// 将声明的 PluginPermissions 转换为面向用户展示的中文权限胶囊列表。
    private func permissionLabels(for perms: PluginPermissions) -> [String] {
        var labels: [String] = []
        if perms.readSystemMetrics {
            labels.append(RustPluginSettingsText.permMetrics)
        }
        if !perms.readFilesystemPaths.isEmpty {
            labels.append("\(RustPluginSettingsText.permFilesystem) (\(perms.readFilesystemPaths.count))")
        }
        if perms.networkLocalhost {
            labels.append(RustPluginSettingsText.permLocalhost)
        }
        if perms.spawnSubprocess {
            labels.append(RustPluginSettingsText.permSubprocess)
        }
        if labels.isEmpty {
            labels.append(RustPluginSettingsText.permNone)
        }
        return labels
    }
}
