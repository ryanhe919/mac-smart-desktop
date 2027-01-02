// 渲染导入预览弹窗内的 Rust 插件安全矩阵、强制待批准提示与同名异源码冲突决议卡片。
import SmartDesktopCore
import SwiftUI

/// 展示方案包内全部纯文本 Rust 插件的安全审计结果、权限标签与冲突策略选择器。
struct PresetImportPluginMatrixView: View {
    let plugins: [PresetInspectedPlugin]
    let toolchainAvailable: Bool
    var isLocked: Bool = false
    @Binding var conflictPolicies: [String: PresetPluginConflictPolicy]

    /// 排布强制待批准安全提示、无工具链提示与逐条插件安全状态行。
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SettingsSectionHeader(PresetSettingsText.importPluginsSection)
            pendingApprovalNoticeBanner
            if !toolchainAvailable {
                noToolchainBanner
            }
            SettingsGroupCard {
                ForEach(Array(plugins.enumerated()), id: \.element.id) { index, plugin in
                    pluginRow(plugin)
                    if index < plugins.count - 1 {
                        SettingsInsetDivider(hasIcon: false)
                    }
                }
            }
        }
    }

    /// 渲染外部导入插件一律保持待批准未启用、忽略自动批准开关的强制安全策略提示条。
    private var pendingApprovalNoticeBanner: some View {
        SettingsGlassSurfaceCard(
            padding: 10,
            cornerRadius: SettingsMetrics.glassSurfaceCardRadius,
            tint: SettingsTheme.brewAmber
        ) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: PresetSettingsText.symbolLockShield)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(SettingsTheme.brewAmber)
                Text(PresetSettingsText.importPluginPendingBanner)
                    .font(.system(size: SettingsMetrics.font.mono))
                    .foregroundStyle(SettingsTheme.detail)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// 在本机缺少 Rust 工具链时提示保留源码与 samplePayloads 预览能力。
    private var noToolchainBanner: some View {
        SettingsGlassSurfaceCard(
            padding: 10,
            cornerRadius: SettingsMetrics.glassSurfaceCardRadius,
            tint: SettingsTheme.accentBlue
        ) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: PresetSettingsText.symbolInfoCircle)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(SettingsTheme.accentBlue)
                Text(PresetSettingsText.importPluginNoToolchainBanner)
                    .font(.system(size: SettingsMetrics.font.mono))
                    .foregroundStyle(SettingsTheme.detail)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// 渲染单个待导入 Rust 插件的元信息、权限微标签、审计状态胶囊与同名冲突单选栏。
    private func pluginRow(_ inspected: PresetInspectedPlugin) -> some View {
        let entry = inspected.entry
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 8) {
                SettingsIconBadge(
                    symbol: RustPluginSettingsText.tabSymbol,
                    gradient: SettingsBadgeGradient(RustPluginSettingsText.tabGradient),
                    size: .row
                )
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(entry.name)
                            .font(.system(size: SettingsMetrics.font.body, weight: .semibold))
                            .foregroundStyle(SettingsTheme.ink)
                        Text(entry.id)
                            .font(.system(size: SettingsMetrics.font.micro, design: .monospaced))
                            .foregroundStyle(SettingsTheme.detail)
                    }
                    Text(entry.description)
                        .font(.system(size: SettingsMetrics.font.mono))
                        .foregroundStyle(SettingsTheme.detail)
                        .lineLimit(2)
                }
                Spacer()
                pluginStatusPill(for: inspected)
            }
            permissionBadgesRow(for: entry.permissions)
            if case let .blocked(reasons) = inspected.auditStatus {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(reasons, id: \.self) { reason in
                        Text("• \(reason)")
                            .font(.system(size: SettingsMetrics.font.micro))
                            .foregroundStyle(SettingsTheme.dangerCoral)
                    }
                }
            } else if case .conflictDifferentSource = inspected.localState {
                conflictPolicyPicker(for: entry.id)
            }
        }
        .padding(.horizontal, SettingsMetrics.row.hPad)
        .padding(.vertical, 10)
    }

    /// 按审计结果与本地同名状态渲染高对比语义胶囊。
    private func pluginStatusPill(for inspected: PresetInspectedPlugin) -> some View {
        if !inspected.auditStatus.isPassed {
            return StatusPillBadge(text: PresetSettingsText.importPluginStatusBlocked, tone: .danger)
        }
        switch inspected.localState {
        case .newPlugin:
            return StatusPillBadge(text: PresetSettingsText.importPluginStatusNew, tone: .warning)
        case .sameHashReuse:
            return StatusPillBadge(text: PresetSettingsText.importPluginStatusReuse, tone: .granted)
        case .conflictDifferentSource:
            return StatusPillBadge(text: PresetSettingsText.importPluginStatusConflict, tone: .warning)
        }
    }

    /// 渲染单条插件声明的四类系统权限紧凑微标签行。
    private func permissionBadgesRow(for permissions: PluginPermissions) -> some View {
        let tags = permissionLabels(for: permissions)
        return HStack(spacing: 6) {
            ForEach(tags, id: \.self) { tag in
                SettingsMicroTag(text: tag, tone: .neutral)
            }
        }
    }

    /// 为存在同名异源码冲突的插件渲染「保留本地版本 / 备份快照后覆盖」胶囊分段选择器。
    private func conflictPolicyPicker(for pluginId: String) -> some View {
        let binding = Binding<PresetPluginConflictPolicy>(
            get: { conflictPolicies[pluginId] ?? .keepLocal },
            set: { conflictPolicies[pluginId] = $0 }
        )
        return HStack {
            Text(PresetSettingsText.importConflictPolicyLabel)
                .font(.system(size: SettingsMetrics.font.mono, weight: .medium))
                .foregroundStyle(SettingsTheme.detail)
            Spacer()
            SettingsGlassSegmentedBar(
                selection: binding,
                options: PresetPluginConflictPolicy.allCases,
                title: { policy in
                    policy == .keepLocal
                        ? PresetSettingsText.importPluginPolicyKeep
                        : PresetSettingsText.importPluginPolicyOverwrite
                }
            )
            .disabled(isLocked)
            .opacity(isLocked ? 0.6 : 1.0)
        }
    }

    /// 提取插件权限清单对应的中文微标签数组。
    private func permissionLabels(for permissions: PluginPermissions) -> [String] {
        var labels: [String] = []
        if permissions.readSystemMetrics {
            labels.append(RustPluginSettingsText.permMetrics)
        }
        if !permissions.readFilesystemPaths.isEmpty {
            labels.append("\(RustPluginSettingsText.permFilesystem) (\(permissions.readFilesystemPaths.count))")
        }
        if permissions.networkLocalhost {
            labels.append(RustPluginSettingsText.permLocalhost)
        }
        if permissions.spawnSubprocess {
            labels.append(RustPluginSettingsText.permSubprocess)
        }
        if labels.isEmpty {
            labels.append(RustPluginSettingsText.permNone)
        }
        return labels
    }
}
