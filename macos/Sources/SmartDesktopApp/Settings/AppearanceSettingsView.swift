// 渲染包含实时迷你液态玻璃壁纸预览卡、壁纸亮度条与系统联动状态的外观设置分页。
import SmartDesktopCore
import SwiftUI

/// 渲染 Apple Liquid Glass 迷你桌面预览与实时系统主题、壁纸和无障碍状态分页。
struct AppearanceSettingsView: View {
    let viewModel: SettingsViewModel

    @Environment(\.sdReducedTransparency) private var reducedTransparency

    /// 纵向排布 168pt 实时迷你壁纸预览 Hero 卡、可选刷新反馈、智能壁纸搭配卡与实时联动状态卡片。
    var body: some View {
        VStack(alignment: .leading, spacing: SettingsMetrics.section.gap) {
            miniDesktopPreviewCard
            if let notice = viewModel.appearanceRefreshNotice, !notice.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(SettingsTheme.safeEmerald)
                    Text(notice)
                        .font(.system(size: SettingsMetrics.font.mono))
                        .foregroundStyle(SettingsTheme.detail)
                }
                .padding(.horizontal, SettingsMetrics.section.headerLead)
            }
            AppearanceWallpaperCard(viewModel: viewModel)
            systemLinkageSection
        }
    }

    /// 渲染 168pt 高度带微缩菜单栏、4-4-4 液态玻璃组件群与左下角实时主题角标的预览卡。
    private var miniDesktopPreviewCard: some View {
        let theme = viewModel.theme
        let shape = RoundedRectangle(cornerRadius: SettingsMetrics.preview.r, style: .continuous)
        let accent = Color(hexString: theme.accentColor)
        return ZStack(alignment: .bottomLeading) {
            wallpaperGradient(for: theme)
            luminanceModulationLayer(for: theme)
            VStack(spacing: 8) {
                miniMenuBar(for: theme)
                miniWidgetsGrid(for: theme, accent: accent)
                Spacer(minLength: 0)
            }
            liveThemeBadge(for: theme)
                .padding(10)
        }
        .frame(maxWidth: .infinity)
        .frame(height: SettingsMetrics.preview.h)
        .clipShape(shape)
        .overlay {
            ZStack {
                shape.strokeBorder(SettingsTheme.edge, lineWidth: SettingsMetrics.groupRimWidth)
                shape.inset(by: SettingsMetrics.groupRimWidth)
                    .strokeBorder(
                        LinearGradient(
                            colors: theme.appearance == .dark
                                ? [Color.white.opacity(0.18), Color.clear]
                                : [Color.white.opacity(0.85), Color.white.opacity(0.15)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: SettingsMetrics.groupRimWidth
                    )
            }
            .allowsHitTesting(false)
        }
        .shadow(
            color: reducedTransparency ? .clear : Color.black.opacity(theme.appearance == .dark ? 0.24 : 0.08),
            radius: reducedTransparency ? 0 : 10,
            y: reducedTransparency ? 0 : 3
        )
    }

    /// 根据实时壁纸色调与系统外观绘制多段渐变微缩桌面壁纸底图。
    private func wallpaperGradient(for theme: ThemeState) -> LinearGradient {
        let bg = SettingsColors.wallpaperBg
        let colors: [Color] = switch theme.wallpaperTone {
        case .vibrant:
            [Color(rgbHex: bg.vibA), Color(rgbHex: bg.vibB), Color(rgbHex: bg.vibC)]
        case .light:
            [Color(rgbHex: bg.lightA), Color(rgbHex: bg.lightB)]
        case .dark:
            [Color(rgbHex: bg.darkA), Color(rgbHex: bg.darkB)]
        }
        return LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    /// 随实时壁纸相对亮度叠加极轻明暗调制层以直观体现亮度变化。
    private func luminanceModulationLayer(for theme: ThemeState) -> some View {
        let clamped = max(0.0, min(1.0, theme.wallpaperLuminance))
        let isBright = clamped >= 0.5
        let strength = abs(clamped - 0.5) * 0.22
        return (isBright ? Color.white : Color.black).opacity(strength)
    }

    /// 渲染预览卡顶部 14pt 微缩 macOS 菜单栏。
    private func miniMenuBar(for theme: ThemeState) -> some View {
        let isDark = theme.appearance == .dark
        let fill = reducedTransparency
            ? Color(rgbHex: isDark ? SettingsColors.surfaceD.side : SettingsColors.surfaceL.side)
            : (isDark ? Color.black.opacity(0.32) : Color.white.opacity(0.55))
        return HStack(spacing: 5) {
            Circle().fill(isDark ? Color.white.opacity(0.75) : Color.black.opacity(0.65)).frame(width: 4, height: 4)
            Capsule().fill(isDark ? Color.white.opacity(0.45) : Color.black.opacity(0.35)).frame(width: 24, height: 3)
            Spacer()
            Capsule().fill(isDark ? Color.white.opacity(0.50) : Color.black.opacity(0.40)).frame(width: 18, height: 3)
        }
        .padding(.horizontal, 10)
        .frame(height: SettingsMetrics.preview.menuH)
        .background(fill)
    }

    /// 渲染遵循 4-4-4 中央净空构图的左右双轨与双联方砖微缩液态玻璃小组件群。
    private func miniWidgetsGrid(for theme: ThemeState, accent: Color) -> some View {
        HStack(alignment: .top, spacing: 10) {
            leftMiniRail(for: theme, accent: accent)
                .frame(maxWidth: .infinity)
            Spacer(minLength: 42)
            rightMiniRail(for: theme, accent: accent)
                .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 12)
    }

    /// 渲染左侧项目舱主卡与带底部微卡芯片的上下文简报微缩轨道。
    private func leftMiniRail(for theme: ThemeState, accent: Color) -> some View {
        let ink = theme.appearance == .dark ? Color.white : Color(rgbHex: SettingsColors.slateInk)
        return VStack(spacing: 6) {
            miniSurface(theme: theme, borderColor: accent.opacity(0.45), height: 52) {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 5) {
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(Color(rgbHex: SettingsColors.grads.git.0))
                            .frame(width: 11, height: 11)
                        Text(SettingsText.appearance.mProj)
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(ink.opacity(0.92))
                            .lineLimit(1)
                    }
                    Capsule()
                        .fill(Color(rgbHex: SettingsColors.grads.git.0, opacity: 0.55))
                        .frame(width: 78, height: 3.5)
                    Capsule().fill(ink.opacity(0.22)).frame(width: 54, height: 3)
                }
            }
            miniSurface(theme: theme, borderColor: accent.opacity(0.65), height: 42) {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 5) {
                        Capsule().fill(Color(rgbHex: SettingsColors.grads.ai.0)).frame(width: 2.5, height: 11)
                        Text(SettingsText.appearance.mBrief)
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(ink.opacity(0.92))
                            .lineLimit(1)
                    }
                    HStack(spacing: 4) {
                        Capsule().fill(ink.opacity(0.18)).frame(maxWidth: .infinity).frame(height: 8)
                        Capsule().fill(ink.opacity(0.18)).frame(maxWidth: .infinity).frame(height: 8)
                    }
                }
            }
        }
    }

    /// 渲染右侧端口雷达卡与下方并排微缩最近文件及速记便签双联方砖轨道。
    private func rightMiniRail(for theme: ThemeState, accent: Color) -> some View {
        let ink = theme.appearance == .dark ? Color.white : Color(rgbHex: SettingsColors.slateInk)
        let green = Color(rgbHex: SettingsColors.statusDot.green)
        return VStack(spacing: 6) {
            miniSurface(theme: theme, borderColor: accent.opacity(0.35), height: 46) {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 5) {
                        Circle().fill(green).frame(width: 6, height: 6)
                        Text(SettingsText.appearance.mPorts)
                            .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(ink.opacity(0.92))
                            .lineLimit(1)
                    }
                    HStack(spacing: 4) {
                        Capsule().fill(green.opacity(0.45)).frame(width: 34, height: 4)
                        Capsule().fill(ink.opacity(0.22)).frame(width: 48, height: 4)
                    }
                }
            }
            rightTwinMiniTiles(for: theme, ink: ink)
        }
    }

    /// 渲染右轨底部的最近文件与暖金速记便签并排双联微缩方砖。
    private func rightTwinMiniTiles(for theme: ThemeState, ink: Color) -> some View {
        let gold = Color(rgbHex: SettingsColors.grads.diag.0)
        return HStack(spacing: 6) {
            miniSurface(theme: theme, borderColor: nil, height: 48) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 4) {
                        Circle().fill(Color(rgbHex: SettingsColors.grads.inbox.0)).frame(width: 5.5, height: 5.5)
                        Text(SettingsText.appearance.mInbox)
                            .font(.system(size: 8.5, weight: .semibold))
                            .foregroundStyle(ink.opacity(0.92))
                            .lineLimit(1)
                    }
                    Capsule().fill(ink.opacity(0.22)).frame(width: 38, height: 3)
                    Capsule().fill(ink.opacity(0.15)).frame(width: 28, height: 3)
                }
            }
            miniSurface(theme: theme, borderColor: nil, height: 48) {
                VStack(alignment: .leading, spacing: 4) {
                    Capsule().fill(gold.opacity(0.88)).frame(height: 2.5)
                    Text(SettingsText.appearance.mNote)
                        .font(.system(size: 8.5, weight: .semibold))
                        .foregroundStyle(ink.opacity(0.92))
                        .lineLimit(1)
                    Capsule().fill(gold.opacity(0.32)).frame(width: 36, height: 3)
                }
            }
        }
    }

    /// 渲染单枚 8pt 圆角微缩液态玻璃小组件底座并实时响应降透实面降级。
    private func miniSurface(
        theme: ThemeState,
        borderColor: Color?,
        height: CGFloat,
        @ViewBuilder content: () -> some View
    ) -> some View {
        let isDark = theme.appearance == .dark
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        let cardBg = reducedTransparency
            ? Color(rgbHex: isDark ? SettingsColors.surfaceD.card : SettingsColors.surfaceL.card)
            : (isDark ? Color.white.opacity(0.14) : Color.white.opacity(0.64))
        let resolvedBorder = borderColor ?? (isDark ? Color.white.opacity(0.22) : Color.white.opacity(0.82))
        return content()
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: height, maxHeight: height, alignment: .topLeading)
            .background(cardBg, in: shape)
            .overlay(shape.strokeBorder(resolvedBorder, lineWidth: SettingsMetrics.divider.thickness))
    }

    /// 渲染左下角实时展示中文外观、中文壁纸色调与等宽亮度值的 22pt 主题角标胶囊。
    private func liveThemeBadge(for theme: ThemeState) -> some View {
        let isDark = theme.appearance == .dark
        let modeLabel = isDark ? SettingsText.appearance.dark : SettingsText.appearance.light
        let toneLabel = wallpaperToneLabel(theme.wallpaperTone)
        let text = String(
            format: SettingsText.appearance.badgeFmt,
            modeLabel,
            toneLabel,
            theme.wallpaperLuminance
        )
        let bg = reducedTransparency
            ? Color(rgbHex: isDark ? SettingsColors.surfaceD.card : SettingsColors.surfaceL.card)
            : Color.black.opacity(0.45)
        let fg = reducedTransparency && !isDark ? Color(rgbHex: SettingsColors.slateInk) : Color.white
        return Text(text)
            .font(.system(size: SettingsMetrics.font.mono, weight: .medium, design: .monospaced))
            .monospacedDigit()
            .foregroundStyle(fg)
            .padding(.horizontal, 9)
            .frame(height: 22)
            .background(bg, in: Capsule())
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.22), lineWidth: SettingsMetrics.divider.thickness))
    }

    /// 渲染包含外观模式、壁纸色调亮度条、系统强调色、窗口模式与无障碍双胶囊的状态卡片。
    private var systemLinkageSection: some View {
        let theme = viewModel.theme
        return VStack(alignment: .leading, spacing: 0) {
            SettingsSectionHeader(SettingsText.appearance.sec)
            SettingsGroupCard {
                appearanceModeRow(theme: theme)
                SettingsInsetDivider(hasIcon: true)
                wallpaperLuminanceRow(theme: theme)
                SettingsInsetDivider(hasIcon: true)
                accentColorRow(theme: theme)
                SettingsInsetDivider(hasIcon: true)
                windowModeRow
                SettingsInsetDivider(hasIcon: true)
                accessibilityStatusRow(theme: theme)
            }
        }
    }

    /// 渲染当前浅色或深色系统外观状态行。
    private func appearanceModeRow(theme: ThemeState) -> some View {
        let isDark = theme.appearance == .dark
        return SettingsRow(
            iconSymbol: isDark ? "moon.stars.fill" : "sun.max.fill",
            iconGradient: SettingsBadgeGradient(SettingsColors.grads.appear),
            title: SettingsText.appearance.mode
        ) {
            StatusPillBadge(
                text: isDark ? SettingsText.appearance.dark : SettingsText.appearance.light,
                tone: .neutral
            )
        }
    }

    /// 渲染壁纸色调标签、110pt 黑白渐变亮度可视化进度条与等宽亮度数值行。
    private func wallpaperLuminanceRow(theme: ThemeState) -> some View {
        let clamped = max(0.0, min(1.0, theme.wallpaperLuminance))
        let toneText = wallpaperToneLabel(theme.wallpaperTone)
        let lumText = String(format: SettingsText.appearance.lumFmt, clamped)
        return SettingsRow(
            iconSymbol: "photo.fill",
            iconGradient: SettingsBadgeGradient(SettingsColors.grads.ai),
            title: SettingsText.appearance.wall
        ) {
            HStack(spacing: 8) {
                Text(toneText)
                    .font(.system(size: SettingsMetrics.font.sub))
                    .foregroundStyle(SettingsTheme.detail)
                luminanceTrack(value: clamped)
                Text(lumText)
                    .font(.system(size: SettingsMetrics.font.mono, weight: .medium, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(SettingsTheme.ink)
            }
        }
    }

    /// 渲染宽 110pt 高 6pt 的左黑右白渐变亮度轨道与白描边指示圆点。
    private func luminanceTrack(value: Double) -> some View {
        let width = SettingsMetrics.preview.lumW
        let height = SettingsMetrics.preview.lumH
        let dotSize: CGFloat = 10
        let offsetX = CGFloat(value) * (width - dotSize)
        return ZStack(alignment: .leading) {
            Capsule()
                .fill(LinearGradient(colors: [.black, .white], startPoint: .leading, endPoint: .trailing))
                .frame(width: width, height: height)
                .overlay(Capsule().strokeBorder(Color.secondary.opacity(0.35), lineWidth: 0.5))
            Circle()
                .fill(SettingsTheme.accentBlue)
                .frame(width: dotSize, height: dotSize)
                .overlay(Circle().strokeBorder(Color.white, lineWidth: 1.5))
                .offset(x: offsetX)
        }
        .frame(width: width, height: dotSize)
    }

    /// 渲染 14pt 圆形系统强调色块与等宽 Hex 色值行。
    private func accentColorRow(theme: ThemeState) -> some View {
        SettingsRow(
            iconSymbol: "paintpalette.fill",
            iconGradient: SettingsBadgeGradient(SettingsColors.grads.brand),
            title: SettingsText.appearance.accent
        ) {
            HStack(spacing: 7) {
                Circle()
                    .fill(Color(hexString: theme.accentColor))
                    .frame(width: SettingsMetrics.icons.swatch, height: SettingsMetrics.icons.swatch)
                    .overlay(Circle().strokeBorder(Color.primary.opacity(0.22), lineWidth: 0.5))
                Text(theme.accentColor)
                    .font(.system(size: SettingsMetrics.font.sub, weight: .medium, design: .monospaced))
                    .foregroundStyle(SettingsTheme.ink)
                    .monospacedDigit()
            }
        }
    }

    /// 渲染桌面底层态或 HUD 浮现态窗口双态状态行。
    private var windowModeRow: some View {
        let isHUD = viewModel.windowMode == .hud
        return SettingsRow(
            iconSymbol: "macwindow",
            iconGradient: SettingsBadgeGradient(SettingsColors.grads.general),
            title: SettingsText.appearance.win
        ) {
            StatusPillBadge(
                text: isHUD ? SettingsText.appearance.hud : SettingsText.appearance.desktop,
                tone: isHUD ? .warning : .granted
            )
        }
    }

    /// 渲染并排展示降低透明度与减弱动态效果实时开关的双微胶囊无障碍行。
    private func accessibilityStatusRow(theme: ThemeState) -> some View {
        SettingsRow(
            iconSymbol: "figure.stand",
            iconGradient: SettingsBadgeGradient(SettingsColors.grads.perm),
            title: SettingsText.appearance.a11y
        ) {
            HStack(spacing: 6) {
                StatusPillBadge(
                    text: theme.reducedTransparency ? SettingsText.appearance.rtOn : SettingsText.appearance.rtOff,
                    tone: theme.reducedTransparency ? .warning : .neutral,
                    showDot: false
                )
                StatusPillBadge(
                    text: theme.reducedMotion ? SettingsText.appearance.rmOn : SettingsText.appearance.rmOff,
                    tone: theme.reducedMotion ? .warning : .neutral,
                    showDot: false
                )
            }
        }
    }

    /// 将壁纸色调枚举映射为中文语义展示标签。
    private func wallpaperToneLabel(_ tone: WallpaperTone) -> String {
        switch tone {
        case .dark: SettingsText.appearance.dark
        case .light: SettingsText.appearance.light
        case .vibrant: SettingsText.appearance.vibrant
        }
    }
}
