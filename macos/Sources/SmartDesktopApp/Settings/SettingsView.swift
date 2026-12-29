// 渲染包含工作区目录管理、默认编辑器、采集器开关、HUD 热键与视觉状态的 SwiftUI 设置视图。
import SmartDesktopCore
import SwiftUI

/// 为设置卡片在 macOS 26 及以上应用原生玻璃材质并在旧版回退至超薄毛玻璃与镜面描边。
struct SettingsGlassCardModifier: ViewModifier {
    /// 根据系统版本为内容容器应用对应层级的玻璃材质背景。
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: AppConstants.settingsCardCornerRadius, style: .continuous)
        if #available(macOS 26.0, *) {
            content
                .padding(AppConstants.settingsCardPadding)
                .glassEffect(.regular, in: shape)
        } else {
            content
                .padding(AppConstants.settingsCardPadding)
                .background(.ultraThinMaterial, in: shape)
                .overlay(
                    shape.strokeBorder(
                        Color.white.opacity(AppConstants.settingsCardFallbackStrokeOpacity),
                        lineWidth: AppConstants.settingsCardFallbackStrokeWidth
                    )
                )
        }
    }
}

/// 渲染 SmartDesktop 原生设置主界面并支持在通用感知、AI 模型与诊断分页间切换。
struct SettingsRootView: View {
    let viewModel: SettingsViewModel

    /// 构建带分段导航栏与可滚动 Apple Liquid Glass 分区卡片的原生设置页面。
    var body: some View {
        VStack(alignment: .leading, spacing: AppConstants.settingsSectionSpacing) {
            headerSection
            Picker("", selection: tabBinding) {
                ForEach(SettingsTab.allCases) { tab in
                    Text(tab.displayName).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            ScrollView {
                switch viewModel.selectedTab {
                case .general:
                    generalTabContent
                case .ai:
                    AISettingsView(viewModel: viewModel)
                case .diagnostics:
                    DiagnosticsView(viewModel: viewModel)
                }
            }
        }
        .padding(AppConstants.settingsContentPadding)
        .frame(
            width: AppConstants.settingsWindowWidth,
            height: AppConstants.settingsWindowHeight,
            alignment: .topLeading
        )
        .background(.ultraThinMaterial)
    }

    /// 渲染通用与本地感知分页下的工作区、编辑器热键、采集器开关与视觉状态卡片。
    private var generalTabContent: some View {
        VStack(alignment: .leading, spacing: AppConstants.settingsSectionSpacing) {
            workspaceCard
            editorAndHotKeyCard
            collectorsCard
            statusCard
        }
    }

    /// 渲染设置页顶部品牌标题与功能副标题。
    private var headerSection: some View {
        VStack(alignment: .leading, spacing: AppConstants.settingsRowSpacing / 2) {
            Text(AppConstants.statusBarAccessibilityTitle)
                .font(.title2.weight(.semibold))
            Text(AppConstants.settingsHeaderSubtitle)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    /// 渲染授权工作区目录列表、添加目录按钮与逐条删除操作卡片。
    private var workspaceCard: some View {
        VStack(alignment: .leading, spacing: AppConstants.settingsRowSpacing) {
            HStack {
                Text(AppConstants.settingsSectionWorkspace)
                    .font(.headline)
                Spacer()
                Button(AppConstants.settingsWorkspaceAddButton) {
                    viewModel.onPickWorkspaceDirectories?()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }
            if viewModel.preferences.workspaceRoots.isEmpty {
                Text(AppConstants.settingsWorkspaceEmptyHint)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(viewModel.preferences.workspaceRoots, id: \.self) { path in
                    workspaceRow(path: path)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(SettingsGlassCardModifier())
    }

    /// 渲染默认代码编辑器与全局 HUD 快捷键选择器配置卡片。
    private var editorAndHotKeyCard: some View {
        VStack(alignment: .leading, spacing: AppConstants.settingsRowSpacing) {
            Picker(AppConstants.settingsSectionEditor, selection: editorBinding) {
                ForEach(AppConstants.settingsEditorOptions, id: \.id) { option in
                    Text(option.label).tag(option.id)
                }
            }
            Picker(AppConstants.settingsSectionHotKey, selection: hotKeyBinding) {
                ForEach(HUDHotKeyPreset.allCases) { preset in
                    Text(preset.displayName).tag(preset)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(SettingsGlassCardModifier())
    }

    /// 渲染六个本地感知采集器的独立启用开关卡片。
    private var collectorsCard: some View {
        VStack(alignment: .leading, spacing: AppConstants.settingsRowSpacing) {
            Text(AppConstants.settingsSectionCollectors)
                .font(.headline)
            Toggle(AppConstants.settingsToggleProjectGit, isOn: collectorBinding(\.enableProjectGit))
            Toggle(AppConstants.settingsToggleDevPorts, isOn: collectorBinding(\.enableDevPorts))
            Toggle(AppConstants.settingsToggleInbox, isOn: collectorBinding(\.enableInbox))
            Toggle(AppConstants.settingsToggleActiveApp, isOn: collectorBinding(\.enableActiveApp))
            Toggle(AppConstants.settingsToggleITerm2, isOn: collectorBinding(\.enableITerm2))
            Toggle(AppConstants.settingsToggleChrome, isOn: collectorBinding(\.enableChrome))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(SettingsGlassCardModifier())
    }

    /// 渲染当前系统外观、强调色圆点、壁纸亮度与感知运行状态摘要卡片。
    private var statusCard: some View {
        let luminanceText = String(format: AppConstants.settingsLuminanceFormat, viewModel.theme.wallpaperLuminance)
        let transparencyText = viewModel.theme.reducedTransparency
            ? AppConstants.settingsTransparencyReduced
            : AppConstants.settingsTransparencyNormal
        let motionText = viewModel.theme.reducedMotion
            ? AppConstants.settingsMotionReduced
            : AppConstants.settingsMotionNormal
        let sensingText = viewModel.isSensingPaused
            ? AppConstants.settingsValueSensingPaused
            : AppConstants.settingsValueSensingReady
        return VStack(alignment: .leading, spacing: AppConstants.settingsRowSpacing) {
            Text(AppConstants.settingsSectionStatus)
                .font(.headline)
            statusRow(label: AppConstants.settingsLabelWindowMode, value: viewModel.windowMode.rawValue)
            statusRow(label: AppConstants.settingsLabelAppearance, value: viewModel.theme.appearance.rawValue)
            accentColorRow
            statusRow(
                label: AppConstants.settingsLabelWallpaper,
                value: "\(viewModel.theme.wallpaperTone.rawValue) (\(luminanceText))"
            )
            statusRow(label: AppConstants.settingsLabelAccessibility, value: "\(transparencyText) · \(motionText)")
            statusRow(label: AppConstants.settingsLabelHotKey, value: viewModel.preferences.hudHotKeyPreset.displayName)
            statusRow(label: AppConstants.settingsLabelSensing, value: sensingText)
            Divider()
            HStack {
                Spacer()
                Button(AppConstants.settingsReopenOnboardingButton) {
                    viewModel.onReopenOnboarding?()
                }
                .controlSize(.small)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(SettingsGlassCardModifier())
    }

    /// 渲染单条工作区绝对路径与右侧移除操作按钮。
    private func workspaceRow(path: String) -> some View {
        HStack(spacing: AppConstants.settingsRowSpacing) {
            Text(path)
                .font(.system(.footnote, design: .monospaced))
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer()
            Button {
                viewModel.removeWorkspacePath(path)
            } label: {
                Image(systemName: AppConstants.settingsWorkspaceRemoveSymbol)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
    }

    /// 渲染带系统强调色圆点预览的强调色诊断行。
    private var accentColorRow: some View {
        HStack {
            Text(AppConstants.settingsLabelAccentColor)
                .foregroundStyle(.secondary)
            Spacer()
            HStack(spacing: AppConstants.settingsAccentSwatchSpacing) {
                Circle()
                    .fill(Color.accentColor)
                    .frame(
                        width: AppConstants.settingsAccentSwatchSize,
                        height: AppConstants.settingsAccentSwatchSize
                    )
                Text(viewModel.theme.accentColor)
                    .font(.system(.body, design: .monospaced))
            }
        }
        .font(.callout)
    }

    /// 渲染单行左右对齐的状态标签与等宽状态值。
    private func statusRow(label: String, value: String) -> some View {
        HStack {
            Text(label)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.system(.body, design: .monospaced))
        }
        .font(.callout)
    }

    /// 创建绑定至当前激活设置分页的分段选择器双向绑定。
    private var tabBinding: Binding<SettingsTab> {
        Binding(
            get: { viewModel.selectedTab },
            set: { viewModel.selectedTab = $0 }
        )
    }

    /// 创建绑定至用户默认编辑器偏好键的选择器双向绑定。
    private var editorBinding: Binding<String> {
        Binding(
            get: { viewModel.preferences.preferredEditorId ?? AppConstants.settingsEditorAutoTag },
            set: { viewModel.setPreferredEditorTag($0) }
        )
    }

    /// 创建绑定至全局 HUD 快捷键预设的选择器双向绑定。
    private var hotKeyBinding: Binding<HUDHotKeyPreset> {
        Binding(
            get: { viewModel.preferences.hudHotKeyPreset },
            set: { viewModel.setHotKeyPreset($0) }
        )
    }

    /// 为指定采集器开关属性键路径创建即时落盘的双向绑定。
    private func collectorBinding(_ keyPath: WritableKeyPath<UserPreferences, Bool>) -> Binding<Bool> {
        Binding(
            get: { viewModel.preferences[keyPath: keyPath] },
            set: { viewModel.setCollectorFlag(keyPath, enabled: $0) }
        )
    }
}
