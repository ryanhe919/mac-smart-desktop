// 渲染包含就绪度进度环 Hero 卡、核心权限、五态 AppleEvents 联动与目录免弹窗引导的系统权限分页。
import SwiftUI

/// 渲染对标 OhMyMac 液态玻璃规范的系统权限集中引导设置分页。
struct PermissionsSettingsView: View {
    let viewModel: SettingsViewModel

    @State private var recheckRotationDegrees: Double = 0
    @Environment(\.sdReducedTransparency) private var reducedTransparency
    @Environment(\.sdReducedMotion) private var reducedMotion

    /// 纵向排布权限就绪度 Hero 卡、条件签名风险告警卡与四大权限及隐私承诺分区。
    var body: some View {
        VStack(alignment: .leading, spacing: SettingsMetrics.section.gap) {
            readinessHeroCard
            if viewModel.signingHealth == .adHocOrUnstable {
                signingRiskBannerCard
            }
            corePermissionsSection
            automationPermissionsSection
            filesAndFoldersSection
            privacyPromiseFooterCard
        }
        .onAppear {
            guard !viewModel.consumeTabAppearRefreshGuard(for: .permissions) else {
                return
            }
            viewModel.refreshPermissions()
        }
    }

    /// 渲染顶部 54pt 环形就绪进度指示器、数字翻滚标题与蓝宝石引导按钮的 GlassSurfaceCard。
    private var readinessHeroCard: some View {
        let snap = viewModel.permissions
        let allReady = snap.pendingBadgeCount == 0
        let heroTint = allReady ? SettingsTheme.safeEmerald : SettingsTheme.accentBlue
        let title = allReady
            ? PermissionConstants.hero.allReady
            : String(format: PermissionConstants.hero.readyFmt, snap.grantedCount, snap.totalCount)
        return SettingsGlassSurfaceCard(
            padding: SettingsMetrics.cardPad.hero,
            cornerRadius: SettingsMetrics.glassSurfaceHeroRadius,
            tint: heroTint,
            isHighlighted: !allReady
        ) {
            HStack(alignment: .center, spacing: 14) {
                readinessRing(snapshot: snap)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.system(size: SettingsMetrics.font.hero, weight: .semibold))
                        .foregroundStyle(SettingsTheme.ink)
                        .monospacedDigit()
                        .contentTransition(reducedMotion ? .identity : .numericText())
                        .animation(numericTextAnimation, value: snap.grantedCount)
                    Text(PermissionConstants.hero.sub)
                        .font(.system(size: SettingsMetrics.font.sub))
                        .foregroundStyle(SettingsTheme.detail)
                        .fixedSize(horizontal: false, vertical: true)
                    if let signingCaption = viewModel.fixedSigningIdentityCaption {
                        fixedSigningIdentityBadge(caption: signingCaption)
                    }
                    if let notice = viewModel.permissionGuideNotice {
                        Text(notice)
                            .font(.system(size: SettingsMetrics.font.mono))
                            .foregroundStyle(SettingsTheme.accentBlue)
                            .padding(.top, 2)
                    }
                }
                Spacer(minLength: 8)
                heroActionButtons(allReady: allReady)
            }
        }
    }

    /// 渲染 54x54pt 线宽 5pt 圆头环形权限就绪进度环与等宽 X/Y 数字翻滚居中计数。
    private func readinessRing(snapshot: SystemPermissionSnapshot) -> some View {
        let ringColors: [Color] = snapshot.pendingBadgeCount == 0
            ? [SettingsTheme.safeEmerald, SettingsTheme.safeEmerald]
            : snapshot.hasCriticalMissing
            ? [SettingsTheme.brewAmber, SettingsTheme.brewAmber]
            : [SettingsTheme.accentBlue, SettingsTheme.storeIndigo]
        return ZStack {
            Circle()
                .stroke(SettingsTheme.line, lineWidth: SettingsMetrics.ctrl.ringW)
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
                .foregroundStyle(SettingsTheme.ink)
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

    /// 渲染 Hero 卡右侧蓝宝石一键引导授权主胶囊与次级重新检测胶囊按钮。
    private func heroActionButtons(allReady: Bool) -> some View {
        let isRecheckBusy = viewModel.isRefreshingPermissions || viewModel.requestingPermissionId != nil
        return VStack(alignment: .trailing, spacing: 8) {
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
                if viewModel.isRefreshingPermissions {
                    HStack(spacing: 5) {
                        if !reducedMotion {
                            ProgressView().controlSize(.small)
                        }
                        Text(PermissionConstants.hero.checking)
                    }
                } else {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.clockwise")
                            .rotationEffect(.degrees(reducedMotion ? 0 : recheckRotationDegrees))
                        Text(PermissionConstants.hero.recheck)
                    }
                }
            }
            .buttonStyle(SettingsGlassPillButtonStyle(variant: .secondary))
            .disabled(isRecheckBusy)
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

    /// 渲染分区二四个 AppleEvents 应用自动化联动权限卡片及未运行目标温和提示。
    private var automationPermissionsSection: some View {
        let items: [SystemPermissionID] = [
            .automationITerm2, .automationChrome, .automationFinder, .automationSystemEvents,
        ]
        let hasStoppedTarget = items.contains { viewModel.permissions.state(for: $0) == .targetNotRunning }
        return VStack(alignment: .leading, spacing: 0) {
            SettingsSectionHeader(PermissionConstants.sections.auto)
            SettingsGroupCard {
                ForEach(Array(items.enumerated()), id: \.element) { idx, item in
                    if idx > 0 {
                        SettingsInsetDivider(hasIcon: true)
                    }
                    permissionRow(for: item, microTagTone: .neutral)
                }
                if hasStoppedTarget {
                    SettingsInsetDivider(hasIcon: false)
                    automationNotRunningHintFooter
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

    /// 渲染完全磁盘访问未授权时展示的编号 1-2-3 柔蓝零模糊微型引导操作条。
    private var fullDiskGuideStepsStrip: some View {
        let shape = RoundedRectangle(cornerRadius: SettingsMetrics.commandBoxCornerRadius, style: .continuous)
        return VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(PermissionConstants.fdaSteps.enumerated()), id: \.offset) { idx, stepText in
                HStack(alignment: .center, spacing: 8) {
                    Text("\(idx + 1)")
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Color.white)
                        .frame(width: SettingsMetrics.ctrl.step, height: SettingsMetrics.ctrl.step)
                        .background(SettingsTheme.accentBlue, in: Circle())
                    Text(stepText)
                        .font(.system(size: SettingsMetrics.font.mono))
                        .foregroundStyle(SettingsTheme.detail)
                }
            }
        }
        .padding(.vertical, 9)
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(reducedTransparency ? SettingsTheme.field : SettingsTheme.selection.opacity(0.65), in: shape)
        .overlay(shape.strokeBorder(SettingsTheme.edge, lineWidth: 0.5))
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
                    .foregroundStyle(SettingsTheme.safeEmerald)
                VStack(alignment: .leading, spacing: 2) {
                    Text(PermissionConstants.sections.privT)
                        .font(.system(size: SettingsMetrics.font.sub, weight: .semibold))
                        .foregroundStyle(SettingsTheme.ink)
                    Text(PermissionConstants.sections.privS)
                        .font(.system(size: SettingsMetrics.font.mono))
                        .foregroundStyle(SettingsTheme.detail)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Button(PermissionConstants.sections.addWs) {
                    viewModel.selectedTab = .general
                }
                .buttonStyle(SettingsGlassPillButtonStyle(variant: .link))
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
                    .disabled(viewModel.requestingPermissionId != nil)
                } else if state == .granted {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(SettingsTheme.safeEmerald)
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
            return (PermissionConstants.btns.grant, .compactProminent)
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
