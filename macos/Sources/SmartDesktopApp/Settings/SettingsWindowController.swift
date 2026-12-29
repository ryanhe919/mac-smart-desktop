// 提供展示 M0 主题与窗口运行态并预留 M1/M2 配置的原生 SwiftUI 设置窗口。
import AppKit
import Observation
import SmartDesktopCore
import SwiftUI

/// 为原生设置面板提供可观察的实时主题、窗口模式与感知状态模型。
@MainActor
@Observable
public final class SettingsViewModel {
    public var theme: ThemeState
    public var windowMode: WindowMode
    public var isSensingPaused: Bool

    /// 使用初始主题、窗口模式与感知状态创建设置视图模型。
    public init(theme: ThemeState, windowMode: WindowMode, isSensingPaused: Bool = false) {
        self.theme = theme
        self.windowMode = windowMode
        self.isSensingPaused = isSensingPaused
    }
}

/// 管理单实例原生 SwiftUI 设置窗口的创建、展示与状态同步。
@MainActor
public final class SettingsWindowController {
    public let viewModel: SettingsViewModel
    private var window: NSWindow?

    /// 使用初始主题状态与窗口模式初始化原生设置窗口控制器。
    public init(theme: ThemeState = .defaultDark, windowMode: WindowMode = .desktop) {
        viewModel = SettingsViewModel(theme: theme, windowMode: windowMode)
    }

    /// 激活并前置展示原生设置窗口。
    public func showWindow() {
        let targetWindow = ensureWindow()
        NSApplication.shared.activate()
        targetWindow.center()
        targetWindow.makeKeyAndOrderFront(nil)
    }

    /// 将最新采样的主题状态同步到设置窗口展示模型。
    public func updateTheme(_ theme: ThemeState) {
        viewModel.theme = theme
    }

    /// 将最新窗口双态模式同步到设置窗口展示模型。
    public func updateWindowMode(_ mode: WindowMode) {
        viewModel.windowMode = mode
    }

    /// 将菜单栏感知暂停状态同步到设置窗口展示模型。
    public func updateSensingPaused(_ paused: Bool) {
        viewModel.isSensingPaused = paused
    }

    /// 懒加载并复用承载 SwiftUI 设置视图的标准原生窗口。
    private func ensureWindow() -> NSWindow {
        if let existing = window {
            return existing
        }
        let rect = NSRect(
            x: 0,
            y: 0,
            width: AppConstants.settingsWindowWidth,
            height: AppConstants.settingsWindowHeight
        )
        let newWindow = NSWindow(
            contentRect: rect,
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        newWindow.title = AppConstants.settingsWindowTitle
        newWindow.titlebarAppearsTransparent = true
        newWindow.isReleasedWhenClosed = false
        newWindow.contentView = NSHostingView(rootView: SettingsRootView(viewModel: viewModel))
        window = newWindow
        return newWindow
    }
}

/// 为设置卡片在 macOS 26 及以上应用原生玻璃材质并在旧版优雅回退至超薄毛玻璃。
private struct SettingsGlassCardModifier: ViewModifier {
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
        }
    }
}

/// 渲染 M0 原生设置占位界面、实时主题诊断状态与后续里程碑说明。
private struct SettingsRootView: View {
    let viewModel: SettingsViewModel

    /// 构建包含状态诊断卡片与预留说明卡片的设置主视图。
    var body: some View {
        VStack(alignment: .leading, spacing: AppConstants.settingsSectionSpacing) {
            VStack(alignment: .leading, spacing: AppConstants.settingsRowSpacing / 2) {
                Text(AppConstants.statusBarAccessibilityTitle)
                    .font(.title2.weight(.semibold))
                Text(AppConstants.settingsHeaderSubtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            statusCard
            reservedCard
            Spacer(minLength: 0)
        }
        .padding(AppConstants.settingsContentPadding)
        .frame(
            width: AppConstants.settingsWindowWidth,
            height: AppConstants.settingsWindowHeight,
            alignment: .topLeading
        )
        .background(.ultraThinMaterial)
    }

    /// 渲染当前系统外观、强调色、壁纸亮度与窗口运行态摘要卡片。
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
            statusRow(label: AppConstants.settingsLabelWindowMode, value: viewModel.windowMode.rawValue)
            statusRow(label: AppConstants.settingsLabelAppearance, value: viewModel.theme.appearance.rawValue)
            accentColorRow
            statusRow(
                label: AppConstants.settingsLabelWallpaper,
                value: "\(viewModel.theme.wallpaperTone.rawValue) (\(luminanceText))"
            )
            statusRow(
                label: AppConstants.settingsLabelAccessibility,
                value: "\(transparencyText) · \(motionText)"
            )
            statusRow(label: AppConstants.settingsLabelHotKey, value: CoreConstants.defaultHotKeyDisplay)
            statusRow(label: AppConstants.settingsLabelSensing, value: sensingText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(SettingsGlassCardModifier())
    }

    /// 渲染 M1 与 M2 配置能力预留提示卡片。
    private var reservedCard: some View {
        Text(AppConstants.settingsReservedNote)
            .font(.footnote)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(SettingsGlassCardModifier())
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
}
