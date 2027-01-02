// 扩展 OnboardingView 渲染工作区选择、四通道 AI 单选配置与实时系统权限三步详情内容。
import SmartDesktopCore
import SmartDesktopLLM
import SwiftUI

/// 为 OnboardingView 扩展工作区目录、AI 通道单选与关键权限状态三步配置卡片视图。
extension OnboardingView {
    /// 渲染第一步工作区目录授权与默认代码编辑器 MacGroup 配置卡片组。
    var workspaceStepContent: some View {
        VStack(alignment: .leading, spacing: SettingsMetrics.section.gap) {
            SettingsGroupCard {
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text(AppConstants.settingsSectionWorkspace)
                            .font(.system(size: SettingsMetrics.sectionTitleSize, weight: .semibold))
                            .foregroundStyle(SettingsTheme.ink)
                        Spacer()
                        Button(AppConstants.settingsWorkspaceAddButton) {
                            viewModel.onPickWorkspaceDirectories?()
                        }
                        .buttonStyle(SettingsGlassPillButtonStyle(variant: .compactProminent))
                    }
                    .padding(.horizontal, SettingsMetrics.row.hPad)
                    .padding(.vertical, SettingsMetrics.cardPad.compactV)
                    SettingsInsetDivider(hasIcon: false)
                    workspaceListContent
                }
            }

            SettingsGroupCard {
                HStack(spacing: SettingsMetrics.row.iconGap) {
                    Text(AppConstants.settingsSectionEditor)
                        .font(.system(size: SettingsMetrics.font.body, weight: .medium))
                        .foregroundStyle(SettingsTheme.ink)
                    Spacer()
                    Picker(AppConstants.settingsSectionEditor, selection: editorBinding) {
                        ForEach(AppConstants.settingsEditorOptions, id: \.id) { option in
                            Text(option.label).tag(option.id)
                        }
                    }
                    .labelsHidden()
                    .frame(width: SettingsMetrics.ctrl.editorW)
                }
                .padding(.horizontal, SettingsMetrics.row.hPad)
                .padding(.vertical, SettingsMetrics.cardPad.compactV)
            }
        }
    }

    /// 渲染第二步四通道单选卡片、CLI 自动探测、加载态连通检测与直达 AI 设置快捷入口。
    var aiStepContent: some View {
        let columns = [
            GridItem(.flexible(), spacing: SettingsMetrics.grid.gap),
            GridItem(.flexible(), spacing: SettingsMetrics.grid.gap),
        ]
        return VStack(alignment: .leading, spacing: SettingsMetrics.section.gap) {
            LazyVGrid(columns: columns, spacing: SettingsMetrics.grid.gap) {
                onboardingProviderCard(
                    choice: .antigravity, title: SettingsText.aiProviders.agyT, desc: SettingsText.aiProviders.agyD,
                    symbol: "sparkles", gradient: SettingsColors.grads.ai
                )
                onboardingProviderCard(
                    choice: .codex, title: SettingsText.aiProviders.codexT, desc: SettingsText.aiProviders.codexD,
                    symbol: "terminal.fill", gradient: SettingsColors.grads.term
                )
                onboardingProviderCard(
                    choice: .local, title: SettingsText.aiProviders.localT, desc: SettingsText.aiProviders.localD,
                    symbol: "desktopcomputer", gradient: SettingsColors.grads.sensing
                )
                onboardingProviderCard(
                    choice: .gemini, title: SettingsText.aiProviders.geminiT, desc: SettingsText.aiProviders.geminiD,
                    symbol: "cloud.fill", gradient: SettingsColors.grads.appear
                )
            }
            aiHealthAndSettingsCard
        }
    }

    /// 渲染第三步感知开关与实时关键系统权限状态概览卡片组，避免完成瞬间突袭弹窗。
    var privacyStepContent: some View {
        VStack(alignment: .leading, spacing: SettingsMetrics.section.gap) {
            SettingsGroupCard {
                VStack(alignment: .leading, spacing: 0) {
                    Text(AppConstants.settingsSectionCollectors)
                        .font(.system(size: SettingsMetrics.sectionTitleSize, weight: .semibold))
                        .foregroundStyle(SettingsTheme.ink)
                        .padding(.horizontal, SettingsMetrics.row.hPad)
                        .padding(.vertical, SettingsMetrics.cardPad.compactV)
                    SettingsInsetDivider(hasIcon: false)
                    privacyToggleRow(AppConstants.settingsToggleDevPorts, keyPath: \.enableDevPorts)
                    SettingsInsetDivider(hasIcon: false)
                    privacyToggleRow(AppConstants.settingsToggleInbox, keyPath: \.enableInbox)
                    SettingsInsetDivider(hasIcon: false)
                    privacyToggleRow(AppConstants.settingsToggleITerm2, keyPath: \.enableITerm2)
                    SettingsInsetDivider(hasIcon: false)
                    privacyToggleRow(AppConstants.settingsToggleChrome, keyPath: \.enableChrome)
                    SettingsInsetDivider(hasIcon: false)
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.shield.fill")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(SettingsTheme.safeEmerald)
                        Text(AppConstants.onboardingPrivacyNote)
                            .font(.system(size: SettingsMetrics.font.mono))
                            .foregroundStyle(SettingsTheme.detail)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, SettingsMetrics.row.hPad)
                    .padding(.vertical, SettingsMetrics.row.vPad)
                }
            }
            onboardingPermissionsCard
        }
    }

    /// 渲染第二步底部的 CLI 路径探测、带加载指示器的通道检测与前往 AI 设置快捷按钮卡片。
    private var aiHealthAndSettingsCard: some View {
        SettingsGroupCard {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    Text(AppConstants.settingsAISectionHealth)
                        .font(.system(size: SettingsMetrics.sectionTitleSize, weight: .semibold))
                        .foregroundStyle(SettingsTheme.ink)
                    Spacer()
                    Button(SettingsText.onboardingOpenAISettingsButton) {
                        viewModel.openSettingsTab(.ai)
                    }
                    .buttonStyle(SettingsGlassPillButtonStyle(variant: .link))
                    Button {
                        viewModel.runConnectionTests()
                    } label: {
                        HStack(spacing: 5) {
                            if viewModel.isCheckingHealth {
                                ProgressView().controlSize(.small)
                            }
                            Text(
                                viewModel.isCheckingHealth
                                    ? AppConstants.onboardingCheckingAIButton
                                    : AppConstants.onboardingCheckAIButton
                            )
                        }
                    }
                    .buttonStyle(SettingsGlassPillButtonStyle(variant: .compactSecondary))
                    .disabled(viewModel.isCheckingHealth)
                }
                .padding(.horizontal, SettingsMetrics.row.hPad)
                .padding(.vertical, SettingsMetrics.cardPad.compactV)
                SettingsInsetDivider(hasIcon: false)
                VStack(alignment: .leading, spacing: 10) {
                    detectedCLIRow(name: AppConstants.settingsAICLIAntigravity, path: viewModel.resolvedAntigravityPath)
                    detectedCLIRow(name: AppConstants.settingsAICLICodex, path: viewModel.resolvedCodexPath)
                    if !viewModel.providerHealths.isEmpty {
                        SettingsInsetDivider(hasIcon: false)
                        ForEach(viewModel.providerHealths) { health in
                            AIProviderHealthRow(health: health)
                        }
                    }
                }
                .padding(.horizontal, SettingsMetrics.row.hPad)
                .padding(.vertical, SettingsMetrics.cardPad.compactV)
            }
        }
    }

    /// 渲染第三步的关键系统权限实时状态概览卡及单步引导和直达系统权限分页入口。
    private var onboardingPermissionsCard: some View {
        let keyPermissions = onboardingRelevantPermissions
        return SettingsGroupCard {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text(SettingsText.onboardingPermissionsSectionTitle)
                        .font(.system(size: SettingsMetrics.sectionTitleSize, weight: .semibold))
                        .foregroundStyle(SettingsTheme.ink)
                    Spacer()
                    Button(SettingsText.onboardingOpenPermissionsButton) {
                        viewModel.openSettingsTab(.permissions)
                    }
                    .buttonStyle(SettingsGlassPillButtonStyle(variant: .link))
                }
                .padding(.horizontal, SettingsMetrics.row.hPad)
                .padding(.vertical, SettingsMetrics.cardPad.compactV)
                SettingsInsetDivider(hasIcon: false)
                ForEach(Array(keyPermissions.enumerated()), id: \.element) { idx, permId in
                    if idx > 0 {
                        SettingsInsetDivider(hasIcon: false)
                    }
                    onboardingPermissionRow(for: permId)
                }
            }
        }
    }

    /// 按当前启用的联动开关动态汇总引导第三步展示的关键系统权限标识列表。
    private var onboardingRelevantPermissions: [SystemPermissionID] {
        var ids: [SystemPermissionID] = [.accessibility, .fullDiskAccess]
        if viewModel.preferences.enableITerm2 {
            ids.append(.automationITerm2)
        }
        if viewModel.preferences.enableChrome {
            ids.append(.automationChrome)
        }
        return ids
    }

    /// 渲染引导第三步单条关键权限状态胶囊与按需触发的非侵入授权按钮。
    private func onboardingPermissionRow(for id: SystemPermissionID) -> some View {
        let state = viewModel.permissions.state(for: id)
        let pill = onboardingPermissionPill(for: state)
        let isBusy = viewModel.requestingPermissionId == id
        return HStack(spacing: 10) {
            SettingsIconBadge(
                symbol: id.sfSymbol,
                gradient: SettingsBadgeGradient(id.gradientHexes),
                size: .sidebar
            )
            Text(id.title)
                .font(.system(size: SettingsMetrics.font.sub, weight: .medium))
                .foregroundStyle(SettingsTheme.ink)
            Spacer(minLength: 8)
            StatusPillBadge(text: pill.text, tone: pill.tone)
            if isBusy {
                ProgressView().controlSize(.small)
            } else if !state.isSatisfied, state != .notInstalled {
                Button(PermissionConstants.btns.grant) {
                    viewModel.requestPermission(id)
                }
                .buttonStyle(SettingsGlassPillButtonStyle(variant: .compactSecondary))
                .disabled(viewModel.requestingPermissionId != nil)
            }
        }
        .padding(.horizontal, SettingsMetrics.row.hPad)
        .padding(.vertical, 9)
    }

    /// 将单条权限状态映射为引导第三步使用的胶囊文案与语义配色。
    private func onboardingPermissionPill(for state: SystemPermissionState) -> (text: String, tone: StatusPillTone) {
        switch state {
        case .granted: (PermissionConstants.pills.ok, .granted)
        case .coveredByFullDiskAccess: (PermissionConstants.pills.cov, .granted)
        case .notDetermined: (PermissionConstants.pills.pend, .warning)
        case .denied: (PermissionConstants.pills.den, .danger)
        case .targetNotRunning: (PermissionConstants.pills.stop, .neutral)
        case .notInstalled: (PermissionConstants.pills.miss, .muted)
        }
    }

    /// 构造引导第二步单枚固定 AI 通道单选卡片。
    private func onboardingProviderCard(
        choice: AIProviderChoice,
        title: String,
        desc: String,
        symbol: String,
        gradient: (UInt32, UInt32)
    ) -> some View {
        AIProviderChoiceCard(
            choice: choice,
            title: title,
            description: desc,
            symbol: symbol,
            gradient: SettingsBadgeGradient(gradient),
            isSelected: viewModel.preferences.ai.selectedProvider == choice
        ) {
            viewModel.setSelectedAIProvider(choice)
        }
    }

    /// 渲染已授权工作区列表或空态提示行。
    @ViewBuilder
    private var workspaceListContent: some View {
        if viewModel.preferences.workspaceRoots.isEmpty {
            Text(AppConstants.settingsWorkspaceEmptyHint)
                .font(.system(size: SettingsMetrics.font.sub))
                .foregroundStyle(SettingsTheme.detail)
                .padding(.horizontal, SettingsMetrics.row.hPad)
                .padding(.vertical, SettingsMetrics.cardPad.compactV)
        } else {
            ForEach(Array(viewModel.preferences.workspaceRoots.enumerated()), id: \.element) { idx, path in
                if idx > 0 {
                    SettingsInsetDivider(hasIcon: false)
                }
                workspaceRow(path: path)
            }
        }
    }

    /// 渲染第三步引导中的单条采集器小型开关设置行。
    private func privacyToggleRow(_ title: String, keyPath: WritableKeyPath<UserPreferences, Bool>) -> some View {
        HStack(spacing: SettingsMetrics.row.iconGap) {
            Text(title)
                .font(.system(size: SettingsMetrics.font.body, weight: .medium))
                .foregroundStyle(SettingsTheme.ink)
            Spacer(minLength: 8)
            Toggle(title, isOn: collectorBinding(keyPath))
                .toggleStyle(.switch)
                .controlSize(.small)
                .labelsHidden()
        }
        .padding(.horizontal, SettingsMetrics.row.hPad)
        .padding(.vertical, 9)
    }

    /// 渲染单条已添加工作区绝对路径与移除图标按钮。
    private func workspaceRow(path: String) -> some View {
        HStack(spacing: SettingsMetrics.row.iconGap) {
            Image(systemName: "folder.fill")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(SettingsTheme.accentBlue)
            Text(path)
                .font(.system(size: SettingsMetrics.font.mono, design: .monospaced))
                .foregroundStyle(SettingsTheme.ink)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer()
            Button {
                viewModel.removeWorkspacePath(path)
            } label: {
                Image(systemName: AppConstants.settingsWorkspaceRemoveSymbol)
                    .foregroundStyle(SettingsTheme.detail)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, SettingsMetrics.row.hPad)
        .padding(.vertical, 9)
    }

    /// 渲染单条本机 CLI 工具自动探测状态胶囊与等宽路径行。
    private func detectedCLIRow(name: String, path: String?) -> some View {
        HStack(spacing: 8) {
            Text(name)
                .font(.system(size: SettingsMetrics.font.body, weight: .medium))
                .foregroundStyle(SettingsTheme.ink)
            StatusPillBadge(
                text: path == nil ? SettingsText.aiCopy.cliMiss : SettingsText.aiCopy.cliFound,
                tone: path == nil ? .neutral : .granted
            )
            Spacer(minLength: 8)
            Text(path ?? AppConstants.settingsAIDetectedMissing)
                .font(.system(size: SettingsMetrics.font.mono, design: .monospaced))
                .foregroundStyle(path == nil ? SettingsTheme.detail : SettingsTheme.safeEmerald)
                .lineLimit(1)
                .truncationMode(.middle)
        }
    }

    /// 创建绑定至默认编辑器选择器的双向绑定。
    private var editorBinding: Binding<String> {
        Binding(
            get: { viewModel.preferences.preferredEditorId ?? AppConstants.settingsEditorAutoTag },
            set: { viewModel.setPreferredEditorTag($0) }
        )
    }

    /// 为指定采集器开关属性键路径创建向导内局部双向绑定。
    private func collectorBinding(_ keyPath: WritableKeyPath<UserPreferences, Bool>) -> Binding<Bool> {
        Binding(
            get: { viewModel.preferences[keyPath: keyPath] },
            set: { viewModel.setCollectorFlag(keyPath, enabled: $0) }
        )
    }
}
