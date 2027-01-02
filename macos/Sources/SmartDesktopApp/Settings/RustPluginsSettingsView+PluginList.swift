// 扩展 RustPluginsSettingsView 渲染已安装插件列表、可展开可复制错误区与互斥操作按钮行。
import SmartDesktopCore
import SwiftUI

/// 为 RustPluginsSettingsView 扩展已安装插件清单、权限微标签与生命周期操作视图。
extension RustPluginsSettingsView {
    /// 渲染已安装插件列表及顶部「扫描本地插件」「打开插件目录」操作按钮组与语义反馈条。
    var installedPluginsSection: some View {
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
                    .disabled(isAnyPluginOperationBusy)
                }
            }
            if let notice = viewModel.pluginNotice, !notice.isEmpty {
                pluginListNoticeRow(text: notice, isError: viewModel.pluginNoticeIsError)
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

    /// 渲染插件列表上方的翡翠绿成功或珊瑚红错误语义提示行。
    private func pluginListNoticeRow(text: String, isError: Bool) -> some View {
        let color = isError ? SettingsTheme.dangerCoral : SettingsTheme.safeEmerald
        let symbol = isError ? PresetSettingsText.symbolWarningTriangle : PresetSettingsText.symbolCheckCircle
        return HStack(alignment: .top, spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: SettingsMetrics.font.mono, weight: .semibold))
                .foregroundStyle(color)
                .padding(.top, 1)
            Text(text)
                .font(.system(size: SettingsMetrics.font.sub))
                .foregroundStyle(isError ? SettingsTheme.dangerCoral : SettingsTheme.detail)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.leading, SettingsMetrics.section.headerLead)
        .padding(.bottom, 6)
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

    /// 渲染单个已注册 Rust 插件的元数据、状态胶囊、权限标签、可展开错误详情与操作按钮。
    private func pluginRowView(_ plugin: RustPluginSummary) -> some View {
        let isBusy = viewModel.pluginBusyId == plugin.id
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    pluginTitleAndTagsRow(plugin)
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
                pluginErrorDetailsView(pluginId: plugin.id, errorText: errorText)
            }
            pluginActionButtonsRow(plugin, isRowBusy: isBusy)
        }
        .padding(.horizontal, SettingsMetrics.row.hPad)
        .padding(.vertical, SettingsMetrics.row.vPad)
    }

    /// 渲染插件名称、来源、构建方式与执行引擎徽章行。
    private func pluginTitleAndTagsRow(_ plugin: RustPluginSummary) -> some View {
        SettingsFlowLayout(spacing: 6) {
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
    }

    /// 渲染解除三行硬截断、支持文本选择、展开全文与一键复制的插件错误详情区。
    private func pluginErrorDetailsView(pluginId: String, errorText: String) -> some View {
        let isExpanded = expandedErrorPluginIds.contains(pluginId)
        let isCopied = copiedErrorPluginId == pluginId
        return VStack(alignment: .leading, spacing: 4) {
            Text(errorText)
                .font(.system(size: SettingsMetrics.font.mono, design: .monospaced))
                .foregroundStyle(SettingsTheme.dangerCoral)
                .lineLimit(isExpanded ? nil : 3)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
            HStack(spacing: 10) {
                Button(isExpanded ? RustPluginSettingsText.errorCollapseButton : RustPluginSettingsText.errorExpandButton) {
                    if isExpanded {
                        expandedErrorPluginIds.remove(pluginId)
                    } else {
                        expandedErrorPluginIds.insert(pluginId)
                    }
                }
                .buttonStyle(SettingsGlassPillButtonStyle(variant: .link))
                Button(isCopied ? RustPluginSettingsText.errorCopiedButton : RustPluginSettingsText.errorCopyButton) {
                    viewModel.onCopyToClipboard?(errorText)
                    copiedErrorPluginId = pluginId
                }
                .buttonStyle(SettingsGlassPillButtonStyle(variant: .link))
            }
        }
    }

    /// 渲染单插件声明权限的紧凑胶囊标签行。
    private func pluginPermissionTagsRow(_ perms: PluginPermissions) -> some View {
        let labels = permissionLabels(for: perms)
        return SettingsFlowLayout(spacing: 6) {
            ForEach(labels, id: \.self) { label in
                SettingsMicroTag(text: label, tone: .neutral)
            }
        }
    }

    /// 渲染单插件对应的批准蓝宝石主胶囊、启停与带二次确认的移除按钮并在忙态互斥禁用兄弟行。
    private func pluginActionButtonsRow(_ plugin: RustPluginSummary, isRowBusy: Bool) -> some View {
        let disableActions = isAnyPluginOperationBusy
        return HStack(spacing: 8) {
            Text(plugin.id)
                .font(.system(size: SettingsMetrics.font.micro, design: .monospaced))
                .foregroundStyle(SettingsTheme.detail)
            Spacer()
            if isRowBusy {
                ProgressView().controlSize(.small)
            }
            if plugin.approvalState != .approved {
                Button(RustPluginSettingsText.actionApprove) {
                    viewModel.approvePlugin(id: plugin.id)
                }
                .buttonStyle(SettingsGlassPillButtonStyle(variant: .compactProminent))
                .disabled(disableActions || plugin.status == .compileError)
            } else {
                Button(plugin.enabled ? RustPluginSettingsText.actionDisable : RustPluginSettingsText.actionEnable) {
                    viewModel.setPluginEnabled(id: plugin.id, enabled: !plugin.enabled)
                }
                .buttonStyle(SettingsGlassPillButtonStyle(variant: .compactSecondary))
                .disabled(disableActions)
            }
            Button(RustPluginSettingsText.actionRemove) {
                pendingRemovePlugin = plugin
            }
            .buttonStyle(SettingsGlassPillButtonStyle(variant: .compactDestructive))
            .disabled(disableActions)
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
