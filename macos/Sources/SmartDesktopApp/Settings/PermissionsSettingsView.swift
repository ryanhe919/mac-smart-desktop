// 渲染包含就绪度进度环、核心权限、五态 AppleEvents 联动与目录免弹窗引导的系统权限分页。
import SwiftUI

/// 渲染对标 Apple Privacy & Security 与 Liquid Glass 的系统权限集中引导设置分页。
struct PermissionsSettingsView: View {
    let viewModel: SettingsViewModel

    @State private var recheckRotationDegrees: Double = 0
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.sdReducedTransparency) private var reducedTransparency
    @Environment(\.sdReducedMotion) private var reducedMotion

    /// 纵向排布权限就绪度 Hero 卡与四大权限及隐私承诺分区。
    var body: some View {
        VStack(alignment: .leading, spacing: SettingsMetrics.section.gap) {
            readinessHeroCard
            corePermissionsSection
            automationPermissionsSection
            filesAndFoldersSection
            privacyPromiseFooterCard
        }
        .onAppear {
            viewModel.refreshPermissions()
        }
    }

    /// 渲染顶部 54pt 环形就绪进度指示器、标题说明与一键引导和重新检测操作卡。
    private var readinessHeroCard: some View {
        let snap = viewModel.permissions
        let allReady = snap.pendingBadgeCount == 0
        let title = allReady
            ? PermissionConstants.hero.allReady
            : String(format: PermissionConstants.hero.readyFmt, snap.grantedCount, snap.totalCount)
        return SettingsGroupCard(heroTintColors: [
            Color(rgbHex: SettingsColors.grads.perm.0, opacity: 0.06),
            Color(rgbHex: SettingsColors.grads.perm.1, opacity: 0.02),
        ]) {
            HStack(alignment: .center, spacing: 14) {
                readinessRing(snapshot: snap)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.system(size: SettingsMetrics.font.hero, weight: .semibold))
                        .monospacedDigit()
                        .contentTransition(reducedMotion ? .identity : .numericText())
                        .animation(numericTextAnimation, value: snap.grantedCount)
                    Text(PermissionConstants.hero.sub)
                        .font(.system(size: SettingsMetrics.font.sub))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let notice = viewModel.permissionGuideNotice {
                        Text(notice)
                            .font(.system(size: SettingsMetrics.font.mono))
                            .foregroundStyle(Color.accentColor)
                            .padding(.top, 2)
                    }
                }
                Spacer(minLength: 8)
                heroActionButtons(allReady: allReady)
            }
            .padding(SettingsMetrics.cardPad.hero)
        }
    }

    /// 渲染 54x54pt 线宽 5pt 圆头环形权限就绪进度环与等宽 X/Y 居中计数。
    private func readinessRing(snapshot: SystemPermissionSnapshot) -> some View {
        let trackColor = colorScheme == .dark
            ? Color.white.opacity(0.10)
            : Color(rgbHex: SettingsColors.slateInk, opacity: 0.08)
        let ringColors: [Color] = snapshot.pendingBadgeCount == 0
            ? [Color(rgbHex: SettingsColors.statusDot.green), Color(rgbHex: SettingsColors.statusDot.green)]
            : snapshot.hasCriticalMissing
            ? [Color(rgbHex: SettingsColors.statusDot.amber), Color(rgbHex: SettingsColors.statusDot.amber)]
            : [Color(rgbHex: SettingsColors.grads.perm.0), Color(rgbHex: SettingsColors.grads.appear.0)]
        return ZStack {
            Circle()
                .stroke(trackColor, lineWidth: SettingsMetrics.ctrl.ringW)
            Circle()
                .trim(from: 0, to: snapshot.progressRatio)
                .stroke(
                    LinearGradient(colors: ringColors, startPoint: .topLeading, endPoint: .bottomTrailing),
                    style: StrokeStyle(lineWidth: SettingsMetrics.ctrl.ringW, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .animation(
                    reducedMotion ? .linear(duration: SettingsMetrics.timing.fade) : .easeOut(duration: 0.35),
                    value: snapshot.progressRatio
                )
            Text("\(snapshot.grantedCount)/\(snapshot.totalCount)")
                .font(.system(size: SettingsMetrics.font.body, weight: .semibold, design: .monospaced))
                .monospacedDigit()
                .contentTransition(reducedMotion ? .identity : .numericText())
                .animation(numericTextAnimation, value: snapshot.grantedCount)
        }
        .frame(width: SettingsMetrics.ctrl.ring, height: SettingsMetrics.ctrl.ring)
        .accessibilityLabel("\(snapshot.grantedCount) / \(snapshot.totalCount)")
    }

    /// 返回权限计数翻滚动画，在减弱动效模式下返回空值以立即静态刷新。
    private var numericTextAnimation: Animation? {
        reducedMotion ? nil : .snappy(duration: SettingsMetrics.numericCountSnappyDuration)
    }

    /// 渲染 Hero 卡右侧一键引导授权主按钮与重新检测次级按钮。
    private func heroActionButtons(allReady: Bool) -> some View {
        VStack(alignment: .trailing, spacing: 8) {
            Button(allReady ? PermissionConstants.hero.doneBtn : PermissionConstants.hero.guide) {
                viewModel.runGuidedPermissionStep()
            }
            .buttonStyle(SettingsGlassPillButtonStyle(variant: .prominent))
            .disabled(allReady || viewModel.requestingPermissionId != nil)
            Button {
                if !reducedMotion {
                    withAnimation(.easeInOut(duration: 0.45)) {
                        recheckRotationDegrees += 360
                    }
                }
                viewModel.refreshPermissions()
            } label: {
                if reducedMotion, viewModel.isRefreshingPermissions {
                    Text(PermissionConstants.hero.checking)
                } else {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.clockwise")
                            .rotationEffect(.degrees(reducedMotion ? 0 : recheckRotationDegrees))
                        Text(PermissionConstants.hero.recheck)
                    }
                }
            }
            .buttonStyle(SettingsGlassPillButtonStyle(variant: .secondary))
        }
    }

    /// 渲染分区一核心自动化权限卡片（辅助功能与屏幕录制）。
    private var corePermissionsSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsSectionHeader(PermissionConstants.sections.core)
            SettingsGroupCard {
                permissionRow(for: .accessibility, microTagTone: .danger)
                SettingsInsetDivider(hasIcon: true)
                permissionRow(for: .screenRecording, microTagTone: .neutral)
            }
        }
    }

    /// 渲染分区二四个 AppleEvents 应用自动化联动权限卡片。
    private var automationPermissionsSection: some View {
        let items: [SystemPermissionID] = [
            .automationITerm2, .automationChrome, .automationFinder, .automationSystemEvents,
        ]
        return VStack(alignment: .leading, spacing: 0) {
            SettingsSectionHeader(PermissionConstants.sections.auto)
            SettingsGroupCard {
                ForEach(Array(items.enumerated()), id: \.element) { idx, item in
                    if idx > 0 {
                        SettingsInsetDivider(hasIcon: true)
                    }
                    permissionRow(for: item, microTagTone: .neutral)
                }
            }
        }
    }

    /// 渲染分区三完全磁盘访问推荐首行、三步微型指引及三大常用受保护目录分项卡片。
    private var filesAndFoldersSection: some View {
        let folders: [SystemPermissionID] = [.folderDownloads, .folderDesktop, .folderDocuments]
        let fdaGranted = viewModel.permissions.state(for: .fullDiskAccess).isSatisfied
        return VStack(alignment: .leading, spacing: 0) {
            SettingsSectionHeader(PermissionConstants.sections.files)
            SettingsGroupCard {
                permissionRow(for: .fullDiskAccess, microTagTone: .granted)
                if !fdaGranted {
                    fullDiskGuideStepsStrip
                }
                SettingsInsetDivider(hasIcon: true)
                ForEach(Array(folders.enumerated()), id: \.element) { idx, folder in
                    if idx > 0 {
                        SettingsInsetDivider(hasIcon: true)
                    }
                    permissionRow(for: folder, microTagTone: .neutral)
                }
            }
        }
    }

    /// 渲染完全磁盘访问未授权时展示的编号 1-2-3 三步微型引导操作条。
    private var fullDiskGuideStepsStrip: some View {
        let blue = Color(rgbHex: SettingsColors.grads.perm.0)
        let bg = reducedTransparency
            ? Color(rgbHex: colorScheme == .dark ? SettingsColors.pillNeutral.rtDBg : SettingsColors.pillNeutral.rtLBg)
            : blue.opacity(colorScheme == .dark ? 0.10 : 0.06)
        return VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(PermissionConstants.fdaSteps.enumerated()), id: \.offset) { idx, stepText in
                HStack(alignment: .center, spacing: 8) {
                    Text("\(idx + 1)")
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Color.white)
                        .frame(width: SettingsMetrics.ctrl.step, height: SettingsMetrics.ctrl.step)
                        .background(blue, in: Circle())
                    Text(stepText)
                        .font(.system(size: SettingsMetrics.font.mono))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(bg, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .padding(.leading, SettingsMetrics.divider.iconLead)
        .padding(.trailing, SettingsMetrics.divider.trail)
        .padding(.bottom, 10)
    }

    /// 渲染分区四本机只读隐私承诺与直达工作区目录配置的底部入口卡片。
    private var privacyPromiseFooterCard: some View {
        SettingsGroupCard {
            HStack(spacing: 12) {
                Image(systemName: "checkmark.shield.fill")
                    .font(.system(size: SettingsMetrics.icons.shield))
                    .foregroundStyle(Color(rgbHex: SettingsColors.statusDot.green))
                VStack(alignment: .leading, spacing: 2) {
                    Text(PermissionConstants.sections.privT)
                        .font(.system(size: 12, weight: .semibold))
                    Text(PermissionConstants.sections.privS)
                        .font(.system(size: SettingsMetrics.font.mono))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Button(PermissionConstants.sections.addWs) {
                    viewModel.selectedTab = .general
                }
                .buttonStyle(SettingsGlassPillButtonStyle(variant: .compactSecondary))
            }
            .padding(.vertical, SettingsMetrics.cardPad.compactV)
            .padding(.horizontal, SettingsMetrics.cardPad.compactH)
        }
    }

    /// 渲染单条权限行及其五态高对比状态胶囊与状态驱动智能授权按钮。
    private func permissionRow(for id: SystemPermissionID, microTagTone: StatusPillTone) -> some View {
        let state = viewModel.permissions.state(for: id)
        let pillInfo = pillDisplay(for: id, state: state)
        let actionInfo = actionDisplay(for: id, state: state)
        let isBusy = viewModel.requestingPermissionId == id
        return SettingsRow(
            iconSymbol: id.sfSymbol,
            iconGradient: SettingsBadgeGradient(id.gradientHexes),
            title: id.title,
            microTag: id.microTag,
            microTagTone: microTagTone,
            subtitle: id.subtitle
        ) {
            HStack(spacing: 8) {
                StatusPillBadge(text: pillInfo.text, tone: pillInfo.tone)
                if isBusy {
                    ProgressView().controlSize(.small)
                } else if let actionInfo {
                    Button(actionInfo.title) {
                        viewModel.requestPermission(id)
                    }
                    .buttonStyle(SettingsGlassPillButtonStyle(variant: actionInfo.variant))
                } else if state == .granted {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(Color(rgbHex: SettingsColors.statusDot.green))
                        .accessibilityHidden(true)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(id.title)，\(pillInfo.text)\(actionInfo.map { "，\($0.title)" } ?? "")")
    }

    /// 将单项权限的当前状态映射为语义胶囊展示文本与五档高对比色调。
    private func pillDisplay(
        for id: SystemPermissionID,
        state: SystemPermissionState
    ) -> (text: String, tone: StatusPillTone) {
        switch state {
        case .granted:
            return (PermissionConstants.pills.ok, .granted)
        case .coveredByFullDiskAccess:
            return (PermissionConstants.pills.cov, .granted)
        case .notDetermined:
            if id == .screenRecording {
                return (PermissionConstants.pills.off, .neutral)
            }
            if id == .fullDiskAccess {
                return (PermissionConstants.pills.off, .warning)
            }
            return (PermissionConstants.pills.pend, .warning)
        case .denied:
            return (PermissionConstants.pills.den, .danger)
        case .targetNotRunning:
            return (PermissionConstants.pills.stop, .neutral)
        case .notInstalled:
            return (PermissionConstants.pills.miss, .muted)
        }
    }

    /// 根据权限类型与五态结果返回右侧智能操作按钮标题及视觉层级，无需操作返回空值。
    private func actionDisplay(
        for id: SystemPermissionID,
        state: SystemPermissionState
    ) -> (title: String, variant: SettingsPillButtonVariant)? {
        if state.isSatisfied || state == .notInstalled {
            return nil
        }
        if id == .accessibility {
            return (PermissionConstants.btns.grant, .compactAccentOutline)
        }
        if id == .screenRecording || id == .fullDiskAccess {
            return (PermissionConstants.btns.open, .compactSecondary)
        }
        if id.isProtectedFolder {
            return state == .denied
                ? (PermissionConstants.btns.go, .compactSecondary)
                : (PermissionConstants.btns.req, .compactAccentOutline)
        }
        switch state {
        case .notDetermined:
            return (PermissionConstants.btns.now, .compactAccentOutline)
        case .denied:
            return (PermissionConstants.btns.go, .compactSecondary)
        case .targetNotRunning:
            return (PermissionConstants.btns.launch, .compactSecondary)
        case .granted, .coveredByFullDiskAccess, .notInstalled:
            return nil
        }
    }
}
